package admin

import (
	"context"
	"errors"
	"fmt"
	htmlpkg "html"
	"log/slog"
	"math"
	"strconv"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"

	"lookly/internal/mail"
	"lookly/internal/store"
)

// Budget warnings (B8.4, docs/plan/B8.md story 20, D3): when the month's AI
// cost reaches 70% or 90% of the monthly budget, every active Super Admin
// gets one e-mail per threshold per month, and each e-mail is audited. The
// budget only warns; it never stops the AI.

// ActionBudgetWarningSent is the audit entry of one warning e-mail.
const ActionBudgetWarningSent = "ai.budget_warning_sent"

// budgetActor is the audit log's "admin" for a warning: the server sent it.
const budgetActor = "server"

// budgetThresholds are the warnings' thresholds, in percent of the budget,
// highest first.
var budgetThresholds = []int{90, 70}

// BudgetWarner checks the month's AI cost against the budget and sends the
// warnings due.
type BudgetWarner struct {
	centre *AICentreService
	pool   *pgxpool.Pool
	sender mail.Sender
	log    *slog.Logger
}

// NewBudgetWarner is a BudgetWarner.
func NewBudgetWarner(centre *AICentreService, pool *pgxpool.Pool, sender mail.Sender, log *slog.Logger) *BudgetWarner {
	return &BudgetWarner{centre: centre, pool: pool, sender: sender, log: log}
}

// Check sends the warning of the highest threshold the month's cost has
// reached to each active Super Admin who has not had it, or a higher one,
// this month (reaching 90% at once sends the 90% warning only). Nothing is
// sent without a budget or while the cost is unknown. A check that finds
// another running leaves it to that one. It returns how many e-mails left;
// an error means one or more did not and are tried at the next check.
func (w *BudgetWarner) Check(ctx context.Context) (int, error) {
	sent := 0
	err := pgx.BeginTxFunc(ctx, w.pool, pgx.TxOptions{IsoLevel: pgx.ReadCommitted}, func(tx pgx.Tx) error {
		locked, err := store.New(tx).TryLockBudgetWarnings(ctx)
		if err != nil {
			return fmt.Errorf("lock the budget warnings: %w", err)
		}
		if !locked {
			return nil // another check is running
		}
		sent, err = w.send(ctx)
		return err
	})
	if err != nil {
		return sent, fmt.Errorf("ai budget warnings: %w", err)
	}
	return sent, nil
}

// send sends the warnings due. Each sent e-mail is audited at once (not in
// the lock's transaction), so a failure later does not send it again.
func (w *BudgetWarner) send(ctx context.Context) (int, error) {
	budget, err := w.centre.MonthBudget(ctx)
	if err != nil {
		return 0, err
	}
	if budget.BudgetUSD == nil {
		return 0, nil
	}
	if budget.CostUSD == nil {
		w.log.WarnContext(ctx, "budget not checked: the month's AI cost is unknown (a successful call has no cost)", "month", budget.Month)
		return 0, nil
	}
	// In millionths of a dollar (the records' precision), to compare
	// exactly.
	cost := int64(math.Round(*budget.CostUSD * 1e6))
	limit := int64(*budget.BudgetUSD) * 1_000_000
	threshold := 0
	for _, t := range budgetThresholds {
		if cost*100 >= limit*int64(t) {
			threshold = t
			break
		}
	}
	if threshold == 0 {
		return 0, nil
	}
	q := store.New(w.pool)
	admins, err := q.ActiveSuperAdmins(ctx)
	if err != nil {
		return 0, fmt.Errorf("read the Super Admins: %w", err)
	}
	warning := budgetWarning{month: budget.Month, threshold: threshold, costMicros: cost, budgetUSD: *budget.BudgetUSD}
	sent := 0
	var failed []error
	for _, a := range admins {
		done, err := q.BudgetWarningSent(ctx, store.BudgetWarningSentParams{Action: ActionBudgetWarningSent, AdminID: a.ID, Month: budget.Month, Threshold: int32(threshold)})
		if err != nil {
			return sent, fmt.Errorf("read the warnings sent: %w", err)
		}
		if done {
			continue
		}
		if err := w.sender.Send(ctx, warning.email(a.Email, a.Name)); errors.Is(err, mail.ErrDisabled) {
			// The server sends no mail (allowed): the panel's budget card
			// is the warning.
			w.log.WarnContext(ctx, "budget warning not sent: mail is disabled", "month", budget.Month, "threshold", threshold)
			return sent, nil
		} else if err != nil {
			failed = append(failed, fmt.Errorf("send to admin %s: %w", a.ID, err))
			continue
		}
		sent++
		// Recorded even when the job's time ran out as the message left: an
		// unrecorded warning would be sent again.
		record, cancel := context.WithTimeout(context.WithoutCancel(ctx), 5*time.Second)
		err = audit(record, q, time.Now(), Entry{
			AdminEmail: budgetActor, Action: ActionBudgetWarningSent, TargetType: "admin", TargetID: a.ID, TargetLabel: a.Email,
			Details: map[string]any{"month": budget.Month, "threshold": threshold, "costUsd": *budget.CostUSD, "budgetUsd": *budget.BudgetUSD},
		})
		cancel()
		if err != nil {
			// Sent but not recorded: the next check sends it again.
			return sent, fmt.Errorf("audit the warning to admin %s: %w", a.ID, err)
		}
		w.log.InfoContext(ctx, "budget warning sent", "adminId", a.ID, "month", budget.Month, "threshold", threshold)
	}
	return sent, errors.Join(failed...)
}

// budgetWarning is one month's warning of one threshold.
type budgetWarning struct {
	month      string // YYYY-MM
	threshold  int    // percent
	costMicros int64  // millionths of a dollar
	budgetUSD  int
}

// uzbekMonths are the months' names in Uzbek.
var uzbekMonths = [...]string{"yanvar", "fevral", "mart", "aprel", "may", "iyun", "iyul", "avgust", "sentabr", "oktabr", "noyabr", "dekabr"}

// email is the warning to one Super Admin: the month, what was spent and
// the budget. The cost and the share are rounded down (to the cent, to
// the percent), so the two agree.
func (b budgetWarning) email(to, name string) mail.Message {
	month := b.month
	if t, err := time.Parse("2006-01", b.month); err == nil {
		month = strconv.Itoa(t.Year()) + "-yil " + uzbekMonths[t.Month()-1]
	}
	cents := b.costMicros / 10_000
	cost := fmt.Sprintf("$%d.%02d", cents/100, cents%100)
	percent := b.costMicros * 100 / (int64(b.budgetUSD) * 1_000_000)
	lines := []string{
		"Assalomu alaykum, " + name + "!",
		month + " oyidagi AI xarajati " + cost + " ga yetdi. Bu oylik byudjetning ($" + strconv.Itoa(b.budgetUSD) + ") " + strconv.FormatInt(percent, 10) + " foizi.",
		"Byudjet faqat ogohlantiradi: AI ishlashda davom etadi. Batafsil ma’lumot admin paneldagi “AI markazi” sahifasida.",
		"Bu xat har bir chegara (70 va 90 foiz) uchun oyiga bir marta yuboriladi.",
		"Lookly",
	}
	html := make([]string, len(lines))
	for i, line := range lines {
		html[i] = "<p>" + htmlpkg.EscapeString(line) + "</p>"
	}
	return mail.Message{
		To:      to,
		Subject: "Lookly: AI xarajati oylik byudjetning " + strconv.Itoa(b.threshold) + " foiziga yetdi",
		Text:    strings.Join(lines, "\n\n"),
		HTML:    strings.Join(html, "\n"),
	}
}
