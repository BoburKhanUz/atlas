// Package app is the lookly command:
//   - serve: the HTTP API;
//   - worker: the background jobs (River);
//   - health: probes a running server (the container's health check: the
//     image has no shell or curl);
//   - health --worker: checks the worker's heartbeat in the database (the
//     worker container's health check);
//   - migrate: makes or continues the schema, then River's tables (ADR 0007);
//   - migrate river: creates River's tables in their own schema;
//   - eval: the AI evaluation's cases through this server's pipeline;
//   - ai-digest, ai-monitor: operator tools (a user id's rollout digest;
//     the AI dashboard and alerts from log files). They read no
//     configuration (ai-monitor reads TZ, for local times);
//   - demo-seed: the store reviewers' demo account from a manifest and
//     photos (deploy/demo/README.md), with the server's configuration and
//     no AI call;
//   - admin create, admin reset: the admin panel's first Super Admin, and
//     the recovery of an admin who lost their password or authenticator
//     (docs/plan/B8.md); the database only.
package app

import (
	"context"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"net"
	"net/http"
	"strings"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/accounts"
	"lookly/internal/admin"
	"lookly/internal/ai"
	"lookly/internal/aicalls"
	"lookly/internal/aireports"
	"lookly/internal/apppolicy"
	"lookly/internal/appsettings"
	"lookly/internal/appversion"
	"lookly/internal/auth"
	"lookly/internal/clienterrors"
	"lookly/internal/color"
	"lookly/internal/config"
	"lookly/internal/database"
	"lookly/internal/engine"
	"lookly/internal/geoip"
	"lookly/internal/health"
	"lookly/internal/heartbeat"
	"lookly/internal/httpapi"
	"lookly/internal/idempotency"
	"lookly/internal/imaging"
	"lookly/internal/jobs"
	"lookly/internal/legal"
	"lookly/internal/mail"
	"lookly/internal/maintenance"
	"lookly/internal/media"
	"lookly/internal/notices"
	"lookly/internal/outfits"
	"lookly/internal/payments"
	"lookly/internal/profile"
	"lookly/internal/quota"
	"lookly/internal/ratelimit"
	"lookly/internal/sealing"
	"lookly/internal/session"
	"lookly/internal/sms"
	"lookly/internal/storage"
	"lookly/internal/stores"
	"lookly/internal/stylist"
	"lookly/internal/subscriptions"
	"lookly/internal/telegram"
	"lookly/internal/vision"
	"lookly/internal/wardrobe"
	"lookly/internal/weather"
	"lookly/migrations"
)

// version is stamped at build time: -ldflags "-X lookly/internal/app.version=<v>".
var version = "dev"

const (
	usage = "usage: lookly serve | worker | health [--worker] | migrate | migrate river | eval (see lookly eval --help) | ai-digest <user id>... | ai-monitor --input=<log file>... (see docs/ai/monitoring.md) | demo-seed --manifest <file> [--apply] [--reset] | admin create|reset (see lookly admin)"

	// Exit codes: 1 a runtime failure, 2 a usage or configuration error.
	exitFailure = 1
	exitUsage   = 2

	healthPingTimeout = 2 * time.Second
	healthProbeWait   = 3 * time.Second
)

// Server timeouts. Long work (AI, image variants) runs in background jobs,
// so no request needs more than these.
const (
	readHeaderTimeout = 5 * time.Second
	readTimeout       = 30 * time.Second
	writeTimeout      = 60 * time.Second
	idleTimeout       = 120 * time.Second
	maxHeaderBytes    = 16 << 10
	// picturesAtOnce is how many uploaded pictures are processed at a time:
	// each can take hundreds of megabytes while decoded (ADR 0009).
	picturesAtOnce = 2
)

// Run executes one command and returns the process exit code. ctx ends the
// command (main cancels it on SIGINT/SIGTERM).
func Run(ctx context.Context, args []string, getenv func(string) (string, bool), stdout, stderr io.Writer) int {
	return run(ctx, args, getenv, legal.Current(), stdout, stderr)
}

// run is Run with the legal texts that production start-up checks (open).
func run(ctx context.Context, args []string, getenv func(string) (string, bool), texts legal.Texts, stdout, stderr io.Writer) int {
	if len(args) > 0 && args[0] == "eval" {
		return RunEval(ctx, args[1:], getenv, osStdin, stdout, stderr)
	}
	if len(args) > 0 && args[0] == "ai-digest" {
		return aiDigest(args[1:], stdout, stderr)
	}
	if len(args) > 0 && args[0] == "ai-monitor" {
		return aiMonitor(args[1:], getenv, stdout, stderr)
	}
	if len(args) > 0 && args[0] == "admin" {
		return adminCommand(ctx, args[1:], getenv, stdout, stderr)
	}
	if len(args) > 0 && args[0] == "demo-seed" {
		return demoSeed(ctx, args[1:], getenv, texts, stdout, stderr)
	}
	switch strings.Join(args, " ") {
	case "serve":
		return serve(ctx, getenv, texts, stdout, stderr)
	case "worker":
		return worker(ctx, getenv, texts, stdout, stderr)
	case "health":
		return probe(ctx, getenv, stderr)
	case "health --worker":
		return probeWorker(ctx, getenv, stdout, stderr)
	case "migrate":
		return migrate(ctx, getenv, stdout, stderr)
	case "migrate river":
		return migrateRiver(ctx, getenv, stdout, stderr)
	default:
		fmt.Fprintln(stderr, usage)
		return exitUsage
	}
}

// api builds the HTTP API over the database: the domain services, the gate
// every request passes, and the router generated from the contract. geo is
// the GeoIP database (nil: none).
func api(cfg config.Config, pool *pgxpool.Pool, log *slog.Logger, images storage.Store, geo *geoip.Locator) (http.Handler, error) {
	queue, err := jobs.NewQueue(pool, log)
	if err != nil {
		return nil, fmt.Errorf("job queue: %w", err)
	}
	tokens := auth.NewTokens(cfg.JWTSecret)
	sessions := session.New(pool, session.Config{
		Tokens:     tokens,
		Keys:       session.Keys{Active: cfg.SessionEncKey, DecryptOnly: cfg.SessionDecryptKeys},
		AccessTTL:  cfg.AccessTokenTTL,
		RefreshTTL: cfg.RefreshTokenTTL,
		Log:        log,
	})
	consent := legal.NewService(pool)
	limiter := ratelimit.New(pool, cfg.JWTSecret)
	// Phone sign-in (B9): the gateway connected in the admin panel, or the
	// provider of the server's settings; none sends nothing.
	smsKeys := sms.NewKeys(sealing.Keys{Active: cfg.SessionEncKey, DecryptOnly: cfg.SessionDecryptKeys})
	smsGateway := sms.NewGateway(sms.GatewayConfig{Pool: pool, Keys: smsKeys, Server: cfg.SMS, Log: log})
	users := accounts.New(accounts.Config{
		Pool: pool, Sessions: sessions, Limiter: limiter, Consent: consent, Hasher: auth.Bcrypt{}, Log: log,
		Queue: queue, MailEnabled: cfg.Mail.Enabled(),
		SMS: smsGateway, CodeSecret: cfg.JWTSecret,
	})
	forecasts := weather.New(pool, weatherProvider(cfg), limiter, log)
	// The AI: every call (and every colour analysis) told to the monitoring
	// and kept as a call record (the AI centre's figures, B8.4), every
	// request to the monitoring, the day's quotas, the providers the
	// configuration names.
	monitor := ai.NewMonitor(log, string(cfg.Env))
	records := aicalls.New(pool, log)
	settings := appsettings.New(pool, log, cfg.Env)
	// The mobile app's version policy and maintenance mode
	// (docs/plan/P0-app-policy.md): the gate reads it on every request of the
	// app; a Super Admin's save reads it again at once. The payments'
	// settings (B11) are read from it too.
	appPolicy := apppolicy.New(apppolicy.Config{Loader: settings, Log: log, ColorProfile: cfg.ColorProfile})
	// Premium (B11): each user's limits and features by their tier.
	subs := subscriptions.New(pool, appPolicy, log)
	tiers := subscriptions.Tiers{S: subs}
	quotas := quota.New(pool, monitor, log, quota.WithTiers(tiers))
	pay := newPayments(cfg, pool, subs, log)
	storeService, err := newStores(cfg, subs, log)
	if err != nil {
		return nil, fmt.Errorf("stores: %w", err)
	}
	models, err := ai.NewClient(cfg.AI, ai.DefaultAddresses, ai.Recorders{monitor, records})
	if err != nil {
		return nil, fmt.Errorf("AI providers: %w", err)
	}
	pictures := imaging.NewProcessor(picturesAtOnce)
	keys := idempotency.New(pool)
	// The admin panel's sign-in (B8): its authenticator secrets are sealed
	// under keys derived from the session encryption keys.
	adminAccounts := admin.New(admin.Config{Pool: pool, Hasher: auth.Bcrypt{}, Tiers: tiers})
	adminSettings := admin.NewSettings(adminAccounts, limiter, settings)
	adminSettings.AfterSave(appPolicy.Refresh)
	admins := admin.NewAuth(admin.AuthConfig{
		Service: adminAccounts,
		Limiter: limiter,
		Keys:    admin.Keys{Active: cfg.SessionEncKey, DecryptOnly: cfg.SessionDecryptKeys},
		Log:     log,
	})
	server := httpapi.NewServer(httpapi.Services{
		AdminSMS: admin.NewSMS(admin.SMSConfig{
			Service: adminAccounts, Limiter: limiter, Codes: admins, Keys: smsKeys, Gateway: smsGateway, Tester: users,
		}),
		AdminTelegram: newAdminTelegram(cfg, adminAccounts, limiter, admins, adminSettings, log),
		Telegram: telegram.NewWebhook(telegram.WebhookConfig{
			Pool: pool, Limiter: limiter, Site: cfg.PublicBaseURL, Support: SupportContact(settings), Log: log,
			SignInOn: appPolicy.TelegramSignInOn, NoticesOn: appPolicy.TelegramNotificationsOn, Queue: queue,
		}),
		Health:   health.New(pool, version, healthPingTimeout),
		Accounts: users,
		Sessions: sessions,
		Legal:    consent,
		Profile:  profile.New(pool),
		Wardrobe: wardrobe.New(pool, images, log),
		Weather:  forecasts,
		Outfits: outfits.New(pool, forecasts, limiter, outfits.NewPicker(outfits.PickerConfig{
			Pool: pool, Client: models, Quotas: quotas, Monitor: monitor, Route: cfg.AI.Outfit, Rollout: cfg.AI.Rollout,
			Allowed: appPolicy.OutfitAIAllowed, Consented: consent.AIAllowed, Queue: queue, Log: log,
		}), appPolicy.ColorProfileAllowed, log),
		Uploads: wardrobe.NewUploads(wardrobe.UploadsConfig{
			Pool: pool, Images: images, Processor: pictures, Queue: queue, Limiter: limiter, Keys: keys, Log: log, Tiers: tiers,
			Analyzer: vision.NewAnalyzer(vision.AnalyzerConfig{
				Client: models, Quotas: quotas, Pictures: pictures, Monitor: monitor, Settings: cfg.AI.Vision, Rollout: cfg.AI.Rollout, Allowed: appPolicy.VisionAIAllowed, Log: log,
			}),
		}),
		Quotas: quotas,
		Checks: wardrobe.NewChecks(wardrobe.ChecksConfig{
			Pool: pool, Images: images, Processor: pictures, Queue: queue, Limiter: limiter, Keys: keys, Log: log, Tiers: tiers,
			Analyzer: vision.NewAnalyzer(CheckAnalyzer(cfg.Env, vision.AnalyzerConfig{
				Client: models, Quotas: quotas, Pictures: pictures, Monitor: monitor, Settings: cfg.AI.Vision, Rollout: cfg.AI.Rollout, Allowed: appPolicy.VisionAIAllowed, Log: log,
			})),
		}),
		Stylist: stylist.New(stylist.Config{
			Pool: pool, Keys: keys, Client: models, Quotas: quotas, Monitor: monitor, Route: cfg.AI.Stylist, Rollout: cfg.AI.Rollout, Log: log,
			Queue: queue,
		}),
		Colors:          color.NewService(pool, pictures, monitor, records, quotas, log),
		Reports:         clienterrors.NewService(limiter, log, clienterrors.NewRecords(pool, log)),
		AiReports:       aireports.New(pool, log),
		AdminAiReports:  admin.NewAiReports(adminAccounts, limiter),
		Settings:        settings,
		Admin:           admins,
		AdminAccounts:   admin.NewAccounts(admin.AccountsConfig{Service: adminAccounts, Limiter: limiter, Queue: queue, MailEnabled: cfg.Mail.Enabled()}),
		AdminUsers:      admin.NewUserActions(admin.UserActionsConfig{Service: adminAccounts, Limiter: limiter, Sessions: sessions, Accounts: users, Codes: admins}),
		AdminAI:         admin.NewAICentre(pool, settings, AdminAISettings(cfg.AI)),
		AdminDashboard:  admin.NewDashboard(pool, settings),
		AdminStatistics: admin.NewStatistics(pool),
		AdminInsights:   admin.NewInsights(pool),
		AdminSettings:   adminSettings,
		Subscriptions:   subs,
		Stores:          storeService,
		Payments:        pay,
		AdminPaymentKeys: admin.NewPaymentKeys(admin.PaymentKeysConfig{
			Service: adminAccounts, Limiter: limiter, Codes: admins, Seals: paymentSeals(cfg), Ways: pay,
		}),
		ConsentLimiter: limiter,
		BillingLimiter: limiter,
		AdminStatus: admin.NewSystemStatus(admin.SystemStatusConfig{
			Pool: pool, Storage: storage.CheckOf(images), Jobs: jobs.Scheduled(),
			Version: version, StartedAt: time.Now(), MinAppVersion: minAppVersionText(cfg.MinAppVersion), Log: log,
		}),
		Media:              media.NewSigner(cfg.MediaSigningSecret, cfg.MediaURLTTL, cfg.PublicBaseURL),
		Images:             images,
		CookieSecure:       cfg.CookieSecure,
		TrustProxy:         cfg.TrustProxy,
		MinAppVersion:      cfg.MinAppVersion,
		AppPolicy:          appPolicy,
		GeoIP:              geo,
		ServerColorProfile: cfg.ColorProfile,
		ServerAI:           httpapi.ServerAI{Stylist: cfg.AI.Rollout.Stylist, Vision: cfg.AI.Rollout.Vision, Outfit: cfg.AI.Rollout.Outfit},
	})
	return httpapi.New(server, log, &httpapi.Gate{
		Tokens: tokens, Sessions: sessions, Consent: consent, Users: users, Admins: admins, TrustProxy: cfg.TrustProxy, HTTPSOnly: cfg.CookieSecure,
		MinAppVersion: cfg.MinAppVersion, Policy: appPolicy,
	}), nil
}

// newAdminTelegram manages the Telegram bot.
func newAdminTelegram(cfg config.Config, service *admin.Service, limiter *ratelimit.Limiter, codes *admin.Auth, settings *admin.SettingsService, log *slog.Logger) *admin.Telegram {
	client, tokens, webhook := telegramBot(cfg)
	return admin.NewTelegram(admin.TelegramConfig{
		Service: service, Limiter: limiter, Codes: codes, API: client, Tokens: tokens, WebhookURL: webhook, Settings: settings, Log: log,
	})
}

// telegramBot is what the server and the worker reach the bot with: Telegram
// itself, unless a test names a stand-in (never on a deployed server), the
// keys its token is sealed with, and the webhook's address ("" for none).
func telegramBot(cfg config.Config) (*telegram.Client, telegram.Tokens, string) {
	api, real := cfg.TelegramAPI, cfg.TelegramAPI == ""
	if real {
		api = telegram.API
	}
	webhook, _ := telegram.WebhookURL(cfg.PublicBaseURL, real)
	return telegram.NewClient(api), telegram.NewTokens(sealing.Keys{Active: cfg.SessionEncKey, DecryptOnly: cfg.SessionDecryptKeys}), webhook
}

// SupportContact is the contact the bot names: the support's Telegram, or
// its e-mail when there is no Telegram.
func SupportContact(settings *appsettings.Service) func(context.Context) (string, error) {
	return func(ctx context.Context) (string, error) {
		support, err := settings.Support(ctx)
		switch {
		case err != nil:
			return "", err
		case support.Telegram != nil:
			return "@" + *support.Telegram, nil
		case support.Email != nil:
			return *support.Email, nil
		}
		return "", nil
	}
}

// storeTimeout bounds one call to a store's API.
const storeTimeout = 10 * time.Second

// newStores is the stores' service over the configured stores: a store
// whose keys are not set is not configured, and its calls are refused.
func newStores(cfg config.Config, subs *subscriptions.Service, log *slog.Logger) (*stores.Service, error) {
	client := &http.Client{Timeout: storeTimeout}
	var (
		google *stores.GooglePlay
		push   *stores.PushVerifier
		apple  *stores.AppleVerifier
	)
	p := cfg.Payments
	if account := p.GooglePlayServiceAccount; account != nil {
		var err error
		google, err = stores.NewGooglePlay(account.ClientEmail, account.PrivateKey, account.TokenURI, p.GooglePlayPackage, stores.GooglePlayAPI, client, p.GoogleRealPurchases, time.Now)
		if err != nil {
			return nil, err
		}
		push = stores.NewPushVerifier(p.GoogleRTDNAudience, p.GoogleRTDNServiceAccount, stores.GoogleCerts, client, time.Now)
	}
	if p.AppleRootCA != nil {
		apple = stores.NewAppleVerifier(p.AppleRootCA, p.AppleBundleID, p.AppleEnvironment, p.AppleAppID)
	}
	return stores.NewService(subs, google, push, apple, time.Now, log), nil
}

// minAppVersionText is the oldest app version served, "" for every one.
func minAppVersionText(v *appversion.Version) string {
	if v == nil {
		return ""
	}
	return v.String()
}

// weatherProvider is who the configuration says is asked for the weather.
func weatherProvider(cfg config.Config) weather.Provider {
	if cfg.WeatherProvider == config.WeatherMock {
		return weather.Mock{}
	}
	return weather.NewOpenMeteo(weather.OpenMeteoURL, nil, 0)
}

// storageCheckTimeout bounds the question to the bucket at start.
const storageCheckTimeout = 10 * time.Second

// openStorage opens the image storage; nil and the exit code when it
// cannot be used. A directory that is not there and a bucket that refuses
// the request (its name, the credentials) are settings to fix: the command
// does not start. A bucket that cannot be reached right now may come back:
// that is logged, and the command starts.
func openStorage(ctx context.Context, cfg config.Config, log *slog.Logger, stderr io.Writer) (storage.Store, int) {
	if cfg.StorageDriver != config.StorageR2 {
		images, err := storage.NewLocal(cfg.StorageLocalDir)
		if err != nil {
			fmt.Fprintf(stderr, "STORAGE_LOCAL_DIR: %v\n", err)
			return nil, exitUsage
		}
		return images, 0
	}
	bucket, err := storage.NewR2(storage.R2Config{
		Endpoint: cfg.R2.Endpoint, Bucket: cfg.R2.Bucket, Region: cfg.R2.Region,
		AccessKeyID: cfg.R2.AccessKeyID, SecretAccessKey: cfg.R2.SecretAccessKey,
	})
	if err != nil {
		fmt.Fprintf(stderr, "R2: %v\n", err)
		return nil, exitUsage
	}
	checkCtx, cancel := context.WithTimeout(ctx, storageCheckTimeout)
	defer cancel()
	switch permanent, err := bucket.Check(checkCtx); {
	case err != nil && permanent:
		fmt.Fprintf(stderr, "R2 (R2_ENDPOINT, R2_BUCKET, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY): %v\n", err)
		return nil, exitUsage
	case err != nil:
		log.Error("the image bucket does not answer; starting all the same", "err", err.Error())
	}
	return bucket, 0
}

// openGeoIP opens the GeoIP database when LOOKLY_GEOIP_DB names one (nil
// without). One that cannot be opened is a setting to fix: the server does
// not start, as a server that silently never knew the country would hide
// the mistake.
func openGeoIP(cfg config.Config, log *slog.Logger, stderr io.Writer) (*geoip.Locator, int) {
	if cfg.GeoIPDB == "" {
		log.Info("no GeoIP database (LOOKLY_GEOIP_DB): GET /api/v1/app/language answers null")
		return nil, 0
	}
	geo, err := geoip.Open(cfg.GeoIPDB)
	if err != nil {
		fmt.Fprintf(stderr, "LOOKLY_GEOIP_DB: %v\n", err)
		return nil, exitUsage
	}
	return geo, 0
}

func serve(ctx context.Context, getenv func(string) (string, bool), texts legal.Texts, stdout, stderr io.Writer) int {
	cfg, log, pool, code := open(ctx, getenv, texts, stdout, stderr)
	if pool == nil {
		return code
	}
	defer pool.Close()

	if cfg.Env == config.Production && !cfg.TrustProxy {
		// Not refused: a server reached directly must not believe forwarding
		// headers. But behind the reverse proxy this setting is a mistake.
		log.Warn("TRUST_PROXY is not 1: client addresses are unknown, so sign-in is limited per account only and registration shares one limit")
	}
	// The images are served from here: a storage directory that is not
	// there would answer every image link with 404.
	images, code := openStorage(ctx, cfg, log, stderr)
	if images == nil {
		return code
	}
	geo, code := openGeoIP(cfg, log, stderr)
	if code != 0 {
		return code
	}
	// The database is closed only after a clean stop: when the grace period
	// runs out, srv.Close does not wait for running handlers, and one of them
	// may still be reading the memory-mapped file.
	abandoned := false
	defer func() {
		if !abandoned {
			_ = geo.Close()
		}
	}()
	handler, err := api(cfg, pool, log, images, geo)
	if err != nil {
		log.Error("server setup", "err", err.Error())
		return exitFailure
	}

	listener, err := net.Listen("tcp", cfg.HTTPAddr)
	if err != nil {
		log.Error("cannot listen", "addr", cfg.HTTPAddr, "err", err.Error())
		return exitFailure
	}
	srv := &http.Server{
		Handler:           handler,
		ReadHeaderTimeout: readHeaderTimeout,
		ReadTimeout:       readTimeout,
		WriteTimeout:      writeTimeout,
		IdleTimeout:       idleTimeout,
		MaxHeaderBytes:    maxHeaderBytes,
		ErrorLog:          slog.NewLogLogger(log.Handler(), slog.LevelWarn),
		// Requests keep running when the stop signal arrives; Shutdown waits for them.
		BaseContext: func(net.Listener) context.Context { return context.WithoutCancel(ctx) },
	}
	log.Info("starting", "version", version, "addr", listener.Addr().String(), "config", cfg)

	served := make(chan error, 1)
	go func() { served <- srv.Serve(listener) }()

	select {
	case err := <-served:
		log.Error("server stopped", "err", err.Error())
		return exitFailure
	case <-ctx.Done():
	}
	log.Info("stopping", "grace", cfg.ShutdownGrace.String())
	shutdownCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), cfg.ShutdownGrace)
	defer cancel()
	if err := srv.Shutdown(shutdownCtx); err != nil {
		log.Error("requests still running when the grace period ended", "err", err.Error())
		// Close the remaining connections: their requests' contexts end, so
		// running queries are cancelled and pool.Close (deferred) does not wait
		// on them past the grace period.
		if err := srv.Close(); err != nil {
			log.Error("closing connections", "err", err.Error())
		}
		abandoned = true
		return exitFailure
	}
	if err := <-served; !errors.Is(err, http.ErrServerClosed) {
		log.Error("server stopped", "err", err.Error())
		return exitFailure
	}
	log.Info("stopped")
	return 0
}

// probe asks the local server's /api/health: exit 0 on 200, 1 otherwise.
// It reads only LOOKLY_HTTP_ADDR (the container has the server's settings).
func probe(ctx context.Context, getenv func(string) (string, bool), stderr io.Writer) int {
	addr := ":8080"
	if v, ok := getenv("LOOKLY_HTTP_ADDR"); ok && strings.TrimSpace(v) != "" {
		addr = strings.TrimSpace(v)
	}
	host, port, err := net.SplitHostPort(addr)
	if err != nil {
		fmt.Fprintln(stderr, "LOOKLY_HTTP_ADDR: must be host:port or :port")
		return exitUsage
	}
	if host == "" || host == "0.0.0.0" || host == "::" {
		host = "127.0.0.1"
	}
	ctx, cancel := context.WithTimeout(ctx, healthProbeWait)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, "http://"+net.JoinHostPort(host, port)+"/api/health", nil)
	if err != nil {
		fmt.Fprintln(stderr, err)
		return exitFailure
	}
	// Straight to the local server: never through an HTTP proxy from the
	// environment.
	client := &http.Client{Transport: &http.Transport{Proxy: nil}}
	resp, err := client.Do(req)
	if err != nil {
		fmt.Fprintln(stderr, "unhealthy:", err)
		return exitFailure
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		fmt.Fprintln(stderr, "unhealthy: status", resp.StatusCode)
		return exitFailure
	}
	return 0
}

// probeWorker checks the worker's heartbeat: exit 0 when the last beat is
// at most heartbeat.MaxAge old, 1 when it is older, missing, or the
// database cannot be read within healthProbeWait. It reads only the
// database's settings.
func probeWorker(ctx context.Context, getenv func(string) (string, bool), stdout, stderr io.Writer) int {
	_, pool, code := openDatabase(ctx, getenv, io.Discard, stderr)
	if pool == nil {
		return code
	}
	defer pool.Close()
	ctx, cancel := context.WithTimeout(ctx, healthProbeWait)
	defer cancel()
	beat, err := heartbeat.Check(ctx, pool)
	if err != nil {
		fmt.Fprintln(stderr, "unhealthy:", err)
		return exitFailure
	}
	fmt.Fprintf(stdout, "healthy: the worker's last heartbeat was %s ago (version %s)\n", beat.Age.Round(time.Second), beat.Version)
	return 0
}

// worker runs the background jobs until ctx ends, then stops River within
// the grace period (running jobs are cancelled after it). Its heartbeat
// runs beside River, apart from it, from the jobs' start to the stop
// signal.
func worker(ctx context.Context, getenv func(string) (string, bool), texts legal.Texts, stdout, stderr io.Writer) int {
	cfg, log, pool, code := open(ctx, getenv, texts, stdout, stderr)
	if pool == nil {
		return code
	}
	defer pool.Close()
	if !reachable(ctx, pool, stderr) {
		return exitFailure
	}
	if err := jobs.CheckMigrated(ctx, pool); err != nil {
		fmt.Fprintln(stderr, err)
		return exitFailure
	}
	// The images of deleted accounts are removed here: a storage directory
	// that is not there would make that a silent no-op.
	images, code := openStorage(ctx, cfg, log, stderr)
	if images == nil {
		return code
	}
	sender := mail.New(cfg.Mail)
	settings := appsettings.New(pool, log, cfg.Env)
	centre := admin.NewAICentre(pool, settings, AdminAISettings(cfg.AI))
	// The uploads' analyses (B12): the providers the configuration names,
	// every call told to the monitoring and kept as a call record, the admin
	// panel's switch, a processing slot for every analysis at a time.
	monitor := ai.NewMonitor(log, string(cfg.Env))
	models, err := ai.NewClient(cfg.AI, ai.DefaultAddresses, ai.Recorders{monitor, aicalls.New(pool, log)})
	if err != nil {
		log.Error("worker setup: AI providers", "err", err.Error())
		return exitFailure
	}
	policy := apppolicy.New(apppolicy.Config{Loader: settings, Log: log, ColorProfile: cfg.ColorProfile})
	// Asked right before each call to an AI provider: a user may withdraw a
	// consent, or be blocked, while the work waits.
	consent := legal.NewService(pool)
	premium := subscriptions.New(pool, policy, log)
	workerQuotas := quota.New(pool, monitor, log, quota.WithTiers(subscriptions.Tiers{S: premium}))
	// One processor for both kinds of analysis: they share its memory.
	pictures := imaging.NewProcessor(jobs.AnalysisWorkers)
	analyzer := vision.NewAnalyzer(vision.AnalyzerConfig{
		Client: models, Quotas: workerQuotas, Pictures: pictures, Monitor: monitor,
		Settings: cfg.AI.Vision, Rollout: cfg.AI.Rollout, Allowed: policy.VisionAIAllowed, Consented: consent.AIAllowed, Log: log,
	})
	analyses := wardrobe.NewAnalyses(wardrobe.AnalysesConfig{
		Pool: pool, Images: images, Analyzer: analyzer, Events: monitor, Log: log,
	})
	// The purchase checks' analyses (BA2): the same analysis, strict and
	// under the purchase check's quota.
	checkAnalyses := wardrobe.NewCheckAnalyses(wardrobe.AnalysesConfig{
		Pool: pool, Images: images, Events: monitor, Log: log,
		Analyzer: vision.NewAnalyzer(CheckAnalyzer(cfg.Env, vision.AnalyzerConfig{
			Client: models, Quotas: workerQuotas, Pictures: pictures, Monitor: monitor,
			Settings: cfg.AI.Vision, Rollout: cfg.AI.Rollout, Allowed: policy.VisionAIAllowed, Consented: consent.AIAllowed, Log: log,
		})),
	})
	// The stylist's answers (B12 part 2): the same providers, the admin
	// panel's switch read before each answer. The unit an answer holds was
	// taken by the API; the worker only gives it back.
	answers := stylist.New(stylist.Config{
		Pool: pool, Client: models, Monitor: monitor, Route: cfg.AI.Stylist,
		Log: log, Allowed: policy.StylistAllowed, Consented: consent.AIAllowed, Events: monitor,
	})
	// The stylist's choices among generated outfits (B12 part 2): the same
	// providers, the admin panel's switch read before each choice. The unit
	// a choice holds was taken by the API; the worker only gives it back.
	picks := outfits.NewPicker(outfits.PickerConfig{
		Pool: pool, Client: models, Monitor: monitor, Route: cfg.AI.Outfit, Allowed: policy.OutfitAIAllowed, Consented: consent.AIAllowed, Events: monitor, Log: log,
	})
	bot, botTokens, webhook := telegramBot(cfg)
	messenger := telegram.NewMessenger(telegram.MessengerConfig{
		Pool: pool, Client: bot, Tokens: botTokens, Key: telegram.NewSignInKey(cfg.JWTSecret), WebhookURL: webhook, Log: log,
	})
	forecasts := weather.New(pool, weatherProvider(cfg), ratelimit.New(pool, cfg.JWTSecret), log)
	client, err := jobs.NewClient(pool, log, jobs.Workers{
		Telegram: messenger,
		Notices: notices.New(notices.Config{
			Pool: pool, Outlets: messenger, On: policy.TelegramNotificationsOn, Kinds: policy.TelegramNotices,
			Standing: consent.Standing, Premium: premium.StatusOfUser, Weather: forecasts.Current,
			// Only the morning's outfits are asked of it: it needs no picker,
			// no limits and no colour profile.
			Morning: outfits.New(pool, forecasts, nil, nil, nil, log).Morning, Log: log,
		}),
		PayX:            newPayments(cfg, pool, premium, log),
		Cleanup:         maintenance.New(pool),
		ResetMailer:     accounts.NewResetMailer(pool, sender, cfg.LinkOrigin(), log),
		CodeMailer:      accounts.NewCodeMailer(pool, sender, cfg.JWTSecret, log),
		Invites:         admin.NewInviteMailer(admin.New(admin.Config{Pool: pool}), sender, cfg.LinkOrigin(), log),
		Storage:         images,
		Sweeper:         wardrobe.NewSweeper(pool, images, log, nil, cfg.SweepMaxRemovals),
		Budget:          admin.NewBudgetWarner(centre, pool, sender, log),
		Analyses:        analyses,
		AnalysisTimeout: jobs.AnalysisTimeout(cfg.AI.Vision.Timeout),
		Rejected:        wardrobe.New(pool, images, log),
		Abandoned:       analyses,
		CheckAnalyses:   checkAnalyses,
		Checks:          wardrobe.New(pool, images, log),
		AbandonedChecks: checkAnalyses,
		Answers:         answers,
		AnswerTimeout:   jobs.AnswerTimeout(stylist.DeadlineMs * time.Millisecond),
		Picks:           picks,
		PickTimeout:     jobs.PickTimeout(picks.Budget()),
	})
	if err != nil {
		log.Error("worker setup", "err", database.Describe(err))
		return exitFailure
	}
	log.Info("worker starting", "version", version, "config", cfg)
	return runJobs(ctx, client, heartbeat.Config{DB: pool, Version: version, Log: log}, cfg.ShutdownGrace, log)
}

// jobsClient is River's client as the worker runs it.
type jobsClient interface {
	Start(ctx context.Context) error
	Stop(ctx context.Context) error
	StopAndCancel(ctx context.Context) error
}

// runJobs starts the jobs, and the heartbeat once they started, runs them
// until ctx ends, then stops them within grace (running jobs are cancelled
// after it). It returns once the heartbeat has stopped, so the caller may
// close the database.
func runJobs(ctx context.Context, client jobsClient, beat heartbeat.Config, grace time.Duration, log *slog.Logger) int {
	if err := client.Start(context.WithoutCancel(ctx)); err != nil {
		log.Error("worker start", "err", database.Describe(err))
		return exitFailure
	}
	// Only a worker whose jobs started beats: one that fails to start and
	// is restarted in a loop never looks healthy. The beat stops at the
	// stop signal, before the jobs do, and is waited for before returning.
	beats := heartbeat.Start(ctx, beat)
	defer func() { <-beats }()
	<-ctx.Done()
	log.Info("worker stopping", "grace", grace.String())
	stopCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), grace)
	defer cancel()
	if err := client.Stop(stopCtx); err != nil {
		log.Error("jobs still running when the grace period ended: cancelling them", "err", err.Error())
		cancelCtx, cancelStop := context.WithTimeout(context.WithoutCancel(ctx), 5*time.Second)
		defer cancelStop()
		if err := client.StopAndCancel(cancelCtx); err != nil {
			log.Error("cancelling jobs", "err", err.Error())
		}
		return exitFailure
	}
	log.Info("worker stopped")
	return 0
}

// migrate brings the database to the newest schema: the application's tables
// (migrations.Migrate: the Go migrations; on a database Prisma made, the
// baseline recorded as applied), then River's (idempotent; runs at the same
// time wait for each other).
func migrate(ctx context.Context, getenv func(string) (string, bool), stdout, stderr io.Writer) int {
	log, pool, code := openDatabase(ctx, getenv, stdout, stderr)
	if pool == nil {
		return code
	}
	defer pool.Close()
	if !reachable(ctx, pool, stderr) {
		return exitFailure
	}
	out, err := migrations.Migrate(ctx, pool)
	if err != nil {
		log.Error("migrate", "err", database.Describe(err))
		return exitFailure
	}
	switch {
	case out.RecordedBaseline:
		log.Info("schema: the database Prisma made is recorded at the baseline", "applied", out.Applied)
	case len(out.Applied) > 0:
		log.Info("schema: migrations applied", "versions", out.Applied)
	default:
		log.Info("schema: already current")
	}
	applied, err := jobs.Migrate(ctx, pool)
	if err != nil {
		log.Error("migrate river", "err", database.Describe(err))
		return exitFailure
	}
	if len(applied) == 0 {
		log.Info("river migrations already current", "schema", jobs.Schema)
	} else {
		log.Info("river migrations applied", "schema", jobs.Schema, "versions", applied)
	}
	return 0
}

// migrateRiver creates River's schema and tables (idempotent).
func migrateRiver(ctx context.Context, getenv func(string) (string, bool), stdout, stderr io.Writer) int {
	log, pool, code := openDatabase(ctx, getenv, stdout, stderr)
	if pool == nil {
		return code
	}
	defer pool.Close()
	if !reachable(ctx, pool, stderr) {
		return exitFailure
	}
	applied, err := jobs.Migrate(ctx, pool)
	if err != nil {
		log.Error("migrate river", "err", database.Describe(err))
		return exitFailure
	}
	if len(applied) == 0 {
		log.Info("river migrations already current", "schema", jobs.Schema)
	} else {
		log.Info("river migrations applied", "schema", jobs.Schema, "versions", applied)
	}
	return 0
}

// open loads the configuration and opens the pool. On failure it prints the
// reason and returns a nil pool with the exit code. Production refuses legal
// texts that are not the lawyer's final ones (D7): users would be asked to
// accept drafts. Staging, development and test serve the drafts.
func open(ctx context.Context, getenv func(string) (string, bool), texts legal.Texts, stdout, stderr io.Writer) (config.Config, *slog.Logger, *pgxpool.Pool, int) {
	cfg, err := config.Load(getenv)
	if err != nil {
		fmt.Fprintln(stderr, err)
		return config.Config{}, nil, nil, exitUsage
	}
	if cfg.Env == config.Production {
		if err := texts.CheckFinal(); err != nil {
			fmt.Fprintf(stderr, "LOOKLY_ENV=production refuses to start: %v (put in the lawyer's final texts: docs/release/legal-update.md)\n", err)
			return config.Config{}, nil, nil, exitUsage
		}
	}
	// The WebP encoder must be the one this project ships (ADR 0009).
	if err := imaging.CheckEncoder(); err != nil {
		fmt.Fprintln(stderr, err)
		return config.Config{}, nil, nil, exitUsage
	}
	log := slog.New(slog.NewJSONHandler(stdout, &slog.HandlerOptions{Level: cfg.LogLevel}))
	pool, err := database.Open(ctx, cfg)
	if err != nil {
		fmt.Fprintln(stderr, err)
		return config.Config{}, nil, nil, exitUsage
	}
	return cfg, log, pool, 0
}

// openDatabase is open for the commands that work on the database alone (the
// migrations): only the database's settings are read, not the server's
// secrets.
func openDatabase(ctx context.Context, getenv func(string) (string, bool), stdout, stderr io.Writer) (*slog.Logger, *pgxpool.Pool, int) {
	cfg, err := config.LoadDatabase(getenv)
	if err != nil {
		fmt.Fprintln(stderr, err)
		return nil, nil, exitUsage
	}
	log := slog.New(slog.NewJSONHandler(stdout, &slog.HandlerOptions{Level: cfg.LogLevel}))
	pool, err := database.Open(ctx, cfg)
	if err != nil {
		fmt.Fprintln(stderr, err)
		return nil, nil, exitUsage
	}
	return log, pool, 0
}

// reachable checks the database before a command that needs it from the
// start (serve does not: it starts while the database is down). The driver's
// error names the user, database and host: database.Describe gives the
// reason without them.
func reachable(ctx context.Context, pool *pgxpool.Pool, stderr io.Writer) bool {
	ctx, cancel := context.WithTimeout(ctx, database.ConnectTimeout)
	defer cancel()
	if err := pool.Ping(ctx); err != nil {
		fmt.Fprintf(stderr, "cannot reach the database: %s; check DATABASE_URL and that PostgreSQL is running\n", database.Describe(err))
		return false
	}
	return true
}

// AdminAISettings are the AI settings the admin panel's AI centre shows:
// each part's provider and model, whether the keys are set, the prompt and
// analysis versions, and the daily limits.
func AdminAISettings(cfg config.AI) admin.AISettings {
	return admin.NewAISettings(cfg, admin.AIRoute{Provider: color.Provider, Model: color.Version}, admin.PromptVersions{
		Stylist: stylist.PromptVersion, ClothingAnalysis: vision.AnalysisVersion,
		OutfitRanking: engine.RankingVersion, OutfitEngine: engine.Version, ColorAnalysis: color.Version,
	})
}

// CheckAnalyzer is the garment analyzer's configuration for the buying
// advisor's checks (docs/plan/BA2.md): charged under the purchase check's
// quota, and strict: refused (AI_UNAVAILABLE) where the owner's switch or
// the rollout leaves the user out, and the development mock analyses only
// on a development or test server (an allow-list: any other environment is
// refused), because a made-up analysis would give a made-up verdict.
func CheckAnalyzer(env config.Env, c vision.AnalyzerConfig) vision.AnalyzerConfig {
	c.Feature = ai.PurchaseCheck
	c.Strict = true
	c.MockAllowed = env == config.Development || env == config.Test
	return c
}

// paymentSeals seals the payment ways' keys connected in the admin panel.
func paymentSeals(cfg config.Config) payments.Seals {
	return payments.NewSeals(sealing.Keys{Active: cfg.SessionEncKey, DecryptOnly: cfg.SessionDecryptKeys})
}

// newPayments is the website's payments: the ways connected in the admin
// panel, or those of the server's settings.
func newPayments(cfg config.Config, pool *pgxpool.Pool, billing payments.BillingSource, log *slog.Logger) *payments.Service {
	p := cfg.Payments
	return payments.New(payments.Config{
		Pool: pool, Seals: paymentSeals(cfg), Money: payments.MoneyOf(cfg.Env), PayXOrigin: p.PayXOrigin, Billing: billing, Log: log,
		Server: payments.Keys{
			ClickServiceID: p.ClickServiceID, ClickMerchantID: p.ClickMerchantID, ClickSecretKey: p.ClickSecretKey, ClickCheckoutURL: p.ClickCheckoutURL,
			PaymeMerchantID: p.PaymeMerchantID, PaymeKey: p.PaymeKey, PaymeCheckoutURL: p.PaymeCheckoutURL, PublicBaseURL: cfg.PublicBaseURL,
		},
	})
}
