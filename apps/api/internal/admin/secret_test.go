package admin

import (
	"bytes"
	"strings"
	"testing"
)

func TestTheAuthenticatorSecretIsSealedToItsAdminAndSurvivesAKeyRotation(t *testing.T) {
	t.Parallel()
	old := bytes.Repeat([]byte{1}, 32)
	current := bytes.Repeat([]byte{2}, 32)
	secret := []byte("12345678901234567890")

	sealed := sealSecret(secret, "a1", Keys{Active: old})
	if bytes.Contains(sealed, secret) || !strings.HasPrefix(string(sealed), "v1.") {
		t.Fatalf("sealed value %q", sealed)
	}
	if again := sealSecret(secret, "a1", Keys{Active: old}); bytes.Equal(again, sealed) {
		t.Error("two seals are equal: the nonce is not random")
	}
	if got, stale, ok := openSecret(sealed, "a1", Keys{Active: old}); !ok || stale || !bytes.Equal(got, secret) {
		t.Errorf("open with its key: %q stale %v ok %v", got, stale, ok)
	}
	// After a rotation the old key is decrypt-only: it still opens, marked stale.
	if got, stale, ok := openSecret(sealed, "a1", Keys{Active: current, DecryptOnly: [][]byte{old}}); !ok || !stale || !bytes.Equal(got, secret) {
		t.Errorf("open after rotation: %q stale %v ok %v", got, stale, ok)
	}
	for name, c := range map[string]struct {
		value []byte
		admin string
		keys  Keys
	}{
		"another admin's row":  {sealed, "a2", Keys{Active: old}},
		"a key we do not have": {sealed, "a1", Keys{Active: current}},
		"tampered":             {append(bytes.Clone(sealed[:len(sealed)-2]), 'A', 'A'), "a1", Keys{Active: old}},
		"not ours":             {[]byte("v2.x.y.z"), "a1", Keys{Active: old}},
		"empty":                {nil, "a1", Keys{Active: old}},
	} {
		if _, _, ok := openSecret(c.value, c.admin, c.keys); ok {
			t.Errorf("%s: opened", name)
		}
	}
}
