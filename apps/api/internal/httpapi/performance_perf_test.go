//go:build integration && perf

package httpapi_test

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"regexp"
	"slices"
	"sort"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
)

// The performance measurement of F1 (docs/plan/F1.md, "Performance
// limits"): the server on its own, on a seeded database, without the
// network in between. Run it with
//
//	LOOKLY_TEST_DATABASE_URL=... go test -race=false -count=1 \
//	  -tags integration,nodynamic,perf -run TestPerformance -v ./internal/httpapi/
//
// and LOOKLY_PERF_PLANS=<file> to keep the query plans of what was measured.
// It is behind its own build tag because its limits are times: a busy CI
// runner would make them noise, so it is a measurement the release runs,
// not a test of every push (CI only compiles it).
//
// Uploads are not timed here: their time is the image work, measured by
// BenchmarkPhonePhoto in internal/imaging (docs/plan/F1.md). AI is off.

const (
	perfItems     = 500 // the measured user's wardrobe
	perfOutfits   = 200 // saved outfits
	perfDays      = 365 // a year of calendar days: 304 back, today, 60 planned ahead
	perfAhead     = 60  // planned days ahead (GLOSSARY: OutfitDay)
	perfFeedback  = 30  // a month of outfit feedback, one a day
	perfFamilies  = 4   // signed-in devices of a neighbour
	perfRotations = 30  // rotated sessions each device keeps (30 days of refreshes)
	perfNeighbors = 50  // other users with the same amount of data each
	perfRounds    = 100 // timed requests per endpoint
)

// The limits at the 95th percentile.
const (
	readLimit     = 100 * time.Millisecond
	generateLimit = 300 * time.Millisecond
)

// The tables seeded big (every user's wardrobe, outfits, days and
// feedback), each with the columns that reach one user's rows: a measured
// statement must read them only through an index on one of these.
var perUserTables = map[string][]string{
	"WardrobeItem":   {"userId", "id"},
	"WardrobeImage":  {"wardrobeItemId", "id"},
	"Outfit":         {"userId", "id"},
	"OutfitItem":     {"outfitId", "wardrobeItemId", "id"},
	"OutfitDay":      {"userId"},
	"OutfitFeedback": {"userId", "outfitId", "id"},
	"Session":        {"id", "userId", "familyId", "tokenHash"},
}

// SessionFamily (a few rows per user) is checked as a small table: the
// planner may read its few pages whole, and must reach it by key once
// scans are discouraged.

// statements records each distinct statement the server sends while on.
type statements struct {
	mu   sync.Mutex
	on   bool
	seen map[string][]any
	keys []string
}

func (s *statements) TraceQueryStart(ctx context.Context, _ *pgx.Conn, data pgx.TraceQueryStartData) context.Context {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.on {
		if _, ok := s.seen[data.SQL]; !ok {
			s.seen[data.SQL] = data.Args
			s.keys = append(s.keys, data.SQL)
		}
	}
	return ctx
}

func (s *statements) TraceQueryEnd(context.Context, *pgx.Conn, pgx.TraceQueryEndData) {}

func (s *statements) record(on bool) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.on = on
}

func TestPerformance(t *testing.T) {
	traced := &statements{seen: map[string][]any{}}
	settings := testAI(t)
	settings.Rollout.Outfit = false // outfit generation without AI: the engine alone
	a := newAPI(t, apiOptions{tracer: traced, ai: &settings})
	m := a.mobileRegister(nil)
	user := a.userID(m.email)

	started := time.Now()
	for n := range perfNeighbors {
		other := fmt.Sprintf("perf_neighbor_%02d", n)
		a.exec(`INSERT INTO "User" ("id","email","passwordHash","updatedAt") VALUES ($1, $1 || '@perf.local', 'x', now())`, other)
		seedPerfUser(a, other)
		seedPerfSessions(a, other)
	}
	seedPerfUser(a, user)
	a.exec(`ANALYZE`)
	t.Logf("seeded %d users, each with %d items, %d saved outfits, %d calendar days, %d feedback and a profile (the others also %d devices with %d sessions each), in %s",
		perfNeighbors+1, perfItems, perfOutfits, perfDays, perfFeedback, perfFamilies, perfRotations, time.Since(started).Round(time.Millisecond))

	// The previous month in Tashkent: every one of its days is seeded.
	tashkent := time.FixedZone("Asia/Tashkent", 5*60*60)
	now := time.Now().In(tashkent)
	monthStart := time.Date(now.Year(), now.Month()-1, 1, 0, 0, 0, 0, time.UTC)
	monthEnd := monthStart.AddDate(0, 1, -1)
	calendar := fmt.Sprintf("%s?from=%s&to=%s", calendarPath, monthStart.Format(time.DateOnly), monthEnd.Format(time.DateOnly))

	// The third page of 200: the items after the 400th, by the cursor the
	// second page gives.
	page := func(path string) answer {
		got := a.do(call{method: http.MethodGet, path: path, contract: itemsPath, mobile: true, bearer: m.accessToken})
		a.is(got, http.StatusOK, "")
		return got
	}
	cursor := func(got answer) string {
		next, ok := got.body["nextCursor"].(string)
		if !ok {
			t.Fatalf("no next page: %s", got.raw)
		}
		return url.QueryEscape(next)
	}
	second := cursor(page(itemsPath + "?limit=200"))
	third := itemsPath + "?limit=200&cursor=" + cursor(page(itemsPath+"?limit=200&cursor="+second))
	shoes := query[int](a, `SELECT count(*) FROM "WardrobeItem" WHERE "userId" = $1 AND "category" = 'shoes'`, user)

	type endpoint struct {
		name, method, path string
		body               any
		limit              time.Duration
		before             func()
		check              func(answer) error // what the answer must hold
	}
	freshLimits := func() { a.exec(`DELETE FROM "RateLimitBucket"`) }
	endpoints := []endpoint{
		{name: "wardrobe list (first 100)", method: http.MethodGet, path: itemsPath, limit: readLimit, check: count("items", 100)},
		{name: "wardrobe list (first 200)", method: http.MethodGet, path: itemsPath + "?limit=200", limit: readLimit, check: count("items", 200)},
		{name: "wardrobe list (items 401-500)", method: http.MethodGet, path: third, limit: readLimit, check: lastPage(100)},
		{name: "wardrobe list (shoes)", method: http.MethodGet, path: itemsPath + "?category=shoes&limit=200", limit: readLimit, check: count("items", shoes)},
		{name: "saved outfits (newest 50)", method: http.MethodGet, path: outfitsPath + "?saved=true", limit: readLimit, check: count("outfits", 50)},
		{name: "calendar month (full)", method: http.MethodGet, path: calendar, limit: readLimit, check: count("days", monthEnd.Day())},
		{name: "wardrobe statistics", method: http.MethodGet, path: "/api/v1/wardrobe/stats", limit: readLimit, check: statistics(perfItems, perfOutfits)},
		{name: "profile", method: http.MethodGet, path: "/api/v1/profile", limit: readLimit, check: filled("profile", "preferences")},
		{name: "signed-in user", method: http.MethodGet, path: "/api/v1/auth/me", limit: readLimit, check: filled("user")},
		// As the app asks (outfits_repository.dart): an occasion, the weather
		// it already has, a seed and three outfits.
		{name: "outfit generation", method: http.MethodPost, path: generatePath, limit: generateLimit, before: freshLimits, check: atLeast("outfits", 1),
			body: map[string]any{"occasion": "work", "seed": 7, "topN": 3, "weather": map[string]any{
				"temperature": 12, "feelsLike": 10, "condition": "Bulutli", "precipitationProbability": 20, "humidity": 60, "windSpeed": 9, "uvIndex": 2,
			}}},
	}

	// Each answer once through the contract check, recording what it ran.
	bodies := make([][]byte, len(endpoints))
	for i, e := range endpoints {
		if e.body != nil {
			encoded, err := json.Marshal(e.body)
			if err != nil {
				t.Fatal(err)
			}
			bodies[i] = encoded
		}
		if e.before != nil {
			e.before()
		}
		traced.record(true)
		got := a.do(call{method: e.method, path: e.path, contract: strings.SplitN(e.path, "?", 2)[0], mobile: true, bearer: m.accessToken, body: e.body})
		traced.record(false)
		a.is(got, http.StatusOK, "")
		if err := e.check(got); err != nil {
			t.Fatalf("%s: %v\n%s", e.name, err, got.raw)
		}
	}

	var report []string
	failed := false
	for i, e := range endpoints {
		times := make([]time.Duration, 0, perfRounds)
		for n := range perfRounds + 5 {
			if e.before != nil {
				e.before()
			}
			r := httptest.NewRequest(e.method, "http://app.example.uz"+e.path, bytes.NewReader(bodies[i]))
			r.Header.Set("X-Atlas-Client", "mobile")
			r.Header.Set("Authorization", "Bearer "+m.accessToken)
			if bodies[i] != nil {
				r.Header.Set("Content-Type", "application/json")
			}
			w := httptest.NewRecorder()
			at := time.Now()
			a.handler.ServeHTTP(w, r)
			took := time.Since(at)
			if w.Code != http.StatusOK {
				t.Fatalf("%s: status %d: %s", e.name, w.Code, w.Body.String())
			}
			if n >= 5 { // the first five warm the caches
				times = append(times, took)
			}
		}
		slices.Sort(times)
		p50, p95, worst := percentile(times, 50), percentile(times, 95), times[len(times)-1]
		verdict := "ok"
		if p95 > e.limit {
			verdict, failed = "OVER THE LIMIT", true
		}
		report = append(report, fmt.Sprintf("%-30s p50 %8s  p95 %8s  max %8s  limit %s  %s", e.name, roundTime(p50), roundTime(p95), roundTime(worst), e.limit, verdict))
	}
	t.Log("\n" + strings.Join(report, "\n"))

	plans, scans := explain(t, a, traced)
	if path := os.Getenv("LOOKLY_PERF_PLANS"); path != "" {
		if err := os.WriteFile(path, []byte(plans), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	for _, scan := range scans {
		t.Errorf("a measured statement reads rows of every user: %s", scan)
	}
	if failed {
		t.Error("an endpoint is over its limit")
	}
}

// percentile is the p-th percentile of sorted times (nearest rank).
func percentile(sorted []time.Duration, p int) time.Duration {
	rank := (len(sorted)*p + 99) / 100
	return sorted[max(rank, 1)-1]
}

// count: the answer's list field holds exactly n entries.
func count(field string, n int) func(answer) error {
	return func(got answer) error {
		if list, _ := got.body[field].([]any); len(list) != n {
			return fmt.Errorf("%s: %d entries, want %d", field, len(list), n)
		}
		return nil
	}
}

// atLeast: the answer's list field holds n entries or more.
func atLeast(field string, n int) func(answer) error {
	return func(got answer) error {
		if list, _ := got.body[field].([]any); len(list) < n {
			return fmt.Errorf("%s: %d entries, want at least %d", field, len(list), n)
		}
		return nil
	}
}

// lastPage: n items and no page after them.
func lastPage(n int) func(answer) error {
	return func(got answer) error {
		if err := count("items", n)(got); err != nil {
			return err
		}
		if got.body["nextCursor"] != nil {
			return fmt.Errorf("a page after the last: %v", got.body["nextCursor"])
		}
		return nil
	}
}

// filled: each field is an object, not null.
func filled(fields ...string) func(answer) error {
	return func(got answer) error {
		for _, f := range fields {
			if _, ok := got.body[f].(map[string]any); !ok {
				return fmt.Errorf("%s is %v", f, got.body[f])
			}
		}
		return nil
	}
}

// statistics: the counts of the seeded wardrobe.
func statistics(items, outfits int) func(answer) error {
	return func(got answer) error {
		stats, _ := got.body["stats"].(map[string]any)
		if stats["itemCount"] != float64(items) || stats["savedOutfitCount"] != float64(outfits) {
			return fmt.Errorf("itemCount %v, savedOutfitCount %v; want %d, %d", stats["itemCount"], stats["savedOutfitCount"], items, outfits)
		}
		return nil
	}
}

// withoutComments is sql without its "--" lines (sqlc starts each query
// with its name).
func withoutComments(sql string) string {
	var kept []string
	for _, line := range strings.Split(sql, "\n") {
		if !strings.HasPrefix(strings.TrimSpace(line), "--") {
			kept = append(kept, line)
		}
	}
	return strings.Join(kept, "\n")
}

func roundTime(d time.Duration) time.Duration { return d.Round(10 * time.Microsecond) }

// seedPerfUser gives userID the measured amount of data: items with their
// pictures, saved outfits of three items, a calendar day on each of
// perfDays days (planned ahead up to perfAhead, every other past day worn),
// a feedback on each of the last perfFeedback days, a profile with
// preferences and a colour profile.
func seedPerfUser(a *api, userID string) {
	a.t.Helper()
	a.exec(`
INSERT INTO "WardrobeItem" ("id","userId","category","subcategory","colors","style","formality","season","createdAt","updatedAt")
SELECT $1 || '_item_' || n, $1, k.category, k.subcategory, k.colors, k.style, k.formality, k.season,
       now() - make_interval(mins => n), now() - make_interval(mins => n)
FROM generate_series(1, $2::int) AS n
JOIN (VALUES
  (0, 'shirt', 'tshirt', '["white"]', 'casual', 'casual', '["spring","summer"]'),
  (1, 'shirt', 'shirt', '["blue"]', 'classic', 'smart_casual', '["spring","summer","autumn","winter"]'),
  (2, 'shirt', 'sweater', '["gray"]', 'casual', 'casual', '["autumn","winter"]'),
  (3, 'pants', 'jeans', '["navy"]', 'casual', 'casual', '["spring","summer","autumn","winter"]'),
  (4, 'pants', 'trousers', '["beige"]', 'classic', 'smart_casual', '["spring","summer","autumn","winter"]'),
  (5, 'outerwear', 'coat', '["black"]', 'classic', 'smart_casual', '["autumn","winter"]'),
  (6, 'shoes', 'sneakers', '["white"]', 'casual', 'casual', '["spring","summer","autumn","winter"]'),
  (7, 'shoes', 'boots', '["brown"]', 'classic', 'smart_casual', '["autumn","winter"]'),
  (8, 'bag', 'backpack', '["black"]', 'casual', 'casual', '["spring","summer","autumn","winter"]')
) AS k(slot, category, subcategory, colors, style, formality, season) ON k.slot = n % 9`, userID, perfItems)
	a.exec(`
INSERT INTO "WardrobeImage" ("id","wardrobeItemId","storageKey","thumbnailKey","displayKey","isPrimary","width","height","bytes","mimeType")
SELECT i."id" || '_image', i."id", 'users/' || $1 || '/' || i."id" || '.webp', 'users/' || $1 || '/' || i."id" || '_thumb.webp',
       'users/' || $1 || '/' || i."id" || '_display.webp', true, 1200, 1600, 180000, 'image/webp'
FROM "WardrobeItem" i WHERE i."userId" = $1`, userID)
	// Outfit n: a top (slot 0, 1 or 2), a bottom (3 or 4) and shoes (6 or 7).
	a.exec(`
INSERT INTO "Outfit" ("id","userId","name","occasion","isSaved","savedAt","createdAt","updatedAt")
SELECT $1 || '_outfit_' || n, $1, 'Obraz ' || n, 'casual', true, now() - make_interval(hours => n),
       now() - make_interval(hours => n), now() - make_interval(hours => n)
FROM generate_series(1, $2::int) AS n`, userID, perfOutfits)
	a.exec(`
INSERT INTO "OutfitItem" ("id","outfitId","wardrobeItemId","role")
SELECT $1 || '_outfit_' || n || '_' || p.role, $1 || '_outfit_' || n, $1 || '_item_' || (p.slot + 9 * (n % 50) + 9), p.role
FROM generate_series(1, $2::int) AS n
CROSS JOIN LATERAL (VALUES (n % 3, 'top'), (3 + n % 2, 'bottom'), (6 + n % 2, 'shoes')) AS p(slot, role)`, userID, perfOutfits)
	a.exec(`
INSERT INTO "OutfitDay" ("userId","day","outfitId","worn")
SELECT $1, (now() AT TIME ZONE 'Asia/Tashkent')::date - d, $1 || '_outfit_' || (1 + (d + $4::int) % $3::int), d > 0 AND d % 2 = 0
FROM generate_series(-$4::int, $2::int - $4::int - 1) AS d`, userID, perfDays, perfOutfits, perfAhead)
	a.exec(`
INSERT INTO "OutfitFeedback" ("id","userId","outfitId","feedback","createdAt")
SELECT $1 || '_feedback_' || d, $1, $1 || '_outfit_' || (1 + d), (ARRAY['liked','disliked','rejected','saved'])[1 + d % 4],
       now() - make_interval(days => d)
FROM generate_series(0, $2::int - 1) AS d`, userID, perfFeedback)
	a.exec(`
INSERT INTO "ColorProfile" ("id","userId","undertone","season","contrastLevel","recommendedColors","neutralColors","cautionColors",
  "analysisJson","confidence","undertoneConfidence","secondarySeason","secondaryConfidence","createdAt","updatedAt")
VALUES ($1 || '_colors', $1, 'cool', 'winter', 'high', '["navy","blue","black"]', '["gray","white"]', '["beige","brown"]', '{}',
  0.9, 0.8, 'summer', 0.4, now(), now())`, userID)
	a.exec(`
INSERT INTO "UserProfile" ("id","userId","gender","preferredFit","colorProfileId","updatedAt")
VALUES ($1 || '_profile', $1, 'male', 'regular', $1 || '_colors', now())
ON CONFLICT ("userId") DO UPDATE SET "gender" = 'male', "preferredFit" = 'regular', "colorProfileId" = EXCLUDED."colorProfileId"`, userID)
	a.exec(`
INSERT INTO "UserPreferences" ("id","userId","preferredStyles","favoriteColors","dislikedColors","updatedAt")
VALUES ($1 || '_preferences', $1, '["casual","classic"]', '["navy","white"]', '["pink"]', now())
ON CONFLICT ("userId") DO UPDATE SET "preferredStyles" = EXCLUDED."preferredStyles", "favoriteColors" = EXCLUDED."favoriteColors",
  "dislikedColors" = EXCLUDED."dislikedColors"`, userID)
}

// seedPerfSessions gives userID signed-in devices, each with the rotated
// sessions a month of refreshes leaves (kept 30 days, docs/architecture/sessions.md).
func seedPerfSessions(a *api, userID string) {
	a.t.Helper()
	a.exec(`
INSERT INTO "SessionFamily" ("id","userId","clientType","absoluteExpiresAt")
SELECT $1 || '_family_' || f, $1, 'mobile', now() + interval '60 days' FROM generate_series(1, $2::int) AS f`, userID, perfFamilies)
	a.exec(`
INSERT INTO "Session" ("id","userId","tokenHash","expiresAt","familyId","createdAt","revokedAt","replacedById","rotatedAt")
SELECT $1 || '_session_' || f || '_' || r, $1, md5($1 || f || '_' || r), now() + interval '30 days', $1 || '_family_' || f,
       now() - make_interval(days => $3::int - r),
       CASE WHEN r < $3::int THEN now() - make_interval(days => $3::int - r) END,
       CASE WHEN r < $3::int THEN $1 || '_session_' || f || '_' || (r + 1) END,
       CASE WHEN r < $3::int THEN now() - make_interval(days => $3::int - r) END
FROM generate_series(1, $2::int) AS f CROSS JOIN generate_series(1, $3::int) AS r`, userID, perfFamilies, perfRotations)
}

// planNode is a node of EXPLAIN (FORMAT JSON).
type planNode struct {
	Type        string     `json:"Node Type"`
	Relation    string     `json:"Relation Name"`
	IndexCond   string     `json:"Index Cond"`
	RecheckCond string     `json:"Recheck Cond"`
	Index       string     `json:"Index Name"`
	Plans       []planNode `json:"Plans"`
}

// reads are the table reads of a plan: each node that reads a table's rows,
// with the condition that bounds it ("" when it reads them all).
func (n planNode) reads(out *[]planNode) {
	switch n.Type {
	case "Seq Scan", "Index Scan", "Index Only Scan", "Bitmap Heap Scan":
		*out = append(*out, n)
	}
	for _, c := range n.Plans {
		c.reads(out)
	}
}

func (n planNode) cond() string {
	if n.Type == "Bitmap Heap Scan" {
		return n.RecheckCond
	}
	return n.IndexCond
}

// signature is the plan's shape: its nodes, tables and indexes.
func (n planNode) signature(b *strings.Builder) {
	fmt.Fprintf(b, "(%s %s %s", n.Type, n.Relation, n.Index)
	for _, c := range n.Plans {
		c.signature(b)
	}
	b.WriteString(")")
}

// bounded: cond reaches the rows by one of the key columns.
// A condition with an OR is not bounded: one of its branches may name no
// key (a BitmapOr reads every user's rows for it).
func bounded(cond string, keys []string) bool {
	if strings.Contains(cond, " OR ") {
		return false
	}
	for _, k := range keys {
		if regexp.MustCompile(`(^|[(\s.])"?` + regexp.QuoteMeta(k) + `"?\s*=`).MatchString(cond) {
			return true
		}
	}
	return false
}

// explain is the plan of every statement recorded, with the reads that
// reach rows of every user. Each statement is planned twice: with its
// recorded arguments (the custom plan) and without them (PostgreSQL 16's
// GENERIC_PLAN, what a prepared statement may switch to after five runs).
// A big table (perUserTables) must be read only through an index condition
// on one of its key columns. A small table may be scanned, as the planner
// reads a page or two faster than an index; there the plan is asked again
// with scans discouraged, and it must then reach the rows through an index
// condition: the statement still finds its rows by key when the table grows.
func explain(t *testing.T, a *api, traced *statements) (string, []string) {
	t.Helper()
	var out strings.Builder
	var scans []string
	keys := slices.Clone(traced.keys)
	if len(keys) < 10 {
		t.Fatalf("only %d statements were recorded", len(keys))
	}
	sort.Strings(keys)
	for _, sql := range keys {
		head := strings.ToUpper(strings.TrimSpace(withoutComments(sql)))
		if !strings.HasPrefix(head, "SELECT") && !strings.HasPrefix(head, "WITH") &&
			!strings.HasPrefix(head, "UPDATE") && !strings.HasPrefix(head, "INSERT") && !strings.HasPrefix(head, "DELETE") {
			continue // SET, transaction control
		}
		one := strings.Join(strings.Fields(withoutComments(sql)), " ")
		fmt.Fprintf(&out, "-- %s\n", one)
		var shown string
		for _, generic := range []bool{false, true} {
			kind := "custom plan"
			args := traced.seen[sql]
			if generic {
				kind, args = "generic plan", nil
			}
			text, root := plan(t, a, sql, args, generic, false)
			var shape strings.Builder
			root.signature(&shape)
			if shape.String() != shown {
				fmt.Fprintf(&out, "-- %s\n%s\n", kind, text)
				shown = shape.String()
			} else {
				fmt.Fprintf(&out, "-- %s: the same\n", kind)
			}
			bad, small := unbounded(root)
			for _, b := range bad {
				scans = append(scans, fmt.Sprintf("%s, %s) in %s", b, kind, one))
			}
			if len(small) == 0 {
				continue
			}
			text, root = plan(t, a, sql, args, generic, true)
			fmt.Fprintf(&out, "-- %s with scans discouraged (%s)\n%s\n", kind, strings.Join(small, ", "), text)
			for _, b := range unindexed(root, small) {
				scans = append(scans, fmt.Sprintf("%s, %s) in %s", b, kind, one))
			}
		}
		out.WriteString("\n")
	}
	return out.String(), scans
}

// keyless are the tables read whole by design: one row per setting.
var keyless = []string{"AppSetting"}

// unbounded are the reads of a plan that reach rows of every user, each as
// "table (how", and the small tables it scanned (to be planned again with
// scans discouraged).
func unbounded(root planNode) (bad, small []string) {
	var reads []planNode
	root.reads(&reads)
	for _, r := range reads {
		if columns, big := perUserTables[r.Relation]; big {
			if r.Type == "Seq Scan" || !bounded(r.cond(), columns) {
				bad = append(bad, fmt.Sprintf("%s (%s", r.Relation, r.Type))
			}
		} else if r.Type != "Seq Scan" && r.cond() == "" && !slices.Contains(keyless, r.Relation) {
			// A whole index walked (for its order) reads every row too.
			bad = append(bad, fmt.Sprintf("%s (%s without a condition", r.Relation, r.Type))
		} else if r.Type == "Seq Scan" && !slices.Contains(small, r.Relation) && !slices.Contains(keyless, r.Relation) {
			small = append(small, r.Relation)
		}
	}
	return bad, small
}

// unindexed are the small tables a plan made with scans discouraged still
// reads whole: no index condition reaches their rows.
func unindexed(root planNode, small []string) (bad []string) {
	var reads []planNode
	root.reads(&reads)
	for _, r := range reads {
		if slices.Contains(small, r.Relation) && (r.Type == "Seq Scan" || r.cond() == "") {
			bad = append(bad, fmt.Sprintf("%s (no index serves it", r.Relation))
		}
	}
	return bad
}

// plan is EXPLAIN of sql, as text and as its root node: with its arguments,
// or as the generic plan; with keyed, sequential scans are discouraged for
// the planner (in a transaction that is rolled back).
func plan(t *testing.T, a *api, sql string, args []any, generic, keyed bool) (string, planNode) {
	t.Helper()
	ctx := context.Background()
	tx, err := a.pool.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if keyed {
		if _, err := tx.Exec(ctx, "SET LOCAL enable_seqscan = off"); err != nil {
			t.Fatal(err)
		}
	}
	options := ""
	if generic {
		options = "GENERIC_PLAN, "
	}
	lines := explainRows(t, tx, "EXPLAIN ("+options+"FORMAT TEXT) "+sql, args)
	var root []struct {
		Plan planNode `json:"Plan"`
	}
	if err := json.Unmarshal([]byte(strings.Join(explainRows(t, tx, "EXPLAIN ("+options+"FORMAT JSON) "+sql, args), "")), &root); err != nil || len(root) != 1 {
		t.Fatalf("explain %q as JSON: %v", sql, err)
	}
	return strings.Join(lines, "\n"), root[0].Plan
}

// explainRows runs an EXPLAIN. Without arguments it goes as one simple
// query, so that the "$n" of a generic plan stay placeholders (pgx would
// ask for their values).
func explainRows(t *testing.T, tx pgx.Tx, sql string, args []any) []string {
	t.Helper()
	if args == nil {
		results, err := tx.Conn().PgConn().Exec(context.Background(), sql).ReadAll()
		if err != nil {
			t.Fatalf("%q: %v", sql, err)
		}
		var lines []string
		for _, r := range results {
			for _, row := range r.Rows {
				lines = append(lines, string(row[0]))
			}
		}
		return lines
	}
	rows, err := tx.Query(context.Background(), sql, args...)
	if err != nil {
		t.Fatalf("%q: %v", sql, err)
	}
	defer rows.Close()
	var lines []string
	for rows.Next() {
		var line string
		if err := rows.Scan(&line); err != nil {
			t.Fatal(err)
		}
		lines = append(lines, line)
	}
	if err := rows.Err(); err != nil {
		t.Fatalf("%q: %v", sql, err)
	}
	return lines
}
