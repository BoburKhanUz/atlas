package ai

import "testing"

func TestBilled(t *testing.T) {
	t.Parallel()
	billed := map[Kind]bool{MalformedResponse: true, ContentFiltered: true}
	for _, kind := range []Kind{Timeout, Network, RateLimited, Unavailable, Auth, Config,
		InvalidRequest, MalformedResponse, ContentFiltered, Cancelled, ProviderError} {
		if got := (&Error{Kind: kind}).Billed(); got != billed[kind] {
			t.Errorf("%s: Billed() = %v, want %v", kind, got, billed[kind])
		}
	}
}
