//go:build integration

// The five auth operations through the real router, gate and services on a
// real PostgreSQL. The web- and mobile-mode cases are ported from
// apps/web/tests/integration/session-http.itest.ts; the rest come from
// docs/plan/B2.md (what the Go server does differently, on purpose).
// Every response is checked against the contract.

package httpapi_test

import (
	"bytes"
	"cmp"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"os"
	"slices"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"golang.org/x/crypto/bcrypt"

	"lookly/internal/accounts"
	"lookly/internal/admin"
	"lookly/internal/ai"
	"lookly/internal/aicalls"
	"lookly/internal/aireports"
	"lookly/internal/apierr"
	"lookly/internal/app"
	"lookly/internal/apppolicy"
	"lookly/internal/appsettings"
	"lookly/internal/appversion"
	"lookly/internal/auth"
	"lookly/internal/clienterrors"
	"lookly/internal/color"
	"lookly/internal/config"
	"lookly/internal/contracttest"
	"lookly/internal/dbtest"
	"lookly/internal/golden"
	"lookly/internal/health"
	"lookly/internal/httpapi"
	"lookly/internal/idempotency"
	"lookly/internal/imaging"
	"lookly/internal/jobs"
	"lookly/internal/legal"
	"lookly/internal/media"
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
	"lookly/internal/stores/storestest"
	"lookly/internal/stylist"
	"lookly/internal/subscriptions"
	"lookly/internal/telegram"
	"lookly/internal/vision"
	"lookly/internal/wardrobe"
	"lookly/internal/weather"
	"lookly/migrations"
)

const password = "parol-1234"

// quickHasher is bcrypt at the lowest costs, so that hundreds of sign-ins
// take seconds: new hashes at cost 5, anything weaker asks for a re-hash (as
// cost 10 does against 12 on the server). It counts what it is asked.
type quickHasher struct {
	mu       sync.Mutex
	verified []string // the hashes passwords were compared with
	hashed   int
}

const quickCost = 5

func (h *quickHasher) Hash(plain string) (string, error) {
	if len(plain) > auth.MaxPasswordBytes {
		return "", auth.ErrPasswordTooLong
	}
	h.mu.Lock()
	h.hashed++
	h.mu.Unlock()
	hash, err := bcrypt.GenerateFromPassword([]byte(plain), quickCost)
	return string(hash), err
}

func (h *quickHasher) Verify(plain, hash string) bool {
	h.mu.Lock()
	h.verified = append(h.verified, hash)
	h.mu.Unlock()
	return auth.VerifyPassword(plain, hash)
}

func (h *quickHasher) NeedsRehash(hash string) bool {
	cost, err := bcrypt.Cost([]byte(hash))
	return err != nil || cost < quickCost
}

// Decoys: one at the test's current cost, one at its "legacy" cost.
func (h *quickHasher) Decoys() (current, legacy string, err error) {
	password := []byte(auth.NewRefreshToken())
	c, err := bcrypt.GenerateFromPassword(password, quickCost)
	if err != nil {
		return "", "", err
	}
	l, err := bcrypt.GenerateFromPassword(password, bcrypt.MinCost)
	return string(c), string(l), err
}

// costsSince are the costs of the hashes compared with since the mark, sorted.
func (h *quickHasher) costsSince(mark int) []int {
	h.mu.Lock()
	defer h.mu.Unlock()
	var costs []int
	for _, hash := range h.verified[mark:] {
		cost, _ := bcrypt.Cost([]byte(hash))
		costs = append(costs, cost)
	}
	slices.Sort(costs)
	return costs
}

func (h *quickHasher) comparisons() int {
	h.mu.Lock()
	defer h.mu.Unlock()
	return len(h.verified)
}

type apiOptions struct {
	// env is the server's environment for the payments' settings (staging
	// never sells to everyone): the test environment when empty.
	env config.Env
	// colorProfileFlag: the server's flag allows the colour profile
	// (LOOKLY_COLOR_PROFILE_ENABLED); colorProfile: it does, and the admin
	// panel's switch is on. Neither: off, as every server is until both are.
	colorProfileFlag, colorProfile bool
	// images replaces the image storage (a temporary directory).
	images storage.Store
	// media replaces the link signer; now, the clock the links are signed by.
	media *media.Signer
	now   func() time.Time
	// processor replaces the image processor (two pictures at a time).
	processor *imaging.Processor

	trustProxy   bool
	cookieSecure bool
	hasher       accounts.Hasher
	lockTimeout  time.Duration
	// mailDisabled: no mail transport is configured.
	mailDisabled bool
	// sms is the SMS provider (B9); nil: the server has none.
	sms sms.Sender
	// smsGatewayAt is the stand-in of the gateway connected in the panel.
	smsGatewayAt string
	// smsServer is the provider of the server's settings beside it.
	smsServer config.SMS
	// smsPerDay is the whole server's daily SMS ceiling; 0: 1000.
	smsPerDay int
	// queue replaces the job queue (River on the test's database).
	queue accounts.Queue
	// checkEnv is the environment the purchase checks' analyzer is made
	// for (app.CheckAnalyzer): the test environment when empty, where the
	// mock may analyse.
	checkEnv config.Env
	// telegramAt is where the Bot API answers (a stand-in; nowhere when
	// empty); telegramKeys replaces the keys that seal the bot's token and
	// noWebhook leaves the server without a public address.
	telegramAt   string
	telegramKeys *sealing.Keys
	noWebhook    bool
	// weather replaces the weather provider (the mock).
	weather weather.Provider
	// ai replaces the AI configuration (the mock everywhere, the rollout
	// open); aiAt is where its providers are asked.
	ai   *config.AI
	aiAt ai.Addresses
	// rankingBudget and rankingAttempt replace the outfit choice's time
	// limits when not zero.
	rankingBudget, rankingAttempt time.Duration
	// stylistDeadline replaces the stylist's time limit when not zero.
	stylistDeadline time.Duration
	// The system status: statusPing replaces the database ping,
	// statusStorage the storage check, statusClock the clock that times
	// them; minAppVersion is the oldest app version served.
	statusPing    admin.Pinger
	statusStorage func(context.Context) error
	statusClock   func() time.Time
	minAppVersion string
	// tracer sees every statement the server sends to its database (the
	// performance measurement records the plans of what it ran).
	tracer pgx.QueryTracer
	// Premium (B11): google and apple stand in for the stores (nil: the
	// store is not configured); paymentKeys replaces the website
	// providers' keys (by default both configured with test keys).
	google      *storestest.Google
	apple       *storestest.AppleChain
	paymentKeys *payments.Keys
	// payxAt is the stand-in of PayX's API.
	payxAt string
	// storeConfig is the stores' configuration as config.Load reads it for
	// a server environment (storeConfigFor): what the environment decides
	// (Google's test purchases, the App Store's environment, app id and
	// root, the push's audience and sender) is taken from it, as
	// app.newStores takes it; the addresses stay the fakes'. nil: Google's
	// test purchases refused and the App Store's Sandbox.
	storeConfig *config.Payments
}

// The website providers' keys of a test server.
const (
	testClickServiceID = "11111"
	testClickMerchant  = "22222"
	testClickSecret    = "click-test-secret"
	testPaymeMerchant  = "5e730e8e0b852a417aa49ceb"
	testPaymeKey       = "payme-test-key"
	testSiteOrigin     = "https://lookly.test"
	testBundleID       = "uz.lookly.app"
	testRTDNAudience   = "https://lookly.test/api/v1/payments/google/rtdn"
	testRTDNPusher     = "pubsub-push@lookly-test.iam.gserviceaccount.com"
)

func defaultPaymentKeys() payments.Keys {
	return payments.Keys{
		ClickServiceID: testClickServiceID, ClickMerchantID: testClickMerchant, ClickSecretKey: testClickSecret, ClickCheckoutURL: "https://my.click.uz/services/pay",
		PaymeMerchantID: testPaymeMerchant, PaymeKey: testPaymeKey, PaymeCheckoutURL: "https://checkout.test.paycom.uz", PublicBaseURL: testSiteOrigin,
	}
}

func (o apiOptions) settingsEnv() config.Env {
	if o.env == "" {
		return config.Test
	}
	return o.env
}

// testStores is the stores' service of a test server over the fakes.
func testStores(t *testing.T, subs *subscriptions.Service, o apiOptions, log *slog.Logger) *stores.Service {
	t.Helper()
	var (
		google *stores.GooglePlay
		push   *stores.PushVerifier
		apple  *stores.AppleVerifier
	)
	p := config.Payments{GooglePlayPackage: testBundleID, GoogleRTDNAudience: testRTDNAudience, GoogleRTDNServiceAccount: testRTDNPusher,
		AppleBundleID: testBundleID, AppleEnvironment: config.AppleProduction, GoogleRealPurchases: true}
	if o.storeConfig != nil {
		p = *o.storeConfig
	}
	if g := o.google; g != nil {
		email, key := g.ClientEmail, g.ServiceAccountKey
		if account := p.GooglePlayServiceAccount; account != nil {
			email, key = account.ClientEmail, account.PrivateKey
		}
		var err error
		google, err = stores.NewGooglePlay(email, key, g.TokenURL(), p.GooglePlayPackage, g.APIURL(), g.Server.Client(), p.GoogleRealPurchases, time.Now)
		if err != nil {
			t.Fatal(err)
		}
		push = stores.NewPushVerifier(p.GoogleRTDNAudience, p.GoogleRTDNServiceAccount, g.CertsURL(), g.Server.Client(), time.Now)
	}
	if o.apple != nil {
		root := o.apple.Root
		if p.AppleRootCA != nil {
			root = p.AppleRootCA
		}
		apple = stores.NewAppleVerifier(root, p.AppleBundleID, p.AppleEnvironment, p.AppleAppID)
	}
	return stores.NewService(subs, google, push, apple, time.Now, log)
}

// api is the server on its own database.
type api struct {
	t         *testing.T
	pool      *pgxpool.Pool
	handler   http.Handler
	tokens    auth.Tokens
	hasher    *quickHasher
	images    storage.Store
	media     *media.Signer
	processor *imaging.Processor
	limiter   *ratelimit.Limiter
	analyzer  *vision.Analyzer
	// analyses run the analysis job of an accepted upload (analyse).
	analyses *wardrobe.Analyses
	// analysisQueue queues them.
	analysisQueue wardrobe.AnalysisQueue
	// checkAnalyses run the analysis job of a purchase check
	// (analyseCheck).
	checkAnalyses *wardrobe.CheckAnalyses
	// stylist admits the chat's messages and answers them (answerAll).
	stylist *stylist.Service
	// picker asks for the stylist's outfit choices and makes them (pickAll).
	picker *outfits.Picker
	// messenger sends the Telegram bot's messages of the sign-ins (TG2).
	messenger *telegram.Messenger
	// subs keeps the users' Premium (B11); payments takes the website's.
	subs     *subscriptions.Service
	payments *payments.Service
	// paymentSeals seals the payment ways' keys.
	paymentSeals payments.Seals
	sessions     *session.Service
	gate         *httpapi.Gate
	// policy is the app's policy in force; appSettings saves the settings.
	policy      *apppolicy.Cache
	appSettings *admin.SettingsService
	admins      *admin.Service
	accounts    *admin.Accounts
	admin       *admin.Auth
	// adminShift moves the admin panel's clock ahead (adminLater).
	adminShift *atomic.Int64
	// adminClient is the address the admin requests come from (through a
	// trusted proxy), when set.
	adminClient string
	log         *bytes.Buffer
	logMu       *sync.Mutex
	seq         int
}

type lockedWriter struct {
	mu *sync.Mutex
	w  io.Writer
}

func (l lockedWriter) Write(p []byte) (int, error) {
	l.mu.Lock()
	defer l.mu.Unlock()
	return l.w.Write(p)
}

func newAPI(t *testing.T, o apiOptions) *api {
	t.Helper()
	ctx := context.Background()
	pool := dbtest.Empty(t)
	if o.tracer != nil {
		cfg := pool.Config()
		cfg.ConnConfig.Tracer = o.tracer
		traced, err := pgxpool.NewWithConfig(ctx, cfg)
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(traced.Close) // before the database is dropped
		pool = traced
	}
	if err := migrations.Apply(ctx, pool); err != nil {
		t.Fatal(err)
	}
	if o.colorProfile {
		o.colorProfileFlag = true
		if _, err := pool.Exec(ctx, `INSERT INTO "AppSetting" (key, value) VALUES ($1, 'true')`, appsettings.KeyFeatureColorProfile); err != nil {
			t.Fatal(err)
		}
	}
	dbtest.InstallTestClock(t, pool) // unset: the real clock, until a test sets it
	a := &api{t: t, pool: pool, tokens: auth.NewTokens([]byte("http-test-secret-http-test-secret-http")), hasher: &quickHasher{}, log: &bytes.Buffer{}, logMu: &sync.Mutex{}}
	log := slog.New(slog.NewJSONHandler(lockedWriter{a.logMu, a.log}, nil))
	var sessionOptions []session.Option
	if o.lockTimeout > 0 {
		sessionOptions = append(sessionOptions, session.WithLockTimeout(o.lockTimeout))
	}
	key := harnessSessionKey
	a.sessions = session.New(pool, session.Config{
		Tokens: a.tokens, Keys: session.Keys{Active: key}, AccessTTL: 15 * time.Minute, RefreshTTL: 30 * 24 * time.Hour, Log: log,
	}, sessionOptions...)
	consent := legal.NewService(pool)
	var hasher accounts.Hasher = a.hasher
	if o.hasher != nil {
		hasher = o.hasher
	}
	var queue accounts.Queue = o.queue
	if queue == nil {
		if _, err := jobs.Migrate(ctx, pool); err != nil {
			t.Fatal(err)
		}
		q, err := jobs.NewQueue(pool, log)
		if err != nil {
			t.Fatal(err)
		}
		queue = q
	}
	limiter := ratelimit.New(pool, []byte("http-test-secret-http-test-secret-http"))
	smsKeys := sms.NewKeys(sealing.Keys{Active: key})
	o.smsServer.OnlineGroupBaseURL = o.smsGatewayAt
	smsGateway := sms.NewGateway(sms.GatewayConfig{Pool: pool, Keys: smsKeys, Server: o.smsServer, Log: log})
	var smsSource sms.Source = smsGateway
	if o.sms != nil {
		smsSource = sms.Fixed(o.sms, cmp.Or(o.smsPerDay, 1000))
	}
	users := accounts.New(accounts.Config{
		Pool: pool, Sessions: a.sessions, Limiter: limiter,
		Consent: consent, Hasher: hasher, Log: log, Queue: queue, MailEnabled: !o.mailDisabled,
		SMS: smsSource, CodeSecret: []byte("http-test-secret-http-test-secret-http"),
	})
	a.limiter = limiter
	a.images, a.media, a.processor = o.images, o.media, o.processor
	if a.processor == nil {
		a.processor = imaging.NewProcessor(2)
	}
	if a.images == nil {
		local, err := storage.NewLocal(t.TempDir())
		if err != nil {
			t.Fatal(err)
		}
		a.images = local
	}
	if a.media == nil {
		a.media = media.NewSigner([]byte("http-test-media-secret-http-test-media-secret"), time.Hour, "")
	}
	var forecasts weather.Provider = weather.Mock{}
	if o.weather != nil {
		forecasts = o.weather
	}
	weatherService := weather.New(pool, forecasts, limiter, log)
	// The app's policy as the server keeps it (docs/plan/P0-app-policy.md),
	// timed by a fixed clock: a save reads it again at once. Premium's
	// tiers read the payments' settings from it (B11).
	a.policy = apppolicy.New(apppolicy.Config{Loader: appsettings.New(pool, log, o.settingsEnv()), Now: func() time.Time { return statusStarted }, Log: log, ColorProfile: o.colorProfileFlag})
	a.subs = subscriptions.New(pool, a.policy, log)
	tiers := subscriptions.Tiers{S: a.subs}
	a.analyzer = newAnalyzer(t, pool, a.processor, log, o.ai, o.aiAt, tiers)
	a.analyses = wardrobe.NewAnalyses(wardrobe.AnalysesConfig{
		Pool: pool, Images: a.images, Analyzer: a.analyzer, Events: ai.NewMonitor(log, "test"), Log: log,
	})
	uploadQueue, ok := queue.(wardrobe.AnalysisQueue)
	if !ok {
		t.Fatalf("the queue %T does not queue analyses", queue)
	}
	a.analysisQueue = uploadQueue
	checkQueue, ok := queue.(wardrobe.CheckQueue)
	if !ok {
		t.Fatalf("the queue %T does not queue purchase checks", queue)
	}
	checkEnv := o.checkEnv
	if checkEnv == "" {
		checkEnv = config.Test
	}
	checkAnalyzer := newCheckAnalyzer(t, pool, a.processor, log, o.ai, o.aiAt, tiers, checkEnv, a.policy.VisionAIAllowed)
	a.checkAnalyses = wardrobe.NewCheckAnalyses(wardrobe.AnalysesConfig{
		Pool: pool, Images: a.images, Analyzer: checkAnalyzer, Events: ai.NewMonitor(log, "test"), Log: log,
	})
	keys := idempotency.New(pool)
	aiSettings := testAI(t)
	if o.ai != nil {
		aiSettings = *o.ai
	}
	colorMonitor := ai.NewMonitor(log, "test")
	// The admin panel's clock runs a shift ahead of the real one (adminLater).
	a.adminShift = new(atomic.Int64)
	a.admins = admin.New(admin.Config{Pool: pool, Hasher: a.hasher, Now: a.adminNow, Tiers: tiers})
	inviteQueue, ok := queue.(admin.InviteQueue)
	if !ok {
		t.Fatalf("the queue %T does not queue invites", queue)
	}
	a.accounts = admin.NewAccounts(admin.AccountsConfig{Service: a.admins, Limiter: limiter, Queue: inviteQueue, MailEnabled: !o.mailDisabled})
	a.admin = admin.NewAuth(admin.AuthConfig{Service: a.admins, Limiter: limiter, Keys: admin.Keys{Active: key}, Log: log})
	a.appSettings = admin.NewSettings(a.admins, limiter, appsettings.New(pool, log, o.settingsEnv()))
	a.appSettings.AfterSave(a.policy.Refresh)
	answers, ok := queue.(stylist.Queue)
	if !ok {
		t.Fatalf("the queue %T does not queue answers", queue)
	}
	a.stylist = newStylist(t, pool, keys, log, o.ai, o.aiAt, o.stylistDeadline, answers, a.policy.StylistAllowed, tiers)
	picks, ok := queue.(outfits.PickQueue)
	if !ok {
		t.Fatalf("the queue %T does not queue outfit choices", queue)
	}
	a.picker = newPicker(t, pool, log, o.ai, o.aiAt, o.rankingBudget, o.rankingAttempt, picks, a.policy.OutfitAIAllowed, tiers)
	paymentKeys := defaultPaymentKeys()
	if o.paymentKeys != nil {
		paymentKeys = *o.paymentKeys
	}
	a.paymentSeals = payments.NewSeals(sealing.Keys{Active: key})
	a.payments = payments.New(payments.Config{
		Pool: pool, Server: paymentKeys, Seals: a.paymentSeals, Money: payments.MoneyOf(o.settingsEnv()), PayXOrigin: o.payxAt, Billing: a.subs, Log: log,
	})
	telegramKeys := sealing.Keys{Active: key}
	if o.telegramKeys != nil {
		telegramKeys = *o.telegramKeys
	}
	webhookAt := telegramWebhookAt
	if o.noWebhook {
		webhookAt = ""
	}
	signInQueue, ok := queue.(telegram.SignInQueue)
	if !ok {
		t.Fatalf("the queue %T does not queue the bot's messages", queue)
	}
	telegramTokens := telegram.NewTokens(telegramKeys)
	a.messenger = telegram.NewMessenger(telegram.MessengerConfig{
		Pool: pool, Client: telegram.NewClient(o.telegramAt), Tokens: telegramTokens,
		Key: telegram.NewSignInKey([]byte("http-test-secret-http-test-secret-http")), WebhookURL: webhookAt, Log: log,
	})
	server := httpapi.NewServer(httpapi.Services{
		ServerColorProfile: o.colorProfileFlag,
		AdminSMS:           admin.NewSMS(admin.SMSConfig{Service: a.admins, Limiter: limiter, Codes: a.admin, Keys: smsKeys, Gateway: smsGateway, Tester: users}),
		AdminTelegram: admin.NewTelegram(admin.TelegramConfig{
			Service: a.admins, Limiter: limiter, Codes: a.admin, API: telegram.NewClient(o.telegramAt),
			Tokens: telegramTokens, WebhookURL: webhookAt, Settings: a.appSettings, Log: log,
		}),
		Telegram: telegram.NewWebhook(telegram.WebhookConfig{
			Pool: pool, Limiter: limiter, Site: "https://lookly.example",
			Support: app.SupportContact(appsettings.New(pool, log, o.settingsEnv())), Log: log,
			SignInOn: a.policy.TelegramSignInOn, NoticesOn: a.policy.TelegramNotificationsOn, Queue: signInQueue,
		}),
		AppPolicy: a.policy, MinAppVersion: minAppVersionOf(t, o.minAppVersion),
		Health: health.New(pool, "test", time.Second), Accounts: users, Sessions: a.sessions, Legal: consent, ConsentLimiter: limiter, Profile: profile.New(pool),
		Weather: weatherService, Outfits: outfits.New(pool, weatherService, limiter, a.picker, a.policy.ColorProfileAllowed, log),
		Wardrobe: wardrobe.New(pool, a.images, log), Media: a.media, Images: a.images, Now: o.now,
		Uploads: wardrobe.NewUploads(wardrobe.UploadsConfig{
			Pool: pool, Images: a.images, Processor: a.processor, Analyzer: a.analyzer, Limiter: limiter, Keys: keys, Queue: uploadQueue, Log: log,
			Tiers: tiers,
		}),
		Quotas: quota.New(pool, colorMonitor, log, quota.WithTiers(tiers)),
		Checks: wardrobe.NewChecks(wardrobe.ChecksConfig{
			Pool: pool, Images: a.images, Processor: a.processor, Analyzer: checkAnalyzer, Limiter: limiter, Keys: keys, Queue: checkQueue, Log: log,
			Tiers: tiers,
		}),
		Stylist:         a.stylist,
		Colors:          color.NewService(pool, a.processor, colorMonitor, aicalls.New(pool, log), quota.New(pool, colorMonitor, log, quota.WithTiers(tiers)), log),
		Reports:         clienterrors.NewService(limiter, log, clienterrors.NewRecords(pool, log)),
		AiReports:       aireports.New(pool, log),
		AdminAiReports:  admin.NewAiReports(a.admins, limiter),
		Admin:           a.admin,
		AdminAccounts:   a.accounts,
		AdminUsers:      admin.NewUserActions(admin.UserActionsConfig{Service: a.admins, Limiter: limiter, Sessions: a.sessions, Accounts: users, Codes: a.admin}),
		AdminAI:         admin.NewAICentre(pool, appsettings.New(pool, log, o.settingsEnv()), app.AdminAISettings(aiSettings)),
		AdminDashboard:  admin.NewDashboard(pool, appsettings.New(pool, log, o.settingsEnv())),
		AdminStatistics: admin.NewStatistics(pool),
		AdminInsights:   admin.NewInsights(pool),
		AdminSettings:   a.appSettings,
		AdminStatus:     admin.NewSystemStatus(statusConfig(pool, a.images, log, o)),
		Settings:        appsettings.New(pool, log, o.settingsEnv()),
		CookieSecure:    o.cookieSecure, TrustProxy: o.trustProxy,
		Subscriptions:    a.subs,
		Stores:           testStores(t, a.subs, o, log),
		Payments:         a.payments,
		AdminPaymentKeys: admin.NewPaymentKeys(admin.PaymentKeysConfig{Service: a.admins, Limiter: limiter, Codes: a.admin, Seals: a.paymentSeals, Ways: a.payments}),
		BillingLimiter:   limiter,
	})
	a.gate = &httpapi.Gate{Tokens: a.tokens, Sessions: a.sessions, Consent: consent, Users: users, Admins: a.admin, TrustProxy: o.trustProxy, HTTPSOnly: o.cookieSecure, Policy: a.policy, MinAppVersion: minAppVersionOf(t, o.minAppVersion)}
	a.handler = httpapi.New(server, log, a.gate)
	return a
}

// minAppVersionOf is the server setting LOOKLY_MIN_APP_VERSION of a test
// server; nil for "".
func minAppVersionOf(t *testing.T, s string) *appversion.Version {
	if s == "" {
		return nil
	}
	return minimum(t, s)
}

// statusStarted is when the test servers say they started.
var statusStarted = time.Date(2026, 12, 1, 7, 30, 0, 0, time.UTC)

// statusConfig is the system status of a test server: its images' check
// unless the options replace it.
func statusConfig(pool *pgxpool.Pool, images storage.Store, log *slog.Logger, o apiOptions) admin.SystemStatusConfig {
	check := storage.CheckOf(images)
	if o.statusStorage != nil {
		check = o.statusStorage
	}
	return admin.SystemStatusConfig{
		Pool: pool, Ping: o.statusPing, Storage: check, Jobs: jobs.Scheduled(),
		Version: "test", StartedAt: statusStarted, MinAppVersion: o.minAppVersion, Clock: o.statusClock, Log: log,
	}
}

func (a *api) logs() string {
	a.logMu.Lock()
	defer a.logMu.Unlock()
	return a.log.String()
}

// call is one request.
type call struct {
	method  string // POST by default
	path    string
	body    any    // nil: no body; a string: sent as it is; anything else: as JSON
	mobile  bool   // X-Atlas-Client: mobile
	bearer  string // Authorization: Bearer
	cookies map[string]string
	headers map[string]string
	// contract is the path as the contract writes it, when the request's
	// path has a parameter or a query.
	contract string
}

type answer struct {
	status  int
	header  http.Header
	raw     []byte
	body    map[string]any
	cookies map[string]*http.Cookie // what the answer sets
}

func (a *api) do(c call) answer {
	a.t.Helper()
	if c.method == "" {
		c.method = http.MethodPost
	}
	var body io.Reader
	switch b := c.body.(type) {
	case nil:
	case string:
		body = strings.NewReader(b)
	case io.Reader:
		body = b // sent as it is, without a declared length
	default:
		encoded, err := json.Marshal(b)
		if err != nil {
			a.t.Fatal(err)
		}
		body = bytes.NewReader(encoded)
	}
	r := httptest.NewRequest(c.method, "http://app.example.uz"+c.path, body)
	if c.mobile {
		r.Header.Set("X-Atlas-Client", "mobile")
	}
	if c.bearer != "" {
		r.Header.Set("Authorization", "Bearer "+c.bearer)
	}
	var pairs []string
	for name, value := range c.cookies {
		pairs = append(pairs, name+"="+value)
	}
	if len(pairs) > 0 {
		r.Header.Set("Cookie", strings.Join(pairs, "; "))
	}
	for name, value := range c.headers {
		r.Header.Set(name, value)
	}
	w := httptest.NewRecorder()
	a.handler.ServeHTTP(w, r)

	out := answer{status: w.Code, header: w.Header(), raw: w.Body.Bytes(), cookies: map[string]*http.Cookie{}}
	contractPath := c.contract
	if contractPath == "" {
		contractPath = c.path
	}
	contracttest.Response(a.t, c.method, contractPath, w.Code, w.Header(), out.raw)
	if err := json.Unmarshal(out.raw, &out.body); err != nil {
		a.t.Fatalf("%s %s: body is not a JSON object: %s", c.method, c.path, out.raw)
	}
	for _, cookie := range w.Result().Cookies() {
		out.cookies[cookie.Name] = cookie
	}
	// Answers that hold tokens are never to be stored. Nothing else carries
	// the header, as with the Next.js API: Chromium keeps a no-store answer
	// "pending" for as long as the page has not read its body, and the web
	// client does not read the body of a successful refresh.
	wantCache := ""
	if _, tokens := out.body["refreshToken"]; tokens {
		wantCache = "no-store"
	}
	if strings.HasPrefix(c.path, "/api/admin/") {
		wantCache = "no-store" // nothing the admin API answers is kept
	}
	if (c.path == "/api/v1/app/support" || c.path == "/api/v1/app/landing" || c.path == "/api/v1/app/version" || c.path == "/api/v1/billing/plans") && w.Code == http.StatusOK {
		wantCache = "no-store" // a value the owner saves shows at once
	}
	if c.path == "/api/v1/app/language" && w.Code == http.StatusOK {
		wantCache = "no-store" // it depends on the caller's address
	}
	if c.path == "/api/health" {
		wantCache = "no-store" // the database's state now
	}
	if strings.HasPrefix(c.path, "/api/v1/payments/") || c.path == telegram.WebhookPath {
		wantCache = "no-store" // nothing a payment provider, a store (B11) or Telegram reads is kept
	}
	if c.path == "/api/v1/openapi.json" && w.Code == http.StatusOK {
		wantCache = "public, max-age=300" // the contract may be cached a while
	}
	if got := w.Header().Get("Cache-Control"); got != wantCache {
		a.t.Errorf("%s %s (%d): Cache-Control %q, want %q", c.method, c.path, w.Code, got, wantCache)
	}
	// Telegram's webhook answers in its own shape, never the error envelope.
	if w.Code >= 400 && c.path != telegram.WebhookPath && (out.body["requestId"] == "" || out.body["requestId"] != w.Header().Get("X-Request-Id")) {
		a.t.Errorf("%s %s: requestId %v, header %q", c.method, c.path, out.body["requestId"], w.Header().Get("X-Request-Id"))
	}
	return out
}

// is checks the status and, for errors, the code.
func (a *api) is(got answer, status int, code apierr.Code) {
	a.t.Helper()
	gotCode, _ := got.body["code"].(string)
	if got.status != status || gotCode != string(code) {
		a.t.Fatalf("got %d %q, want %d %q\nbody: %s", got.status, gotCode, status, code, got.raw)
	}
}

func (a answer) text(path ...string) string {
	var v any = a.body
	for _, key := range path {
		m, _ := v.(map[string]any)
		v = m[key]
	}
	s, _ := v.(string)
	return s
}

// cleared reports whether the answer deletes the cookie.
func (a answer) cleared(name string) bool {
	c, set := a.cookies[name]
	return set && c.Value == "" && c.MaxAge < 0
}

func (a *api) newEmail() string {
	a.seq++
	return fmt.Sprintf("user%d@test.local", a.seq)
}

// registration is an adult's registration with both AI consents, so that a
// test about something else needs no consent step (the consents' own tests
// leave them out: newConsent).
func registration(email string) map[string]any {
	return map[string]any{"email": email, "password": password, "acceptedLegalVersion": legal.Version, "ageConfirmed": true,
		"birthDate": "1990-05-17", "aiProcessingConsent": true, "crossBorderConsent": true}
}

type webSession struct {
	email  string
	at, rt string
	answer answer
}

// webLogin registers an account and signs it in once more, in web mode.
func (a *api) webLogin() webSession {
	a.t.Helper()
	email := a.newEmail()
	a.is(a.do(call{path: "/api/v1/auth/register", body: registration(email)}), http.StatusCreated, "")
	return a.webLoginAs(email)
}

func (a *api) webLoginAs(email string) webSession {
	a.t.Helper()
	got := a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": email, "password": password}})
	a.is(got, http.StatusOK, "")
	s := webSession{email: email, answer: got}
	if at, rt := got.cookies[httpapi.AccessCookie], got.cookies[httpapi.RefreshCookie]; at != nil && rt != nil {
		s.at, s.rt = at.Value, rt.Value
	}
	if s.at == "" || s.rt == "" {
		a.t.Fatalf("login set cookies %v", got.cookies)
	}
	return s
}

type mobileSession struct {
	email                     string
	accessToken, refreshToken string
	answer                    answer
}

func (a *api) mobileRegister(extra map[string]any) mobileSession {
	a.t.Helper()
	email := a.newEmail()
	body := registration(email)
	for k, v := range extra {
		body[k] = v
	}
	got := a.do(call{path: "/api/v1/auth/register", body: body, mobile: true})
	a.is(got, http.StatusCreated, "")
	return mobileSession{email: email, accessToken: got.text("accessToken"), refreshToken: got.text("refreshToken"), answer: got}
}

func (a *api) refreshWeb(rt string) answer {
	a.t.Helper()
	cookies := map[string]string{}
	if rt != "" {
		cookies[httpapi.RefreshCookie] = rt
	}
	return a.do(call{path: "/api/v1/auth/refresh", cookies: cookies})
}

func (a *api) refreshMobile(token string) answer {
	a.t.Helper()
	return a.do(call{path: "/api/v1/auth/refresh", mobile: true, body: map[string]any{"refreshToken": token}})
}

func (a *api) me(c call) answer {
	a.t.Helper()
	c.method, c.path = http.MethodGet, "/api/v1/auth/me"
	return a.do(c)
}

func query[T any](a *api, sql string, args ...any) T {
	a.t.Helper()
	var v T
	if err := a.pool.QueryRow(context.Background(), sql, args...).Scan(&v); err != nil {
		a.t.Fatalf("%s: %v", sql, err)
	}
	return v
}

func (a *api) exec(sql string, args ...any) {
	a.t.Helper()
	if _, err := a.pool.Exec(context.Background(), sql, args...); err != nil {
		a.t.Fatalf("%s: %v", sql, err)
	}
}

func (a *api) familyOf(refreshToken string) string {
	a.t.Helper()
	return query[string](a, `SELECT "familyId" FROM "Session" WHERE "tokenHash" = $1`, auth.HashToken(refreshToken))
}

func (a *api) revokeReason(family string) string {
	a.t.Helper()
	return query[string](a, `SELECT coalesce("revokeReason", '') FROM "SessionFamily" WHERE "id" = $1`, family)
}

func (a *api) liveIn(family string) int {
	a.t.Helper()
	return query[int](a, `SELECT count(*) FROM "Session" WHERE "familyId" = $1 AND "revokedAt" IS NULL`, family)
}

// ageRotation moves a token's rotation back in time, instead of waiting.
func (a *api) ageRotation(rt string, d time.Duration) {
	a.t.Helper()
	a.exec(`UPDATE "Session" SET "rotatedAt" = "rotatedAt" - $2::interval WHERE "tokenHash" = $1`, auth.HashToken(rt), fmt.Sprintf("%d milliseconds", d.Milliseconds()))
}

// ─── Web mode ────────────────────────────────────────────────────────────

func TestWebLoginSetsCookiesAndPutsNoTokensInTheBody(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	s := a.webLogin()
	user, _ := s.answer.body["user"].(map[string]any)
	if len(s.answer.body) != 1 || len(user) != 4 || user["email"] != s.email || user["phone"] != nil || user["name"] != nil || user["id"] == "" {
		t.Fatalf("body %s", s.answer.raw)
	}
	if strings.Contains(string(s.answer.raw), s.at) || strings.Contains(string(s.answer.raw), s.rt) {
		t.Error("a token is in the body of a web answer")
	}
	for name, maxAge := range map[string]int{httpapi.AccessCookie: 900, httpapi.RefreshCookie: 2592000} {
		c := s.answer.cookies[name]
		if c.Path != "/" || !c.HttpOnly || c.SameSite != http.SameSiteLaxMode || c.Secure || c.MaxAge != maxAge || c.Domain != "" {
			t.Errorf("%s: %+v, want Path=/, HttpOnly, SameSite=Lax, not Secure, Max-Age=%d", name, c, maxAge)
		}
	}
	if len(s.answer.cookies) != 2 {
		t.Errorf("cookies %v", s.answer.cookies)
	}
	// Only the token's hash is stored.
	if n := query[int](a, `SELECT count(*) FROM "Session" WHERE "tokenHash" = $1`, auth.HashToken(s.rt)); n != 1 {
		t.Errorf("%d sessions with the token's hash", n)
	}
	if n := query[int](a, `SELECT count(*) FROM "Session" WHERE "tokenHash" = $1`, s.rt); n != 0 {
		t.Error("the refresh token itself is stored")
	}
	if got := query[string](a, `SELECT "clientType" FROM "SessionFamily" WHERE "id" = $1`, a.familyOf(s.rt)); got != "web" || a.revokeReason(a.familyOf(s.rt)) != "" {
		t.Errorf("family: %s", got)
	}
	// The access token names the session; nothing secret reaches the log.
	claims, ok := a.tokens.Verify(s.at, time.Now())
	if !ok || claims.Email != s.email || claims.SID == "" {
		t.Errorf("access token claims %+v %v", claims, ok)
	}
	for _, secret := range []string{password, s.at, s.rt, s.email} {
		if strings.Contains(a.logs(), secret) {
			t.Errorf("the log holds %q", secret)
		}
	}
}

func TestCookiesAreSecureWhenConfigured(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{cookieSecure: true})
	s := a.webLogin()
	for name, c := range s.answer.cookies {
		if !c.Secure {
			t.Errorf("%s is not Secure", name)
		}
	}
	// Where cookies are Secure the site is https: a page served over plain
	// http under our host name (by someone on the network) is another site.
	loginBody := map[string]any{"email": s.email, "password": password}
	a.is(a.do(call{path: "/api/v1/auth/login", headers: map[string]string{"Origin": "http://app.example.uz"}, body: loginBody}), http.StatusForbidden, apierr.Forbidden)
	a.is(a.do(call{path: "/api/v1/auth/login", headers: map[string]string{"Origin": "https://app.example.uz"}, body: loginBody}), http.StatusOK, "")
	// The cookies that clear a session are Secure too.
	out := a.do(call{path: "/api/v1/auth/logout", cookies: map[string]string{httpapi.RefreshCookie: s.rt}})
	for name, c := range out.cookies {
		if !c.Secure {
			t.Errorf("the clearing %s is not Secure", name)
		}
	}
}

func TestRegisterSignsInAndAWrongPasswordDoesNot(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	email := a.newEmail()
	got := a.do(call{path: "/api/v1/auth/register", body: registration(email)})
	a.is(got, http.StatusCreated, "")
	if got.text("user", "email") != email || got.cookies[httpapi.AccessCookie] == nil || got.cookies[httpapi.RefreshCookie] == nil || len(got.body) != 1 {
		t.Fatalf("register: %s, cookies %v", got.raw, got.cookies)
	}

	mark := a.hasher.comparisons()
	wrong := a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": email, "password": "nope-nope"}})
	a.is(wrong, http.StatusUnauthorized, apierr.Unauthorized)
	if len(wrong.cookies) != 0 || wrong.text("error") != "Email yoki parol noto‘g‘ri" {
		t.Errorf("wrong password: %s, cookies %v", wrong.raw, wrong.cookies)
	}
	wrongWork := a.hasher.costsSince(mark)

	// An unknown email gets the same answer after the same work.
	mark = a.hasher.comparisons()
	unknown := a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": "nobody@test.local", "password": "nope-nope"}})
	a.is(unknown, http.StatusUnauthorized, apierr.Unauthorized)
	if unknown.text("error") != wrong.text("error") || len(unknown.cookies) != 0 {
		t.Errorf("unknown email: %s", unknown.raw)
	}
	unknownWork := a.hasher.costsSince(mark)

	// So does an account whose hash the old server left (a weaker cost):
	// every account is one of these on the day of the cutover.
	legacyHash, err := bcrypt.GenerateFromPassword([]byte(password), bcrypt.MinCost)
	if err != nil {
		t.Fatal(err)
	}
	a.exec(`INSERT INTO "User" ("id","email","passwordHash","updatedAt") VALUES ('u_legacy', 'legacy@test.local', $1, now())`, string(legacyHash))
	mark = a.hasher.comparisons()
	legacy := a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": "legacy@test.local", "password": "nope-nope"}})
	a.is(legacy, http.StatusUnauthorized, apierr.Unauthorized)
	legacyWork := a.hasher.costsSince(mark)

	// One comparison at the current cost and one at the legacy cost, each time.
	want := []int{bcrypt.MinCost, quickCost}
	for name, work := range map[string][]int{"a wrong password": wrongWork, "an unknown email": unknownWork, "a wrong password on an old hash": legacyWork} {
		if !slices.Equal(work, want) {
			t.Errorf("%s compared against hashes of costs %v, want %v", name, work, want)
		}
	}
	if got := query[string](a, `SELECT "passwordHash" FROM "User" WHERE "id" = 'u_legacy'`); got != string(legacyHash) {
		t.Error("a failed sign-in replaced the stored hash")
	}
	// The email is matched whatever its case.
	upper := a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": strings.ToUpper(email), "password": password}})
	a.is(upper, http.StatusOK, "")
	if upper.text("user", "email") != email {
		t.Errorf("signed in as %q", upper.text("user", "email"))
	}
}

func TestWebRefreshRotatesAndAnImmediateReplayReturnsTheSameToken(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	s := a.webLogin()
	first := a.refreshWeb(s.rt)
	a.is(first, http.StatusOK, "")
	rt2 := first.cookies[httpapi.RefreshCookie].Value
	if rt2 == s.rt || first.text("user", "email") != s.email || len(first.body) != 1 {
		t.Fatalf("refresh: %s", first.raw)
	}
	again := a.refreshWeb(s.rt)
	a.is(again, http.StatusOK, "")
	if again.cookies[httpapi.RefreshCookie].Value != rt2 {
		t.Error("the replay returned another refresh token")
	}
	claims, ok := a.tokens.Verify(again.cookies[httpapi.AccessCookie].Value, time.Now())
	if successor := query[string](a, `SELECT "id" FROM "Session" WHERE "tokenHash" = $1`, auth.HashToken(rt2)); !ok || claims.SID != successor {
		t.Errorf("the replay's access token is for session %q, want %q", claims.SID, successor)
	}
	if a.liveIn(a.familyOf(s.rt)) != 1 {
		t.Error("the replay rotated again")
	}
	a.is(a.refreshWeb(rt2), http.StatusOK, "")
}

func TestReuseAfterTheGraceWindowEndsThatFamilyAndClearsCookies(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	s := a.webLogin()
	otherDevice := a.webLoginAs(s.email)
	a.is(a.refreshWeb(s.rt), http.StatusOK, "")
	a.ageRotation(s.rt, 61*time.Second)
	got := a.refreshWeb(s.rt)
	a.is(got, http.StatusUnauthorized, apierr.RefreshReused)
	if !got.cleared(httpapi.AccessCookie) || !got.cleared(httpapi.RefreshCookie) {
		t.Errorf("cookies after reuse: %v", got.cookies)
	}
	for _, c := range got.cookies {
		if c.Path != "/" || !c.HttpOnly || c.SameSite != http.SameSiteLaxMode {
			t.Errorf("the clearing cookie %+v would not replace the session cookie", c)
		}
	}
	if a.revokeReason(a.familyOf(s.rt)) != "reuse" {
		t.Errorf("reason %q", a.revokeReason(a.familyOf(s.rt)))
	}
	a.is(a.refreshWeb(otherDevice.rt), http.StatusOK, "")
}

func TestARaceKeepsTheCookies(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	s := a.webLogin()
	a.is(a.refreshWeb(s.rt), http.StatusOK, "")
	// No stored successor: a replay inside the window cannot be served.
	a.exec(`UPDATE "Session" SET "successorTokenEnc" = NULL WHERE "tokenHash" = $1`, auth.HashToken(s.rt))
	got := a.refreshWeb(s.rt)
	a.is(got, http.StatusUnauthorized, apierr.SessionRace)
	if len(got.cookies) != 0 {
		t.Errorf("a race touched the cookies: %v", got.cookies)
	}
}

func TestExpiredUnknownAndMissingRefreshTokens(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	s := a.webLogin()
	a.exec(`UPDATE "Session" SET "expiresAt" = (now() AT TIME ZONE 'UTC') - interval '1 second' WHERE "tokenHash" = $1`, auth.HashToken(s.rt))
	got := a.refreshWeb(s.rt)
	a.is(got, http.StatusUnauthorized, apierr.SessionExpired)
	if !got.cleared(httpapi.AccessCookie) || !got.cleared(httpapi.RefreshCookie) {
		t.Errorf("cookies after expiry: %v", got.cookies)
	}
	missing := a.refreshWeb("")
	a.is(missing, http.StatusUnauthorized, apierr.InvalidToken)
	unknown := a.refreshWeb("not-a-real-token")
	a.is(unknown, http.StatusUnauthorized, apierr.InvalidToken)
	if !unknown.cleared(httpapi.RefreshCookie) || !missing.cleared(httpapi.RefreshCookie) {
		t.Error("an invalid token did not clear the cookie")
	}
	// A body in web mode is not read at all, whatever it holds.
	fresh := a.webLogin()
	ignored := a.do(call{path: "/api/v1/auth/refresh", cookies: map[string]string{httpapi.RefreshCookie: fresh.rt}, body: `{not json`})
	a.is(ignored, http.StatusOK, "")
	token := a.webLogin()
	inBody := a.do(call{path: "/api/v1/auth/refresh", body: map[string]any{"refreshToken": token.rt}})
	a.is(inBody, http.StatusUnauthorized, apierr.InvalidToken) // web mode reads the cookie only
	if a.liveIn(a.familyOf(token.rt)) != 1 || a.revokeReason(a.familyOf(token.rt)) != "" {
		t.Error("a token in a web-mode body was used")
	}
}

func TestLogoutEndsTheFamilyClearsCookiesAndIsIdempotent(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	s := a.webLogin()
	otherDevice := a.webLoginAs(s.email)
	both := map[string]string{httpapi.AccessCookie: s.at, httpapi.RefreshCookie: s.rt}
	got := a.do(call{path: "/api/v1/auth/logout", cookies: both})
	a.is(got, http.StatusOK, "")
	if string(bytes.TrimSpace(got.raw)) != `{"ok":true}` || !got.cleared(httpapi.AccessCookie) || !got.cleared(httpapi.RefreshCookie) {
		t.Fatalf("logout: %s, cookies %v", got.raw, got.cookies)
	}
	if a.revokeReason(a.familyOf(s.rt)) != "logout" {
		t.Errorf("reason %q", a.revokeReason(a.familyOf(s.rt)))
	}
	a.is(a.refreshWeb(s.rt), http.StatusUnauthorized, apierr.SessionRevoked)
	a.is(a.do(call{path: "/api/v1/auth/logout", cookies: both}), http.StatusOK, "")
	a.is(a.do(call{path: "/api/v1/auth/logout"}), http.StatusOK, "")
	a.is(a.refreshWeb(otherDevice.rt), http.StatusOK, "")

	// With the access cookie alone: the session it names is ended.
	b := a.webLogin()
	a.is(a.do(call{path: "/api/v1/auth/logout", cookies: map[string]string{httpapi.AccessCookie: b.at}}), http.StatusOK, "")
	if a.revokeReason(a.familyOf(b.rt)) != "logout" {
		t.Errorf("sign-out by the access token: reason %q", a.revokeReason(a.familyOf(b.rt)))
	}
}

func TestMeWithTheAccessCookie(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	s := a.webLogin()
	got := a.me(call{cookies: map[string]string{httpapi.AccessCookie: s.at}})
	a.is(got, http.StatusOK, "")
	user, _ := got.body["user"].(map[string]any)
	if user["email"] != s.email || user["phone"] != nil || user["name"] != nil || got.body["consentRequired"] != false || got.body["ageStatus"] != "ok" || len(user) != 5 || len(got.body) != 3 {
		t.Fatalf("me: %s", got.raw)
	}
	// The creation time, in UTC, as JavaScript writes it (milliseconds, Z).
	created, err := time.Parse("2006-01-02T15:04:05.000Z", got.text("user", "createdAt"))
	if err != nil || time.Since(created) > time.Minute || time.Since(created) < -time.Minute {
		t.Errorf("createdAt %q (%v)", got.text("user", "createdAt"), err)
	}
	// The request log names the caller by id (never by email), so an
	// incident can be traced to an account; an anonymous request names none.
	claims, _ := a.tokens.Verify(s.at, time.Now())
	if !strings.Contains(a.logs(), `"route":"GET /api/v1/auth/me","status":200`) || !strings.Contains(a.logs(), `"userId":"`+claims.Sub+`"`) || strings.Contains(a.logs(), s.email) {
		t.Errorf("the request log does not name the caller by id:\n%s", a.logs())
	}
	a.is(a.me(call{}), http.StatusUnauthorized, apierr.Unauthorized)
	if strings.Count(a.logs(), `"userId"`) != 1 {
		t.Errorf("an anonymous request has a userId in the log:\n%s", a.logs())
	}
	a.is(a.me(call{cookies: map[string]string{httpapi.AccessCookie: "not-a-token"}}), http.StatusUnauthorized, apierr.Unauthorized)
	// The refresh token is not an access token, in either cookie.
	a.is(a.me(call{cookies: map[string]string{httpapi.RefreshCookie: s.at}}), http.StatusUnauthorized, apierr.Unauthorized)
	a.is(a.me(call{cookies: map[string]string{httpapi.AccessCookie: s.rt}}), http.StatusUnauthorized, apierr.Unauthorized)
}

// ─── Mobile mode ─────────────────────────────────────────────────────────

func TestMobileRegisterAndLoginReturnTokensInTheBodyAndNoCookies(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(map[string]any{"deviceName": "  iPhone 17 ", "name": "Aziza"})
	if len(m.answer.cookies) != 0 || len(m.answer.body) != 6 || m.accessToken == "" || m.refreshToken == "" || m.answer.text("user", "name") != "Aziza" {
		t.Fatalf("register: %s, cookies %v", m.answer.raw, m.answer.cookies)
	}
	family := a.familyOf(m.refreshToken)
	if got := query[string](a, `SELECT "clientType" FROM "SessionFamily" WHERE "id" = $1`, family); got != "mobile" {
		t.Errorf("client type %s", got)
	}
	if got := query[string](a, `SELECT "deviceName" FROM "Session" WHERE "tokenHash" = $1`, auth.HashToken(m.refreshToken)); got != "iPhone 17" {
		t.Errorf("device name %q", got)
	}
	// Times as JavaScript writes them; the limits of a new session.
	parse := func(field string) time.Time {
		at, err := time.Parse("2006-01-02T15:04:05.000Z", m.answer.text(field))
		if err != nil {
			t.Fatalf("%s %q: %v", field, m.answer.text(field), err)
		}
		return at
	}
	now := time.Now()
	for field, want := range map[string]time.Duration{"accessTokenExpiresAt": 15 * time.Minute, "refreshTokenExpiresAt": 30 * 24 * time.Hour, "sessionExpiresAt": 90 * 24 * time.Hour} {
		if left := parse(field).Sub(now); left > want || left < want-time.Minute {
			t.Errorf("%s is %s from now, want %s", field, left, want)
		}
	}
	if claims, ok := a.tokens.Verify(m.accessToken, now); !ok || claims.Email != m.email {
		t.Errorf("access token %+v %v", claims, ok)
	}

	login := a.do(call{path: "/api/v1/auth/login", mobile: true, body: map[string]any{"email": m.email, "password": password, "deviceName": "iPad"}})
	a.is(login, http.StatusOK, "")
	if len(login.cookies) != 0 || login.text("refreshToken") == "" || login.text("refreshToken") == m.refreshToken {
		t.Errorf("login: %s", login.raw)
	}
	if got := query[string](a, `SELECT "deviceName" FROM "Session" WHERE "tokenHash" = $1`, auth.HashToken(login.text("refreshToken"))); got != "iPad" {
		t.Errorf("device name %q", got)
	}
	// A web sign-in stores no device name, whatever is sent.
	web := a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": m.email, "password": password, "deviceName": "Chrome"}})
	if n := query[int](a, `SELECT count(*) FROM "Session" WHERE "tokenHash" = $1 AND "deviceName" IS NULL`, auth.HashToken(web.cookies[httpapi.RefreshCookie].Value)); n != 1 {
		t.Error("a web session has a device name")
	}
}

func TestMobileRefreshBearerAccessReplayAndLogout(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	m := a.mobileRegister(nil)
	a.is(a.me(call{bearer: m.accessToken}), http.StatusOK, "")

	r1 := a.refreshMobile(m.refreshToken)
	a.is(r1, http.StatusOK, "")
	if len(r1.cookies) != 0 || r1.text("refreshToken") == m.refreshToken || r1.text("sessionExpiresAt") != m.answer.text("sessionExpiresAt") {
		t.Fatalf("refresh: %s, cookies %v", r1.raw, r1.cookies)
	}
	replay := a.refreshMobile(m.refreshToken)
	a.is(replay, http.StatusOK, "")
	if replay.text("refreshToken") != r1.text("refreshToken") {
		t.Error("the replay returned another refresh token")
	}
	// A refresh cookie is not read in mobile mode; without the token in the body: 400.
	noToken := a.do(call{path: "/api/v1/auth/refresh", mobile: true, cookies: map[string]string{httpapi.RefreshCookie: r1.text("refreshToken")}, body: map[string]any{}})
	a.is(noToken, http.StatusBadRequest, apierr.ValidationError)
	a.is(a.do(call{path: "/api/v1/auth/refresh", mobile: true}), http.StatusBadRequest, apierr.ValidationError)

	out := a.do(call{path: "/api/v1/auth/logout", mobile: true, body: map[string]any{"refreshToken": r1.text("refreshToken")}})
	a.is(out, http.StatusOK, "")
	if len(out.cookies) != 0 || a.revokeReason(a.familyOf(r1.text("refreshToken"))) != "logout" {
		t.Errorf("logout: cookies %v, reason %q", out.cookies, a.revokeReason(a.familyOf(r1.text("refreshToken"))))
	}
	dead := a.refreshMobile(r1.text("refreshToken"))
	a.is(dead, http.StatusUnauthorized, apierr.SessionRevoked)
	if len(dead.cookies) != 0 {
		t.Errorf("a mobile refusal set cookies: %v", dead.cookies)
	}
	// Sign-out with only the access token (no body) ends that session too.
	n := a.mobileRegister(nil)
	a.is(a.do(call{path: "/api/v1/auth/logout", mobile: true, bearer: n.accessToken}), http.StatusOK, "")
	if a.revokeReason(a.familyOf(n.refreshToken)) != "logout" {
		t.Error("sign-out by the bearer token did not end the session")
	}
	a.is(a.do(call{path: "/api/v1/auth/logout", mobile: true, body: map[string]any{"refreshToken": ""}}), http.StatusBadRequest, apierr.ValidationError)
}

func TestAUTH03_ATokenUsedInTheOtherModeIsAMismatch(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	web := a.webLogin()
	viaMobile := a.refreshMobile(web.rt)
	a.is(viaMobile, http.StatusUnauthorized, apierr.ClientMismatch)
	if len(viaMobile.cookies) != 0 {
		t.Errorf("cookies %v", viaMobile.cookies)
	}
	mobile := a.mobileRegister(nil)
	asCookie := a.refreshWeb(mobile.refreshToken)
	a.is(asCookie, http.StatusUnauthorized, apierr.ClientMismatch)
	if !asCookie.cleared(httpapi.RefreshCookie) || a.revokeReason(a.familyOf(mobile.refreshToken)) != "" {
		t.Error("a mismatch must clear the web cookies and revoke nothing")
	}
	// Any other value of the header means web.
	odd := a.do(call{path: "/api/v1/auth/refresh", headers: map[string]string{"X-Atlas-Client": "ios"}, cookies: map[string]string{httpapi.RefreshCookie: web.rt}})
	a.is(odd, http.StatusOK, "")
	if odd.cookies[httpapi.RefreshCookie] == nil {
		t.Error("no cookies for an unknown client value")
	}
}

// ─── What the Go server adds or tightens ─────────────────────────────────

func TestAnAuthorizationHeaderNeverFallsBackToCookies(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	s := a.webLogin()
	cookies := map[string]string{httpapi.AccessCookie: s.at}
	a.is(a.me(call{cookies: cookies}), http.StatusOK, "")
	for name, authorization := range map[string]string{"an invalid bearer token": "Bearer nope", "an empty header": "", "another scheme": "Basic eDp5"} {
		got := a.me(call{cookies: cookies, headers: map[string]string{"Authorization": authorization}})
		if got.status != http.StatusUnauthorized {
			t.Errorf("%s next to a valid cookie: %d", name, got.status)
		}
	}
	// And a valid bearer token wins over another user's cookie.
	other := a.mobileRegister(nil)
	got := a.me(call{cookies: cookies, bearer: other.accessToken})
	if got.text("user", "email") != other.email {
		t.Errorf("signed in as %q, want the bearer's %q", got.text("user", "email"), other.email)
	}
}

func TestASessionThatEndedIsRefusedAtOnce(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	cookieOf := func(at string) call { return call{cookies: map[string]string{httpapi.AccessCookie: at}} }

	// Sign-out: the access token stops working now, not in 15 minutes.
	s := a.webLogin()
	a.is(a.me(cookieOf(s.at)), http.StatusOK, "")
	a.is(a.do(call{path: "/api/v1/auth/logout", cookies: map[string]string{httpapi.RefreshCookie: s.rt}}), http.StatusOK, "")
	a.is(a.me(cookieOf(s.at)), http.StatusUnauthorized, apierr.Unauthorized)

	// A rotation does not end the old access token (requests in flight
	// during a refresh go through) …
	r := a.webLogin()
	rotated := a.refreshWeb(r.rt)
	a.is(a.me(cookieOf(r.at)), http.StatusOK, "")
	a.is(a.me(cookieOf(rotated.cookies[httpapi.AccessCookie].Value)), http.StatusOK, "")
	// … a detected reuse ends both.
	a.ageRotation(r.rt, 61*time.Second)
	a.is(a.refreshWeb(r.rt), http.StatusUnauthorized, apierr.RefreshReused)
	a.is(a.me(cookieOf(r.at)), http.StatusUnauthorized, apierr.Unauthorized)
	a.is(a.me(cookieOf(rotated.cookies[httpapi.AccessCookie].Value)), http.StatusUnauthorized, apierr.Unauthorized)

	// A token must name a session, and that session must be its user's.
	u, v := a.webLogin(), a.webLogin()
	uClaims, _ := a.tokens.Verify(u.at, time.Now())
	vClaims, _ := a.tokens.Verify(v.at, time.Now())
	in := time.Now().Add(time.Minute)
	for name, claims := range map[string]auth.Claims{
		"no session id":            {Sub: uClaims.Sub, Email: uClaims.Email},
		"another user's session":   {Sub: uClaims.Sub, Email: uClaims.Email, SID: vClaims.SID},
		"a session that never was": {Sub: uClaims.Sub, Email: uClaims.Email, SID: "c000000000000000000000000"},
	} {
		forged := a.tokens.Sign(claims, time.Now(), in)
		if got := a.me(cookieOf(forged)); got.status != http.StatusUnauthorized {
			t.Errorf("a correctly signed token with %s: %d", name, got.status)
		}
	}
	// An expired token, and one signed with another secret.
	expired := a.tokens.Sign(uClaims, time.Now().Add(-time.Hour), time.Now().Add(-time.Second))
	a.is(a.me(cookieOf(expired)), http.StatusUnauthorized, apierr.Unauthorized)
	foreign := auth.NewTokens([]byte("another-secret-another-secret-another")).Sign(uClaims, time.Now(), in)
	a.is(a.me(cookieOf(foreign)), http.StatusUnauthorized, apierr.Unauthorized)
	a.is(a.me(cookieOf(u.at)), http.StatusOK, "")

	// A deleted account: its sessions go with it.
	a.exec(`DELETE FROM "User" WHERE "id" = $1`, uClaims.Sub)
	a.is(a.me(cookieOf(u.at)), http.StatusUnauthorized, apierr.Unauthorized)
}

func TestWritesFromAnotherSiteAreRefused(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	s := a.webLogin()
	both := map[string]string{httpapi.AccessCookie: s.at, httpapi.RefreshCookie: s.rt}
	evil := map[string]string{"Origin": "https://evil.example"}

	// Another site cannot sign the user out, or rotate the session …
	a.is(a.do(call{path: "/api/v1/auth/logout", cookies: both, headers: evil}), http.StatusForbidden, apierr.Forbidden)
	a.is(a.do(call{path: "/api/v1/auth/refresh", cookies: both, headers: evil}), http.StatusForbidden, apierr.Forbidden)
	if a.revokeReason(a.familyOf(s.rt)) != "" || a.liveIn(a.familyOf(s.rt)) != 1 {
		t.Fatal("a refused cross-site request changed the session")
	}
	// … or sign the browser in as somebody else (the body is not even read).
	loginBody := map[string]any{"email": s.email, "password": password}
	crossLogin := a.do(call{path: "/api/v1/auth/login", cookies: both, headers: evil, body: loginBody})
	a.is(crossLogin, http.StatusForbidden, apierr.Forbidden)
	a.is(a.do(call{path: "/api/v1/auth/register", cookies: both, headers: evil, body: registration(a.newEmail())}), http.StatusForbidden, apierr.Forbidden)
	a.is(a.do(call{path: "/api/v1/auth/logout", cookies: both, headers: map[string]string{"Origin": "null"}}), http.StatusForbidden, apierr.Forbidden)
	if !strings.Contains(a.logs(), "cross-site write rejected") {
		t.Error("the refusal is not logged")
	}

	// A browser does not send these cookies (SameSite=Lax) on a write from
	// another site, so the real attack carries none: a form on another site
	// posting a sign-in, to leave this browser signed in to the attacker's
	// account. Refused all the same, with nothing set and nobody signed in.
	sessions := query[int](a, `SELECT count(*) FROM "Session"`)
	form := map[string]string{"Origin": "https://evil.example", "Content-Type": "text/plain"}
	crossForm := a.do(call{path: "/api/v1/auth/login", headers: form, body: loginBody})
	a.is(crossForm, http.StatusForbidden, apierr.Forbidden)
	a.is(a.do(call{path: "/api/v1/auth/register", headers: form, body: registration(a.newEmail())}), http.StatusForbidden, apierr.Forbidden)
	// Nor can another site clear the session cookies through sign-out.
	crossOut := a.do(call{path: "/api/v1/auth/logout", headers: form})
	a.is(crossOut, http.StatusForbidden, apierr.Forbidden)
	if len(crossForm.cookies) != 0 || len(crossOut.cookies) != 0 || query[int](a, `SELECT count(*) FROM "Session"`) != sessions {
		t.Errorf("a refused cross-site write set cookies (%v, %v) or started a session", crossForm.cookies, crossOut.cookies)
	}

	// The same site, a request without an Origin (the mobile app sends
	// none) and one with an Authorization header all pass.
	a.is(a.do(call{path: "/api/v1/auth/login", cookies: both, headers: map[string]string{"Origin": "https://app.example.uz"}, body: loginBody}), http.StatusOK, "")
	a.is(a.do(call{path: "/api/v1/auth/login", cookies: both, body: loginBody}), http.StatusOK, "")
	a.is(a.do(call{path: "/api/v1/auth/login", mobile: true, body: loginBody}), http.StatusOK, "")
	m := a.mobileRegister(nil)
	a.is(a.do(call{path: "/api/v1/auth/logout", mobile: true, cookies: both, headers: evil, bearer: m.accessToken}), http.StatusOK, "")
	// Reading is never refused.
	a.is(a.me(call{cookies: both, headers: evil}), http.StatusOK, "")
}

// The consent gate, on a route as later stages add them: not in the gate's
// table, so it needs a session and a current consent.
func TestTheConsentGateAndWhatItExempts(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	var caller httpapi.Identity
	reached := 0
	gated := httpapi.Gated(a.gate, slog.New(slog.NewJSONHandler(io.Discard, nil)), "GET /api/v1/profile", http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		reached++
		caller, _ = httpapi.IdentityFrom(r.Context())
		w.WriteHeader(http.StatusNoContent)
	}))
	profile := func(at string) (int, string) {
		r := httptest.NewRequest(http.MethodGet, "http://app.example.uz/api/v1/profile", nil)
		if at != "" {
			r.Header.Set("Authorization", "Bearer "+at)
		}
		w := httptest.NewRecorder()
		gated.ServeHTTP(w, r)
		if w.Code == http.StatusNoContent {
			return w.Code, ""
		}
		contracttest.Response(t, http.MethodGet, "/api/v1/profile", w.Code, w.Header(), w.Body.Bytes())
		var body struct{ Code string }
		_ = json.Unmarshal(w.Body.Bytes(), &body)
		return w.Code, body.Code
	}

	m := a.mobileRegister(nil)
	claims, _ := a.tokens.Verify(m.accessToken, time.Now())
	if status, code := profile(""); status != http.StatusUnauthorized || code != "UNAUTHORIZED" || reached != 0 {
		t.Fatalf("no token: %d %s, handler reached %d times", status, code, reached)
	}
	if status, _ := profile(m.accessToken); status != http.StatusNoContent || reached != 1 {
		t.Fatalf("current consent: %d, handler reached %d times", status, reached)
	}
	if caller != (httpapi.Identity{UserID: claims.Sub, Email: m.email, SessionID: claims.SID}) {
		t.Errorf("the handler saw %+v", caller)
	}

	// The texts changed: the consent on record is older than the minimum.
	a.exec(`UPDATE "LegalConsent" SET "version" = '2026-10-17.1-draft' WHERE "userId" = $1`, claims.Sub)
	if status, code := profile(m.accessToken); status != http.StatusForbidden || code != "CONSENT_REQUIRED" || reached != 1 {
		t.Fatalf("outdated consent: %d %s, handler reached %d times", status, code, reached)
	}
	// "Who am I" still answers, and says that consent is required; sign-out works.
	me := a.me(call{bearer: m.accessToken})
	a.is(me, http.StatusOK, "")
	if me.body["consentRequired"] != true {
		t.Errorf("me: %s", me.raw)
	}
	// One valid consent among older ones is enough; none at all is not.
	a.exec(`INSERT INTO "LegalConsent" ("id","userId","version","ageConfirmed") VALUES ('lc_new', $1, $2, true)`, claims.Sub, legal.MinConsentVersion)
	if status, _ := profile(m.accessToken); status != http.StatusNoContent {
		t.Errorf("after accepting the minimum version: %d", status)
	}
	a.exec(`DELETE FROM "LegalConsent" WHERE "userId" = $1`, claims.Sub)
	if status, code := profile(m.accessToken); status != http.StatusForbidden || code != "CONSENT_REQUIRED" {
		t.Errorf("no consent at all: %d %s", status, code)
	}
	a.is(a.do(call{path: "/api/v1/auth/logout", mobile: true, bearer: m.accessToken}), http.StatusOK, "")
	if status, code := profile(m.accessToken); status != http.StatusUnauthorized || code != "UNAUTHORIZED" {
		t.Errorf("after sign-out: %d %s", status, code)
	}
}

func TestRegistrationCreatesTheAccountWithItsCompanionRows(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	body := registration("Aziza.Karimova@Example.UZ")
	body["name"] = "Aziza"
	got := a.do(call{path: "/api/v1/auth/register", body: body})
	a.is(got, http.StatusCreated, "")
	if got.text("user", "email") != "aziza.karimova@example.uz" || got.text("user", "name") != "Aziza" {
		t.Fatalf("user: %s", got.raw)
	}
	id := got.text("user", "id")
	if len(id) != 25 || id[0] != 'c' {
		t.Errorf("id %q", id)
	}
	var email, hash string
	var name *string
	var createdDrift, updatedDrift float64
	if err := a.pool.QueryRow(context.Background(), `
		SELECT "email", "name", "passwordHash",
		       abs(extract(epoch FROM "createdAt" - (now() AT TIME ZONE 'UTC')))::float8,
		       abs(extract(epoch FROM "updatedAt" - (now() AT TIME ZONE 'UTC')))::float8
		  FROM "User" WHERE "id" = $1`, id).Scan(&email, &name, &hash, &createdDrift, &updatedDrift); err != nil {
		t.Fatal(err)
	}
	if email != "aziza.karimova@example.uz" || name == nil || *name != "Aziza" || createdDrift > 60 || updatedDrift > 60 {
		t.Errorf("stored user: %s %v, times %v s and %v s from UTC now", email, name, createdDrift, updatedDrift)
	}
	if hash == password || !auth.VerifyPassword(password, hash) {
		t.Error("the password is not stored as its hash")
	}
	if n := query[int](a, `SELECT count(*) FROM "UserProfile" WHERE "userId" = $1`, id); n != 1 {
		t.Errorf("%d profiles", n)
	}
	if got := query[string](a, `SELECT "preferredStyles" || "dislikedStyles" || "favoriteColors" || "dislikedColors" || "language" FROM "UserPreferences" WHERE "userId" = $1`, id); got != "[][][][]uz" {
		t.Errorf("preferences %q", got)
	}
	if got := query[string](a, `SELECT "version" || ' ' || "ageConfirmed"::text FROM "LegalConsent" WHERE "userId" = $1`, id); got != legal.Version+" true" {
		t.Errorf("consent %q", got)
	}
	if drift := query[float64](a, `SELECT abs(extract(epoch FROM "acceptedAt" - (now() AT TIME ZONE 'UTC')))::float8 FROM "LegalConsent" WHERE "userId" = $1`, id); drift > 60 {
		t.Errorf("consent time is %v s from UTC now", drift)
	}

	// A name with a character PostgreSQL cannot store (NUL) loses it; the
	// registration does not fail on it.
	odd := registration(a.newEmail())
	odd["name"] = "Az\u0000iza"
	stored := a.do(call{path: "/api/v1/auth/register", body: odd})
	a.is(stored, http.StatusCreated, "")
	if stored.text("user", "name") != "Aziza" {
		t.Errorf("name stored as %q", stored.text("user", "name"))
	}
	onlyNUL := registration(a.newEmail())
	onlyNUL["name"] = "\u0000"
	if got := a.do(call{path: "/api/v1/auth/register", body: onlyNUL}); got.status != http.StatusCreated || got.body["user"].(map[string]any)["name"] != nil {
		t.Errorf("a name of NUL alone: %d %s", got.status, got.raw)
	}
	a.exec(`DELETE FROM "User" WHERE "email" <> 'aziza.karimova@example.uz'`)

	// The same email again, in any case: a conflict, with nothing created.
	again := registration("AZIZA.KARIMOVA@example.uz")
	conflict := a.do(call{path: "/api/v1/auth/register", body: again})
	a.is(conflict, http.StatusConflict, apierr.Conflict)
	if conflict.text("error") != "Bu email allaqachon ro‘yxatdan o‘tgan" || len(conflict.cookies) != 0 {
		t.Errorf("conflict: %s", conflict.raw)
	}
	if n := query[int](a, `SELECT count(*) FROM "User"`); n != 1 {
		t.Errorf("%d users", n)
	}
}

func TestTwoRegistrationsOfOneEmailAtOnceGiveOneAccount(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	for round := range 8 {
		email := a.newEmail()
		const racers = 4
		statuses := make(chan int, racers)
		var wg sync.WaitGroup
		for range racers {
			wg.Add(1)
			go func() {
				defer wg.Done()
				r := httptest.NewRequest(http.MethodPost, "http://app.example.uz/api/v1/auth/register", strings.NewReader(mustJSON(registration(email))))
				w := httptest.NewRecorder()
				a.handler.ServeHTTP(w, r)
				statuses <- w.Code
			}()
		}
		wg.Wait()
		close(statuses)
		counts := map[int]int{}
		for status := range statuses {
			counts[status]++
		}
		if counts[http.StatusCreated] != 1 || counts[http.StatusConflict] != racers-1 {
			t.Fatalf("round %d: statuses %v, want one 201 and the rest 409", round, counts)
		}
		for _, table := range []string{"User", "UserProfile", "UserPreferences", "LegalConsent"} {
			column := `"userId"`
			if table == "User" {
				column = `"id"`
			}
			n := query[int](a, fmt.Sprintf(`SELECT count(*) FROM %q WHERE %s IN (SELECT "id" FROM "User" WHERE "email" = $1)`, table, column), email)
			if n != 1 {
				t.Fatalf("round %d: %d rows in %s for the email", round, n, table)
			}
		}
	}
	if n := query[int](a, `SELECT (SELECT count(*) FROM "UserProfile") + (SELECT count(*) FROM "UserPreferences") + (SELECT count(*) FROM "LegalConsent") - 3 * (SELECT count(*) FROM "User")`); n != 0 {
		t.Errorf("rows without their user, or users without their rows: %d", n)
	}
}

func mustJSON(v any) string {
	b, err := json.Marshal(v)
	if err != nil {
		panic(err)
	}
	return string(b)
}

func TestPasswordsAtRegistrationAreAtMost72Bytes(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	register := func(pw string) answer {
		body := registration(a.newEmail())
		body["password"] = pw
		return a.do(call{path: "/api/v1/auth/register", body: body})
	}
	// Each has a letter and a digit, as a new password must (B9).
	a.is(register(strings.Repeat("p", 71)+"1"), http.StatusCreated, "")
	a.is(register(strings.Repeat("ў", 35)+"12"), http.StatusCreated, "") // 37 characters, 72 bytes
	for _, long := range []string{strings.Repeat("p", 72) + "1", strings.Repeat("ў", 36) + "1", strings.Repeat("p", 199) + "1"} {
		got := register(long)
		a.is(got, http.StatusBadRequest, apierr.ValidationError)
		details, _ := got.body["details"].([]any)
		first, _ := details[0].(map[string]any)
		if len(details) != 1 || first["path"] != "password" || first["message"] != accounts.MsgPasswordTooLong.String() || got.text("error") != accounts.MsgPasswordTooLong.String() {
			t.Errorf("%d bytes: %s", len(long), got.raw)
		}
	}
	if n := query[int](a, `SELECT count(*) FROM "User"`); n != 2 {
		t.Errorf("%d users, want the two with passwords of 72 bytes", n)
	}
}

// Accounts of the old server keep signing in, and a weaker hash is
// replaced by one of the current cost.
//
// The test server's hasher is quickHasher (cost 5), not auth.Bcrypt (cost
// 12): under the race detector one cost-12 hash takes seconds of CPU, and a
// full integration run starved such a sign-in past the 30 s request limit
// (a 500 from "context deadline exceeded"). What auth.Bcrypt does is
// tested where no deadline applies (internal/auth: cost 12 for new
// hashes, a re-hash asked of the old server's cost 10, its vectors
// verifying); here the sign-in path is tested with the same rules at lower
// costs.
func TestOldHashesSignInAndAreReplaced(t *testing.T) {
	t.Parallel()
	g := golden.LoadAuth(t)
	a := newAPI(t, apiOptions{})
	insert := func(id, email, hash string) {
		a.exec(`INSERT INTO "User" ("id","email","passwordHash","updatedAt") VALUES ($1, $2, $3, now())`, id, email, hash)
		a.exec(`INSERT INTO "LegalConsent" ("id","userId","version","ageConfirmed") VALUES ($1, $2, $3, true)`, "lc_"+id, id, legal.Version)
	}
	login := func(email, password string) answer {
		return a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": email, "password": password}})
	}
	hashOf := func(id string) string {
		return query[string](a, `SELECT "passwordHash" FROM "User" WHERE "id" = $1`, id)
	}
	weaker := func(password string) string {
		hash, err := bcrypt.GenerateFromPassword([]byte(password), quickCost-1)
		if err != nil {
			t.Fatal(err)
		}
		return string(hash)
	}

	// A password hashed by the old server (bcryptjs) signs in over HTTP.
	old := g.Bcrypt[0]
	insert("u_old", "old@test.local", old.Hash)
	a.is(login("old@test.local", old.Password+"x"), http.StatusUnauthorized, apierr.Unauthorized)
	a.is(login("old@test.local", old.Password), http.StatusOK, "")

	// A hash weaker than the current cost is replaced after a successful
	// sign-in, never after a failed one, and only once.
	const pw = "eski-parol-2024"
	weak := weaker(pw)
	insert("u_weak", "weak@test.local", weak)
	a.is(login("weak@test.local", pw+"x"), http.StatusUnauthorized, apierr.Unauthorized)
	if hashOf("u_weak") != weak {
		t.Fatal("a failed sign-in changed the stored hash")
	}
	a.is(login("weak@test.local", pw), http.StatusOK, "")
	stored := hashOf("u_weak")
	if cost, err := bcrypt.Cost([]byte(stored)); err != nil || cost != quickCost || stored == weak {
		t.Fatalf("after signing in the hash is %q (cost %d, %v), want a new one at cost %d", stored, cost, err, quickCost)
	}
	if !auth.VerifyPassword(pw, stored) {
		t.Fatal("the new hash is not of the same password")
	}
	a.is(login("weak@test.local", pw), http.StatusOK, "")
	if hashOf("u_weak") != stored {
		t.Error("a hash of the current cost was replaced again")
	}

	// A password over 72 bytes set under the old server: it still signs in
	// (bcrypt always read its first 72 bytes), and its weaker hash is left
	// alone, since a new one cannot be made.
	var long string
	for _, c := range g.Bcrypt {
		if c.Bytes > 72 && c.Bytes <= 200 {
			long = c.Password
		}
	}
	if long == "" {
		t.Fatal("no long password among the vectors")
	}
	longHash := weaker(long[:auth.MaxPasswordBytes])
	insert("u_long", "long@test.local", longHash)
	a.is(login("long@test.local", long), http.StatusOK, "")
	if hashOf("u_long") != longHash {
		t.Error("the hash of a password over 72 bytes was replaced")
	}
	// Expected, so not a warning: only real failures to re-hash are logged.
	if strings.Contains(a.logs(), "could not be hashed again") || strings.Contains(a.logs(), "could not be stored") {
		t.Errorf("a sign-in logged a re-hash problem:\n%s", a.logs())
	}
}

func TestSignInAttemptsAreLimitedPerAccountOnFailuresOnly(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	t0 := time.Now().UTC().Truncate(time.Second)
	dbtest.SetClock(t, a.pool, t0)
	victim, bystander := a.newEmail(), a.newEmail()
	for _, email := range []string{victim, bystander} {
		a.is(a.do(call{path: "/api/v1/auth/register", body: registration(email)}), http.StatusCreated, "")
	}
	attempt := func(email, pw string) answer {
		return a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": email, "password": pw}})
	}
	// Successes are not counted, however many.
	for range 15 {
		a.is(attempt(victim, password), http.StatusOK, "")
	}
	// Ten failures pass (as failures); the eleventh attempt is refused, even
	// with the right password, until the window ends.
	for i := 1; i <= 10; i++ {
		a.is(attempt(strings.ToUpper(victim), "wrong-password"), http.StatusUnauthorized, apierr.Unauthorized)
		if i == 5 {
			a.is(attempt(victim, password), http.StatusOK, "") // a success in between clears nothing
		}
	}
	dbtest.SetClock(t, a.pool, t0.Add(4*time.Minute+500*time.Millisecond))
	for _, pw := range []string{"wrong-password", password} {
		limited := attempt(victim, pw)
		a.is(limited, http.StatusTooManyRequests, apierr.RateLimited)
		if got := limited.header.Get("Retry-After"); got != "660" { // 10 min 59.5 s left, rounded up
			t.Errorf("Retry-After %q, want 660", got)
		}
		if len(limited.cookies) != 0 {
			t.Error("a limited attempt set cookies")
		}
	}
	before := a.hasher.comparisons()
	attempt(victim, password)
	if a.hasher.comparisons() != before {
		t.Error("a limited attempt still compared the password")
	}
	// Another account is not affected, nor is an unknown email.
	a.is(attempt(bystander, password), http.StatusOK, "")
	a.is(attempt("nobody@test.local", "x"), http.StatusUnauthorized, apierr.Unauthorized)
	// The window ends on the database clock.
	dbtest.SetClock(t, a.pool, t0.Add(15*time.Minute-time.Millisecond))
	a.is(attempt(victim, password), http.StatusTooManyRequests, apierr.RateLimited)
	dbtest.SetClock(t, a.pool, t0.Add(15*time.Minute))
	a.is(attempt(victim, password), http.StatusOK, "")

	// Neither the email nor anything computed from it alone is stored.
	rows, err := a.pool.Query(context.Background(), `SELECT "key" FROM "RateLimitBucket"`)
	if err != nil {
		t.Fatal(err)
	}
	keys, err := pgx.CollectRows(rows, pgx.RowTo[string])
	if err != nil || len(keys) == 0 {
		t.Fatalf("keys %v (%v)", keys, err)
	}
	for _, key := range keys {
		if strings.Contains(key, "@") || strings.Contains(key, victim) || key == auth.HashToken(victim) || len(key) != 64 {
			t.Errorf("stored key %q", key)
		}
	}
}

func TestSignInAttemptsAreLimitedPerAddressBehindTheTrustedProxy(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{trustProxy: true})
	from := func(address, email string) answer {
		return a.do(call{path: "/api/v1/auth/login", headers: map[string]string{"X-Forwarded-For": "10.0.0.1, " + address}, body: map[string]any{"email": email, "password": "wrong-password"}})
	}
	// Fifty failures from one address, spread over many accounts.
	for i := range 50 {
		a.is(from("203.0.113.7", fmt.Sprintf("spray%d@test.local", i)), http.StatusUnauthorized, apierr.Unauthorized)
	}
	limited := from("203.0.113.7", "one-more@test.local")
	a.is(limited, http.StatusTooManyRequests, apierr.RateLimited)
	if seconds, err := strconv.Atoi(limited.header.Get("Retry-After")); err != nil || seconds < 1 || seconds > 900 {
		t.Errorf("Retry-After %q", limited.header.Get("Retry-After"))
	}
	// The refused attempt did not use up that account's own attempts, and
	// another address goes on.
	a.is(from("198.51.100.4", "one-more@test.local"), http.StatusUnauthorized, apierr.Unauthorized)
	// Addresses of one IPv6 network (/64) count together; another network apart.
	for i := range 50 {
		a.is(from(fmt.Sprintf("2001:db8:1:2::%x", i+1), fmt.Sprintf("v6-%d@test.local", i)), http.StatusUnauthorized, apierr.Unauthorized)
	}
	a.is(from("2001:db8:1:2:ffff::1", "v6-more@test.local"), http.StatusTooManyRequests, apierr.RateLimited)
	a.is(from("2001:db8:1:3::1", "v6-more@test.local"), http.StatusUnauthorized, apierr.Unauthorized)
}

func TestRegistrationsAreLimited(t *testing.T) {
	t.Parallel()
	t.Run("per address behind the trusted proxy", func(t *testing.T) {
		t.Parallel()
		a := newAPI(t, apiOptions{trustProxy: true})
		from := func(address string, body map[string]any) answer {
			return a.do(call{path: "/api/v1/auth/register", headers: map[string]string{"X-Forwarded-For": address}, body: body})
		}
		taken := a.newEmail()
		a.is(from("203.0.113.7", registration(taken)), http.StatusCreated, "")
		// Every attempt that reaches the service counts, also one that finds
		// the email taken (the answer says whether an email is registered).
		for i := 2; i <= 10; i++ {
			body := registration(a.newEmail())
			want := http.StatusCreated
			if i%2 == 0 {
				body, want = registration(taken), http.StatusConflict
			}
			if got := from("203.0.113.7", body); got.status != want {
				t.Fatalf("attempt %d: %d, want %d", i, got.status, want)
			}
		}
		limited := from("203.0.113.7", registration(a.newEmail()))
		a.is(limited, http.StatusTooManyRequests, apierr.RateLimited)
		if seconds, err := strconv.Atoi(limited.header.Get("Retry-After")); err != nil || seconds < 3500 || seconds > 3600 {
			t.Errorf("Retry-After %q, want about an hour", limited.header.Get("Retry-After"))
		}
		// A body that fails validation is not counted; another address is not limited.
		invalid := registration("not-an-email")
		for range 15 {
			a.is(from("198.51.100.4", invalid), http.StatusBadRequest, apierr.ValidationError)
		}
		a.is(from("198.51.100.4", registration(a.newEmail())), http.StatusCreated, "")
	})
	t.Run("in one shared bucket when the address is unknown", func(t *testing.T) {
		t.Parallel()
		a := newAPI(t, apiOptions{})
		// Forwarding headers are not believed without the trusted proxy.
		for i := range 100 {
			got := a.do(call{path: "/api/v1/auth/register", headers: map[string]string{"X-Forwarded-For": fmt.Sprintf("203.0.113.%d", i)}, body: registration(a.newEmail())})
			if got.status != http.StatusCreated {
				t.Fatalf("registration %d: %d %s", i+1, got.status, got.raw)
			}
		}
		a.is(a.do(call{path: "/api/v1/auth/register", body: registration(a.newEmail())}), http.StatusTooManyRequests, apierr.RateLimited)
		// Sign-in has no shared bucket: nobody can lock everyone out.
		a.is(a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": "user1@test.local", "password": password}}), http.StatusOK, "")
	})
}

func TestABusySessionStoreAnswers503AndKeepsTheCookies(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{lockTimeout: 300 * time.Millisecond})
	s := a.webLogin()
	ctx := context.Background()
	conn, err := pgx.Connect(ctx, dbtest.URL(a.pool))
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close(ctx)
	tx, err := conn.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := tx.Exec(ctx, `SELECT 1 FROM "SessionFamily" WHERE "id" = $1 FOR UPDATE`, a.familyOf(s.rt)); err != nil {
		t.Fatal(err)
	}
	for _, path := range []string{"/api/v1/auth/refresh", "/api/v1/auth/logout"} {
		busy := a.do(call{path: path, cookies: map[string]string{httpapi.RefreshCookie: s.rt}})
		a.is(busy, http.StatusServiceUnavailable, apierr.SessionBusy)
		if busy.header.Get("Retry-After") != "1" || len(busy.cookies) != 0 {
			t.Errorf("%s: Retry-After %q, cookies %v", path, busy.header.Get("Retry-After"), busy.cookies)
		}
	}
	if err := tx.Rollback(ctx); err != nil {
		t.Fatal(err)
	}
	a.is(a.refreshWeb(s.rt), http.StatusOK, "")
}

// Starting a session can find the store busy too: sign-in and registration
// then answer 503 SESSION_BUSY, as the contract lists for them.
func TestABusyStoreAtSignInAnswers503(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{lockTimeout: 300 * time.Millisecond})
	known := a.newEmail()
	a.is(a.do(call{path: "/api/v1/auth/register", body: registration(known)}), http.StatusCreated, "")
	ctx := context.Background()
	conn, err := pgx.Connect(ctx, dbtest.URL(a.pool))
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close(ctx)
	tx, err := conn.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := tx.Exec(ctx, `LOCK TABLE "SessionFamily" IN ACCESS EXCLUSIVE MODE`); err != nil {
		t.Fatal(err)
	}
	busyLogin := a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": known, "password": password}})
	fresh := a.newEmail()
	busyRegister := a.do(call{path: "/api/v1/auth/register", body: registration(fresh)})
	for name, busy := range map[string]answer{"login": busyLogin, "register": busyRegister} {
		a.is(busy, http.StatusServiceUnavailable, apierr.SessionBusy)
		if busy.header.Get("Retry-After") != "1" || len(busy.cookies) != 0 {
			t.Errorf("%s: Retry-After %q, cookies %v", name, busy.header.Get("Retry-After"), busy.cookies)
		}
	}
	if err := tx.Rollback(ctx); err != nil {
		t.Fatal(err)
	}
	// The sign-in works once the store is free. The registration had
	// already created its account (as on the Next.js API, the session
	// starts after it): the same request again is a conflict, and the
	// person signs in instead.
	a.is(a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": known, "password": password}}), http.StatusOK, "")
	a.is(a.do(call{path: "/api/v1/auth/register", body: registration(fresh)}), http.StatusConflict, apierr.Conflict)
	a.is(a.do(call{path: "/api/v1/auth/login", body: map[string]any{"email": fresh, "password": password}}), http.StatusOK, "")
}

// Bodies through the real router: the gate judges them before the generated
// decoder (the vectors of auth-validation.json cover the rules themselves).
func TestRequestBodiesThroughTheRouter(t *testing.T) {
	t.Parallel()
	a := newAPI(t, apiOptions{})
	g := golden.LoadAuthValidation(t)
	for _, section := range []struct {
		path   string
		mobile bool
		cases  []golden.ValidationCase
	}{
		{"/api/v1/auth/login", false, g.Login},
		{"/api/v1/auth/register", false, withOwnerDecisions(t, "register", g.Register)},
		{"/api/v1/auth/refresh", true, g.Refresh},
		{"/api/v1/auth/logout", true, g.Logout},
	} {
		refused := 0
		for _, c := range section.cases {
			if c.OK {
				continue
			}
			refused++
			got := a.do(call{path: section.path, mobile: section.mobile, body: c.Body})
			if got.status != c.Status || got.text("code") != c.Code || got.text("error") != c.Error {
				t.Errorf("%s, %s: %d %s %q, want %d %s %q", section.path, c.Name, got.status, got.text("code"), got.text("error"), c.Status, c.Code, c.Error)
			}
		}
		if refused < 10 {
			t.Errorf("%s: %d refused vectors", section.path, refused)
		}
	}
	if n := query[int](a, `SELECT count(*) FROM "User"`); n != 0 {
		t.Errorf("an invalid request created %d users", n)
	}
	// Over the body limit: 413, whatever the body says.
	big := `{"email":"a@test.local","password":"` + strings.Repeat("p", httpapi.DefaultBodyLimit) + `"}`
	a.is(a.do(call{path: "/api/v1/auth/login", body: big}), http.StatusRequestEntityTooLarge, apierr.PayloadTooLarge)
	// The client mode header twice is refused by the generated router (the
	// Next.js API read it as web mode).
	r := httptest.NewRequest(http.MethodPost, "http://app.example.uz/api/v1/auth/logout", nil)
	r.Header.Add("X-Atlas-Client", "mobile")
	r.Header.Add("X-Atlas-Client", "mobile")
	w := httptest.NewRecorder()
	a.handler.ServeHTTP(w, r)
	if w.Code != http.StatusBadRequest {
		t.Errorf("the client header twice: %d", w.Code)
	}
}

// ─── Client recovery vectors ─────────────────────────────────────────────

// docs/api/client-recovery-vectors.json tells the clients (web and mobile)
// what to do after each answer of POST /auth/refresh. This test makes the
// server give every answer the vectors name, in both modes, and checks what
// the clients rely on: the code, Retry-After, and what happens to the web
// cookies (set on success, cleared on a terminal code, untouched otherwise).
func TestTheServerGivesTheRefreshAnswersOfTheRecoveryVectors(t *testing.T) {
	t.Parallel()
	raw, err := os.ReadFile(contracttest.RepoPath("docs/api/client-recovery-vectors.json"))
	if err != nil {
		t.Fatal(err)
	}
	var doc struct {
		Rules struct {
			TerminalCodes []string `json:"terminalCodes"`
		} `json:"rules"`
		Vectors []struct {
			ID               string `json:"id"`
			RefreshResponses []struct {
				Status            int    `json:"status"`
				Code              string `json:"code"`
				RetryAfterSeconds int    `json:"retryAfterSeconds"`
				Network           string `json:"network"`
			} `json:"refreshResponses"`
		} `json:"vectors"`
	}
	if err := json.Unmarshal(raw, &doc); err != nil {
		t.Fatal(err)
	}
	// The codes after which a client discards its tokens are the ones after
	// which the server clears the web cookies.
	want, got := slices.Sorted(slices.Values(doc.Rules.TerminalCodes)), slices.Sorted(slices.Values(httpapi.TerminalCodes()))
	if !slices.Equal(want, got) || len(want) != 5 {
		t.Fatalf("terminal codes: the vectors say %v, the server clears cookies on %v", want, got)
	}

	a := newAPI(t, apiOptions{lockTimeout: 300 * time.Millisecond})
	for _, mobile := range []bool{false, true} {
		mode := map[bool]string{false: "web", true: "mobile"}[mobile]
		// signIn gives a fresh session's refresh token; refresh presents one.
		signIn := func() string {
			if mobile {
				return a.mobileRegister(nil).refreshToken
			}
			return a.webLogin().rt
		}
		refresh := func(token string) answer {
			if mobile {
				return a.refreshMobile(token)
			}
			return a.refreshWeb(token)
		}
		// next is the refresh token a successful answer carries.
		next := func(ok answer) string {
			if mobile {
				return ok.text("refreshToken")
			}
			return ok.cookies[httpapi.RefreshCookie].Value
		}
		lockFamily := func(token string) (release func()) {
			ctx := context.Background()
			conn, err := pgx.Connect(ctx, dbtest.URL(a.pool))
			if err != nil {
				t.Fatal(err)
			}
			tx, err := conn.Begin(ctx)
			if err != nil {
				t.Fatal(err)
			}
			if _, err := tx.Exec(ctx, `SELECT 1 FROM "SessionFamily" WHERE "id" = $1 FOR UPDATE`, a.familyOf(token)); err != nil {
				t.Fatal(err)
			}
			return func() {
				_ = tx.Rollback(ctx)
				conn.Close(ctx)
			}
		}

		// Each situation returns the answer under test and, when the session
		// must still work afterwards, the token that proves it.
		situations := map[string]func() (answer, string){
			"200": func() (answer, string) {
				ok := refresh(signIn())
				return ok, next(ok)
			},
			"401 SESSION_RACE": func() (answer, string) {
				token := signIn()
				rotated := refresh(token)
				a.exec(`UPDATE "Session" SET "successorTokenEnc" = NULL WHERE "tokenHash" = $1`, auth.HashToken(token))
				return refresh(token), next(rotated) // V03: the next refresh, with the current token, succeeds
			},
			"503 SESSION_BUSY": func() (answer, string) {
				token := signIn()
				release := lockFamily(token)
				defer release()
				// V07: three in a row, and nothing changes.
				refresh(token)
				refresh(token)
				return refresh(token), token // V06: once the store is free, the same token works
			},
			"401 INVALID_TOKEN": func() (answer, string) { return refresh(auth.NewRefreshToken()), "" },
			"401 SESSION_EXPIRED": func() (answer, string) {
				token := signIn()
				a.exec(`UPDATE "Session" SET "expiresAt" = (now() AT TIME ZONE 'UTC') - interval '1 second' WHERE "tokenHash" = $1`, auth.HashToken(token))
				return refresh(token), ""
			},
			"401 SESSION_REVOKED": func() (answer, string) {
				token := signIn()
				if err := a.sessions.End(context.Background(), session.EndOptions{RefreshToken: token}); err != nil {
					t.Fatal(err)
				}
				return refresh(token), ""
			},
			"401 REFRESH_REUSED": func() (answer, string) {
				token := signIn()
				refresh(token)
				a.ageRotation(token, 61*time.Second)
				return refresh(token), ""
			},
			"401 CLIENT_MISMATCH": func() (answer, string) {
				if mobile {
					return refresh(a.webLogin().rt), ""
				}
				return refresh(a.mobileRegister(nil).refreshToken), ""
			},
		}

		seen := map[string]bool{}
		for _, vector := range doc.Vectors {
			for _, response := range vector.RefreshResponses {
				if response.Network != "" {
					continue // no answer at all: nothing for the server to give
				}
				codes := []string{response.Code}
				if response.Code == "<each terminal code>" {
					codes = doc.Rules.TerminalCodes
				}
				for _, code := range codes {
					key := strings.TrimSpace(fmt.Sprintf("%d %s", response.Status, code))
					if seen[key] {
						continue
					}
					seen[key] = true
					situation, known := situations[key]
					if !known {
						t.Errorf("%s (%s): no situation makes the server answer %s", vector.ID, mode, key)
						continue
					}
					got, stillGood := situation()
					if got.status != response.Status || got.text("code") != code {
						t.Errorf("%s (%s): got %d %q, want %s", vector.ID, mode, got.status, got.text("code"), key)
						continue
					}
					if response.RetryAfterSeconds > 0 && got.header.Get("Retry-After") != strconv.Itoa(response.RetryAfterSeconds) {
						t.Errorf("%s (%s): Retry-After %q, want %d", vector.ID, mode, got.header.Get("Retry-After"), response.RetryAfterSeconds)
					}
					terminalCode := slices.Contains(doc.Rules.TerminalCodes, code)
					switch {
					case mobile && len(got.cookies) != 0:
						t.Errorf("%s (mobile): cookies %v", vector.ID, got.cookies)
					case mobile && response.Status == http.StatusOK && (got.text("accessToken") == "" || got.text("refreshToken") == ""):
						t.Errorf("%s (mobile): no tokens in %s", vector.ID, got.raw)
					case !mobile && response.Status == http.StatusOK && (got.cookies[httpapi.AccessCookie] == nil || got.cookies[httpapi.RefreshCookie] == nil || got.cleared(httpapi.RefreshCookie)):
						t.Errorf("%s (web): a successful refresh set %v", vector.ID, got.cookies)
					case !mobile && terminalCode && !(got.cleared(httpapi.AccessCookie) && got.cleared(httpapi.RefreshCookie)):
						t.Errorf("%s (web): %s did not clear the cookies: %v", vector.ID, code, got.cookies)
					case !mobile && response.Status != http.StatusOK && !terminalCode && len(got.cookies) != 0:
						t.Errorf("%s (web): %s touched the cookies: %v", vector.ID, code, got.cookies)
					}
					if stillGood != "" {
						if after := refresh(stillGood); after.status != http.StatusOK {
							t.Errorf("%s (%s): after %s the session's token answers %d %s", vector.ID, mode, key, after.status, after.text("code"))
						}
					}
				}
			}
		}
		if len(seen) != len(situations) {
			t.Errorf("%s: the vectors name %d answers, the test has %d situations", mode, len(seen), len(situations))
		}
	}
}

// harnessSessionKey is the test server's SESSION_ENC_KEY.
var harnessSessionKey = bytes.Repeat([]byte{7}, 32)

// adminNow is the admin panel's clock: the real time plus adminShift.
func (a *api) adminNow() time.Time {
	return time.Now().Add(time.Duration(a.adminShift.Load()))
}

// adminLater moves the admin panel's clock d ahead.
func (a *api) adminLater(d time.Duration) {
	a.adminShift.Add(int64(d))
}
