package accounts

import (
	"context"
	"crypto/subtle"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"

	"lookly/internal/apierr"
	"lookly/internal/platform"
	"lookly/internal/ratelimit"
	"lookly/internal/store"
	"lookly/internal/telegram"
)

// The Telegram account in the profile (docs/plan/TG-telegram-bot.md, "TG3
// design"): linking it by a signed-in user, unlinking it, and what the bot
// sends to it. The link needs both halves: the session that began, and the
// code the bot gave the Telegram account that opened the link.

const (
	// telegramLinkOpenTime is how long a link from the profile can be opened.
	telegramLinkOpenTime = 10 * time.Minute
	// The morning outfit's times, in minutes of the Tashkent day (ADR 0014's
	// half hours); the database has the same rule.
	morningFirst, morningLast, morningStep = 5 * 60, 12 * 60, 30
)

// The limits of one user: links asked for, wrong codes, and changes of the
// settings together with unlinking.
var (
	TelegramLinkPerUser       = ratelimit.Rule{Name: "telegram-link:user", Limit: 10, Window: time.Hour}
	TelegramLinkVerifyPerUser = ratelimit.Rule{Name: "telegram-link-verify:user", Limit: 30, Window: time.Hour}
	TelegramChangePerUser     = ratelimit.Rule{Name: "telegram-settings:user", Limit: 60, Window: time.Hour}
)

// TelegramNotifications are what a user chose to receive from the bot.
// MorningMinute is in minutes of the Tashkent day, MorningCity the id of a
// weather.City: set when MorningOutfit is on, and only then.
type TelegramNotifications struct {
	NewSignIn, Premium, GarmentAnalysis, MorningOutfit bool
	MorningMinute                                      int
	MorningCity                                        *string
}

// TelegramProfile is the Telegram account of a user, as the profile shows
// it. LinkedAt is nil while none is linked, and so is the rest then but the
// bot's username ("" while none is connected).
type TelegramProfile struct {
	LinkedAt      *time.Time
	Blocked       bool
	CanUnlink     bool
	Bot           string
	Notifications TelegramNotifications
}

// Session names a signed-in request: its session and its user.
type Session struct{ ID, UserID string }

// TelegramProfile reads the state. smsOn: SMS sign-in works now.
func (s *Service) TelegramProfile(ctx context.Context, userID string, smsOn bool) (TelegramProfile, error) {
	q := store.New(s.pool)
	row, err := q.TelegramProfile(ctx, userID)
	if errors.Is(err, pgx.ErrNoRows) {
		return TelegramProfile{}, apierr.New(apierr.Unauthorized) // deleted since the gate
	} else if err != nil {
		return TelegramProfile{}, fmt.Errorf("read the Telegram account: %w", err)
	}
	out := TelegramProfile{LinkedAt: row.LinkedAt}
	if row.LinkedAt != nil {
		out.Blocked, out.CanUnlink = row.Blocked, s.otherWayIn(row, smsOn)
		out.Notifications = TelegramNotifications{
			NewSignIn: row.NewSignIn, Premium: row.Premium, GarmentAnalysis: row.GarmentAnalysis,
			MorningOutfit: row.MorningOutfit, MorningMinute: int(row.MorningMinute), MorningCity: row.MorningCity,
		}
	}
	bot, err := q.TelegramBot(ctx)
	if err != nil && !errors.Is(err, pgx.ErrNoRows) {
		return TelegramProfile{}, fmt.Errorf("read the bot: %w", err)
	}
	out.Bot = bot.Username
	return out, nil
}

// otherWayIn: the account can be signed in to without its Telegram account.
// A number the bot took from a Telegram account is no way in before an SMS
// proves it, nor an address nobody confirmed; a password is none either: the
// app no longer asks for one.
func (s *Service) otherWayIn(row store.TelegramProfileRow, smsOn bool) bool {
	return (row.PhoneProven && smsOn) || (row.EmailConfirmed && s.mailEnabled)
}

// changeMethods runs a change of a user's ways to sign in: the request's
// session still stands, and its family (given to change) and then the
// user's row are held (docs/architecture/sessions.md).
func (s *Service) changeMethods(ctx context.Context, caller Session, change func(tx pgx.Tx, family string) error) error {
	return s.sessions.InTransaction(ctx, func(tx pgx.Tx, _ time.Time) error {
		family, err := holdCaller(ctx, tx, caller.ID, caller.UserID)
		if err != nil {
			return err
		}
		if _, err := store.New(tx).LockPhoneLinkUser(ctx, caller.UserID); errors.Is(err, pgx.ErrNoRows) {
			return apierr.New(apierr.Unauthorized) // the account was deleted meanwhile
		} else if err != nil {
			return fmt.Errorf("lock the user: %w", err)
		}
		return change(tx, family)
	})
}

// StartTelegramLink begins linking a Telegram account, in place of an
// attempt begun before: the link that opens it in the bot, and the longest
// its code can take to be typed. The bot writes in the account's language.
func (s *Service) StartTelegramLink(ctx context.Context, caller Session) (url string, expiresIn time.Duration, err error) {
	hits := []ratelimit.Hit{TelegramLinkPerUser.For(caller.UserID)}
	if err := s.take(ctx, hits...); err != nil {
		return "", 0, err
	}
	defer func() {
		if err != nil {
			s.giveBack(ctx, hits)
		}
	}()
	id := telegram.NewLinkID()
	err = s.changeMethods(ctx, caller, func(tx pgx.Tx, family string) error {
		q := store.New(tx)
		bot, err := q.TelegramBot(ctx)
		if errors.Is(err, pgx.ErrNoRows) {
			return apierr.New(apierr.FeatureDisabled) // disconnected just now
		} else if err != nil {
			return fmt.Errorf("read the bot: %w", err)
		}
		url = telegram.SignInLink(bot.Username, id)
		if _, err := q.TelegramOfUser(ctx, caller.UserID); err == nil {
			return apierr.New(apierr.TelegramAlreadyLinked)
		} else if !errors.Is(err, pgx.ErrNoRows) {
			return fmt.Errorf("look up the Telegram account: %w", err)
		}
		if err := requireProof(ctx, q, caller); err != nil {
			return err
		}
		lang, err := userLang(ctx, q, caller.UserID)
		if err != nil {
			return fmt.Errorf("read the account's language: %w", err)
		}
		if err := q.PutTelegramLink(ctx, store.PutTelegramLinkParams{
			UserID: caller.UserID, ID: platform.NewID(), FamilyID: family, StartHash: telegram.HashSecret(id),
			Language: string(lang), OpenSeconds: telegramLinkOpenTime.Seconds(),
		}); err != nil {
			return fmt.Errorf("begin the attempt to link: %w", err)
		}
		return nil
	})
	return url, telegramLinkOpenTime + telegram.CodeTTL, err
}

// VerifyTelegramLink links the Telegram account that opened the caller's
// link, with the code the bot gave it: the code works once, and only in the
// session that began. One that another account has is refused and stays
// there; which account has it is not said, and only the right code tells
// that one does.
func (s *Service) VerifyTelegramLink(ctx context.Context, caller Session, code string) error {
	hits := []ratelimit.Hit{TelegramLinkVerifyPerUser.For(caller.UserID)}
	if err := s.take(ctx, hits...); err != nil {
		return err
	}
	var (
		refused error // told after the commit: what the try counted, or used up, stays
		wrong   bool
		linked  bool
	)
	err := s.changeMethods(ctx, caller, func(tx pgx.Tx, family string) error {
		q := store.New(tx)
		refused, wrong, linked = nil, false, false
		if err := requireProof(ctx, q, caller); err != nil {
			return err // the code is not looked at, and still works
		}
		over := apierr.New(apierr.TelegramLinkExpired)
		row, err := q.LockTelegramLinkOfUser(ctx, caller.UserID)
		if errors.Is(err, pgx.ErrNoRows) || (err == nil && row.FamilyId != family) {
			refused = over // none, or another session's, which goes on
			return nil
		} else if err != nil {
			return fmt.Errorf("look up the attempt to link: %w", err)
		}
		end := func() error { return q.DeleteTelegramLinkOfUser(ctx, caller.UserID) }
		outcome, triesLeft, err := judgeTry(codeTry{
			expired: row.Expired, attempts: row.Attempts, maxTries: PhoneCodeMaxTries,
			count: func() (int32, error) { return q.CountTelegramLinkTry(ctx, caller.UserID) },
			right: func() bool {
				return subtle.ConstantTimeCompare([]byte(s.telegramKey.LinkCode(row.ID)), []byte(code)) == 1 && row.TelegramId != nil
			},
			drop: end, end: end, use: end,
		})
		if err != nil {
			return err
		}
		if outcome != codeRight {
			wrong = outcome.wrongTry()
			if refused = over; outcome == codeWrong {
				refused = outcome.err(triesLeft)
			}
			return nil
		}
		switch mine, err := q.TelegramOfUser(ctx, caller.UserID); {
		case err == nil && mine != *row.TelegramId:
			refused = apierr.New(apierr.TelegramAlreadyLinked)
			return nil
		case err == nil:
			return nil // linked meanwhile, by a sign-in through the bot
		case !errors.Is(err, pgx.ErrNoRows):
			return fmt.Errorf("look up the account's Telegram account: %w", err)
		}
		if _, err := q.TelegramAccountUser(ctx, *row.TelegramId); err == nil {
			refused = apierr.New(apierr.TelegramInUse)
			return nil
		} else if !errors.Is(err, pgx.ErrNoRows) {
			return fmt.Errorf("look up the Telegram account: %w", err)
		}
		linked = true
		if err := q.LinkTelegramInProfile(ctx, store.LinkTelegramInProfileParams{TelegramID: *row.TelegramId, UserID: caller.UserID}); err != nil {
			return fmt.Errorf("link the Telegram account: %w", err)
		}
		if err := q.AddLinkedNotice(ctx, store.AddLinkedNoticeParams{UserID: caller.UserID, Key: "linked:" + row.ID}); err != nil {
			return fmt.Errorf("tell the Telegram account: %w", err)
		}
		return s.tellByMail(ctx, tx, caller.UserID, accountChange{Kind: mailTelegramLinked})
	})
	if err != nil || !wrong {
		s.giveBack(ctx, hits)
	}
	if isUniqueViolation(err, "TelegramAccount_pkey") {
		return apierr.New(apierr.TelegramInUse) // linked to another between the look and the link
	}
	if err != nil {
		return err
	}
	if refused == nil && linked {
		s.log.InfoContext(ctx, "telegram: account linked in the profile", "userId", caller.UserID)
	}
	return refused
}

// UnlinkTelegram removes the user's Telegram account, the settings with it,
// and an attempt to link one; nothing linked is a success. Refused when it
// would leave no way in. smsOn: SMS sign-in works now.
func (s *Service) UnlinkTelegram(ctx context.Context, caller Session, smsOn bool) error {
	if err := s.take(ctx, TelegramChangePerUser.For(caller.UserID)); err != nil {
		return err
	}
	unlinked := false
	err := s.changeMethods(ctx, caller, func(tx pgx.Tx, _ string) error {
		q := store.New(tx)
		unlinked = false
		if err := q.DeleteTelegramLinkOfUser(ctx, caller.UserID); err != nil {
			return fmt.Errorf("end the attempt to link: %w", err)
		}
		row, err := q.TelegramProfile(ctx, caller.UserID)
		if err != nil {
			return fmt.Errorf("read the Telegram account: %w", err)
		}
		if row.LinkedAt == nil {
			return nil
		}
		if !s.otherWayIn(row, smsOn) {
			return apierr.New(apierr.TelegramLastSignIn)
		}
		if err := requireProof(ctx, q, caller); err != nil {
			return err
		}
		if err := tellUnlinked(ctx, q)(q.UnlinkTelegram(ctx, caller.UserID)); err != nil {
			return err
		}
		unlinked = true
		return s.tellByMail(ctx, tx, caller.UserID, accountChange{Kind: mailTelegramUnlinked})
	})
	if err == nil && unlinked {
		s.log.InfoContext(ctx, "telegram: account unlinked in the profile", "userId", caller.UserID)
	}
	return err
}

// ValidMorning says whether a morning outfit can come at the minute of the
// Tashkent day.
func ValidMorning(minute int) bool {
	return minute >= morningFirst && minute <= morningLast && minute%morningStep == 0
}

// SetTelegramNotifications saves what the bot sends to the user (CONFLICT
// when no Telegram account is linked). The city is kept only for the morning
// outfit.
func (s *Service) SetTelegramNotifications(ctx context.Context, caller Session, n TelegramNotifications) error {
	if err := s.take(ctx, TelegramChangePerUser.For(caller.UserID)); err != nil {
		return err
	}
	if !n.MorningOutfit {
		n.MorningCity = nil
	}
	return s.changeMethods(ctx, caller, func(tx pgx.Tx, _ string) error {
		q := store.New(tx)
		linked, err := q.LinkedTelegram(ctx, caller.UserID)
		if errors.Is(err, pgx.ErrNoRows) {
			return apierr.New(apierr.Conflict)
		} else if err != nil {
			return fmt.Errorf("look up the Telegram account: %w", err)
		}
		if !n.NewSignIn {
			if err := keepSignIns(ctx, q, linked); err != nil {
				return err
			}
		}
		if err := q.SetTelegramNotifications(ctx, store.SetTelegramNotificationsParams{
			UserID: caller.UserID, NewSignIn: n.NewSignIn, Premium: n.Premium, GarmentAnalysis: n.GarmentAnalysis,
			MorningOutfit: n.MorningOutfit, MorningMinute: int32(n.MorningMinute), MorningCity: n.MorningCity,
		}); err != nil {
			return fmt.Errorf("save the notifications: %w", err)
		}
		return nil
	})
}
