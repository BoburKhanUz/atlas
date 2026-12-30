package accounts

import (
	"context"
	"errors"
	"fmt"

	"github.com/jackc/pgx/v5"

	"lookly/internal/i18n"
	"lookly/internal/mail"
	"lookly/internal/platform"
	"lookly/internal/store"
)

// The mails that tell an account's owner of a changed way to sign in (AP,
// docs/plan/AP-account-protection.md). The change only keeps a row and queues
// its job, in its own transaction; the job mails it and removes the row.

// The kinds of a mail, as stored.
const (
	mailPhoneAdded       = "phone_added"
	mailPhoneChanged     = "phone_changed"
	mailEmailChanged     = "email_changed"
	mailTelegramLinked   = "telegram_linked"
	mailTelegramUnlinked = "telegram_unlinked"
)

// accountMailSubject and accountMailLines are what each kind says; the line's
// %s is what the account has now, masked.
var (
	accountMailSubject = i18n.T("Lookly: kirish usuli o‘zgardi", "Lookly: a sign-in method has changed", "Lookly: способ входа изменён")
	accountMailLines   = map[string]i18n.Text{
		mailPhoneAdded: i18n.T("Lookly hisobingizga telefon raqami qo‘shildi: %s.",
			"A phone number was added to your Lookly account: %s.",
			"К вашему аккаунту Lookly добавлен номер телефона: %s."),
		mailPhoneChanged: i18n.T("Lookly hisobingizning telefon raqami o‘zgartirildi. Yangi raqam: %s.",
			"The phone number of your Lookly account was changed. The new number: %s.",
			"Номер телефона вашего аккаунта Lookly изменён. Новый номер: %s."),
		mailEmailChanged: i18n.T("Lookly hisobingizning emaili o‘zgartirildi. Yangi email: %s. Endi hisobingizga bu manzil bilan kirib bo‘lmaydi.",
			"The email of your Lookly account was changed. The new email: %s. This address no longer signs in to your account.",
			"Email вашего аккаунта Lookly изменён. Новый email: %s. Этот адрес больше не подходит для входа в аккаунт."),
		mailTelegramLinked: i18n.T("Lookly hisobingizga Telegram ulandi.",
			"A Telegram account was linked to your Lookly account.",
			"К вашему аккаунту Lookly привязан Telegram."),
		mailTelegramUnlinked: i18n.T("Lookly hisobingizdan Telegram uzildi.",
			"The Telegram account was unlinked from your Lookly account.",
			"Telegram отвязан от вашего аккаунта Lookly."),
	}
	// accountMailUnlinked follows when the linked Telegram account, which stands
	// on the number, went with the change.
	accountMailUnlinked = i18n.T(" Shu bilan birga hisobingizdan Telegram uzildi.",
		" The Telegram account was unlinked from your account with it.",
		" Вместе с этим от вашего аккаунта отвязан Telegram.")
	accountMailNote = i18n.T("Agar bu siz bo‘lsangiz, hech narsa qilish shart emas.",
		"If it was you, there is nothing to do.", "Если это были вы, ничего делать не нужно.")
	// Whoever still has a way in uses it; the owner of a replaced address may
	// have none, and asks for help.
	accountMailAlarm = i18n.T("Agar bu siz bo‘lmasangiz: ilovaga kiring, «Kirish usullari» bo‘limida boshqa qurilmalardan chiqing va kirish usullarini tekshiring. Kira olmasangiz, darhol qo‘llab-quvvatlash xizmatiga yozing: ilovadagi kirish sahifasida aloqa manzillari bor.",
		"If it was not you: open the app, sign out of the other devices under “Sign-in methods” and check the methods there. If you cannot sign in, write to support at once: the app’s sign-in page has the contacts.",
		"Если это были не вы: войдите в приложение, в разделе «Способы входа» выйдите на других устройствах и проверьте способы входа. Если войти не получается, сразу напишите в поддержку: контакты есть на экране входа в приложении.")
)

// AccountMail is the message of a kind in lang. telegramUnlinked: the change
// unlinked the Telegram account too.
func AccountMail(to, kind, detail string, telegramUnlinked bool, lang i18n.Lang) mail.Message {
	line := accountMailLines[kind]
	if detail != "" {
		line = line.Format(detail)
	}
	text := line.In(lang)
	if telegramUnlinked {
		text += accountMailUnlinked.In(lang)
	}
	return codeMessage(to, accountMailSubject.In(lang), []string{
		mailHello.In(lang), text, accountMailNote.In(lang), accountMailAlarm.In(lang),
	})
}

// accountChange is a change to tell of: SendTo the address it replaced (nil:
// the confirmed one the account has), Detail what the account has now, masked.
type accountChange struct {
	Kind             string
	SendTo, Detail   *string
	TelegramUnlinked bool
}

// tellByMail leaves a mail about a change of the user's account inside its
// transaction; nothing when there is nobody to tell, or the server sends no
// mail.
func (s *Service) tellByMail(ctx context.Context, tx pgx.Tx, userID string, change accountChange) error {
	if !s.mailEnabled {
		return nil
	}
	id, err := store.New(tx).AddAccountMail(ctx, store.AddAccountMailParams{ID: platform.NewID(), UserID: userID, Kind: change.Kind, SendTo: change.SendTo, Detail: change.Detail, TelegramUnlinked: change.TelegramUnlinked})
	if errors.Is(err, pgx.ErrNoRows) {
		return nil
	} else if err != nil {
		return fmt.Errorf("keep the mail about the change: %w", err)
	}
	if err := s.queue.AccountMailTx(ctx, tx, id); err != nil {
		return fmt.Errorf("queue the mail about the change: %w", err)
	}
	return nil
}

// SendAccountMail mails the row mailID, in the account's language, and
// removes it. One that is gone was sent, or went with its account.
func (m *CodeMailer) SendAccountMail(ctx context.Context, mailID string) error {
	q := store.New(m.pool)
	row, err := q.AccountMail(ctx, mailID)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil
	} else if err != nil {
		return fmt.Errorf("load account mail %s: %w", mailID, err)
	}
	detail := ""
	if row.Detail != nil {
		detail = *row.Detail
	}
	if err := m.sender.Send(ctx, AccountMail(row.SendTo, row.Kind, detail, row.TelegramUnlinked, storedLang(i18n.Lang(row.Language)))); err != nil {
		return fmt.Errorf("send account mail %s: %w", mailID, mail.HideRecipient(err, row.SendTo))
	}
	if err := q.DeleteAccountMail(ctx, mailID); err != nil {
		// Sent: a retry would send it twice. The cleanup removes the row.
		m.log.WarnContext(ctx, "a sent account mail could not be removed", "mailId", mailID, "err", err.Error())
	}
	m.log.InfoContext(ctx, "account mail sent", "mailId", mailID, "kind", row.Kind)
	return nil
}
