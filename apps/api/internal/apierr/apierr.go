// Package apierr holds the contract's error codes: each code's HTTP status
// and its Uzbek user-facing message (one table, ADR 0003). Domain services
// return *Error; the HTTP layer turns it into the error envelope. Codes never
// change meaning; clients branch on the code, never on the message.
package apierr

import (
	"fmt"
	"net/http"
	"time"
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
)

type entry struct {
	status  int
	message string
}

// table: status and default message per code. The messages of the codes
// that existed before the cutover are the ones the Next.js server sent
// (testdata/golden/error-messages.json records them, and the codes added
// since).
var table = map[Code]entry{
	BadRequest:               {http.StatusBadRequest, "Yaroqsiz so‘rov"},
	ValidationError:          {http.StatusBadRequest, "Ma’lumotlar noto‘g‘ri"},
	Unauthorized:             {http.StatusUnauthorized, "Avtorizatsiya talab qilinadi"},
	Forbidden:                {http.StatusForbidden, "Ruxsat yo‘q"},
	NotFound:                 {http.StatusNotFound, "Topilmadi"},
	Conflict:                 {http.StatusConflict, "Ziddiyat"},
	PayloadTooLarge:          {http.StatusRequestEntityTooLarge, "So‘rov hajmi juda katta"},
	UnsupportedMediaType:     {http.StatusUnsupportedMediaType, "Qo‘llab-quvvatlanmaydigan format"},
	InvalidImage:             {http.StatusUnprocessableEntity, "Rasm faylini o‘qib bo‘lmadi"},
	UnsupportedImageFormat:   {http.StatusUnsupportedMediaType, "Faqat JPG, PNG yoki WEBP rasmlar qabul qilinadi (HEIC emas)"},
	ImageDimensions:          {http.StatusUnprocessableEntity, "Rasm o‘lchami: eng kichik tomoni kamida 256 px, eng katta tomoni ko‘pi bilan 8000 px bo‘lishi kerak"},
	IdempotencyKeyMismatch:   {http.StatusConflict, "Bu Idempotency-Key boshqa so‘rov uchun ishlatilgan"},
	IdempotencyInProgress:    {http.StatusConflict, "Xuddi shu so‘rov hali bajarilmoqda. Birozdan so‘ng qayta urinib ko‘ring."},
	RateLimited:              {http.StatusTooManyRequests, "Juda ko‘p urinish. Birozdan so‘ng qayta urinib ko‘ring."},
	Internal:                 {http.StatusInternalServerError, "Serverda xatolik yuz berdi. Keyinroq qayta urinib ko‘ring."},
	InvalidToken:             {http.StatusUnauthorized, "Sessiya topilmadi. Qayta kiring."},
	SessionExpired:           {http.StatusUnauthorized, "Sessiya muddati tugadi. Qayta kiring."},
	SessionRevoked:           {http.StatusUnauthorized, "Sessiya yakunlangan. Qayta kiring."},
	RefreshReused:            {http.StatusUnauthorized, "Xavfsizlik uchun sessiya yakunlandi. Qayta kiring."},
	SessionRace:              {http.StatusUnauthorized, "Sessiya boshqa so‘rov tomonidan yangilandi. Qayta urinib ko‘ring."},
	ClientMismatch:           {http.StatusUnauthorized, "Bu sessiya boshqa ilova turi uchun. Qayta kiring."},
	SessionBusy:              {http.StatusServiceUnavailable, "Server band. Birozdan so‘ng qayta urinib ko‘ring."},
	NotAGarment:              {http.StatusUnprocessableEntity, "Rasmda bitta kiyim aniq ko‘rinmadi. Bitta kiyimni yorug‘ joyda suratga oling."},
	AiQuotaExceeded:          {http.StatusTooManyRequests, "Bugungi AI limiti tugadi. Limit Toshkent vaqti bilan yarim tunda yangilanadi."},
	AiUnavailable:            {http.StatusServiceUnavailable, "AI xizmati hozir ishlamayapti. Birozdan so‘ng qayta urinib ko‘ring."},
	PhotoQualityTooLow:       {http.StatusUnprocessableEntity, "Rasm sifati tahlil uchun yetarli emas. Kunduzgi yorug‘likda, aniq selfi oling."},
	SkinNotVisible:           {http.StatusUnprocessableEntity, "Rasmda yuz terisi yetarlicha ko‘rinmadi. Yuzingiz to‘liq ko‘rinadigan selfi oling."},
	AnalysisUnavailable:      {http.StatusServiceUnavailable, "Rang tahlili hozir bajarilmadi. Birozdan so‘ng qayta urinib ko‘ring."},
	ResetTokenInvalid:        {http.StatusBadRequest, "Havola yaroqsiz yoki muddati tugagan. Parolni tiklashni qaytadan so‘rang."},
	PasswordResetUnavailable: {http.StatusServiceUnavailable, "Parolni tiklash hozircha ishlamayapti. Keyinroq qayta urinib ko‘ring."},
	ConsentRequired:          {http.StatusForbidden, "Maxfiylik siyosati va Foydalanish shartlari yangilandi. Davom etish uchun ularni ko‘rib chiqing va qabul qiling."},
	AppUpdateRequired:        {http.StatusUpgradeRequired, "Ilovaning yangi versiyasi chiqdi. Davom etish uchun ilovani yangilang."},
	// Owner decision D5 (docs/plan/B8.md); the app adds the support contacts.
	AccountBlocked: {http.StatusForbidden, "Hisobingiz bloklangan. Savollar bo‘lsa, qo‘llab-quvvatlash xizmatiga yozing."},
	// The app's maintenance mode (docs/plan/P0-app-policy.md); the app shows
	// the owner's own message from GET /api/v1/app/version.
	Maintenance: {http.StatusServiceUnavailable, "Ilovada texnik ishlar olib borilmoqda. Birozdan so‘ng qayta urinib ko‘ring."},
	// A section the owner turned off in the admin panel (P1.4,
	// docs/plan/P1-admin-insights.md); the app shows it in place.
	FeatureDisabled: {http.StatusServiceUnavailable, "Bu bo‘lim vaqtincha ishlamayapti."},
	// Phone sign-in and the linking of a number (B9, docs/plan/B9.md). A
	// wrong code says how many tries are left in its own message.
	PhoneCodeInvalid: {http.StatusBadRequest, "Kod noto‘g‘ri. Qayta urinib ko‘ring."},
	PhoneCodeExpired: {http.StatusBadRequest, "Kod eskirgan yoki yaroqsiz. Yangi kod so‘rang."},
	PhoneInUse:       {http.StatusConflict, "Bu telefon raqami boshqa hisobga bog‘langan."},
	SmsUnavailable:   {http.StatusServiceUnavailable, "SMS yuborib bo‘lmadi. Birozdan so‘ng qayta urinib ko‘ring."},
	// The e-mail codes: registration and the password reset by code (B9,
	// docs/plan/B9-email.md). A wrong code says how many tries are left in
	// its own message.
	EmailCodeInvalid: {http.StatusBadRequest, "Kod noto‘g‘ri. Qayta urinib ko‘ring."},
	EmailCodeExpired: {http.StatusBadRequest, "Kod eskirgan yoki ishlatilgan. Yangi kod so‘rang."},
	// Premium (B11). Uzbek only: the table has no other language yet (B10
	// adds English and Russian).
	PremiumRequired:      {http.StatusForbidden, "Bu imkoniyat Premium obunada mavjud."},
	WardrobeLimitReached: {http.StatusForbidden, "Bepul garderob to‘ldi. Ko‘proq kiyim qo‘shish uchun Premium’ga o‘ting yoki keraksizlarini o‘chiring."},
	TrialAlreadyUsed:     {http.StatusConflict, "Bepul sinov muddatidan avval foydalangansiz."},
	SubscriptionActive:   {http.StatusConflict, "Premium obunangiz allaqachon faol."},
	PurchaseInvalid:      {http.StatusUnprocessableEntity, "Xaridni tasdiqlab bo‘lmadi."},
	PurchaseInUse:        {http.StatusConflict, "Bu xarid boshqa Lookly hisobiga bog‘langan."},
	PaymentUnavailable:   {http.StatusServiceUnavailable, "To‘lov xizmati hozir ishlamayapti. Birozdan so‘ng qayta urinib ko‘ring."},
}

// order is the contract's order (for Codes).
var order = []Code{
	BadRequest, ValidationError, Unauthorized, Forbidden, NotFound, Conflict, PayloadTooLarge, UnsupportedMediaType, InvalidImage, UnsupportedImageFormat, ImageDimensions, IdempotencyKeyMismatch, IdempotencyInProgress, RateLimited, Internal, InvalidToken, SessionExpired, SessionRevoked, RefreshReused, SessionRace, ClientMismatch, SessionBusy, NotAGarment, AiQuotaExceeded, AiUnavailable, PhotoQualityTooLow, SkinNotVisible, AnalysisUnavailable, ResetTokenInvalid, PasswordResetUnavailable, ConsentRequired, AppUpdateRequired, AccountBlocked, Maintenance, FeatureDisabled,
	PhoneCodeInvalid, PhoneCodeExpired, PhoneInUse, SmsUnavailable,
	EmailCodeInvalid, EmailCodeExpired,
	PremiumRequired, WardrobeLimitReached, TrialAlreadyUsed, SubscriptionActive, PurchaseInvalid, PurchaseInUse, PaymentUnavailable,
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

// Message is the code's default Uzbek message.
func (c Code) Message() string {
	if e, ok := table[c]; ok {
		return e.message
	}
	return table[Internal].message
}

// Detail points at one invalid field (VALIDATION_ERROR).
type Detail struct {
	Path    string
	Message string
}

// Error is a contract error: a code, the user-facing message and, for
// validation errors, the fields at fault.
type Error struct {
	Code    Code
	Message string
	Details []Detail
	// RetryAfter, when positive, is sent as the Retry-After header (whole
	// seconds, rounded up): the contract documents it for the retryable
	// codes RATE_LIMITED and SESSION_BUSY.
	RetryAfter time.Duration
}

// New returns the code with its default message.
func New(code Code) *Error { return &Error{Code: code, Message: code.Message()} }

// With returns the code with a specific Uzbek message (shown to the user).
func With(code Code, message string) *Error { return &Error{Code: code, Message: message} }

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

// Validation returns VALIDATION_ERROR with a specific Uzbek message (shown to
// the user) and the fields at fault.
func Validation(message string, details ...Detail) *Error {
	return &Error{Code: ValidationError, Message: message, Details: details}
}

// Status is the HTTP status of the error's code.
func (e *Error) Status() int { return e.Code.Status() }

func (e *Error) Error() string { return fmt.Sprintf("%s: %s", e.Code, e.Message) }
