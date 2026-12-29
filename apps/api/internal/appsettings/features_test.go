package appsettings_test

import (
	"slices"
	"testing"

	"lookly/internal/appsettings"
)

// Each of the first switches is on unless stored as "false"; a value that is
// not valid is ignored (on) and named (P1.4).
func TestTheFeatureSwitchesAreOnUnlessTurnedOff(t *testing.T) {
	t.Parallel()
	if got := appsettings.PolicyFrom(nil).Features; got != (appsettings.Features{}) {
		t.Errorf("nothing stored: %+v", got)
	}
	p := appsettings.PolicyFrom(map[string]string{
		appsettings.KeyFeatureStylist:  "false",
		appsettings.KeyFeatureVisionAI: "false", appsettings.KeyFeatureOutfitAI: "off",
	})
	if want := (appsettings.Features{StylistOff: true, VisionAIOff: true}); p.Features != want {
		t.Errorf("features %+v, want %+v", p.Features, want)
	}
	if !slices.Contains(p.Invalid, appsettings.KeyFeatureOutfitAI) {
		t.Errorf("invalid %v", p.Invalid)
	}
	for _, key := range appsettings.FeatureKeys {
		if !appsettings.Known(key) || !appsettings.Valid(key, "true") || !appsettings.Valid(key, "false") || appsettings.Valid(key, "yes") {
			t.Errorf("%s: known/valid", key)
		}
		if !slices.Contains(appsettings.PolicyKeys(), key) {
			t.Errorf("%s is not read with the policy", key)
		}
	}
}

// The colour profile (owner decision of 2026-12-28) is off unless stored as
// "true": nothing stored, a value that is not valid and a policy that could
// not be read all leave it off.
func TestTheColourProfileSwitchIsOffUnlessTurnedOn(t *testing.T) {
	t.Parallel()
	if appsettings.PolicyFrom(nil).Features.ColorProfileOn || (appsettings.Features{}).ColorProfileOn {
		t.Error("on with nothing stored")
	}
	if got := appsettings.PolicyFrom(map[string]string{appsettings.KeyFeatureColorProfile: "true"}).Features; got != (appsettings.Features{ColorProfileOn: true}) {
		t.Errorf("stored as true: %+v", got)
	}
	for _, v := range []string{"false", "yes", "1", "TRUE", ""} {
		if appsettings.PolicyFrom(map[string]string{appsettings.KeyFeatureColorProfile: v}).Features.ColorProfileOn {
			t.Errorf("%q: on", v)
		}
	}
}

// The SMS sign-in switch (B9) is the other way round: off unless stored as
// "true", so nothing stored, a value that is not valid and a policy that
// could not be read all leave it off.
func TestTheSMSSignInSwitchIsOffUnlessTurnedOn(t *testing.T) {
	t.Parallel()
	if appsettings.PolicyFrom(nil).Features.SMSSignInOn || (appsettings.Features{}).SMSSignInOn {
		t.Error("on with nothing stored")
	}
	if !appsettings.PolicyFrom(map[string]string{appsettings.KeyFeatureSMSSignIn: "true"}).Features.SMSSignInOn {
		t.Error("off when stored as true")
	}
	for _, v := range []string{"false", "yes", "1", "TRUE"} {
		p := appsettings.PolicyFrom(map[string]string{appsettings.KeyFeatureSMSSignIn: v})
		if p.Features.SMSSignInOn {
			t.Errorf("%q: on", v)
		}
		if invalid := slices.Contains(p.Invalid, appsettings.KeyFeatureSMSSignIn); invalid == (v == "false") {
			t.Errorf("%q: named invalid %v", v, invalid)
		}
	}
	if !slices.Contains(appsettings.FeatureKeys, appsettings.KeyFeatureSMSSignIn) {
		t.Error("the switch is not one of the feature keys")
	}
}

// The e-mail code at registration (B9, docs/plan/B9-email.md) is off unless
// stored as "true", as SMS sign-in: older apps send no code.
func TestTheEmailCodeSwitchIsOffUnlessTurnedOn(t *testing.T) {
	t.Parallel()
	if appsettings.PolicyFrom(nil).Features.EmailCodeOn || (appsettings.Features{}).EmailCodeOn {
		t.Error("on with nothing stored")
	}
	if got := appsettings.PolicyFrom(map[string]string{appsettings.KeyFeatureEmailCode: "true"}).Features; got != (appsettings.Features{EmailCodeOn: true}) {
		t.Errorf("stored as true: %+v", got)
	}
	for _, v := range []string{"false", "yes", "1", "TRUE"} {
		p := appsettings.PolicyFrom(map[string]string{appsettings.KeyFeatureEmailCode: v})
		if p.Features.EmailCodeOn {
			t.Errorf("%q: on", v)
		}
		if invalid := slices.Contains(p.Invalid, appsettings.KeyFeatureEmailCode); invalid == (v == "false") {
			t.Errorf("%q: named invalid %v", v, invalid)
		}
	}
	if appsettings.KeyFeatureEmailCode != "features.emailVerification" || !slices.Contains(appsettings.FeatureKeys, appsettings.KeyFeatureEmailCode) {
		t.Error("the switch is not one of the feature keys under its name")
	}
}

// The buying advisor's switch (BA2, owner decision 3 of 2026-12-24) is off
// unless stored as "true": nothing stored and a value that is not valid
// leave it off.
func TestTheBuyingAdvisorIsOffUnlessTurnedOn(t *testing.T) {
	t.Parallel()
	if appsettings.KeyFeatureBuyingAdvisor != "features.buyingAdvisor" || !slices.Contains(appsettings.FeatureKeys, appsettings.KeyFeatureBuyingAdvisor) {
		t.Fatal("the switch's key")
	}
	if got := appsettings.PolicyFrom(map[string]string{appsettings.KeyFeatureBuyingAdvisor: "true"}).Features; got != (appsettings.Features{BuyingAdvisorOn: true}) {
		t.Errorf("stored true: %+v", got)
	}
	for _, v := range []string{"false", "yes", ""} {
		p := appsettings.PolicyFrom(map[string]string{appsettings.KeyFeatureBuyingAdvisor: v})
		if p.Features.BuyingAdvisorOn {
			t.Errorf("stored %q: on", v)
		}
		if invalid := slices.Contains(p.Invalid, appsettings.KeyFeatureBuyingAdvisor); invalid == (v == "false") {
			t.Errorf("stored %q: invalid %v", v, invalid)
		}
	}
}

// Sign-in through the Telegram bot (TG2) is off unless stored as "true"; the
// iPhones have a switch of their own. So are its notifications (TG3).
func TestTheTelegramSwitchesAreOffUnlessTurnedOn(t *testing.T) {
	t.Parallel()
	for key, want := range map[string]appsettings.Features{
		appsettings.KeyFeatureTelegramSignIn: {TelegramSignInOn: true}, appsettings.KeyFeatureTelegramSignInIOS: {TelegramSignInIOSOn: true},
		appsettings.KeyFeatureTelegramNotifications: {TelegramNotificationsOn: true},
		appsettings.KeyTelegramNewSignIn:            {TelegramNotices: appsettings.TelegramKinds{NewSignIn: true}},
		appsettings.KeyTelegramPremium:              {TelegramNotices: appsettings.TelegramKinds{Premium: true}},
		appsettings.KeyTelegramMorningOutfit:        {TelegramNotices: appsettings.TelegramKinds{MorningOutfit: true}},
		appsettings.KeyTelegramGarmentAnalysis:      {TelegramNotices: appsettings.TelegramKinds{GarmentAnalysis: true}},
	} {
		if got := appsettings.PolicyFrom(map[string]string{key: "true"}).Features; got != want {
			t.Errorf("%s stored as true: %+v", key, got)
		}
		for _, v := range []string{"false", "yes", "1", "TRUE"} {
			p := appsettings.PolicyFrom(map[string]string{key: v})
			if p.Features != (appsettings.Features{}) {
				t.Errorf("%s %q: %+v", key, v, p.Features)
			}
			if invalid := slices.Contains(p.Invalid, key); invalid == (v == "false") {
				t.Errorf("%s %q: named invalid %v", key, v, invalid)
			}
		}
	}
}

// A kind of message is sent only while the main switch is on too.
func TestNoNoticeIsSentWhileTheMainSwitchIsOff(t *testing.T) {
	t.Parallel()
	f := appsettings.Features{TelegramNotices: appsettings.TelegramKinds{Premium: true}}
	if got := f.NoticesSent(); got != (appsettings.TelegramKinds{}) {
		t.Errorf("off: %+v", got)
	}
	f.TelegramNotificationsOn = true
	if got := f.NoticesSent(); got != (appsettings.TelegramKinds{Premium: true}) {
		t.Errorf("on: %+v", got)
	}
}
