package legal

import (
	"context"
	"time"
)

// SetClock makes the service judge ages at the moment now says.
func (s *Service) SetClock(now func() time.Time) { s.now = now }

// ConsentRequired is the standing's.
func (s *Service) ConsentRequired(ctx context.Context, userID string) (bool, error) {
	standing, err := s.Standing(ctx, userID)
	return standing.ConsentRequired, err
}
