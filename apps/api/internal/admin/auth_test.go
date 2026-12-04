package admin

import (
	"testing"

	"golang.org/x/crypto/bcrypt"

	"lookly/internal/auth"
)

// The fallback decoy must cost a real comparison, at the cost of the
// admins' own hashes, or an unknown e-mail would be refused faster.
func TestTheFallbackDecoyIsAFullCostHash(t *testing.T) {
	cost, err := bcrypt.Cost([]byte(fallbackDecoy))
	if err != nil || cost != auth.PasswordCost {
		t.Fatalf("fallbackDecoy: cost %d (%v), want %d", cost, err, auth.PasswordCost)
	}
	if auth.VerifyPassword("", fallbackDecoy) {
		t.Fatal("fallbackDecoy matches the empty password")
	}
}
