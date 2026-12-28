package legal

import "time"

// SetClock makes the service judge ages at the moment now says.
func (s *Service) SetClock(now func() time.Time) { s.now = now }
