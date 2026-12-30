package notices

import (
	"fmt"
	"math"
	"strings"
	"time"

	"lookly/internal/engine"
	"lookly/internal/i18n"
	"lookly/internal/platform"
	"lookly/internal/weather"
)

// The words of the messages. None has a name, an address, a number, a photo,
// a device's name (whoever signs in writes it) or a word of the stylist's.
// Each that can be switched off ends with where.
var (
	textLinked = i18n.T(
		"Bu Telegram Lookly hisobiga ulandi. Endi xabarlarni shu yerda olasiz. Telegram orqali kirish yoqilgan bo‘lsa, shu Telegram bilan hisobga kirish ham mumkin.\n\nQaysi xabarlar kelishini Lookly ilovasida tanlaysiz: Profil → Telegram. Telegramni o‘zingiz ulamagan bo‘lsangiz, uni o‘sha yerda uzing yoki botni bloklang.",
		"This Telegram is now linked to a Lookly account. You will get messages here, and while signing in through Telegram is on, this Telegram can also sign in to the account.\n\nChoose which messages you get in the Lookly app: Profile → Telegram. If you did not link it yourself, unlink it there or block the bot.",
		"Этот Telegram привязан к аккаунту Lookly. Сообщения будут приходить сюда, а пока включён вход через Telegram, с этого Telegram можно и войти в аккаунт.\n\nКакие сообщения получать, вы выбираете в приложении Lookly: Профиль → Telegram. Если вы не привязывали его сами, отвяжите его там или заблокируйте бота.")
	textUnlinked = i18n.T(
		"Bu Telegram endi Lookly hisobingizga ulanmagan. Buni o‘zingiz qilgan bo‘lsangiz, hech narsa qilish shart emas. Siz qilmagan bo‘lsangiz, Lookly ilovasida profilingizni tekshiring va qo‘llab-quvvatlash xizmatiga yozing: /help",
		"This Telegram is no longer linked to your Lookly account. If you did it yourself, there is nothing to do. If it was not you, check your profile in the Lookly app and write to support: /help",
		"Этот Telegram больше не привязан к вашему аккаунту Lookly. Если вы сделали это сами, ничего делать не нужно. Если нет, проверьте профиль в приложении Lookly и напишите в поддержку: /help")
	textEmailAdded = i18n.T(
		"Lookly hisobingizga email qo‘shildi. Buni o‘zingiz qilgan bo‘lsangiz, hech narsa qilish shart emas. Siz qilmagan bo‘lsangiz, Lookly ilovasida profilingizni tekshiring va qo‘llab-quvvatlash xizmatiga yozing: /help",
		"An email was added to your Lookly account. If you did it yourself, there is nothing to do. If it was not you, check your profile in the Lookly app and write to support: /help",
		"К вашему аккаунту Lookly добавлен email. Если вы сделали это сами, ничего делать не нужно. Если нет, проверьте профиль в приложении Lookly и напишите в поддержку: /help")
	textEmailChanged = i18n.T(
		"Lookly hisobingizning emaili o‘zgartirildi. Buni o‘zingiz qilgan bo‘lsangiz, hech narsa qilish shart emas. Siz qilmagan bo‘lsangiz, Lookly ilovasida profilingizni tekshiring va qo‘llab-quvvatlash xizmatiga yozing: /help",
		"The email of your Lookly account was changed. If you did it yourself, there is nothing to do. If it was not you, check your profile in the Lookly app and write to support: /help",
		"Email вашего аккаунта Lookly изменён. Если вы сделали это сами, ничего делать не нужно. Если нет, проверьте профиль в приложении Lookly и напишите в поддержку: /help")
	textSignIn = ending(i18n.T(
		"Lookly hisobingizga kirildi: %s (Toshkent vaqti).\n\nBu siz bo‘lsangiz, hech narsa qilish shart emas. Bu siz bo‘lmasangiz, Lookly ilovasida profilingizni tekshiring va qo‘llab-quvvatlash xizmatiga yozing: /help",
		"Someone signed in to your Lookly account: %s (Tashkent time).\n\nIf it was you, there is nothing to do. If it was not, check your profile in the Lookly app and write to support: /help",
		"В ваш аккаунт Lookly вошли: %s (время Ташкента).\n\nЕсли это вы, ничего делать не нужно. Если нет, проверьте профиль в приложении Lookly и напишите в поддержку: /help"))
	textPayment = ending(i18n.T(
		"Lookly Premium uchun to‘lov qabul qilindi. Rahmat! Premium %s gacha amal qiladi.",
		"Your payment for Lookly Premium was received. Thank you! Premium is on until %s.",
		"Оплата Lookly Premium получена. Спасибо! Premium действует до %s."))
	textPremiumEnd = ending(i18n.T(
		"Lookly Premium tez orada tugaydi: %s (Toshkent vaqti). U o‘zi uzaytirilmaydi. Davom ettirish uchun ilovada Premium sahifasini oching.",
		"Lookly Premium ends soon: %s (Tashkent time). It does not renew itself. To go on, open the Premium page in the app.",
		"Lookly Premium скоро закончится: %s (время Ташкента). Он не продлевается сам. Чтобы продолжить, откройте страницу Premium в приложении."))
)

// offIn is the end of a message the user can switch off.
var offIn = i18n.T(
	"Bu xabarlarni o‘chirish: Lookly ilovasida Profil → Telegram.",
	"To turn these messages off: Profile → Telegram in the Lookly app.",
	"Отключить эти сообщения: Профиль → Telegram в приложении Lookly.")

// ending puts offIn under a text.
func ending(t i18n.Text) i18n.Text { return i18n.Same("%s\n\n%s").Format(t, offIn) }

// What became of the photos sent to the wardrobe.
var (
	textAnalysed = i18n.T("Kiyim rasmlari tahlil qilindi.", "Your clothes’ photos have been analysed.", "Фото одежды проанализированы.")
	addedTexts   = i18n.P(
		"Garderobga %d ta kiyim qo‘shildi.",
		"%d item was added to your wardrobe.", "%d items were added to your wardrobe.",
		"В гардероб добавлена %d вещь.", "В гардероб добавлены %d вещи.", "В гардероб добавлено %d вещей.")
	failedTexts = i18n.P(
		"%d ta rasm qo‘shilmadi: sababini ilovada ko‘ring.",
		"%d photo was not added: see why in the app.", "%d photos were not added: see why in the app.",
		"%d фото не добавлено: причина указана в приложении.", "%d фото не добавлены: причина указана в приложении.", "%d фото не добавлено: причина указана в приложении.")
)

func analysed(added, failed int) i18n.Text {
	out := textAnalysed
	if added > 0 {
		out = i18n.Same("%s %s").Format(out, addedTexts.N(added))
	}
	if failed > 0 {
		out = i18n.Same("%s %s").Format(out, failedTexts.N(failed))
	}
	return ending(out)
}

var (
	textMorning     = i18n.T("Xayrli tong! Bugungi obraz:", "Good morning! Today’s outfit:", "Доброе утро! Образ на сегодня:")
	textMorningWear = i18n.T("Bu kiyimlar ilovada garderobingizda.", "You will find these clothes in your wardrobe in the app.", "Эти вещи есть в вашем гардеробе в приложении.")
)

// morningText names the garments as the app does, and the city's weather
// when it is known (nil: unknown).
func morningText(city weather.City, now *weather.Current, items []engine.Item, lang i18n.Lang) string {
	var b strings.Builder
	b.WriteString(textMorning.In(lang))
	for _, item := range items {
		b.WriteString("\n• " + engine.DisplayNameIn(item, lang))
	}
	if now != nil {
		fmt.Fprintf(&b, "\n\n%s: %s, %s", city.Name.In(lang), degrees(now.Temperature), strings.ToLower(weather.Label(*now, lang)))
	}
	b.WriteString("\n\n" + ending(textMorningWear).In(lang))
	return b.String()
}

// degrees are a temperature as the app writes it: "+4°", "0°", "-3°".
func degrees(t float64) string {
	whole := int(math.Round(t))
	if whole > 0 {
		return fmt.Sprintf("+%d°", whole)
	}
	return fmt.Sprintf("%d°", whole)
}

// clock and date are a time as Tashkent's clocks and calendars show it.
func clock(t time.Time) string { return platform.TashkentWall(t).Format("02.01.2006, 15:04") }
func date(t time.Time) string  { return platform.TashkentWall(t).Format("02.01.2006") }
