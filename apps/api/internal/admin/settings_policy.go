package admin

import (
	"slices"
	"time"

	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/i18n"
)

// touchesPolicy: a save of these values can break a rule between the
// policy's values (docs/plan/P0-app-policy.md, Validation).
func touchesPolicy(values map[string]*string) bool {
	keys := appsettings.PolicyKeys()
	for key := range values {
		if slices.Contains(keys, key) {
			return true
		}
	}
	return false
}

// policyRefusal is the refusal of a save that would break a rule between
// values that the stored values did not break already; nil when it breaks
// none. stored are the policy's stored values (key → value).
func policyRefusal(stored map[string]string, values map[string]*string, now time.Time) *apierr.Error {
	merged := make(map[string]string, len(stored)+len(values))
	for k, v := range stored {
		merged[k] = v
	}
	for k, v := range values {
		if v == nil {
			delete(merged, k)
		} else {
			merged[k] = *v
		}
	}
	before := map[string]bool{}
	for _, v := range appsettings.Violations(stored, now) {
		before[v.String()] = true
	}
	var details []apierr.Detail
	// V12: a store link that changes must be Lookly's own page (the app
	// sends users to it to update); a link stored before the rule may stay.
	for _, p := range appsettings.Platforms {
		key := appsettings.StoreKey(p)
		if v, ok := values[key]; ok && v != nil && *v != stored[key] && !appsettings.StoreLinkMatchesApp(p, *v) {
			message := msgGooglePlayLink
			if p == appsettings.IOS {
				message = msgAppStoreLink
			}
			details = append(details, apierr.Detail{Path: storeMember(p), Message: message})
		}
	}
	policy := appsettings.PolicyFrom(merged)
	for _, v := range appsettings.Violations(merged, now) {
		if before[v.String()] {
			continue
		}
		details = append(details, violationDetail(v, values, policy))
	}
	if len(details) == 0 {
		return nil
	}
	return apierr.Validation(details[0].Message, details...)
}

// Messages of the settings' rules (the admin API answers in Uzbek).
var (
	msgGooglePlayLink = i18n.T("Havola Lookly ilovasining Google Play sahifasi bo‘lsin (https://play.google.com/store/apps/details?id=uz.lookly.app)",
		"The link must be the Lookly app's Google Play page (https://play.google.com/store/apps/details?id=uz.lookly.app)",
		"Ссылка должна вести на страницу приложения Lookly в Google Play (https://play.google.com/store/apps/details?id=uz.lookly.app)")
	msgAppStoreLink = i18n.T("Havola Lookly ilovasining App Store sahifasi bo‘lsin (https://apps.apple.com/.../id...)",
		"The link must be the Lookly app's App Store page (https://apps.apple.com/.../id...)",
		"Ссылка должна вести на страницу приложения Lookly в App Store (https://apps.apple.com/.../id...)")
	msgForceOnChangeLink = i18n.T("%s’da majburiy yangilash yoqilgan: avval uni o‘chiring, keyin havolani o‘zgartiring",
		"The forced update is on for %s: turn it off first, then change the link",
		"Для %s включено обязательное обновление: сначала выключите его, затем измените ссылку")
	msgForceNeedsStore = i18n.T("Majburiy yangilash uchun avval shu platformaning do‘kon havolasini kiriting",
		"For a forced update, first enter this platform's store link",
		"Для обязательного обновления сначала укажите ссылку на магазин этой платформы")
	msgForceNeedsMinimum = i18n.T("Majburiy yangilash uchun minimal versiyani kiriting",
		"For a forced update, enter the minimum version", "Для обязательного обновления укажите минимальную версию")
	msgForceNeedsReleased = i18n.T("Majburiy yangilash faqat holat “Chiqarilgan” bo‘lganda yoqiladi",
		"A forced update can only be turned on when the status is “Released”",
		"Обязательное обновление включается, только когда статус — «Выпущено»")
	msgLatestForced = i18n.T("Joriy versiyani o‘chirib bo‘lmaydi: %s’da majburiy yangilash yoqilgan",
		"The current version cannot be removed: the forced update is on for %s",
		"Нельзя удалить текущую версию: для %s включено обязательное обновление")
	msgForceNeedsLatest = i18n.T("Majburiy yangilash uchun avval “Yangi versiya”da joriy versiyani saqlang",
		"For a forced update, first save the current version under “New version”",
		"Для обязательного обновления сначала сохраните текущую версию в разделе «Новая версия»")
	msgLatestHasMinimum = i18n.T("Joriy versiyani o‘chirib bo‘lmaydi: %s’da minimal versiya %s belgilangan",
		"The current version cannot be removed: %s has the minimum version %s",
		"Нельзя удалить текущую версию: для %s задана минимальная версия %s")
	msgLatestBelowMinimum = i18n.T("Joriy versiya %s minimal versiyasidan (%s) past bo‘lmasin",
		"The current version must not be lower than the %s minimum version (%s)",
		"Текущая версия не должна быть ниже минимальной версии %s (%s)")
	msgMinimumNeedsLatest = i18n.T("Minimal versiyadan oldin “Yangi versiya”da joriy versiyani saqlang",
		"Before the minimum version, save the current version under “New version”",
		"Прежде чем задавать минимальную версию, сохраните текущую версию в разделе «Новая версия»")
	msgMinimumAboveLatest = i18n.T("Minimal versiya joriy versiyadan (%s) yuqori bo‘lmasin",
		"The minimum version must not be higher than the current version (%s)",
		"Минимальная версия не должна быть выше текущей (%s)")
	msgMaintenanceMessage = i18n.T("Tanaffus yoqilganda foydalanuvchiga ko‘rsatiladigan xabarni yozing",
		"Write the message users see while the maintenance mode is on",
		"Напишите сообщение, которое пользователи увидят во время технических работ")
	msgMaintenanceOrder = i18n.T("Tugash vaqti boshlanish vaqtidan keyin bo‘lsin",
		"The end time must be after the start time", "Время окончания должно быть позже времени начала")
	msgMaintenanceEndAhead = i18n.T("Tugash vaqti hozirgi vaqtdan keyin bo‘lsin",
		"The end time must be in the future", "Время окончания должно быть в будущем")
)

// platformName is the platform as the panel writes it.
func platformName(p appsettings.Platform) string {
	if p == appsettings.IOS {
		return "iOS"
	}
	return "Android"
}

// storeMember is the store link's member in the stores' body.
func storeMember(p appsettings.Platform) string {
	if p == appsettings.IOS {
		return "appStore"
	}
	return "googlePlay"
}

// violationDetail names the member of the saved body at fault and says why,
// in the words of the card that was saved.
func violationDetail(v appsettings.Violation, values map[string]*string, merged appsettings.Policy) apierr.Detail {
	_, savingStores := values[appsettings.StoreKey(v.Platform)]
	_, savingCommon := values[appsettings.KeyLatestVersion]
	name := platformName(v.Platform)
	latest := "—"
	if merged.LatestVersion != nil {
		latest = merged.LatestVersion.String()
	}
	minimum := "—"
	if m := merged.Platform(v.Platform).MinimumVersion; m != nil {
		minimum = m.String()
	}
	switch v.Rule {
	case appsettings.RuleForceNeedsStore:
		if savingStores {
			return apierr.Detail{Path: storeMember(v.Platform), Message: msgForceOnChangeLink.Format(name)}
		}
		return apierr.Detail{Path: "forceUpdate", Message: msgForceNeedsStore}
	case appsettings.RuleForceNeedsMinimum:
		return apierr.Detail{Path: "minimumVersion", Message: msgForceNeedsMinimum}
	case appsettings.RuleForceNeedsReleased:
		return apierr.Detail{Path: "status", Message: msgForceNeedsReleased}
	case appsettings.RuleForceNeedsLatest:
		if savingCommon {
			return apierr.Detail{Path: "latestVersion", Message: msgLatestForced.Format(name)}
		}
		return apierr.Detail{Path: "forceUpdate", Message: msgForceNeedsLatest}
	case appsettings.RuleMinimumAboveLatest:
		switch {
		case savingCommon && merged.LatestVersion == nil:
			return apierr.Detail{Path: "latestVersion", Message: msgLatestHasMinimum.Format(name, minimum)}
		case savingCommon:
			return apierr.Detail{Path: "latestVersion", Message: msgLatestBelowMinimum.Format(name, minimum)}
		case merged.LatestVersion == nil:
			return apierr.Detail{Path: "minimumVersion", Message: msgMinimumNeedsLatest}
		}
		return apierr.Detail{Path: "minimumVersion", Message: msgMinimumAboveLatest.Format(latest)}
	case appsettings.RuleMaintenanceMessage:
		return apierr.Detail{Path: "message", Message: msgMaintenanceMessage}
	case appsettings.RuleMaintenanceOrder:
		return apierr.Detail{Path: "endsAt", Message: msgMaintenanceOrder}
	default: // RuleMaintenanceEndAhead
		return apierr.Detail{Path: "endsAt", Message: msgMaintenanceEndAhead}
	}
}
