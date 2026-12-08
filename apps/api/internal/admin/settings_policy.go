package admin

import (
	"fmt"
	"slices"
	"time"

	"lookly/internal/apierr"
	"lookly/internal/appsettings"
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
			message := "Havola Lookly ilovasining Google Play sahifasi bo‘lsin (https://play.google.com/store/apps/details?id=uz.lookly.app)"
			if p == appsettings.IOS {
				message = "Havola Lookly ilovasining App Store sahifasi bo‘lsin (https://apps.apple.com/.../id...)"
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
			return apierr.Detail{Path: storeMember(v.Platform), Message: fmt.Sprintf("%s’da majburiy yangilash yoqilgan: avval uni o‘chiring, keyin havolani o‘zgartiring", name)}
		}
		return apierr.Detail{Path: "forceUpdate", Message: "Majburiy yangilash uchun avval shu platformaning do‘kon havolasini kiriting"}
	case appsettings.RuleForceNeedsMinimum:
		return apierr.Detail{Path: "minimumVersion", Message: "Majburiy yangilash uchun minimal versiyani kiriting"}
	case appsettings.RuleForceNeedsReleased:
		return apierr.Detail{Path: "status", Message: "Majburiy yangilash faqat holat “Chiqarilgan” bo‘lganda yoqiladi"}
	case appsettings.RuleForceNeedsLatest:
		if savingCommon {
			return apierr.Detail{Path: "latestVersion", Message: fmt.Sprintf("Joriy versiyani o‘chirib bo‘lmaydi: %s’da majburiy yangilash yoqilgan", name)}
		}
		return apierr.Detail{Path: "forceUpdate", Message: "Majburiy yangilash uchun avval “Yangi versiya”da joriy versiyani saqlang"}
	case appsettings.RuleMinimumAboveLatest:
		switch {
		case savingCommon && merged.LatestVersion == nil:
			return apierr.Detail{Path: "latestVersion", Message: fmt.Sprintf("Joriy versiyani o‘chirib bo‘lmaydi: %s’da minimal versiya %s belgilangan", name, minimum)}
		case savingCommon:
			return apierr.Detail{Path: "latestVersion", Message: fmt.Sprintf("Joriy versiya %s minimal versiyasidan (%s) past bo‘lmasin", name, minimum)}
		case merged.LatestVersion == nil:
			return apierr.Detail{Path: "minimumVersion", Message: "Minimal versiyadan oldin “Yangi versiya”da joriy versiyani saqlang"}
		}
		return apierr.Detail{Path: "minimumVersion", Message: fmt.Sprintf("Minimal versiya joriy versiyadan (%s) yuqori bo‘lmasin", latest)}
	case appsettings.RuleMaintenanceMessage:
		return apierr.Detail{Path: "message", Message: "Tanaffus yoqilganda foydalanuvchiga ko‘rsatiladigan xabarni yozing"}
	case appsettings.RuleMaintenanceOrder:
		return apierr.Detail{Path: "endsAt", Message: "Tugash vaqti boshlanish vaqtidan keyin bo‘lsin"}
	default: // RuleMaintenanceEndAhead
		return apierr.Detail{Path: "endsAt", Message: "Tugash vaqti hozirgi vaqtdan keyin bo‘lsin"}
	}
}
