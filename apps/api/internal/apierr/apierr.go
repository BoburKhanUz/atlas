// Package apierr holds the contract's error codes: each code's HTTP status
// and its user-facing message in Uzbek, English and Russian (one table, ADR
// 0003; the languages since B10). Domain services return *Error; the HTTP
// layer turns it into the error envelope in the request's language. Codes
// never change meaning; clients branch on the code, never on the message.
package apierr

import (
	"fmt"
	"net/http"
	"time"

	"lookly/internal/i18n"
)

// Code is one of the contract's error codes (ErrorResponse.code).
type Code string

const (
	BadRequest               Code = "BAD_REQUEST"
	ValidationError          Code = "VALIDATION_ERROR"
	Unauthorized             Code = "UNAUTHORIZED"
	Forbidden                Code = "FORBIDDEN"
	NotFound                 Code = "NOT_FOUND"
	Conflict                 Code = "CONFLICT"
	PayloadTooLarge          Code = "PAYLOAD_TOO_LARGE"
	UnsupportedMediaType     Code = "UNSUPPORTED_MEDIA_TYPE"
	InvalidImage             Code = "INVALID_IMAGE"
	UnsupportedImageFormat   Code = "UNSUPPORTED_IMAGE_FORMAT"
	ImageDimensions          Code = "IMAGE_DIMENSIONS"
	IdempotencyKeyMismatch   Code = "IDEMPOTENCY_KEY_MISMATCH"
	IdempotencyInProgress    Code = "IDEMPOTENCY_IN_PROGRESS"
	RateLimited              Code = "RATE_LIMITED"
	Internal                 Code = "INTERNAL"
	InvalidToken             Code = "INVALID_TOKEN"
	SessionExpired           Code = "SESSION_EXPIRED"
	SessionRevoked           Code = "SESSION_REVOKED"
	RefreshReused            Code = "REFRESH_REUSED"
	SessionRace              Code = "SESSION_RACE"
	ClientMismatch           Code = "CLIENT_MISMATCH"
	SessionBusy              Code = "SESSION_BUSY"
	NotAGarment              Code = "NOT_A_GARMENT"
	AiQuotaExceeded          Code = "AI_QUOTA_EXCEEDED"
	AiUnavailable            Code = "AI_UNAVAILABLE"
	PhotoQualityTooLow       Code = "PHOTO_QUALITY_TOO_LOW"
	SkinNotVisible           Code = "SKIN_NOT_VISIBLE"
	AnalysisUnavailable      Code = "ANALYSIS_UNAVAILABLE"
	ResetTokenInvalid        Code = "RESET_TOKEN_INVALID"
	PasswordResetUnavailable Code = "PASSWORD_RESET_UNAVAILABLE"
	ConsentRequired          Code = "CONSENT_REQUIRED"
	AiConsentRequired        Code = "AI_CONSENT_REQUIRED"
	AppUpdateRequired        Code = "APP_UPDATE_REQUIRED"
	AccountBlocked           Code = "ACCOUNT_BLOCKED"
	Maintenance              Code = "MAINTENANCE"
	FeatureDisabled          Code = "FEATURE_DISABLED"
	PhoneCodeInvalid         Code = "PHONE_CODE_INVALID"
	PhoneCodeExpired         Code = "PHONE_CODE_EXPIRED"
	PhoneInUse               Code = "PHONE_IN_USE"
	SmsUnavailable           Code = "SMS_UNAVAILABLE"
	EmailCodeInvalid         Code = "EMAIL_CODE_INVALID"
	EmailCodeExpired         Code = "EMAIL_CODE_EXPIRED"
	// Premium (B11, docs/plan/B11.md).
	PremiumRequired      Code = "PREMIUM_REQUIRED"
	WardrobeLimitReached Code = "WARDROBE_LIMIT_REACHED"
	TrialAlreadyUsed     Code = "TRIAL_ALREADY_USED"
	SubscriptionActive   Code = "SUBSCRIPTION_ACTIVE"
	PurchaseInvalid      Code = "PURCHASE_INVALID"
	PurchaseInUse        Code = "PURCHASE_IN_USE"
	PaymentUnavailable   Code = "PAYMENT_UNAVAILABLE"
	// The buying advisor (BA2, docs/plan/BA2.md).
	WardrobeTooSmall Code = "WARDROBE_TOO_SMALL"
	// The Telegram bot (docs/plan/TG-telegram-bot.md).
	TelegramUnavailable   Code = "TELEGRAM_UNAVAILABLE"
	TelegramSignInExpired Code = "TELEGRAM_SIGN_IN_EXPIRED"
	TelegramProofRequired Code = "TELEGRAM_PROOF_REQUIRED"
	TelegramNotLinked     Code = "TELEGRAM_NOT_LINKED"
	TelegramLinkExpired   Code = "TELEGRAM_LINK_EXPIRED"
	TelegramAlreadyLinked Code = "TELEGRAM_ALREADY_LINKED"
	TelegramInUse         Code = "TELEGRAM_IN_USE"
	TelegramLastSignIn    Code = "TELEGRAM_LAST_SIGN_IN"

	// MethodProofRequired: the ways to sign in change only after one of the
	// present ones was proven in the session a moment ago (AP).
	MethodProofRequired Code = "METHOD_PROOF_REQUIRED"
)

type entry struct {
	status  int
	message i18n.Text
}

// table: status and default message per code. The Uzbek messages of the
// codes that existed before the cutover are the ones the Next.js server
// sent (testdata/golden/error-messages.json records them, and the codes
// added since); English and Russian since B10 (docs/plan/B10.md).
var table = map[Code]entry{
	BadRequest:      {http.StatusBadRequest, i18n.T("Yaroqsiz so‘rov", "Invalid request", "Некорректный запрос")},
	ValidationError: {http.StatusBadRequest, i18n.T("Ma’lumotlar noto‘g‘ri", "The data is not valid", "Данные указаны неверно")},
	Unauthorized:    {http.StatusUnauthorized, i18n.T("Avtorizatsiya talab qilinadi", "Please sign in", "Требуется вход в аккаунт")},
	Forbidden:       {http.StatusForbidden, i18n.T("Ruxsat yo‘q", "Access denied", "Доступ запрещён")},
	NotFound:        {http.StatusNotFound, i18n.T("Topilmadi", "Not found", "Не найдено")},
	Conflict:        {http.StatusConflict, i18n.T("Ziddiyat", "Conflict", "Конфликт")},
	PayloadTooLarge: {http.StatusRequestEntityTooLarge, i18n.T("So‘rov hajmi juda katta", "The request is too large", "Слишком большой запрос")},
	UnsupportedMediaType: {http.StatusUnsupportedMediaType, i18n.T("Qo‘llab-quvvatlanmaydigan format",
		"Unsupported format", "Неподдерживаемый формат")},
	InvalidImage: {http.StatusUnprocessableEntity, i18n.T("Rasm faylini o‘qib bo‘lmadi",
		"The image file could not be read", "Не удалось прочитать файл изображения")},
	UnsupportedImageFormat: {http.StatusUnsupportedMediaType, i18n.T("Faqat JPG, PNG yoki WEBP rasmlar qabul qilinadi (HEIC emas)",
		"Only JPG, PNG or WEBP images are accepted (not HEIC)", "Принимаются только изображения JPG, PNG или WEBP (не HEIC)")},
	ImageDimensions: {http.StatusUnprocessableEntity, i18n.T("Rasm o‘lchami: eng kichik tomoni kamida 256 px, eng katta tomoni ko‘pi bilan 8000 px bo‘lishi kerak",
		"Image size: the shorter side must be at least 256 px and the longer side at most 8000 px",
		"Размер изображения: меньшая сторона должна быть не меньше 256 px, а большая — не больше 8000 px")},
	IdempotencyKeyMismatch: {http.StatusConflict, i18n.T("Bu Idempotency-Key boshqa so‘rov uchun ishlatilgan",
		"This Idempotency-Key was used for a different request", "Этот Idempotency-Key уже использован для другого запроса")},
	IdempotencyInProgress: {http.StatusConflict, i18n.T("Xuddi shu so‘rov hali bajarilmoqda. Birozdan so‘ng qayta urinib ko‘ring.",
		"The same request is still in progress. Please try again shortly.", "Такой же запрос ещё выполняется. Повторите попытку чуть позже.")},
	RateLimited: {http.StatusTooManyRequests, i18n.T("Juda ko‘p urinish. Birozdan so‘ng qayta urinib ko‘ring.",
		"Too many attempts. Please try again shortly.", "Слишком много попыток. Повторите попытку чуть позже.")},
	Internal: {http.StatusInternalServerError, i18n.T("Serverda xatolik yuz berdi. Keyinroq qayta urinib ko‘ring.",
		"Something went wrong on the server. Please try again later.", "На сервере произошла ошибка. Повторите попытку позже.")},
	InvalidToken: {http.StatusUnauthorized, i18n.T("Sessiya topilmadi. Qayta kiring.",
		"Session not found. Please sign in again.", "Сессия не найдена. Войдите снова.")},
	SessionExpired: {http.StatusUnauthorized, i18n.T("Sessiya muddati tugadi. Qayta kiring.",
		"Your session has expired. Please sign in again.", "Срок действия сессии истёк. Войдите снова.")},
	SessionRevoked: {http.StatusUnauthorized, i18n.T("Sessiya yakunlangan. Qayta kiring.",
		"Your session has ended. Please sign in again.", "Сессия завершена. Войдите снова.")},
	RefreshReused: {http.StatusUnauthorized, i18n.T("Xavfsizlik uchun sessiya yakunlandi. Qayta kiring.",
		"Your session was ended for security reasons. Please sign in again.", "Сессия завершена в целях безопасности. Войдите снова.")},
	SessionRace: {http.StatusUnauthorized, i18n.T("Sessiya boshqa so‘rov tomonidan yangilandi. Qayta urinib ko‘ring.",
		"The session was refreshed by another request. Please try again.", "Сессия была обновлена другим запросом. Повторите попытку.")},
	ClientMismatch: {http.StatusUnauthorized, i18n.T("Bu sessiya boshqa ilova turi uchun. Qayta kiring.",
		"This session belongs to a different kind of app. Please sign in again.", "Эта сессия относится к другому типу приложения. Войдите снова.")},
	SessionBusy: {http.StatusServiceUnavailable, i18n.T("Server band. Birozdan so‘ng qayta urinib ko‘ring.",
		"The server is busy. Please try again shortly.", "Сервер занят. Повторите попытку чуть позже.")},
	NotAGarment: {http.StatusUnprocessableEntity, i18n.T("Rasmda bitta kiyim aniq ko‘rinmadi. Bitta kiyimni yorug‘ joyda suratga oling.",
		"No single garment was clearly visible in the photo. Take a photo of one garment in good light.",
		"На фото не видно чётко одной вещи. Сфотографируйте одну вещь при хорошем освещении.")},
	AiQuotaExceeded: {http.StatusTooManyRequests, i18n.T("Bugungi AI limiti tugadi. Limit Toshkent vaqti bilan yarim tunda yangilanadi.",
		"Today's AI limit has been reached. It resets at midnight Tashkent time.",
		"Дневной лимит AI исчерпан. Он обновится в полночь по ташкентскому времени.")},
	AiUnavailable: {http.StatusServiceUnavailable, i18n.T("AI xizmati hozir ishlamayapti. Birozdan so‘ng qayta urinib ko‘ring.",
		"The AI service is not working right now. Please try again shortly.", "Сервис AI сейчас не работает. Повторите попытку чуть позже.")},
	PhotoQualityTooLow: {http.StatusUnprocessableEntity, i18n.T("Rasm sifati tahlil uchun yetarli emas. Kunduzgi yorug‘likda, aniq selfi oling.",
		"The photo is not good enough to analyse. Take a sharp selfie in daylight.",
		"Качество фото недостаточно для анализа. Сделайте чёткое селфи при дневном свете.")},
	SkinNotVisible: {http.StatusUnprocessableEntity, i18n.T("Rasmda yuz terisi yetarlicha ko‘rinmadi. Yuzingiz to‘liq ko‘rinadigan selfi oling.",
		"Not enough of your face's skin was visible in the photo. Take a selfie that shows your whole face.",
		"Кожа лица недостаточно видна на фото. Сделайте селфи, на котором лицо видно полностью.")},
	AnalysisUnavailable: {http.StatusServiceUnavailable, i18n.T("Rang tahlili hozir bajarilmadi. Birozdan so‘ng qayta urinib ko‘ring.",
		"The colour analysis could not be done right now. Please try again shortly.",
		"Сейчас не удалось выполнить анализ цвета. Повторите попытку чуть позже.")},
	ResetTokenInvalid: {http.StatusBadRequest, i18n.T("Havola yaroqsiz yoki muddati tugagan. Parolni tiklashni qaytadan so‘rang.",
		"The link is invalid or has expired. Please request a new password reset.",
		"Ссылка недействительна или устарела. Запросите восстановление пароля ещё раз.")},
	PasswordResetUnavailable: {http.StatusServiceUnavailable, i18n.T("Parolni tiklash hozircha ishlamayapti. Keyinroq qayta urinib ko‘ring.",
		"Password reset is not available right now. Please try again later.",
		"Восстановление пароля сейчас недоступно. Повторите попытку позже.")},
	ConsentRequired: {http.StatusForbidden, i18n.T("Maxfiylik siyosati va Foydalanish shartlari yangilandi. Davom etish uchun ularni ko‘rib chiqing va qabul qiling.",
		"The Privacy Policy and the Terms of Use have been updated. Please review and accept them to continue.",
		"Политика конфиденциальности и Условия использования обновлены. Чтобы продолжить, ознакомьтесь с ними и примите их.")},
	// The two AI consents (A1, ADR 0024); each is given in the app's profile.
	AiConsentRequired: {http.StatusForbidden, i18n.T("Bu imkoniyat uchun ma’lumotlaringizni sun’iy intellekt xizmatida qayta ishlashga va chet elga uzatishga rozilik kerak.",
		"This feature needs your consent to processing by the AI service and to the transfer of your data abroad.",
		"Для этой функции нужно ваше согласие на обработку данных сервисом искусственного интеллекта и на их передачу за границу.")},
	AppUpdateRequired: {http.StatusUpgradeRequired, i18n.T("Ilovaning yangi versiyasi chiqdi. Davom etish uchun ilovani yangilang.",
		"A new version of the app is out. Please update the app to continue.",
		"Вышла новая версия приложения. Чтобы продолжить, обновите приложение.")},
	// Owner decision D5 (docs/plan/B8.md); the app adds the support contacts.
	AccountBlocked: {http.StatusForbidden, i18n.T("Hisobingiz bloklangan. Savollar bo‘lsa, qo‘llab-quvvatlash xizmatiga yozing.",
		"Your account has been blocked. If you have questions, contact support.",
		"Ваш аккаунт заблокирован. Если у вас есть вопросы, напишите в службу поддержки.")},
	// The app's maintenance mode (docs/plan/P0-app-policy.md); the app shows
	// the owner's own message from GET /api/v1/app/version.
	Maintenance: {http.StatusServiceUnavailable, i18n.T("Ilovada texnik ishlar olib borilmoqda. Birozdan so‘ng qayta urinib ko‘ring.",
		"The app is undergoing maintenance. Please try again shortly.",
		"В приложении идут технические работы. Повторите попытку чуть позже.")},
	// A section the owner turned off in the admin panel (P1.4,
	// docs/plan/P1-admin-insights.md); the app shows it in place.
	FeatureDisabled: {http.StatusServiceUnavailable, i18n.T("Bu bo‘lim vaqtincha ishlamayapti.",
		"This section is temporarily unavailable.", "Этот раздел временно не работает.")},
	// Phone sign-in and the linking of a number (B9, docs/plan/B9.md). A
	// wrong code says how many tries are left in its own message.
	PhoneCodeInvalid: {http.StatusBadRequest, i18n.T("Kod noto‘g‘ri. Qayta urinib ko‘ring.",
		"The code is incorrect. Please try again.", "Неверный код. Попробуйте ещё раз.")},
	PhoneCodeExpired: {http.StatusBadRequest, i18n.T("Kod eskirgan yoki yaroqsiz. Yangi kod so‘rang.",
		"The code has expired or is invalid. Please request a new code.", "Код устарел или недействителен. Запросите новый код.")},
	PhoneInUse: {http.StatusConflict, i18n.T("Bu telefon raqami boshqa hisobga ulangan.",
		"This phone number is linked to another account.", "Этот номер телефона привязан к другому аккаунту.")},
	SmsUnavailable: {http.StatusServiceUnavailable, i18n.T("SMS yuborib bo‘lmadi. Birozdan so‘ng qayta urinib ko‘ring.",
		"The SMS could not be sent. Please try again shortly.", "Не удалось отправить SMS. Повторите попытку чуть позже.")},
	// The e-mail codes: registration and the password reset by code (B9,
	// docs/plan/B9-email.md). A wrong code says how many tries are left in
	// its own message.
	EmailCodeInvalid: {http.StatusBadRequest, i18n.T("Kod noto‘g‘ri. Qayta urinib ko‘ring.",
		"The code is incorrect. Please try again.", "Неверный код. Попробуйте ещё раз.")},
	EmailCodeExpired: {http.StatusBadRequest, i18n.T("Kod eskirgan yoki ishlatilgan. Yangi kod so‘rang.",
		"The code has expired or has already been used. Please request a new code.", "Код устарел или уже использован. Запросите новый код.")},
	// Premium (B11).
	PremiumRequired: {http.StatusForbidden, i18n.T("Bu imkoniyat Premium obunada mavjud.",
		"This feature is available with Premium.", "Эта функция доступна в Premium.")},
	WardrobeLimitReached: {http.StatusForbidden, i18n.T("Bepul garderob to‘ldi. Ko‘proq kiyim qo‘shish uchun Premium’ga o‘ting yoki keraksizlarini o‘chiring.",
		"Your free wardrobe is full. Upgrade to Premium to add more items, or delete the ones you no longer need.",
		"Бесплатный гардероб заполнен. Чтобы добавить больше вещей, перейдите на Premium или удалите ненужные.")},
	TrialAlreadyUsed: {http.StatusConflict, i18n.T("Bepul sinov muddatidan avval foydalangansiz.",
		"You have already used your free trial.", "Вы уже воспользовались бесплатным пробным периодом.")},
	SubscriptionActive: {http.StatusConflict, i18n.T("Premium obunangiz allaqachon faol.",
		"Your Premium subscription is already active.", "Ваша подписка Premium уже активна.")},
	PurchaseInvalid: {http.StatusUnprocessableEntity, i18n.T("Xaridni tasdiqlab bo‘lmadi.",
		"The purchase could not be verified.", "Не удалось подтвердить покупку.")},
	PurchaseInUse: {http.StatusConflict, i18n.T("Bu xarid boshqa Lookly hisobiga bog‘langan.",
		"This purchase is linked to another Lookly account.", "Эта покупка привязана к другому аккаунту Lookly.")},
	PaymentUnavailable: {http.StatusServiceUnavailable, i18n.T("To‘lov xizmati hozir ishlamayapti. Birozdan so‘ng qayta urinib ko‘ring.",
		"The payment service is not available right now. Please try again in a little while.",
		"Платёжный сервис сейчас недоступен. Попробуйте ещё раз немного позже.")},
	// The buying advisor (BA2): the owner's text of the unhappy path.
	WardrobeTooSmall: {http.StatusConflict, i18n.T("Avval garderobingizga kamida 3 ta kiyim qo‘shing.",
		"First add at least 3 garments to your wardrobe.", "Сначала добавьте в гардероб хотя бы 3 вещи.")},
	TelegramUnavailable: {http.StatusServiceUnavailable, i18n.T("Telegram hozir javob bermayapti. Birozdan so‘ng qayta urinib ko‘ring.",
		"Telegram is not answering right now. Please try again in a little while.",
		"Telegram сейчас не отвечает. Попробуйте ещё раз немного позже.")},
	// Sign-in through the bot (TG2).
	TelegramSignInExpired: {http.StatusBadRequest, i18n.T("Telegram orqali kirish vaqti tugadi yoki u yaroqsiz. Qaytadan boshlang.",
		"This Telegram sign-in has expired or is not valid. Please start again.",
		"Время входа через Telegram истекло, или вход недействителен. Начните заново.")},
	TelegramProofRequired: {http.StatusConflict, i18n.T("Bu raqam bilan hisob bor. Telegramni unga ulash uchun raqamni bir marta SMS kod bilan tasdiqlang.",
		"This number already has an account. To link Telegram to it, confirm the number once with an SMS code.",
		"С этим номером уже есть аккаунт. Чтобы привязать к нему Telegram, один раз подтвердите номер кодом из SMS.")},
	TelegramNotLinked: {http.StatusConflict, i18n.T("Bu raqam bilan hisob bor, lekin bu Telegram unga ulanmagan. Boshqa usul bilan kiring.",
		"This number already has an account, but this Telegram is not linked to it. Please sign in another way.",
		"С этим номером уже есть аккаунт, но этот Telegram к нему не привязан. Войдите другим способом.")},
	// Linking in the profile (TG3).
	TelegramLinkExpired: {http.StatusBadRequest, i18n.T("Telegramni ulash vaqti tugadi yoki u yaroqsiz. Qaytadan boshlang.",
		"Linking Telegram has expired or is not valid. Please start again.",
		"Время привязки Telegram истекло, или она недействительна. Начните заново.")},
	TelegramAlreadyLinked: {http.StatusConflict, i18n.T("Hisobingizga boshqa Telegram ulangan. Avval uni uzing.",
		"Another Telegram is linked to your account. Unlink it first.",
		"К вашему аккаунту привязан другой Telegram. Сначала отвяжите его.")},
	TelegramInUse: {http.StatusConflict, i18n.T("Bu Telegram boshqa Lookly hisobiga ulangan. Uni o‘sha hisobda uzing yoki boshqa Telegramni ulang.",
		"This Telegram is linked to another Lookly account. Unlink it there, or link another Telegram.",
		"Этот Telegram привязан к другому аккаунту Lookly. Отвяжите его там или привяжите другой Telegram.")},
	TelegramLastSignIn: {http.StatusConflict, i18n.T("Telegramni uzsangiz, hisobingizga kira olmay qolasiz. Avval email ulang yoki raqamingizni SMS kod bilan tasdiqlang.",
		"Without Telegram you could not sign in to your account. First link an email or confirm your number with an SMS code.",
		"Без Telegram вы не сможете войти в аккаунт. Сначала привяжите email или подтвердите номер кодом из SMS.")},
	// Read only in an app older than AP, which has no step for the proof. It
	// does not advise signing out: the way back in may be switched off.
	MethodProofRequired: {http.StatusForbidden, i18n.T("Xavfsizlik uchun avval bu siz ekaningizni tasdiqlash kerak. Ilovani yangilang va qayta urinib ko‘ring. Yordam bermasa, qo‘llab-quvvatlash xizmatiga yozing.",
		"For your security, you first have to confirm that it is you. Update the app and try again. If that does not help, write to support.",
		"В целях безопасности сначала нужно подтвердить, что это вы. Обновите приложение и попробуйте снова. Если не поможет, напишите в поддержку.")},
}

// order is the contract's order (for Codes).
var order = []Code{
	BadRequest, ValidationError, Unauthorized, Forbidden, NotFound, Conflict, PayloadTooLarge, UnsupportedMediaType, InvalidImage, UnsupportedImageFormat, ImageDimensions, IdempotencyKeyMismatch, IdempotencyInProgress, RateLimited, Internal, InvalidToken, SessionExpired, SessionRevoked, RefreshReused, SessionRace, ClientMismatch, SessionBusy, NotAGarment, AiQuotaExceeded, AiUnavailable, PhotoQualityTooLow, SkinNotVisible, AnalysisUnavailable, ResetTokenInvalid, PasswordResetUnavailable, ConsentRequired, AiConsentRequired, AppUpdateRequired, AccountBlocked, Maintenance, FeatureDisabled,
	PhoneCodeInvalid, PhoneCodeExpired, PhoneInUse, SmsUnavailable,
	EmailCodeInvalid, EmailCodeExpired,
	PremiumRequired, WardrobeLimitReached, TrialAlreadyUsed, SubscriptionActive, PurchaseInvalid, PurchaseInUse, PaymentUnavailable,
	WardrobeTooSmall,
	TelegramUnavailable, TelegramSignInExpired, TelegramProofRequired, TelegramNotLinked, TelegramLinkExpired, TelegramAlreadyLinked, TelegramInUse, TelegramLastSignIn,
	MethodProofRequired,
}

// Codes returns every code, in the contract's order.
func Codes() []Code { return append([]Code(nil), order...) }

// Status is the HTTP status the contract documents for the code. An unknown
// code is a programming error and maps to 500.
func (c Code) Status() int {
	if e, ok := table[c]; ok {
		return e.status
	}
	return http.StatusInternalServerError
}

// Message is the code's default message.
func (c Code) Message() i18n.Text {
	if e, ok := table[c]; ok {
		return e.message
	}
	return table[Internal].message
}

// Detail points at one invalid field (VALIDATION_ERROR).
type Detail struct {
	Path    string
	Message i18n.Text
}

// Error is a contract error: a code, the user-facing message and, for
// validation errors, the fields at fault.
type Error struct {
	Code    Code
	Message i18n.Text
	Details []Detail
	// RetryAfter, when positive, is sent as the Retry-After header (whole
	// seconds, rounded up): the contract documents it for the retryable
	// codes RATE_LIMITED and SESSION_BUSY.
	RetryAfter time.Duration
}

// New returns the code with its default message.
func New(code Code) *Error { return &Error{Code: code, Message: code.Message()} }

// With returns the code with a specific message (shown to the user).
func With(code Code, message i18n.Text) *Error { return &Error{Code: code, Message: message} }

// TooManyAttempts returns RATE_LIMITED asking the client to wait.
func TooManyAttempts(wait time.Duration) *Error {
	e := New(RateLimited)
	e.RetryAfter = wait
	return e
}

// Busy returns SESSION_BUSY: the session store is busy; retry in a second.
func Busy() *Error {
	e := New(SessionBusy)
	e.RetryAfter = time.Second
	return e
}

// RetryAfterSeconds is the Retry-After header value: zero for none, else
// the wait in whole seconds, rounded up.
func (e *Error) RetryAfterSeconds() int {
	if e.RetryAfter <= 0 {
		return 0
	}
	return int((e.RetryAfter + time.Second - 1) / time.Second)
}

// Validation returns VALIDATION_ERROR with a specific message (shown to the
// user) and the fields at fault.
func Validation(message i18n.Text, details ...Detail) *Error {
	return &Error{Code: ValidationError, Message: message, Details: details}
}

// Status is the HTTP status of the error's code.
func (e *Error) Status() int { return e.Code.Status() }

func (e *Error) Error() string { return fmt.Sprintf("%s: %s", e.Code, e.Message.String()) }
