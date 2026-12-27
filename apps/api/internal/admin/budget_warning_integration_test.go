//go:build integration

package admin_test

import (
	"bytes"
	"context"
	"errors"
	"log/slog"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/admin"
	"lookly/internal/appsettings"
	"lookly/internal/config"
	"lookly/internal/dbtest"
	"lookly/internal/mail"
	"lookly/migrations"
)

// Budget warnings (B8.4, docs/plan/B8.md story 20, D3): when the month's AI
// cost reaches 70% or 90% of the budget, every active Super Admin gets one
// e-mail per threshold per month, and each e-mail is audited.

// outbox is a mail sender that keeps what it is given; failFor refuses a
// recipient; entered, when set, is told of each send, which then waits for
// release.
type outbox struct {
	mu      sync.Mutex
	sent    []mail.Message
	failFor map[string]bool
	entered chan struct{}
	release chan struct{}
}

func (o *outbox) Send(_ context.Context, m mail.Message) error {
	if o.entered != nil {
		select {
		case o.entered <- struct{}{}:
		case <-time.After(5 * time.Second):
			return errors.New("a second send while the first waits")
		}
		<-o.release
	}
	o.mu.Lock()
	defer o.mu.Unlock()
	if o.failFor[m.To] {
		return errors.New("the mail server refused")
	}
	o.sent = append(o.sent, m)
	return nil
}

// take returns the messages since the last take.
func (o *outbox) take() []mail.Message {
	o.mu.Lock()
	defer o.mu.Unlock()
	taken := o.sent
	o.sent = nil
	return taken
}

type budgetWorld struct {
	t      *testing.T
	pool   *pgxpool.Pool
	outbox *outbox
	centre *admin.AICentreService
	logger *slog.Logger
	warner *admin.BudgetWarner
	log    *bytes.Buffer
}

// 2026-10-07 13:00 in Tashkent.
var octoberNoon = time.Date(2026, 10, 7, 8, 0, 0, 0, time.UTC)

func newBudgetWorld(t *testing.T) *budgetWorld {
	t.Helper()
	pool := dbtest.Empty(t)
	if err := migrations.Apply(context.Background(), pool); err != nil {
		t.Fatal(err)
	}
	dbtest.InstallTestClock(t, pool)
	dbtest.SetClock(t, pool, octoberNoon)
	w := &budgetWorld{t: t, pool: pool, outbox: &outbox{}, log: &bytes.Buffer{}}
	w.logger = slog.New(slog.NewJSONHandler(w.log, nil))
	w.centre = admin.NewAICentre(pool, appsettings.New(pool, w.logger, config.Test), admin.NewAISettings(config.AI{}, admin.AIRoute{}, admin.PromptVersions{}))
	w.warner = admin.NewBudgetWarner(w.centre, pool, w.outbox, w.logger)
	// The admins: two active Super Admins get the warnings; a disabled
	// one, one whose invite is not accepted yet and an Admin do not.
	w.exec(`INSERT INTO "AdminUser" (id, email, name, role, "passwordHash") VALUES
		('sa1', 'bosh@lookly.uz', 'Bosh', 'super_admin', 'x'),
		('sa2', 'ikkinchi@lookly.uz', 'Ikkinchi', 'super_admin', 'x'),
		('admin1', 'yordamchi@lookly.uz', 'Yordamchi', 'admin', 'x')`)
	w.exec(`INSERT INTO "AdminUser" (id, email, name, role, "passwordHash", "disabledAt") VALUES ('sa3', 'ochirilgan@lookly.uz', 'O‘chirilgan', 'super_admin', 'x', now())`)
	w.exec(`INSERT INTO "AdminUser" (id, email, name, role, "inviteHash", "inviteExpiresAt") VALUES ('sa4', 'taklif@lookly.uz', 'Taklif', 'super_admin', '\x01', now() + interval '1 day')`)
	return w
}

func (w *budgetWorld) exec(sql string, args ...any) {
	w.t.Helper()
	if _, err := w.pool.Exec(context.Background(), sql, args...); err != nil {
		w.t.Fatalf("%s: %v", sql, err)
	}
}

// spend records a successful call of the given cost at the time ("" for
// no cost: a real provider without prices).
func (w *budgetWorld) spend(at time.Time, cost string) {
	w.t.Helper()
	var c any
	if cost != "" {
		c = cost
	}
	w.exec(`INSERT INTO "AiCall" ("at", feature, provider, model, outcome, "latencyMs", "inputTokens", "outputTokens", "costUsd")
		VALUES ($1, 'stylist_chat', 'openai', 'gpt-5-mini', 'ok', 100, 10, 10, $2::text::numeric)`, at.UTC(), c)
}

func (w *budgetWorld) budget(dollars string) {
	w.t.Helper()
	w.exec(`INSERT INTO "AppSetting" (key, value) VALUES ('ai.monthlyBudgetUsd', $1) ON CONFLICT (key) DO UPDATE SET value = excluded.value`, dollars)
}

// check runs one check and returns who got which threshold's e-mail.
func (w *budgetWorld) check() []string {
	w.t.Helper()
	sent, err := w.warner.Check(context.Background())
	if err != nil {
		w.t.Fatalf("check: %v", err)
	}
	return w.received(sent)
}

func (w *budgetWorld) received(sent int) []string {
	w.t.Helper()
	var got []string
	for _, m := range w.outbox.take() {
		threshold := "?"
		for _, t := range []string{"70", "90"} {
			if strings.Contains(m.Subject, " "+t+" foiziga yetdi") {
				threshold = t + "%"
			}
		}
		got = append(got, m.To+" "+threshold)
	}
	if sent != len(got) {
		w.t.Errorf("the check says %d sent, the outbox holds %d", sent, len(got))
	}
	return got
}

func (w *budgetWorld) audits() []string {
	w.t.Helper()
	rows, err := w.pool.Query(context.Background(), `SELECT "adminEmail", "targetId", "targetLabel", details::text FROM "AdminAuditLog" WHERE action = 'ai.budget_warning_sent' ORDER BY id`)
	if err != nil {
		w.t.Fatal(err)
	}
	defer rows.Close()
	var out []string
	for rows.Next() {
		var actor, target, label, details string
		if err := rows.Scan(&actor, &target, &label, &details); err != nil {
			w.t.Fatal(err)
		}
		out = append(out, actor+" "+target+" "+label+" "+details)
	}
	if err := rows.Err(); err != nil {
		w.t.Fatal(err)
	}
	return out
}

func same(got []string, want ...string) bool {
	if len(got) != len(want) {
		return false
	}
	for i := range got {
		if got[i] != want[i] {
			return false
		}
	}
	return true
}

func TestABudgetWarningGoesOncePerThresholdPerMonth(t *testing.T) {
	t.Parallel()
	w := newBudgetWorld(t)
	w.budget("10")
	monthStart := time.Date(2026, 9, 30, 19, 0, 0, 0, time.UTC) // 1 October 00:00 in Tashkent

	// $6.99 of $10: below 70%. The last minute of September does not count.
	w.spend(monthStart.Add(-time.Minute), "50")
	w.spend(monthStart, "6.99")
	if got := w.check(); len(got) != 0 {
		t.Fatalf("below 70%%: %v", got)
	}

	// $7.00: 70% exactly. Each active Super Admin gets one e-mail.
	w.spend(octoberNoon.Add(-time.Hour), "0.01")
	if got := w.check(); !same(got, "bosh@lookly.uz 70%", "ikkinchi@lookly.uz 70%") {
		t.Fatalf("at 70%%: %v", got)
	}
	if got := w.audits(); !same(got,
		`server sa1 bosh@lookly.uz {"month": "2026-10", "costUsd": 7, "budgetUsd": 10, "threshold": 70}`,
		`server sa2 ikkinchi@lookly.uz {"month": "2026-10", "costUsd": 7, "budgetUsd": 10, "threshold": 70}`) {
		t.Errorf("the audit log: %v", got)
	}
	// Once only.
	if got := w.check(); len(got) != 0 {
		t.Fatalf("70%% again: %v", got)
	}

	// $9.00: 90%, once.
	w.spend(octoberNoon.Add(-time.Minute), "2")
	if got := w.check(); !same(got, "bosh@lookly.uz 90%", "ikkinchi@lookly.uz 90%") {
		t.Fatalf("at 90%%: %v", got)
	}
	if got := w.check(); len(got) != 0 {
		t.Fatalf("90%% again: %v", got)
	}
	if got := len(w.audits()); got != 4 {
		t.Errorf("%d audit entries, want 4", got)
	}
	// A Super Admin who joins later gets the month's warning due now.
	w.exec(`INSERT INTO "AdminUser" (id, email, name, role, "passwordHash") VALUES ('sa5', 'yangi@lookly.uz', 'Yangi', 'super_admin', 'x')`)
	if got := w.check(); !same(got, "yangi@lookly.uz 90%") {
		t.Fatalf("a new Super Admin: %v", got)
	}
	// A budget raised after the 90% warning ($9 of $12: 75%) sends no 70%
	// warning: the higher one was had this month.
	w.budget("12")
	if got := w.check(); len(got) != 0 {
		t.Fatalf("a raised budget: %v", got)
	}
	w.budget("10")

	// November starts at nothing; reaching 90% at once sends the 90%
	// warning only.
	november := time.Date(2026, 10, 31, 19, 0, 30, 0, time.UTC) // 1 November 00:00:30 in Tashkent
	dbtest.SetClock(t, w.pool, november)
	if got := w.check(); len(got) != 0 {
		t.Fatalf("a new month: %v", got)
	}
	w.spend(november.Add(-time.Second), "9.5")
	if got := w.check(); !same(got, "bosh@lookly.uz 90%", "ikkinchi@lookly.uz 90%", "yangi@lookly.uz 90%") {
		t.Fatalf("November at 95%%: %v", got)
	}
	if got := w.check(); len(got) != 0 {
		t.Fatalf("November again: %v", got)
	}
	// Nor does the 90% warning alone, with the budget raised ($9.50 of
	// $12: 79%), make the 70% one due.
	w.budget("12")
	if got := w.check(); len(got) != 0 {
		t.Fatalf("November with a raised budget: %v", got)
	}
}

func TestABudgetWarningSaysWhatWasSpent(t *testing.T) {
	t.Parallel()
	w := newBudgetWorld(t)
	w.budget("250")
	w.spend(octoberNoon.Add(-time.Hour), "181.239567")
	w.exec(`UPDATE "AdminUser" SET name = 'Bosh <b>X&Y</b>' WHERE id = 'sa1'`)
	if _, err := w.warner.Check(context.Background()); err != nil {
		t.Fatal(err)
	}
	sent := w.outbox.take()
	if len(sent) != 2 {
		t.Fatalf("%d messages", len(sent))
	}
	m := sent[0]
	if m.To != "bosh@lookly.uz" || m.Subject != "Lookly: AI xarajati oylik byudjetning 70 foiziga yetdi" {
		t.Errorf("to %q, subject %q", m.To, m.Subject)
	}
	// $181.239567 of $250 is 72.49%: both rounded down, $181.23 and 72.
	for _, want := range []string{"2026-yil oktabr oyidagi", "$181.23 ga yetdi", "byudjetning ($250) 72 foizi."} {
		if !strings.Contains(m.Text, want) || !strings.Contains(m.HTML, want) {
			t.Errorf("the message does not say %q:\n%s\n%s", want, m.Text, m.HTML)
		}
	}
	// The name as it is in the text, escaped in the HTML.
	if !strings.Contains(m.Text, "Assalomu alaykum, Bosh <b>X&Y</b>!") || !strings.Contains(m.HTML, "Assalomu alaykum, Bosh &lt;b&gt;X&amp;Y&lt;/b&gt;!") || strings.Contains(m.HTML, "<b>") {
		t.Errorf("the name:\n%s\n%s", m.Text, m.HTML)
	}
}

func TestNoBudgetWarningWithoutABudgetOrAKnownCost(t *testing.T) {
	t.Parallel()
	w := newBudgetWorld(t)
	// No budget: nothing to warn about, whatever is spent.
	w.spend(octoberNoon.Add(-time.Hour), "1000")
	if got := w.check(); len(got) != 0 {
		t.Fatalf("no budget: %v", got)
	}
	// A cost that is not known (a call of a real provider without prices)
	// is never taken for a small one, nor for a large one.
	w.budget("10")
	w.spend(octoberNoon.Add(-time.Minute), "")
	if got := w.check(); len(got) != 0 {
		t.Fatalf("an unknown cost: %v", got)
	}
	// That is logged: the warnings wait for the prices.
	if !strings.Contains(w.log.String(), "the month's AI cost is unknown") {
		t.Errorf("the unknown cost is not logged: %s", w.log.String())
	}
}

// A server that sends no mail (allowed) warns in the panel only: the check
// sends nothing, records nothing and does not fail.
func TestNoBudgetWarningWhenTheServerSendsNoMail(t *testing.T) {
	t.Parallel()
	w := newBudgetWorld(t)
	w.budget("10")
	w.spend(octoberNoon.Add(-time.Hour), "9")
	sent, err := admin.NewBudgetWarner(w.centre, w.pool, mail.Disabled{}, w.logger).Check(context.Background())
	if err != nil || sent != 0 {
		t.Fatalf("%d sent, %v", sent, err)
	}
	if got := w.audits(); len(got) != 0 {
		t.Errorf("recorded: %v", got)
	}
	if !strings.Contains(w.log.String(), "budget warning not sent: mail is disabled") {
		t.Errorf("not logged: %s", w.log.String())
	}
}

// A message that could not be sent is tried again at the next check, to
// whom did not get it only.
func TestABudgetWarningThatFailedIsSentAgainToWhoMissedIt(t *testing.T) {
	t.Parallel()
	w := newBudgetWorld(t)
	w.budget("10")
	w.spend(octoberNoon.Add(-time.Hour), "7.5")
	w.outbox.failFor = map[string]bool{"ikkinchi@lookly.uz": true}
	sent, err := w.warner.Check(context.Background())
	if err == nil {
		t.Fatal("a refused message is no error")
	}
	if got := w.received(sent); !same(got, "bosh@lookly.uz 70%") {
		t.Fatalf("with one refused: %v", got)
	}
	if got := len(w.audits()); got != 1 {
		t.Errorf("%d audit entries, want 1 (only what was sent)", got)
	}
	if strings.Contains(err.Error(), "ikkinchi@lookly.uz") || strings.Contains(w.log.String(), "ikkinchi@lookly.uz") || strings.Contains(w.log.String(), "bosh@lookly.uz") {
		t.Errorf("an address in the error or the log: %v\n%s", err, w.log.String())
	}
	w.outbox.failFor = nil
	if got := w.check(); !same(got, "ikkinchi@lookly.uz 70%") {
		t.Fatalf("the next check: %v", got)
	}
}

// Two checks at once (a slow one and the next) send each e-mail once: the
// second finds the first running and leaves it to it.
func TestTwoBudgetChecksAtOnceSendEachWarningOnce(t *testing.T) {
	t.Parallel()
	w := newBudgetWorld(t)
	w.budget("10")
	w.spend(octoberNoon.Add(-time.Hour), "8")
	w.outbox.entered, w.outbox.release = make(chan struct{}), make(chan struct{})
	first := make(chan error, 1)
	go func() {
		_, err := w.warner.Check(context.Background())
		first <- err
	}()
	select { // the first check is sending
	case <-w.outbox.entered:
	case err := <-first:
		t.Fatalf("the first check ended before it sent: %v", err)
	}
	sent, err := w.warner.Check(context.Background())
	if err != nil || sent != 0 {
		t.Errorf("the second check: %d sent, %v", sent, err)
	}
	go func() {
		for range w.outbox.entered {
		}
	}()
	close(w.outbox.release)
	if err := <-first; err != nil {
		t.Fatal(err)
	}
	close(w.outbox.entered)
	if got := w.received(2); !same(got, "bosh@lookly.uz 70%", "ikkinchi@lookly.uz 70%") {
		t.Fatalf("sent: %v", got)
	}
}
