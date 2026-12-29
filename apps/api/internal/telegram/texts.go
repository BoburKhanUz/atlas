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
