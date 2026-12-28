package ai

import (
	"context"
	"crypto/sha256"
	"encoding/binary"
	"encoding/hex"
	"errors"
	"fmt"

	"lookly/internal/config"
)

// The namespaces of the rollout's hashes. A new bucket namespace would
// reshuffle every user's bucket.
const (
	rolloutBucketNamespace = "atlas-ai-rollout:v1:"
	allowlistNamespace     = "atlas-ai-allowlist:v1:"
)

// Why a user gets, or does not get, an AI feature.
const (
	FeatureDisabled    = "feature_disabled"
	Allowlisted        = "allowlisted"
	RolloutSelected    = "rollout_selected"
	RolloutNotSelected = "rollout_not_selected"
	// AdminDisabled: the owner turned the feature's AI off in the admin
	// panel (P1.4, docs/plan/P1-admin-insights.md); checked before the
	// server's own switch.
	AdminDisabled = "admin_disabled"
)

// Allowed says whether the owner allows a feature's AI now (the admin
// panel's switch, P1.4). A nil Allowed allows it.
type Allowed func(ctx context.Context) bool

// Consented says whether the user's data may be sent to the AI service now
// (legal.Service.AIAllowed: both AI consents in force, an adult's account
// that is not blocked). The client asks it before every request to the
// provider (Permit): a consent can be withdrawn while the work waits, and
// between two requests of the same work.
type Consented func(ctx context.Context, userID string) (bool, error)

// ConsentMissing is the monitoring's reason for work that ended because
// Consented said no.
const ConsentMissing = "consent_missing"

// ConsentUnread is the monitoring's reason for a request that was not sent
// because Consented gave no answer.
const ConsentUnread = "consent_error"

// Ask asks c about the user. A nil one is an error, as a look-up that
// failed is: nothing is sent without an answer.
func (c Consented) Ask(ctx context.Context, userID string) (bool, error) {
	if c == nil {
		return false, errors.New("ai: no consent check configured")
	}
	return c(ctx, userID)
}

// Permit says whether a request may be sent to the provider now. The client
// asks it before each attempt, the automatic retry included, and sends
// nothing without a yes: no answer (ErrPermitUnread) and no Permit at all
// are not one.
type Permit func(ctx context.Context) (bool, error)

// The errors of a request the Permit stopped. Neither is an *Error: the
// provider did not fail, and the client does not try again.
var (
	// ErrNotPermitted: the Permit said no.
	ErrNotPermitted = errors.New("ai: the request is not permitted")
	// ErrPermitUnread: the Permit could not be read.
	ErrPermitUnread = errors.New("ai: whether the request is permitted could not be read")
)

// Permit is the permit of a request that carries the user's data.
func (c Consented) Permit(userID string) Permit {
	return func(ctx context.Context) (bool, error) { return c.Ask(ctx, userID) }
}

// NoUserData is the permit of a request that carries no user's data (the
// evaluation's own cases).
func NoUserData(context.Context) (bool, error) { return true, nil }

// Check is nil when the request may be sent, else ErrNotPermitted or
// ErrPermitUnread with its cause.
func (p Permit) Check(ctx context.Context) error {
	if p == nil {
		return fmt.Errorf("%w: the request has no permit", ErrPermitUnread)
	}
	permitted, err := p(ctx)
	if err != nil {
		return fmt.Errorf("%w: %w", ErrPermitUnread, err)
	}
	if !permitted {
		return ErrNotPermitted
	}
	return nil
}

// RolloutBucket is a user's stable bucket, 0 to 99: the same id is always
// in the same bucket.
func RolloutBucket(userID string) int {
	sum := sha256.Sum256([]byte(rolloutBucketNamespace + userID))
	return int(binary.BigEndian.Uint32(sum[:4]) % 100)
}

// AllowlistDigest is the form of a user id that AI_ROLLOUT_ALLOWLIST
// holds: never the id itself.
func AllowlistDigest(userID string) string {
	sum := sha256.Sum256([]byte(allowlistNamespace + userID))
	return hex.EncodeToString(sum[:])
}

// Eligible decides whether a user gets a feature with its real provider
// (StylistChat, ClothingAnalysis, OutfitExplanation, or PurchaseCheck,
// which follows the vision's switch and rollout): the feature's
// switch, then the allowlist, then the user's bucket against the
// percentage. It selects no provider and relaxes no other check: quotas,
// validation and monitoring apply to an eligible user as to any. The user
// id is only hashed; the reason is a fixed code.
func Eligible(feature Feature, userID string, rollout config.AIRollout) (bool, string) {
	// A purchase check's analysis is the garment analysis: the vision's
	// switch and rollout decide it too.
	on := map[Feature]bool{StylistChat: rollout.Stylist, ClothingAnalysis: rollout.Vision, OutfitExplanation: rollout.Outfit, PurchaseCheck: rollout.Vision}[feature]
	switch {
	case !on:
		return false, FeatureDisabled
	case rollout.Allowlist[AllowlistDigest(userID)]:
		return true, Allowlisted
	case RolloutBucket(userID) < rollout.Percent:
		return true, RolloutSelected
	}
	return false, RolloutNotSelected
}
