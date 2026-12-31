package telegram

import (
	"strings"

	"lookly/internal/i18n"
)

// The bot's texts.
var (
	textHello = i18n.T(
		"Assalomu alaykum! Bu Lookly ilovasining rasmiy boti. Lookly — shaxsiy AI stilistingiz.",
		"Hello! This is the official bot of the Lookly app. Lookly is your personal AI stylist.",
		"Здравствуйте! Это официальный бот приложения Lookly. Lookly — ваш персональный AI-стилист.")
	textSite    = i18n.T("Ilova haqida: %s", "About the app: %s", "О приложении: %s")
	textSupport = i18n.T("Savollar uchun: %s", "Questions: %s", "Вопросы: %s")

	textDescription = i18n.T(
		"Lookly ilovasining rasmiy boti. Lookly — shaxsiy AI stilistingiz: o‘z garderobingizdan obrazlar tanlab beradi.",
		"The official bot of the Lookly app. Lookly is your personal AI stylist: it puts outfits together from your own wardrobe.",
		"Официальный бот приложения Lookly. Lookly — ваш персональный AI-стилист: подбирает образы из вашего гардероба.")
	textStartCommand = i18n.T("Botni boshlash", "Start the bot", "Запустить бота")
	textHelpCommand  = i18n.T("Yordam", "Help", "Помощь")

	// For an admin who connects the bot.
	textTestLinked = i18n.T(
		"Tayyor! Bot Lookly serveriga ulangan. Sinov xabarlari shu chatga keladi.",
		"Done! The bot is connected to the Lookly server. Test messages will come to this chat.",
		"Готово! Бот подключён к серверу Lookly. Тестовые сообщения будут приходить в этот чат.")
	textTestExpired = i18n.T(
		"Bu havola eskirgan yoki ishlatilgan. Admin panelda yangi havola oling.",
		"This link has expired or was used. Get a new one in the admin panel.",
		"Эта ссылка устарела или уже использована. Получите новую в панели администратора.")
	// TextTest is the test message sent from the admin panel.
	TextTest = i18n.T(
		"Sinov xabari: Lookly boti ishlayapti.",
		"Test message: the Lookly bot is working.",
		"Тестовое сообщение: бот Lookly работает.")
)

// Signing in to the app (signin.go). None of them says, or hints, whether a
// number has an account.
var (
	textShareNumber = i18n.T("Raqamni ulashish", "Share my number", "Поделиться номером")
	textAskNumber   = i18n.T(
		"Lookly ilovasiga kirish uchun pastdagi «Raqamni ulashish» tugmasini bosing.\n\nIlovada kirishni o‘zingiz boshlamagan bo‘lsangiz, raqamingizni ulashmang va bu xabarga e’tibor bermang.",
		"To sign in to the Lookly app, press “Share my number” below.\n\nIf you did not start signing in yourself, do not share your number and ignore this message.",
		"Чтобы войти в приложение Lookly, нажмите кнопку «Поделиться номером» ниже.\n\nЕсли вы не начинали вход сами, не делитесь номером и не обращайте внимания на это сообщение.")
	// textCode: the warning comes before the code, so that whoever reads the
	// code has read it.
	textCode = i18n.T(
		"Bu kodni hech kimga aytmang. Uni faqat Lookly ilovasining o‘ziga yozing: Lookly xodimlari kodni hech qachon so‘ramaydi.\n\nKirish kodingiz: %s\n\nKod 5 daqiqa amal qiladi. Uni siz so‘ramagan bo‘lsangiz, bu xabarga e’tibor bermang.",
		"Never tell anyone this code. Type it only in the Lookly app itself: nobody from Lookly will ever ask for it.\n\nYour sign-in code: %s\n\nThe code works for 5 minutes. If you did not ask for this, ignore this message.",
		"Никому не сообщайте этот код. Введите его только в самом приложении Lookly: сотрудники Lookly никогда его не спрашивают.\n\nВаш код для входа: %s\n\nКод действует 5 минут. Если вы его не запрашивали, не обращайте внимания на это сообщение.")
	textCopyCode = i18n.T("Kodni nusxalash", "Copy the code", "Скопировать код")
	textCodeSent = i18n.T(
		"Kod yuborilgan: yuqoridagi xabarga qarang va uni Lookly ilovasiga yozing. Kod kelmagan yoki eskirgan bo‘lsa, kirishni ilovada qaytadan boshlang.",
		"The code has been sent: see the message above and type it in the Lookly app. If it did not come or has expired, start signing in again in the app.",
		"Код отправлен: посмотрите сообщение выше и введите его в приложении Lookly. Если код не пришёл или устарел, начните вход в приложении заново.")
	textPressTheButton = i18n.T(
		"Raqam faqat pastdagi «Raqamni ulashish» tugmasi orqali qabul qilinadi va faqat o‘zingizniki bo‘lishi kerak.",
		"A number is taken only through the “Share my number” button below, and it must be your own.",
		"Номер принимается только через кнопку «Поделиться номером» ниже, и он должен быть вашим собственным.")
	textForeignNumber = i18n.T(
		"Bot orqali faqat O‘zbekiston raqami (+998) bilan kirish mumkin. Ilovada boshqa kirish usulini tanlang.",
		"Only an Uzbek number (+998) can sign in through the bot. Choose another way to sign in, in the app.",
		"Через бота можно войти только с номером Узбекистана (+998). Выберите в приложении другой способ входа.")
	textLinkOver = i18n.T(
		"Bu kirish havolasi endi amal qilmaydi. Lookly ilovasida kirishni qaytadan boshlang.",
		"This sign-in link is no longer valid. Start signing in again in the Lookly app.",
		"Эта ссылка для входа больше не действует. Начните вход в приложении Lookly заново.")
	textTooManyCodes = i18n.T(
		"Bugun juda ko‘p kod so‘raldi. Ertaga qayta urinib ko‘ring yoki ilovada boshqa kirish usulini tanlang.",
		"Too many codes were asked for today. Try again tomorrow, or choose another way to sign in, in the app.",
		"Сегодня запрошено слишком много кодов. Попробуйте завтра или выберите в приложении другой способ входа.")
	textSignInOff = i18n.T(
		"Telegram orqali kirish hozircha ishlamayapti. Ilovada boshqa kirish usulini tanlang.",
		"Signing in through Telegram is not available right now. Choose another way to sign in, in the app.",
		"Вход через Telegram сейчас недоступен. Выберите в приложении другой способ входа.")
)

// Linking a Telegram account in the profile (link.go).
var (
	// textLinkCode: the warning comes first, as in textCode; who gives this
	// code away lets another person's account write to them, and be theirs.
	textLinkCode = i18n.T(
		"Bu kodni hech kimga aytmang. U shu Telegramni Lookly hisobiga ulaydi, keyin bu Telegram o‘sha hisobga kira oladi. Kodni faqat o‘zingizning Lookly ilovangizga yozing.\n\nUlash kodi: %s\n\nKod 5 daqiqa amal qiladi. Ulashni o‘zingiz boshlamagan bo‘lsangiz, bu xabarga e’tibor bermang.",
		"Never tell anyone this code. It links this Telegram to a Lookly account, and this Telegram can then sign in to that account. Type it only in your own Lookly app.\n\nLinking code: %s\n\nThe code works for 5 minutes. If you did not start linking yourself, ignore this message.",
		"Никому не сообщайте этот код. Он привязывает этот Telegram к аккаунту Lookly, и потом с этого Telegram можно входить в тот аккаунт. Введите код только в своём приложении Lookly.\n\nКод привязки: %s\n\nКод действует 5 минут. Если вы не начинали привязку сами, не обращайте внимания на это сообщение.")
	textLinkCodeSent = i18n.T(
		"Kod yuborilgan: yuqoridagi xabarga qarang va uni Lookly ilovasiga yozing. Kod kelmagan yoki eskirgan bo‘lsa, ilovada Telegramni qaytadan ulang.",
		"The code has been sent: see the message above and type it in the Lookly app. If it did not come or has expired, start linking Telegram again in the app.",
		"Код отправлен: посмотрите сообщение выше и введите его в приложении Lookly. Если код не пришёл или устарел, начните привязку Telegram в приложении заново.")
	textProfileLinkOver = i18n.T(
		"Bu ulash havolasi endi amal qilmaydi. Lookly ilovasida Telegramni qaytadan ulang.",
		"This link is no longer valid. Start linking Telegram again in the Lookly app.",
		"Эта ссылка для привязки больше не действует. Начните привязку Telegram в приложении Lookly заново.")
	textTooManyLinkCodes = i18n.T(
		"Bugun juda ko‘p kod so‘raldi. Ertaga qayta urinib ko‘ring.",
		"Too many codes were asked for today. Try again tomorrow.",
		"Сегодня запрошено слишком много кодов. Попробуйте завтра.")
	textLinkingOff = i18n.T(
		"Telegramni ulash hozircha ishlamayapti. Keyinroq urinib ko‘ring.",
		"Linking Telegram is not available right now. Please try later.",
		"Привязка Telegram сейчас недоступна. Попробуйте позже.")
)

type command struct{ name, text string }

type presentation struct {
	code        string // "" is every language without its own
	commands    []command
	description string
}

func presentations() []presentation {
	of := func(code string, lang i18n.Lang) presentation {
		return presentation{code: code, description: textDescription.In(lang), commands: []command{
			{"start", textStartCommand.In(lang)}, {"help", textHelpCommand.In(lang)},
		}}
	}
	return []presentation{of("", i18n.Uzbek), of("en", i18n.English), of("ru", i18n.Russian)}
}

// languageOf is the language the bot answers in: the one of the user's
// Telegram when it is ours, else Uzbek.
func languageOf(code string) i18n.Lang {
	primary, _, _ := strings.Cut(strings.ToLower(code), "-")
	if l, ok := i18n.Parse(primary); ok {
		return l
	}
	return i18n.Uzbek
}
