//go:build integration

package httpapi_test

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log/slog"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"net/textproto"
	"net/url"
	"reflect"
	"slices"
	"strconv"
	"strings"
	"sync"
	"testing"
	"time"

	xwebp "golang.org/x/image/webp"

	"lookly/internal/apierr"
	"lookly/internal/dbtest"
	"lookly/internal/golden"
	"lookly/internal/httpapi"
	"lookly/internal/idempotency"
	"lookly/internal/imaging"
	"lookly/internal/storage"
	"lookly/internal/wardrobe"
)

// formPart is one part of an upload form.
type formPart struct {
	name     string
	filename *string // nil: a text field
	typ      string  // the part's Content-Type ("" for none)
	data     []byte
	// disposition, when set, is the part's Content-Disposition as it is.
	disposition string
	// encoding, when set, is the part's Content-Transfer-Encoding.
	encoding string
}

func filePart(filename, typ string, data []byte) formPart {
	return formPart{name: "file", filename: &filename, typ: typ, data: data}
}

func textPart(name, value string) formPart {
	return formPart{name: name, data: []byte(value)}
}

// form builds a multipart body and its Content-Type.
func form(t *testing.T, parts ...formPart) (string, string) {
	t.Helper()
	var b bytes.Buffer
	w := multipart.NewWriter(&b)
	for _, p := range parts {
		h := textproto.MIMEHeader{}
		disposition := fmt.Sprintf(`form-data; name=%q`, p.name)
		if p.filename != nil {
			disposition += fmt.Sprintf(`; filename=%q`, *p.filename)
		}
		if p.disposition != "" {
			disposition = p.disposition
		}
		h.Set("Content-Disposition", disposition)
		if p.typ != "" {
			h.Set("Content-Type", p.typ)
		}
		if p.encoding != "" {
			h.Set("Content-Transfer-Encoding", p.encoding)
		}
		part, err := w.CreatePart(h)
		if err != nil {
			t.Fatal(err)
		}
		if _, err := part.Write(p.data); err != nil {
			t.Fatal(err)
		}
	}
	if err := w.Close(); err != nil {
		t.Fatal(err)
	}
	return b.String(), w.FormDataContentType()
}

// uploadsCall lists the session user's uploads not yet items.
func uploadsCall(m mobileSession) call {
	return call{method: http.MethodGet, path: "/api/v1/wardrobe/uploads", mobile: true, bearer: m.accessToken}
}

// retryCall asks for a failed upload's analysis again.
func retryCall(m mobileSession, id string) call {
	return call{path: "/api/v1/wardrobe/uploads/" + url.PathEscape(id) + "/retry", contract: "/api/v1/wardrobe/uploads/{id}/retry", mobile: true, bearer: m.accessToken}
}

// uploadCall is an upload of the form by the session's user; key is the
// Idempotency-Key ("" for none).
func uploadCall(t *testing.T, m mobileSession, key string, parts ...formPart) call {
	t.Helper()
	body, contentType := form(t, parts...)
	c := call{path: itemsPath, mobile: true, bearer: m.accessToken, body: body, headers: map[string]string{"Content-Type": contentType}}
	if key != "" {
		c.headers["Idempotency-Key"] = key
	}
	return c
}

// picture is a fixture of testdata/.
func picture(t *testing.T, file string) []byte {
	t.Helper()
	return golden.TestdataFile(t, file)
}

const whiteShirt = "vision/e2e-white-shirt.png"

// uploadWorld is a server with one user and counts of what uploads leave.
type uploadWorld struct {
	*api
	m    mobileSession
	user string
	t0   time.Time
}

func newUploadWorld(t *testing.T, o apiOptions) *uploadWorld {
	t.Helper()
	a := newAPI(t, o)
	m := a.mobileRegister(nil)
	// 09:00 UTC tomorrow: a fixed time of day, and never behind the real
	// clock, by which the tokens of users registered later are issued.
	w := &uploadWorld{api: a, m: m, user: a.userID(m.email), t0: time.Now().UTC().Truncate(24 * time.Hour).Add(33 * time.Hour)}
	dbtest.SetClock(t, a.pool, w.t0)
	t.Cleanup(func() { dbtest.SetClock(t, a.pool, time.Time{}) })
	return w
}

func (w *uploadWorld) clock(at time.Time) { dbtest.SetClock(w.t, w.pool, at) }

func (w *uploadWorld) items() int {
	w.t.Helper()
	return query[int](w.api, `SELECT count(*) FROM "WardrobeItem" WHERE "userId" = $1`, w.user)
}

// uploads are the user's uploads not yet items.
func (w *uploadWorld) uploads() int {
	w.t.Helper()
	return query[int](w.api, `SELECT count(*) FROM "WardrobeUpload" WHERE "userId" = $1`, w.user)
}

// analyse runs the analysis job of the accepted upload id, as the worker
// does.
func (a *api) analyse(id string) {
	a.t.Helper()
	if err := a.analyses.Analyse(context.Background(), id, false); err != nil {
		a.t.Fatalf("analyse %s: %v", id, err)
	}
}

func (w *uploadWorld) keys() int {
	w.t.Helper()
	return query[int](w.api, `SELECT count(*) FROM "IdempotencyKey" WHERE "userId" = $1`, w.user)
}

// files are the keys of everything stored.
func (w *uploadWorld) files() []string {
	w.t.Helper()
	var keys []string
	if err := w.images.List(context.Background(), func(o storage.Object) error {
		keys = append(keys, o.Key)
		return nil
	}); err != nil {
		w.t.Fatal(err)
	}
	slices.Sort(keys)
	return keys
}

// uploadsToday is how many uploads count against the user's day at the
// database clock; taking one more to learn it is undone.
func (w *uploadWorld) uploadsLeft(at time.Time) int {
	w.t.Helper()
	hit := wardrobe.DailyUploadHit(w.user, at)
	left := 0
	for {
		d, err := w.limiter.Take(context.Background(), hit)
		if err != nil {
			w.t.Fatal(err)
		}
		if !d.Allowed {
			break
		}
		left++
	}
	for range left {
		if err := w.limiter.Refund(context.Background(), hit); err != nil {
			w.t.Fatal(err)
		}
	}
	return left
}

// nothingLeft checks that a refused upload left nothing behind: entries
// are the user's items and uploads.
func (w *uploadWorld) nothingLeft(what string, entries, files, keys, left int) {
	w.t.Helper()
	if got := w.items() + w.uploads(); got != entries {
		w.t.Errorf("%s: %d items and uploads, want %d", what, got, entries)
	}
	if got := len(w.files()); got != files {
		w.t.Errorf("%s: %d files stored, want %d: %v", what, got, files, w.files())
	}
	if got := w.keys(); got != keys {
		w.t.Errorf("%s: %d idempotency keys, want %d", what, got, keys)
	}
	if got := w.uploadsLeft(w.t0); got != left {
		w.t.Errorf("%s: %d uploads left today, want %d", what, got, left)
	}
}

// An upload is accepted at once: its picture is stored, it holds the day's
// attempt, and its analysis waits in the queue. The analysis turns it into
// the item, under its id, with the detected attributes.
func TestAnUploadIsAcceptedAndItsAnalysisMakesItsItem(t *testing.T) {
	t.Parallel()
	// The links are signed by a clock that stands still, so that the item
	// reads back with the same links however long the test takes.
	signedAt := time.Now()
	w := newUploadWorld(t, apiOptions{now: func() time.Time { return signedAt }})
	data := picture(t, whiteShirt)
	var want golden.VisionDetection
	for _, c := range golden.LoadVision(t).Detections {
		if c.File == whiteShirt {
			want = c.Detection
		}
	}
	const key = "upload-key-0001"
	stamp := w.t0.Format("2006-01-02T15:04:05.000Z")

	got := w.do(uploadCall(t, w.m, key, filePart("e2e-white-shirt.png", "image/png", data)))
	w.is(got, http.StatusAccepted, "")
	if got.header.Get("Idempotent-Replayed") != "" {
		t.Error("a first upload is marked replayed")
	}
	up := got.body["upload"].(map[string]any)
	id := up["id"].(string)
	if up["state"] != "analysing" || up["reason"] != nil || up["message"] != nil || up["createdAt"] != stamp || up["updatedAt"] != stamp {
		t.Errorf("upload %s", got.raw)
	}
	if image := up["image"].(map[string]any); image["id"] != id || image["width"] != float64(512) || image["height"] != float64(512) || image["isPrimary"] != true {
		t.Errorf("upload's image %v", image)
	}

	// The upload's row: the keys of the three stored files, what was
	// uploaded and under which name.
	var row struct {
		StorageKey, DisplayKey, ThumbnailKey, MimeType, Sha256, HintName string
		Width, Height, Bytes                                             int
	}
	if err := w.pool.QueryRow(context.Background(), `SELECT "storageKey","displayKey","thumbnailKey","mimeType","sha256","hintName","width","height","bytes" FROM "WardrobeUpload" WHERE "id" = $1`, id).
		Scan(&row.StorageKey, &row.DisplayKey, &row.ThumbnailKey, &row.MimeType, &row.Sha256, &row.HintName, &row.Width, &row.Height, &row.Bytes); err != nil {
		t.Fatal(err)
	}
	digest := sha256.Sum256(data)
	base := strings.TrimSuffix(row.StorageKey, ".png")
	if !strings.HasPrefix(base, "users/"+w.user+"/") || !storage.ValidKey(row.StorageKey) || row.DisplayKey != base+"_display.webp" || row.ThumbnailKey != base+"_thumb.webp" ||
		row.MimeType != "image/png" || row.Sha256 != hex.EncodeToString(digest[:]) || row.HintName != "e2e-white-shirt.png" || row.Width != 512 || row.Height != 512 || row.Bytes != len(data) {
		t.Errorf("upload row %+v", row)
	}
	if files := w.files(); !slices.Equal(files, []string{row.StorageKey, row.DisplayKey, row.ThumbnailKey}) {
		t.Errorf("stored files %v", files)
	}
	// The answer's links open the variants: WebP, the display at full size
	// (the picture is smaller than 1600), the thumbnail at 400.
	opens := func(what string, a answer, path ...string) {
		t.Helper()
		for name, side := range map[string]int{"url": 512, "thumbnailUrl": 400} {
			link := a.text(append(path, name)...)
			wr := httptestGet(w.api, link)
			if wr.Code != http.StatusOK || wr.Header().Get("Content-Type") != "image/webp" {
				t.Fatalf("%s %s %s: %d %s", what, name, link, wr.Code, wr.Header().Get("Content-Type"))
			}
			cfg, err := xwebp.DecodeConfig(wr.Body)
			if err != nil || cfg.Width != side || cfg.Height != side {
				t.Errorf("%s %s: %dx%d (%v), want %d", what, name, cfg.Width, cfg.Height, err, side)
			}
		}
	}
	opens("the upload", got, "upload", "image")
	if strings.Contains(string(got.raw), row.StorageKey) {
		t.Error("the answer names the master")
	}
	if left := w.uploadsLeft(w.t0); left != wardrobe.DailyUploads-1 {
		t.Errorf("%d uploads left today", left)
	}
	// Its analysis waits in the queue; the upload is listed, and is no item.
	if n := query[int](w.api, `SELECT count(*) FROM river.river_job WHERE "kind" = 'wardrobe_analyse_upload' AND "args"->>'uploadId' = $1`, id); n != 1 {
		t.Errorf("%d analysis jobs", n)
	}
	listed := w.do(uploadsCall(w.m))
	w.is(listed, http.StatusOK, "")
	if uploads := listed.body["uploads"].([]any); len(uploads) != 1 || !reflect.DeepEqual(uploads[0], got.body["upload"]) || listed.body["hasMore"] != false {
		t.Errorf("listed %s", listed.raw)
	}
	w.is(w.do(itemCall(w.m, http.MethodGet, id, nil)), http.StatusNotFound, "NOT_FOUND")
	if n := len(w.do(listCall(w.m, "")).body["items"].([]any)); n != 0 {
		t.Errorf("%d items listed", n)
	}

	w.analyse(id)

	// The item holds what was detected, uncorrected, under the upload's id.
	read := w.do(itemCall(w.m, http.MethodGet, id, nil))
	w.is(read, http.StatusOK, "")
	item := read.body["item"].(map[string]any)
	if item["category"] != "shirt" || item["subcategory"] != "tshirt" || !reflect.DeepEqual(item["colors"], []any{"ivory"}) ||
		item["pattern"] != "solid" || item["wasCorrected"] != false || len(item["correctionLog"].([]any)) != 0 ||
		item["createdAt"] != stamp || item["updatedAt"] != item["createdAt"] {
		t.Errorf("item %s", read.raw)
	}
	confidences, _ := json.Marshal(item["confidences"])
	wantConfidences, _ := json.Marshal(want.Confidence)
	if string(confidences) != string(wantConfidences) {
		t.Errorf("item confidences %s, want %s", confidences, wantConfidences)
	}
	if item["category"] != want.Category || want.Pattern == nil || item["pattern"] != *want.Pattern {
		t.Errorf("item %v, the mock's detection %+v", item, want)
	}
	// The row, as the Next.js API wrote it.
	stored := w.storedItem(id)
	wantRow := map[string]any{
		"userId": w.user, "colors": `["ivory"]`, "season": `["spring","summer"]`, "correctionLog": "[]", "wasCorrected": false,
		"confidences":      `{"category":0.42,"subcategory":0.15,"color":0.94,"pattern":0.78,"material":0.34,"style":0.38,"season":0.36,"sleeveLength":0.12,"fit":0.13,"formality":0.29,"gender":0.18}`,
		"analysisProvider": "mock", "analysisModel": "mock-vision", "analysisVersion": "mock", "analyzedAt": w.t0.Format("2006-01-02T15:04:05"),
		"analysisRawConfidences": nil, "createdAt": w.t0.Format("2006-01-02T15:04:05"), "updatedAt": w.t0.Format("2006-01-02T15:04:05"),
		"material": "cotton", "sleeveLength": "long", "fit": "regular", "style": "minimal", "gender": "unisex", "formality": "smart_casual",
	}
	for column, value := range wantRow {
		if !reflect.DeepEqual(stored[column], value) {
			t.Errorf("stored %s: %v, want %v", column, stored[column], value)
		}
	}
	// One image row: the upload's three files, what was uploaded.
	var img struct {
		StorageKey, DisplayKey, ThumbnailKey, MimeType, Sha256 string
		Width, Height, Bytes                                   int
		IsPrimary                                              bool
	}
	if err := w.pool.QueryRow(context.Background(), `SELECT "storageKey","displayKey","thumbnailKey","mimeType","sha256","width","height","bytes","isPrimary" FROM "WardrobeImage" WHERE "wardrobeItemId" = $1`, id).
		Scan(&img.StorageKey, &img.DisplayKey, &img.ThumbnailKey, &img.MimeType, &img.Sha256, &img.Width, &img.Height, &img.Bytes, &img.IsPrimary); err != nil {
		t.Fatal(err)
	}
	if img.StorageKey != row.StorageKey || img.DisplayKey != row.DisplayKey || img.ThumbnailKey != row.ThumbnailKey || img.MimeType != row.MimeType ||
		img.Sha256 != row.Sha256 || img.Width != 512 || img.Height != 512 || img.Bytes != len(data) || !img.IsPrimary {
		t.Errorf("image row %+v", img)
	}
	if files := w.files(); len(files) != 3 {
		t.Errorf("stored files %v", files)
	}
	opens("the item", read, "item", "primaryImage")
	if w.uploads() != 0 || len(w.do(uploadsCall(w.m)).body["uploads"].([]any)) != 0 {
		t.Errorf("%d uploads left", w.uploads())
	}

	// A retry of the request answers the item it became.
	again := w.do(uploadCall(t, w.m, key, filePart("e2e-white-shirt.png", "image/png", data)))
	w.is(again, http.StatusAccepted, "")
	if again.header.Get("Idempotent-Replayed") != "true" || again.text("upload", "id") != id || again.text("upload", "state") != "done" ||
		again.text("upload", "image", "id") != item["primaryImage"].(map[string]any)["id"] {
		t.Errorf("the retry: %s", again.raw)
	}
	opens("the retry", again, "upload", "image")
	if left := w.uploadsLeft(w.t0); left != wardrobe.DailyUploads-1 {
		t.Errorf("%d uploads left today", left)
	}
}

func httptestGet(a *api, link string) *httptest.ResponseRecorder {
	a.t.Helper()
	w := httptest.NewRecorder()
	a.handler.ServeHTTP(w, httptest.NewRequest(http.MethodGet, "http://app.example.uz"+link, nil))
	return w
}

// The name the mock reads is the form's "filename" when it has one, and the
// file's own name otherwise; the declared type may be any of the image types.
func TestUploadFileNamesAndDeclaredTypes(t *testing.T) {
	t.Parallel()
	w := newUploadWorld(t, apiOptions{})
	data := picture(t, whiteShirt)
	for name, c := range map[string]struct {
		parts    []formPart
		category string
	}{
		"the file's name":              {[]formPart{filePart("blue-jeans.png", "image/png", data)}, "pants"},
		"the filename field":           {[]formPart{filePart("blue-jeans.png", "image/png", data), textPart("filename", "kurtka.jpg")}, "outerwear"},
		"the field before the file":    {[]formPart{textPart("filename", "sumka"), filePart("blue-jeans.png", "image/png", data)}, "bag"},
		"an empty filename field":      {[]formPart{filePart("dress.png", "image/png", data), textPart("filename", "")}, "dress"},
		"the first of repeated fields": {[]formPart{filePart("x.png", "image/png", data), textPart("filename", "boots"), textPart("filename", "dress")}, "shoes"},
		"a first filename that is a file": {[]formPart{
			{name: "filename", filename: ptr("dress.png"), typ: "image/png", data: []byte("x")}, filePart("boots.png", "image/png", data), textPart("filename", "sumka"),
		}, "shoes"},
		"no hint":                    {[]formPart{filePart("IMG_0001.png", "image/png", data)}, "shirt"},
		"declared in upper case":     {[]formPart{filePart("shoe.png", "IMAGE/PNG", data)}, "shoes"},
		"declared as another image":  {[]formPart{filePart("shoe.png", "image/jpg", data)}, "shoes"},
		"declared as WebP":           {[]formPart{filePart("shoe.png", " image/webp ", data)}, "shoes"},
		"only the first file counts": {[]formPart{filePart("watch.png", "image/png", data), filePart("dress.png", "image/png", []byte("not a picture"))}, "accessory"},
		"files under other names":    {[]formPart{{name: "other", filename: ptr("dress.png"), typ: "image/png", data: []byte("x")}, filePart("polo.png", "image/png", data)}, "shirt"},
	} {
		got := w.do(uploadCall(t, w.m, "", c.parts...))
		w.is(got, http.StatusAccepted, "")
		id := got.text("upload", "id")
		// Whatever it was declared as, the master is what the bytes are.
		if key := query[string](w.api, `SELECT "storageKey" FROM "WardrobeUpload" WHERE "id" = $1`, id); !strings.HasSuffix(key, ".png") {
			t.Errorf("%s: master %s", name, key)
		}
		w.analyse(id)
		if category := query[string](w.api, `SELECT "category" FROM "WardrobeItem" WHERE "id" = $1`, id); category != c.category {
			t.Errorf("%s: category %s, want %s", name, category, c.category)
		}
	}
}

func TestUploadKeepsTheMastersFormatAndTurnsThePictureUpright(t *testing.T) {
	t.Parallel()
	w := newUploadWorld(t, apiOptions{})
	for file, want := range map[string]struct {
		ext, mime     string
		width, height int
	}{
		"images/orientation-6.jpg":  {".jpg", "image/jpeg", 400, 300},
		"images/orientation-1.jpg":  {".jpg", "image/jpeg", 300, 400},
		"images/marked.png":         {".png", "image/png", 300, 400},
		"vision/lossless-navy.webp": {".png", "image/png", 300, 300},
	} {
		got := w.do(uploadCall(t, w.m, "", filePart("x", "image/jpeg", picture(t, file))))
		w.is(got, http.StatusAccepted, "")
		var key, mimeType string
		var width, height int
		if err := w.pool.QueryRow(context.Background(), `SELECT "storageKey","mimeType","width","height" FROM "WardrobeUpload" WHERE "id" = $1`, got.text("upload", "id")).
			Scan(&key, &mimeType, &width, &height); err != nil {
			t.Fatal(err)
		}
		if !strings.HasSuffix(key, want.ext) || mimeType != want.mime || width != want.width || height != want.height {
			t.Errorf("%s: %s %s %dx%d, want %+v", file, key, mimeType, width, height, want)
		}
		image := got.body["upload"].(map[string]any)["image"].(map[string]any)
		if image["width"] != float64(want.width) || image["height"] != float64(want.height) {
			t.Errorf("%s: answered %vx%v", file, image["width"], image["height"])
		}
	}
}

// Every refusal leaves nothing behind: no upload, no file, no key. The attempt
// is not counted against the day either, but for a picture whose header
// passed and whose pixels could not be read: that one took a processing
// slot.
func TestUploadRefusalsStoreNothing(t *testing.T) {
	t.Parallel()
	w := newUploadWorld(t, apiOptions{})
	good := picture(t, whiteShirt)
	const key = "upload-key-0001"
	huge := make([]byte, httpapi.MaxImageBytes+1)
	atLimit := make([]byte, httpapi.MaxImageBytes)
	overBody := strings.Repeat("x", httpapi.UploadBodyLimit+1)

	type refusal struct {
		name    string
		call    call
		status  int
		code    string
		message string // "" when the code's own
		// counted: the attempt stays counted against the day (it took a
		// processing slot).
		counted bool
	}
	with := func(c call, change func(*call)) call {
		c.headers = map[string]string{"Content-Type": c.headers["Content-Type"], "Idempotency-Key": c.headers["Idempotency-Key"]}
		if c.headers["Idempotency-Key"] == "" {
			delete(c.headers, "Idempotency-Key")
		}
		change(&c)
		return c
	}
	valid := uploadCall(t, w.m, key, filePart("shirt.png", "image/png", good))
	cases := []refusal{
		{"a malformed key", with(valid, func(c *call) { c.headers["Idempotency-Key"] = "short" }), 400, "VALIDATION_ERROR", "Idempotency-Key: 8–128 ta belgi (A-Z, a-z, 0-9, _ yoki -)", false},
		{"a malformed key before the form's type", with(valid, func(c *call) {
			c.headers["Idempotency-Key"] = "has space in it"
			c.headers["Content-Type"] = "application/json"
		}), 400, "VALIDATION_ERROR", "", false},
		{"no declared length", with(valid, func(c *call) { c.body = io.NopCloser(strings.NewReader(c.body.(string))) }), 413, "PAYLOAD_TOO_LARGE", "So‘rov hajmi ko‘rsatilmagan", false},
		{"a request over 10 MB", with(valid, func(c *call) { c.body = overBody }), 413, "PAYLOAD_TOO_LARGE", "So‘rov hajmi juda katta", false},
		{"the length before the type", with(valid, func(c *call) { c.body = overBody; c.headers["Content-Type"] = "text/plain" }), 413, "PAYLOAD_TOO_LARGE", "", false},
		{"not a form", with(valid, func(c *call) { c.headers["Content-Type"] = "application/json"; c.body = `{}` }), 415, "UNSUPPORTED_MEDIA_TYPE", "multipart/form-data kutilgan", false},
		{"no type at all", with(valid, func(c *call) { delete(c.headers, "Content-Type") }), 415, "UNSUPPORTED_MEDIA_TYPE", "multipart/form-data kutilgan", false},
		{"a form without a boundary", with(valid, func(c *call) { c.headers["Content-Type"] = "multipart/form-data" }), 400, "BAD_REQUEST", "Yaroqsiz forma ma’lumotlari", false},
		{"a type that only starts as a form's", with(valid, func(c *call) {
			c.headers["Content-Type"] = strings.Replace(c.headers["Content-Type"], "multipart/form-data", "multipart/form-data-like", 1)
		}), 400, "BAD_REQUEST", "Yaroqsiz forma ma’lumotlari", false},
		{"a part without a name", uploadCall(t, w.m, key, filePart("shirt.png", "image/png", good), formPart{disposition: "form-data", data: []byte("x")}), 400, "BAD_REQUEST", "Yaroqsiz forma ma’lumotlari", false},
		{"a part that is no form data", uploadCall(t, w.m, key, formPart{disposition: `attachment; name="file"; filename="shirt.png"`, typ: "image/png", data: good}), 400, "BAD_REQUEST", "Yaroqsiz forma ma’lumotlari", false},
		{"a form that breaks off", with(valid, func(c *call) { c.body = c.body.(string)[:200] }), 400, "BAD_REQUEST", "Yaroqsiz forma ma’lumotlari", false},
		{"a body that is no form", with(valid, func(c *call) { c.body = "hello" }), 400, "BAD_REQUEST", "Yaroqsiz forma ma’lumotlari", false},
		{"no file", uploadCall(t, w.m, key, textPart("filename", "shirt.png")), 400, "BAD_REQUEST", "Rasm fayli topilmadi", false},
		{"an empty form", uploadCall(t, w.m, key), 400, "BAD_REQUEST", "Rasm fayli topilmadi", false},
		{"the file as text", uploadCall(t, w.m, key, textPart("file", string(good))), 400, "BAD_REQUEST", "Rasm fayli topilmadi", false},
		{"text named file before the file", uploadCall(t, w.m, key, textPart("file", "x"), filePart("shirt.png", "image/png", good)), 400, "BAD_REQUEST", "Rasm fayli topilmadi", false},
		{"a file under another name", uploadCall(t, w.m, key, formPart{name: "image", filename: ptr("shirt.png"), typ: "image/png", data: good}), 400, "BAD_REQUEST", "Rasm fayli topilmadi", false},
		{"declared as text", uploadCall(t, w.m, key, filePart("shirt.png", "text/plain", good)), 415, "UNSUPPORTED_IMAGE_FORMAT", "", false},
		{"declared as nothing", uploadCall(t, w.m, key, filePart("shirt.png", "", good)), 415, "UNSUPPORTED_IMAGE_FORMAT", "", false},
		{"declared as HEIC", uploadCall(t, w.m, key, filePart("shirt.heic", "image/heic", good)), 415, "UNSUPPORTED_IMAGE_FORMAT", "", false},
		{"declared with a parameter", uploadCall(t, w.m, key, filePart("shirt.png", "image/png; charset=binary", good)), 415, "UNSUPPORTED_IMAGE_FORMAT", "", false},
		{"the declared type before the size", uploadCall(t, w.m, key, filePart("shirt.png", "text/plain", huge)), 415, "UNSUPPORTED_IMAGE_FORMAT", "", false},
		{"a picture over 8 MB", uploadCall(t, w.m, key, filePart("shirt.png", "image/png", huge)), 413, "PAYLOAD_TOO_LARGE", "Rasm hajmi 8 MB dan oshmasligi kerak", false},
		{"8 MB that are no picture", uploadCall(t, w.m, key, filePart("shirt.png", "image/png", atLimit)), 422, "INVALID_IMAGE", "", false},
		{"HEIC bytes declared as JPEG", uploadCall(t, w.m, key, filePart("shirt.jpg", "image/jpeg", picture(t, "images/heic-brand.bin"))), 415, "UNSUPPORTED_IMAGE_FORMAT", "", false},
		{"a GIF declared as PNG", uploadCall(t, w.m, key, filePart("shirt.png", "image/png", picture(t, "images/picture.gif"))), 415, "UNSUPPORTED_IMAGE_FORMAT", "", false},
		{"bytes that are no picture", uploadCall(t, w.m, key, filePart("shirt.png", "image/png", picture(t, "images/garbage.bin"))), 422, "INVALID_IMAGE", "", false},
		{"a picture cut short", uploadCall(t, w.m, key, filePart("shirt.jpg", "image/jpeg", picture(t, "images/truncated.jpg"))), 422, "INVALID_IMAGE", "", true},
		{"an empty file", uploadCall(t, w.m, key, filePart("shirt.png", "image/png", nil)), 422, "INVALID_IMAGE", "", false},
		{"a picture too small", uploadCall(t, w.m, key, filePart("shirt.png", "image/png", picture(t, "images/tiny.png"))), 422, "IMAGE_DIMENSIONS", "", false},
	}
	left := wardrobe.DailyUploads
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			got := w.do(c.call)
			w.is(got, c.status, apierr.Code(c.code))
			if c.message != "" && got.text("error") != c.message {
				t.Errorf("message %q, want %q", got.text("error"), c.message)
			}
			if got.header.Get("Retry-After") != "" {
				t.Errorf("Retry-After %q", got.header.Get("Retry-After"))
			}
			if c.counted {
				left--
			}
			w.nothingLeft(c.name, 0, 0, 0, left)
		})
	}

	// Who the caller is comes before anything about the upload.
	worst := with(valid, func(c *call) {
		c.headers["Idempotency-Key"] = "short"
		c.headers["Content-Type"] = "text/plain"
		c.body = overBody
	})
	anonymous := worst
	anonymous.bearer = ""
	w.is(w.do(anonymous), http.StatusUnauthorized, "UNAUTHORIZED")
	w.exec(`UPDATE "LegalConsent" SET "version" = $2 WHERE "userId" = $1`, w.user, outdatedVersion)
	w.is(w.do(worst), http.StatusForbidden, "CONSENT_REQUIRED")
	w.is(w.do(valid), http.StatusForbidden, "CONSENT_REQUIRED")
	w.nothingLeft("without consent", 0, 0, 0, left)

	// After all that, the key is free and the picture uploads.
	w.exec(`DELETE FROM "LegalConsent" WHERE "userId" = $1`, w.user)
	a2 := w.mobileRegister(nil)
	fresh := uploadCall(t, a2, key, filePart("shirt.png", "image/png", good))
	w.is(w.do(fresh), http.StatusAccepted, "")
}

// A retry with the same key and the same request answers with the upload
// the first one accepted, and accepts nothing; once analysed, with the item
// it became.
func TestUploadIdempotency(t *testing.T) {
	t.Parallel()
	w := newUploadWorld(t, apiOptions{})
	good, other := picture(t, whiteShirt), picture(t, "vision/e2e-blue-jeans.png")
	const key = "upload-key-0001"
	request := func(key string, parts ...formPart) call { return uploadCall(t, w.m, key, parts...) }
	shirt := []formPart{filePart("white-shirt.png", "image/png", good), textPart("filename", "white-shirt.png")}

	first := w.do(request(key, shirt...))
	w.is(first, http.StatusAccepted, "")
	id := first.text("upload", "id")

	for name, c := range map[string]call{
		"the same request":         request(key, shirt...),
		"its fields reordered":     request(key, shirt[1], shirt[0]),
		"the key with white space": request(" "+key+"\t", shirt...),
	} {
		again := w.do(c)
		w.is(again, http.StatusAccepted, "")
		if again.header.Get("Idempotent-Replayed") != "true" || again.text("upload", "id") != id || again.text("upload", "state") != "analysing" ||
			again.text("upload", "createdAt") != first.text("upload", "createdAt") {
			t.Errorf("%s: replayed %q, upload %s", name, again.header.Get("Idempotent-Replayed"), again.raw)
		}
	}
	// One upload, one set of files, one upload counted.
	w.nothingLeft("after replays", 1, 3, 1, wardrobe.DailyUploads-1)

	// Another request under the key: refused, whatever differs.
	for name, c := range map[string]call{
		"another picture":     request(key, filePart("white-shirt.png", "image/png", other), shirt[1]),
		"another file name":   request(key, filePart("shirt.png", "image/png", good), shirt[1]),
		"another field value": request(key, shirt[0], textPart("filename", "jeans.png")),
		"a field more":        request(key, shirt[0], shirt[1], textPart("note", "x")),
		"a field less":        request(key, shirt[0]),
	} {
		got := w.do(c)
		w.is(got, http.StatusConflict, "IDEMPOTENCY_KEY_MISMATCH")
		if got.header.Get("Retry-After") != "" {
			t.Errorf("%s: Retry-After %q", name, got.header.Get("Retry-After"))
		}
	}
	// The same request under another key, or without one, is a new upload.
	w.is(w.do(request("upload-key-0002", shirt...)), http.StatusAccepted, "")
	w.is(w.do(request("", shirt...)), http.StatusAccepted, "")
	w.nothingLeft("after new uploads", 3, 9, 2, wardrobe.DailyUploads-3)

	// Analysed, a replay answers with the item it became, corrected or not.
	w.analyse(id)
	w.is(w.do(itemCall(w.m, http.MethodPatch, id, map[string]any{"category": "pants", "subcategory": "jeans", "colors": []string{"blue"}})), http.StatusOK, "")
	corrected := w.do(request(key, shirt...))
	w.is(corrected, http.StatusAccepted, "")
	if corrected.header.Get("Idempotent-Replayed") != "true" || corrected.text("upload", "id") != id || corrected.text("upload", "state") != "done" {
		t.Errorf("replay after a correction: %s", corrected.raw)
	}
	w.nothingLeft("after the analysis", 3, 9, 2, wardrobe.DailyUploads-3)

	// Once the item is deleted, the key answers that it is gone.
	w.is(w.do(itemCall(w.m, http.MethodDelete, id, nil)), http.StatusOK, "")
	gone := w.do(request(key, shirt...))
	w.is(gone, http.StatusNotFound, "NOT_FOUND")
	if gone.text("error") != "Bu so‘rov bilan yuklangan rasm o‘chirilgan" {
		t.Errorf("message %q", gone.text("error"))
	}
	// Another user's key of the same name is their own.
	theirs := w.mobileRegister(nil)
	w.is(w.do(uploadCall(t, theirs, key, shirt...)), http.StatusAccepted, "")
}

func TestUploadWhileTheSameRequestRunsWaitsAndACrashedOneIsTakenOver(t *testing.T) {
	t.Parallel()
	w := newUploadWorld(t, apiOptions{})
	good := picture(t, whiteShirt)
	const key = "upload-key-0001"
	parts := []formPart{filePart("white-shirt.png", "image/png", good)}
	hash := idempotency.MultipartHash(good, "white-shirt.png", map[string]string{})
	// A request with the key started a minute ago and has not finished.
	w.exec(`INSERT INTO "IdempotencyKey" ("id","userId","route","key","requestHash","status","createdAt","expiresAt")
		VALUES ('ik1', $1, $2, $3, $4, 'in_progress', $5, $6)`, w.user, wardrobe.UploadRoute, key, hash, w.t0.Add(-time.Minute), w.t0.Add(24*time.Hour-time.Minute))

	got := w.do(uploadCall(t, w.m, key, parts...))
	w.is(got, http.StatusConflict, "IDEMPOTENCY_IN_PROGRESS")
	if got.header.Get("Retry-After") != "5" {
		t.Errorf("Retry-After %q", got.header.Get("Retry-After"))
	}
	w.nothingLeft("while in progress", 0, 0, 1, wardrobe.DailyUploads)
	// Another request under it is told so even while it runs.
	w.is(w.do(uploadCall(t, w.m, key, filePart("other.png", "image/png", good))), http.StatusConflict, "IDEMPOTENCY_KEY_MISMATCH")

	// Five minutes after it started it is taken for crashed.
	w.clock(w.t0.Add(4 * time.Minute))
	done := w.do(uploadCall(t, w.m, key, parts...))
	w.is(done, http.StatusAccepted, "")
	var status, resource string
	if err := w.pool.QueryRow(context.Background(), `SELECT "status","resourceId" FROM "IdempotencyKey" WHERE "id" = 'ik1'`).Scan(&status, &resource); err != nil {
		t.Fatal(err)
	}
	if status != "completed" || resource != done.text("upload", "id") || done.header.Get("Idempotent-Replayed") != "" {
		t.Errorf("after the takeover: %s %s, replayed %q", status, resource, done.header.Get("Idempotent-Replayed"))
	}
	// And from then on it replays.
	again := w.do(uploadCall(t, w.m, key, parts...))
	if again.header.Get("Idempotent-Replayed") != "true" || again.text("upload", "id") != resource {
		t.Errorf("replay after the takeover: %s", again.raw)
	}
}

// A refused upload forgets its key: the retry with a picture that is one
// runs, although its content differs.
func TestUploadRefusalReleasesTheKey(t *testing.T) {
	t.Parallel()
	w := newUploadWorld(t, apiOptions{})
	const key = "upload-key-0001"
	w.is(w.do(uploadCall(t, w.m, key, filePart("shirt.png", "image/png", picture(t, "images/garbage.bin")))), http.StatusUnprocessableEntity, "INVALID_IMAGE")
	w.nothingLeft("after the refusal", 0, 0, 0, wardrobe.DailyUploads)
	got := w.do(uploadCall(t, w.m, key, filePart("shirt.png", "image/png", picture(t, whiteShirt))))
	w.is(got, http.StatusAccepted, "")
	if got.header.Get("Idempotent-Replayed") != "" {
		t.Error("marked replayed")
	}
}

// The limits are the owner's decision of 2026-11-26: a change of either is
// a decision, not a refactoring.
func TestTheUploadLimitsAreTheOwnersDecision(t *testing.T) {
	t.Parallel()
	if wardrobe.DailyUploads != 100 || wardrobe.MaxItems != 1000 {
		t.Fatalf("%d uploads a day, %d items", wardrobe.DailyUploads, wardrobe.MaxItems)
	}
}

// A hundred uploads a day of Uzbekistan time; the day turns at 19:00 UTC.
func TestUploadDailyLimit(t *testing.T) {
	t.Parallel()
	w := newUploadWorld(t, apiOptions{})
	good := picture(t, whiteShirt)
	upload := func(m mobileSession, key string) answer {
		return w.do(uploadCall(t, m, key, filePart("shirt.png", "image/png", good)))
	}
	// 23:59:30 in Tashkent, with 98 uploads behind.
	day := w.t0.Truncate(24 * time.Hour)
	at := day.Add(18*time.Hour + 59*time.Minute + 30*time.Second)
	// The 98 were made in the afternoon; they count all day.
	afternoon := day.Add(10 * time.Hour)
	w.clock(afternoon)
	for range wardrobe.DailyUploads - 2 {
		if d, err := w.limiter.Take(context.Background(), wardrobe.DailyUploadHit(w.user, afternoon)); err != nil || !d.Allowed {
			t.Fatal(d, err)
		}
	}
	w.clock(at)
	const key = "upload-key-0099"
	w.is(upload(w.m, key), http.StatusAccepted, "") // the 99th
	// A refused picture is not one of the hundred.
	w.is(w.do(uploadCall(t, w.m, "", filePart("shirt.png", "image/png", picture(t, "images/garbage.bin")))), http.StatusUnprocessableEntity, "INVALID_IMAGE")
	w.is(upload(w.m, ""), http.StatusAccepted, "") // the 100th

	refused := upload(w.m, "upload-key-0101")
	w.is(refused, http.StatusTooManyRequests, "AI_QUOTA_EXCEEDED")
	if refused.text("error") != "Bugun 100 ta rasm yukladingiz. Limit Toshkent vaqti bilan yarim tunda yangilanadi." || refused.header.Get("Retry-After") != "30" {
		t.Errorf("refusal %s, Retry-After %q", refused.raw, refused.header.Get("Retry-After"))
	}
	if w.uploads() != 2 || len(w.files()) != 6 || w.keys() != 1 {
		t.Errorf("after the refusal: %d uploads, %d files, %d keys", w.uploads(), len(w.files()), w.keys())
	}
	// What the picture is comes before the limit: at the limit, a file we
	// do not take is told so, not to come back tomorrow.
	for file, code := range map[string]apierr.Code{"images/heic-brand.bin": "UNSUPPORTED_IMAGE_FORMAT", "images/tiny.png": "IMAGE_DIMENSIONS", "images/garbage.bin": "INVALID_IMAGE"} {
		got := w.do(uploadCall(t, w.m, "", filePart("shirt.png", "image/png", picture(t, file))))
		if got.status == http.StatusTooManyRequests || got.text("code") != string(code) {
			t.Errorf("%s at the limit: %s", file, got.raw)
		}
	}
	// A replay is not an upload: it is answered at the limit too.
	replay := upload(w.m, key)
	w.is(replay, http.StatusAccepted, "")
	if replay.header.Get("Idempotent-Replayed") != "true" {
		t.Error("the replay at the limit is not marked")
	}
	// Another user has their own day.
	other := w.mobileRegister(nil)
	w.is(upload(other, ""), http.StatusAccepted, "")

	// The last millisecond of the day: still refused, a second to wait.
	w.clock(day.Add(19*time.Hour - time.Millisecond))
	last := upload(w.m, "")
	w.is(last, http.StatusTooManyRequests, "AI_QUOTA_EXCEEDED")
	if last.header.Get("Retry-After") != "1" {
		t.Errorf("Retry-After %q", last.header.Get("Retry-After"))
	}
	// Midnight in Tashkent: a new day.
	w.clock(day.Add(19 * time.Hour))
	w.is(upload(w.m, "upload-key-0101"), http.StatusAccepted, "")
}

// A wardrobe holds a thousand items.
func TestUploadIntoAFullWardrobe(t *testing.T) {
	t.Parallel()
	w := newUploadWorld(t, apiOptions{})
	good := picture(t, whiteShirt)
	w.exec(`INSERT INTO "WardrobeItem" ("id","userId","category","updatedAt")
		SELECT 'cfull' || n, $1, 'shirt', now() FROM generate_series(1, $2::int) n`, w.user, wardrobe.MaxItems-1)
	upload := func(key string) answer {
		return w.do(uploadCall(t, w.m, key, filePart("shirt.png", "image/png", good)))
	}
	w.is(upload(""), http.StatusAccepted, "") // the thousandth

	full := upload("upload-key-0001")
	w.is(full, http.StatusBadRequest, "VALIDATION_ERROR")
	if full.text("error") != "Garderobingizda 1000 ta kiyim bor. Yangisini qo‘shish uchun avval keraksizlarini o‘chiring." || full.header.Get("Retry-After") != "" {
		t.Errorf("refusal %s", full.raw)
	}
	w.nothingLeft("a full wardrobe", wardrobe.MaxItems, 3, 0, wardrobe.DailyUploads-1)
	// Another user's wardrobe is their own.
	other := w.mobileRegister(nil)
	w.is(w.do(uploadCall(t, other, "", filePart("shirt.png", "image/png", good))), http.StatusAccepted, "")

	// One item less, and there is room again, for the same key too.
	w.is(w.do(itemCall(w.m, http.MethodDelete, "cfull1", nil)), http.StatusOK, "")
	w.is(upload("upload-key-0001"), http.StatusAccepted, "")
	if w.items()+w.uploads() != wardrobe.MaxItems {
		t.Errorf("%d items, %d uploads", w.items(), w.uploads())
	}
}

// An upload not yet an item holds its place in the wardrobe: it may become
// one, and a thousand items plus uploads is the limit.
func TestAnUploadHoldsAPlaceInTheWardrobe(t *testing.T) {
	t.Parallel()
	w := newUploadWorld(t, apiOptions{})
	good := picture(t, whiteShirt)
	w.exec(`INSERT INTO "WardrobeItem" ("id","userId","category","updatedAt")
		SELECT 'cfull' || n, $1, 'shirt', now() FROM generate_series(1, $2::int) n`, w.user, wardrobe.MaxItems-1)
	w.exec(`INSERT INTO "WardrobeUpload" ("id","userId","state","storageKey","displayKey","thumbnailKey","width","height","mimeType","bytes","sha256","sample","hintName")
		VALUES ('cupload1', $1, 'analysing', 'k/master', 'k/display', 'k/thumb', 1200, 1600, 'image/webp', 1000, 'abc', decode(repeat('00', 3072), 'hex'), 'shirt.jpg')`, w.user)
	full := w.do(uploadCall(t, w.m, "", filePart("shirt.png", "image/png", good)))
	w.is(full, http.StatusBadRequest, "VALIDATION_ERROR")
	if full.text("error") != "Garderobingizda 1000 ta kiyim bor. Yangisini qo‘shish uchun avval keraksizlarini o‘chiring." {
		t.Errorf("refusal %s", full.raw)
	}
	if w.items() != wardrobe.MaxItems-1 {
		t.Errorf("%d items", w.items())
	}
	// The upload gone, its place is free again.
	w.exec(`DELETE FROM "WardrobeUpload" WHERE "id" = 'cupload1'`)
	w.is(w.do(uploadCall(t, w.m, "", filePart("shirt.png", "image/png", good))), http.StatusAccepted, "")
}

// Uploads at the same time into the last free place: one gets it.
func TestConcurrentUploadsDoNotOverfillAWardrobe(t *testing.T) {
	t.Parallel()
	w := newUploadWorld(t, apiOptions{})
	good := picture(t, whiteShirt)
	w.exec(`INSERT INTO "WardrobeItem" ("id","userId","category","updatedAt")
		SELECT 'cfull' || n, $1, 'shirt', now() FROM generate_series(1, $2::int) n`, w.user, wardrobe.MaxItems-1)
	// More at a time than the API lets one user send: the use case itself.
	uploads := wardrobe.NewUploads(wardrobe.UploadsConfig{
		Pool: w.pool, Images: w.images, Processor: w.processor, Analyzer: w.analyzer, Limiter: w.limiter, Keys: idempotency.New(w.pool), Queue: w.analysisQueue, Log: slog.New(slog.DiscardHandler),
	})
	const n = 5
	var wg sync.WaitGroup
	outcomes := make([]string, n)
	for i := range n {
		wg.Add(1)
		go func() {
			defer wg.Done()
			_, err := uploads.Create(context.Background(), wardrobe.Upload{UserID: w.user, File: good, FileName: "shirt.png", HintName: "shirt.png", Fields: map[string]string{}})
			switch {
			case err == nil:
				outcomes[i] = "created"
			case errors.Is(err, wardrobe.ErrWardrobeFull):
				outcomes[i] = "full"
			default:
				outcomes[i] = err.Error()
			}
		}()
	}
	wg.Wait()
	slices.Sort(outcomes)
	if !slices.Equal(outcomes, []string{"created", "full", "full", "full", "full"}) {
		t.Errorf("outcomes %v", outcomes)
	}
	// Through the API the full wardrobe is a refusal, not a failure.
	w.is(w.do(uploadCall(t, w.m, "", filePart("shirt.png", "image/png", good))), http.StatusBadRequest, "VALIDATION_ERROR")
	// One item more, its three files only, and one upload counted.
	w.nothingLeft("after the race", wardrobe.MaxItems, 3, 0, wardrobe.DailyUploads-1)
}

// failingPuts is a store whose nth write fails.
type failingPuts struct {
	storage.Store
	mu     sync.Mutex
	puts   int
	failAt int
}

func (s *failingPuts) Put(ctx context.Context, key string, data []byte) error {
	s.mu.Lock()
	s.puts++
	fail := s.puts == s.failAt
	s.mu.Unlock()
	if fail {
		return errors.New("the disk is full")
	}
	return s.Store.Put(ctx, key, data)
}

// A failure half way removes what was stored before it.
func TestUploadThatCannotBeStoredLeavesNothing(t *testing.T) {
	t.Parallel()
	for failAt := 1; failAt <= 3; failAt++ {
		local, err := storage.NewLocal(t.TempDir())
		if err != nil {
			t.Fatal(err)
		}
		w := newUploadWorld(t, apiOptions{images: &failingPuts{Store: local, failAt: failAt}})
		const key = "upload-key-0001"
		got := w.do(uploadCall(t, w.m, key, filePart("shirt.png", "image/png", picture(t, whiteShirt))))
		w.is(got, http.StatusInternalServerError, "INTERNAL")
		if strings.Contains(string(got.raw), "disk") || !strings.Contains(w.logs(), "the disk is full") {
			t.Errorf("write %d: answer %s", failAt, got.raw)
		}
		w.nothingLeft("write "+strconv.Itoa(failAt)+" failed", 0, 0, 0, wardrobe.DailyUploads)
		// The retry, with the same key, goes through.
		w.is(w.do(uploadCall(t, w.m, key, filePart("shirt.png", "image/png", picture(t, whiteShirt)))), http.StatusAccepted, "")
	}
}

// When every processing slot stays busy for the whole of the request's
// time, the upload ends with nothing stored and nothing counted.
func TestUploadThatCannotBeProcessedInTimeLeavesNothing(t *testing.T) {
	t.Parallel()
	processor := imaging.NewProcessor(1)
	w := newUploadWorld(t, apiOptions{processor: processor})
	release := processor.Hold()
	defer release()
	// The time runs out while the upload waits for the slot: the 300 ms start
	// there, not before the database steps ahead of it (a busy CI machine
	// can spend that long on them, and the error is then theirs).
	uploads := wardrobe.NewUploads(wardrobe.UploadsConfig{
		Pool: w.pool, Images: w.images, Processor: slotDeadline{processor, 300 * time.Millisecond}, Analyzer: w.analyzer, Limiter: w.limiter, Keys: idempotency.New(w.pool), Queue: w.analysisQueue, Log: slog.New(slog.DiscardHandler),
	})
	ctx, cancel := context.WithTimeout(context.Background(), time.Minute)
	defer cancel()
	_, err := uploads.Create(ctx, wardrobe.Upload{UserID: w.user, File: picture(t, whiteShirt), FileName: "shirt.png", HintName: "shirt.png", Fields: map[string]string{}, IdempotencyKey: "upload-key-0001"})
	if !errors.Is(err, imaging.ErrBusy) || !errors.Is(err, context.DeadlineExceeded) {
		t.Fatalf("err %v", err)
	}
	w.nothingLeft("out of time", 0, 0, 0, wardrobe.DailyUploads)
	// It is answered as "try again shortly", which the apps retry.
	var answered interface {
		Status() int
		RetryAfterSeconds() int
	}
	if !errors.As(httpapi.UploadError(err), &answered) || answered.Status() != http.StatusServiceUnavailable || answered.RetryAfterSeconds() != 15 {
		t.Errorf("answered as %v", httpapi.UploadError(err))
	}
	// A picture refused by its header does not wait for a slot at all.
	got := w.do(uploadCall(t, w.m, "", filePart("shirt.png", "image/png", picture(t, "images/tiny.png"))))
	w.is(got, http.StatusUnprocessableEntity, "IMAGE_DIMENSIONS")
}

// The upload and the selfie have their own budget: a body up to 10 MB and
// time for a slow connection; a restore of store purchases (B11) a body
// that holds its signed transactions; every other route keeps the defaults
// (the stylist chat too: the worker answers it, B12 part 2).
func TestOnlyTheUploadsHaveALargerBudget(t *testing.T) {
	t.Parallel()
	// The Next.js API's sizes, and a minute and a half for a phone on a
	// slow connection.
	if httpapi.UploadBodyLimit != 10*1024*1024 || httpapi.MaxImageBytes != 8*1024*1024 || httpapi.UploadTimeout != 90*time.Second {
		t.Fatalf("limits: %d, %d, %s", httpapi.UploadBodyLimit, httpapi.MaxImageBytes, httpapi.UploadTimeout)
	}
	for _, pattern := range httpapi.ServedRoutes() {
		body, timeout := httpapi.RouteBudget(pattern)
		wantBody, wantTimeout := int64(httpapi.DefaultBodyLimit), httpapi.RequestTimeout
		switch pattern {
		case "POST /api/v1/wardrobe/items", "POST /api/v1/color-profile/analyze", "POST /api/v1/purchase-checks":
			wantBody, wantTimeout = httpapi.UploadBodyLimit, httpapi.UploadTimeout
		case "POST /api/v1/subscription/restore":
			wantBody = httpapi.RestoreBodyLimit
		case "POST /api/v1/telegram/webhook":
			wantBody = httpapi.TelegramBodyLimit
		}
		if body != wantBody || timeout != wantTimeout {
			t.Errorf("%s: %d bytes in %s", pattern, body, timeout)
		}
	}
}

// slotDeadline gives the picture's processing [d] from the moment it is
// asked for, whatever time the request had left.
type slotDeadline struct {
	wardrobe.Processor
	d time.Duration
}

func (s slotDeadline) Process(ctx context.Context, data []byte) (imaging.Variants, error) {
	ctx, cancel := context.WithTimeout(ctx, s.d)
	defer cancel()
	return s.Processor.Process(ctx, data)
}

// deadlineStore records how long the request that stores has left.
type deadlineStore struct {
	storage.Store
	mu   sync.Mutex
	left time.Duration
}

func (s *deadlineStore) Put(ctx context.Context, key string, data []byte) error {
	if deadline, ok := ctx.Deadline(); ok {
		s.mu.Lock()
		s.left = time.Until(deadline)
		s.mu.Unlock()
	}
	return s.Store.Put(ctx, key, data)
}

// An upload really runs with its longer time limit, not the default one.
func TestUploadRunsWithItsOwnTimeLimit(t *testing.T) {
	t.Parallel()
	local, err := storage.NewLocal(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	store := &deadlineStore{Store: local}
	w := newUploadWorld(t, apiOptions{images: store})
	w.is(w.do(uploadCall(t, w.m, "", filePart("shirt.png", "image/png", picture(t, whiteShirt)))), http.StatusAccepted, "")
	if store.left <= httpapi.RequestTimeout || store.left > httpapi.UploadTimeout {
		t.Fatalf("%s left while storing", store.left)
	}
}

// The request's identity is the Next.js API's: the picture, its name, and
// the text fields but those named "file", of a repeated one the last; names
// with the three escapes a browser writes, read back.
func TestUploadIdentityIsTheNextJSAPIs(t *testing.T) {
	t.Parallel()
	w := newUploadWorld(t, apiOptions{})
	good := picture(t, whiteShirt)
	hashOf := func(key string) string {
		return query[string](w.api, `SELECT "requestHash" FROM "IdempotencyKey" WHERE "userId" = $1 AND "key" = $2`, w.user, key)
	}
	for name, c := range map[string]struct {
		parts    []formPart
		filename string
		fields   map[string]string
	}{
		"text named file after the picture": {
			[]formPart{filePart("a.png", "image/png", good), textPart("file", "ignored"), textPart("note", "x")}, "a.png", map[string]string{"note": "x"},
		},
		"a repeated field": {
			[]formPart{textPart("filename", "hat"), filePart("a.png", "image/png", good), textPart("filename", "boots")}, "a.png", map[string]string{"filename": "boots"},
		},
		"files under other names": {
			[]formPart{{name: "other", filename: ptr("b.png"), typ: "image/png", data: []byte("x")}, filePart("a.png", "image/png", good)}, "a.png", map[string]string{},
		},
		"escapes in the names": {
			[]formPart{filePart("a%22b%0A%0d%41.png", "image/png", good), textPart("no%22te%0a%0D%2522", "x%22")}, "a\"b\n\r%41.png", map[string]string{"no\"te\n\r%2522": "x%22"},
		},
		"text that is not UTF-8": {
			[]formPart{filePart("a.png", "image/png", good), textPart("note", "a\xffb")}, "a.png", map[string]string{"note": "a\ufffdb"},
		},
		"text with a byte order mark": {
			[]formPart{filePart("a.png", "image/png", good), textPart("note", "\ufeffx\ufeff")}, "a.png", map[string]string{"note": "x\ufeff"},
		},
		// No transfer encoding is undone: the bytes are the picture, the
		// text is the text ("=41" would be "A").
		"parts declared quoted-printable": {
			[]formPart{{name: "file", filename: ptr("a.png"), typ: "image/png", data: good, encoding: "quoted-printable"}, {name: "note", data: []byte("x=41"), encoding: "quoted-printable"}},
			"a.png", map[string]string{"note": "x=41"},
		},
	} {
		key := "identity-" + strconv.Itoa(len(name))
		w.is(w.do(uploadCall(t, w.m, key, c.parts...)), http.StatusAccepted, "")
		if got, want := hashOf(key), idempotency.MultipartHash(good, c.filename, c.fields); got != want {
			t.Errorf("%s: the request's hash is not the one of %q %v", name, c.filename, c.fields)
		}
	}
}

// A key whose request was completed without a resource answers that the
// upload is gone, as the Next.js API answered for its item.
func TestUploadReplayWithoutAResource(t *testing.T) {
	t.Parallel()
	w := newUploadWorld(t, apiOptions{})
	good := picture(t, whiteShirt)
	const key = "upload-key-0001"
	w.exec(`INSERT INTO "IdempotencyKey" ("id","userId","route","key","requestHash","status","responseStatus","createdAt","expiresAt")
		VALUES ('ik1', $1, $2, $3, $4, 'completed', 201, $5, $6)`, w.user, wardrobe.UploadRoute, key,
		idempotency.MultipartHash(good, "shirt.png", map[string]string{}), w.t0.Add(-time.Minute), w.t0.Add(24*time.Hour-time.Minute))
	gone := w.do(uploadCall(t, w.m, key, filePart("shirt.png", "image/png", good)))
	w.is(gone, http.StatusNotFound, "NOT_FOUND")
	if gone.text("error") != "Bu so‘rov bilan yuklangan rasm o‘chirilgan" {
		t.Errorf("message %q", gone.text("error"))
	}
	w.nothingLeft("the replay", 0, 0, 1, wardrobe.DailyUploads)
}

// duringPut is a store that does something once, before its first write.
type duringPut struct {
	storage.Store
	once sync.Once
	do   func()
}

func (s *duringPut) Put(ctx context.Context, key string, data []byte) error {
	s.once.Do(s.do)
	return s.Store.Put(ctx, key, data)
}

// A request whose claim on the key is taken over while it runs (it was
// taken for crashed) creates nothing and tells its client to ask again: the
// other request answers.
func TestUploadWhoseClaimIsTakenOverCreatesNothing(t *testing.T) {
	t.Parallel()
	local, err := storage.NewLocal(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	store := &duringPut{Store: local}
	w := newUploadWorld(t, apiOptions{images: store})
	const key = "upload-key-0001"
	// The other request claims the key again: the claim's time moves.
	store.do = func() {
		w.exec(`UPDATE "IdempotencyKey" SET "createdAt" = "createdAt" + interval '1 second' WHERE "userId" = $1 AND "key" = $2`, w.user, key)
	}
	got := w.do(uploadCall(t, w.m, key, filePart("shirt.png", "image/png", picture(t, whiteShirt))))
	w.is(got, http.StatusConflict, "IDEMPOTENCY_IN_PROGRESS")
	if got.header.Get("Retry-After") != "5" {
		t.Errorf("Retry-After %q", got.header.Get("Retry-After"))
	}
	// No item and no file; the key stays with the request that took it; the
	// attempt is not counted.
	w.nothingLeft("the claim lost", 0, 0, 1, wardrobe.DailyUploads)
	if status := query[string](w.api, `SELECT "status" FROM "IdempotencyKey" WHERE "userId" = $1 AND "key" = $2`, w.user, key); status != "in_progress" {
		t.Errorf("the key is %s", status)
	}
}

// An account deleted while its upload runs: nothing is created, no file
// stays, and the client is told it is signed out.
func TestUploadOfAnAccountDeletedMeanwhile(t *testing.T) {
	t.Parallel()
	local, err := storage.NewLocal(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	store := &duringPut{Store: local}
	w := newUploadWorld(t, apiOptions{images: store})
	store.do = func() { w.exec(`DELETE FROM "User" WHERE "id" = $1`, w.user) }
	got := w.do(uploadCall(t, w.m, "upload-key-0001", filePart("shirt.png", "image/png", picture(t, whiteShirt))))
	w.is(got, http.StatusUnauthorized, "UNAUTHORIZED")
	if files := w.files(); len(files) != 0 || w.items()+w.uploads() != 0 {
		t.Errorf("left behind: %v, %d items, %d uploads", files, w.items(), w.uploads())
	}
	if strings.Contains(w.logs(), "internal error") {
		t.Errorf("logged as a failure of the server: %s", w.logs())
	}

	// The same when the account is gone before the key is claimed (the gate
	// let the request in a moment earlier).
	uploads := wardrobe.NewUploads(wardrobe.UploadsConfig{
		Pool: w.pool, Images: w.images, Processor: w.processor, Analyzer: w.analyzer, Limiter: w.limiter, Keys: idempotency.New(w.pool), Queue: w.analysisQueue, Log: slog.New(slog.DiscardHandler),
	})
	for _, key := range []string{"", "upload-key-0002"} {
		_, err := uploads.Create(context.Background(), wardrobe.Upload{
			UserID: w.user, File: picture(t, whiteShirt), FileName: "shirt.png", HintName: "shirt.png", Fields: map[string]string{}, IdempotencyKey: key,
		})
		if !errors.Is(err, wardrobe.ErrNoUser) {
			t.Errorf("key %q: err %v", key, err)
		}
	}
	if files := w.files(); len(files) != 0 {
		t.Errorf("left behind: %v", files)
	}
}

// cancelDuringPut ends the request while its last file is stored.
type cancelDuringPut struct {
	storage.Store
	mu     sync.Mutex
	puts   int
	cancel context.CancelFunc
}

func (s *cancelDuringPut) Put(ctx context.Context, key string, data []byte) error {
	err := s.Store.Put(ctx, key, data)
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.puts++; s.puts == 3 {
		s.cancel()
	}
	return err
}

// Once the files are stored, the upload is accepted whatever becomes of the
// request: a client that left learns of the upload from its retry, not of a
// failure that may or may not have happened.
func TestUploadThatEndsWhileItIsAccepted(t *testing.T) {
	t.Parallel()
	local, err := storage.NewLocal(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	store := &cancelDuringPut{Store: local}
	w := newUploadWorld(t, apiOptions{images: store})
	uploads := wardrobe.NewUploads(wardrobe.UploadsConfig{
		Pool: w.pool, Images: store, Processor: w.processor, Analyzer: w.analyzer, Limiter: w.limiter, Keys: idempotency.New(w.pool), Queue: w.analysisQueue, Log: slog.New(slog.DiscardHandler),
	})
	ctx, cancel := context.WithCancel(context.Background())
	store.cancel = cancel
	const key = "upload-key-0001"
	up := wardrobe.Upload{UserID: w.user, File: picture(t, whiteShirt), FileName: "shirt.png", HintName: "shirt.png", Fields: map[string]string{}, IdempotencyKey: key}
	created, err := uploads.Create(ctx, up)
	if err != nil || ctx.Err() == nil {
		t.Fatalf("err %v, the request's context: %v", err, ctx.Err())
	}
	w.nothingLeft("created", 1, 3, 1, wardrobe.DailyUploads-1)
	replay := w.do(uploadCall(t, w.m, key, filePart("shirt.png", "image/png", picture(t, whiteShirt))))
	w.is(replay, http.StatusAccepted, "")
	if replay.header.Get("Idempotent-Replayed") != "true" || replay.text("upload", "id") != created.Upload.ID {
		t.Errorf("the retry: %s", replay.raw)
	}
}

// readCounter counts the bytes read of a body.
type readCounter struct {
	io.Reader
	mu   sync.Mutex
	read int
}

func (r *readCounter) Read(p []byte) (int, error) {
	n, err := r.Reader.Read(p)
	r.mu.Lock()
	r.read += n
	r.mu.Unlock()
	return n, err
}

// A user's third upload at a time is turned away before its body is read:
// an upload holds its picture in memory until it is answered.
func TestUploadsOfAUserAtATimeAreBounded(t *testing.T) {
	t.Parallel()
	if httpapi.MaxUploadsPerUser != 2 || httpapi.MaxUploadsInFlight != 16 {
		t.Fatalf("%d a user, %d in all", httpapi.MaxUploadsPerUser, httpapi.MaxUploadsInFlight)
	}
	processor := imaging.NewProcessor(1)
	w := newUploadWorld(t, apiOptions{processor: processor})
	good := picture(t, whiteShirt)
	release := processor.Hold()
	// Everything the limiter has counted in this database so far.
	counted := func() int { return query[int](w.api, `SELECT COALESCE(sum("count"), 0)::int FROM "RateLimitBucket"`) }
	before := counted()
	var wg sync.WaitGroup
	statuses := make([]int, httpapi.MaxUploadsPerUser)
	for i := range statuses {
		wg.Add(1)
		go func() {
			defer wg.Done()
			statuses[i] = w.do(uploadCall(t, w.m, "", filePart("shirt.png", "image/png", good))).status
		}()
	}
	released := false
	finish := func() {
		if !released {
			released = true
			release()
			wg.Wait()
		}
	}
	defer finish()
	// Both wait for the processor: each is counted against the day by then.
	deadline := time.Now().Add(20 * time.Second)
	for counted() < before+len(statuses) {
		if time.Now().After(deadline) {
			t.Fatal("the uploads did not start")
		}
		time.Sleep(10 * time.Millisecond)
	}

	body, contentType := form(t, filePart("shirt.png", "image/png", good))
	counter := &readCounter{Reader: strings.NewReader(body)}
	r := httptest.NewRequest(http.MethodPost, "http://app.example.uz"+itemsPath, counter)
	r.ContentLength = int64(len(body))
	r.Header.Set("Content-Type", contentType)
	r.Header.Set("X-Atlas-Client", "mobile")
	r.Header.Set("Authorization", "Bearer "+w.m.accessToken)
	answered := make(chan *httptest.ResponseRecorder, 1)
	go func() {
		rec := httptest.NewRecorder()
		w.handler.ServeHTTP(rec, r)
		answered <- rec
	}()
	select {
	case rec := <-answered:
		if rec.Code != http.StatusServiceUnavailable || rec.Header().Get("Retry-After") != "15" ||
			!strings.Contains(rec.Body.String(), `"AI_UNAVAILABLE"`) || !strings.Contains(rec.Body.String(), "Server hozir band. Birozdan so‘ng qayta urinib ko‘ring.") {
			t.Errorf("the third upload: %d %s", rec.Code, rec.Body.String())
		}
		if counter.read != 0 {
			t.Errorf("%d bytes of its body were read", counter.read)
		}
	case <-time.After(20 * time.Second):
		t.Fatal("the third upload was let in")
	}
	// Another user is not held back by this one (theirs waits for the
	// processor as the two do).
	other := w.mobileRegister(nil)
	wg.Add(1)
	otherStatus := 0
	go func() {
		defer wg.Done()
		otherStatus = w.do(uploadCall(t, other, "", filePart("shirt.png", "image/png", good))).status
	}()

	finish()
	if !slices.Equal(statuses, []int{202, 202}) || otherStatus != http.StatusAccepted {
		t.Errorf("the uploads in flight: %v, the other user's %d", statuses, otherStatus)
	}
	// The places are free again.
	w.is(w.do(uploadCall(t, w.m, "", filePart("shirt.png", "image/png", good))), http.StatusAccepted, "")
	w.nothingLeft("in the end", 3, 9+3, 0, wardrobe.DailyUploads-3) // and the other user's three files
}

// stalledPuts is a store whose writes run out of time.
type stalledPuts struct{ storage.Store }

func (stalledPuts) Put(context.Context, string, []byte) error {
	return fmt.Errorf("storage: write: the bucket did not answer: %w", context.DeadlineExceeded)
}

// A storage (or a database) that does not answer in time is answered "try
// again", like a busy server, and what did not answer is logged: only the
// wait for a processing slot is an everyday "busy".
func TestUploadThatRunsOutOfTimeElsewhereIsLoggedWithItsCause(t *testing.T) {
	t.Parallel()
	local, err := storage.NewLocal(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	w := newUploadWorld(t, apiOptions{images: stalledPuts{local}})
	got := w.do(uploadCall(t, w.m, "upload-key-0001", filePart("shirt.png", "image/png", picture(t, whiteShirt))))
	w.is(got, http.StatusServiceUnavailable, "AI_UNAVAILABLE")
	if got.header.Get("Retry-After") != "15" || strings.Contains(string(got.raw), "bucket") {
		t.Errorf("answer %s, Retry-After %q", got.raw, got.header.Get("Retry-After"))
	}
	for _, want := range []string{`"level":"ERROR","msg":"an upload ran out of time"`, "the bucket did not answer", `"userId":"` + w.user + `"`} {
		if !strings.Contains(w.logs(), want) {
			t.Errorf("the log lacks %q: %s", want, w.logs())
		}
	}
	w.nothingLeft("out of time in the storage", 0, 0, 0, wardrobe.DailyUploads)
}

// leavingPuts is a store during whose write the client goes away.
type leavingPuts struct {
	storage.Store
	leave context.CancelFunc
}

func (s leavingPuts) Put(ctx context.Context, _ string, _ []byte) error {
	s.leave()
	<-ctx.Done()
	return fmt.Errorf("storage: write: %w", ctx.Err())
}

// The everyday ends of an upload are not logged as failures: no processing
// slot within the request's time, and a client that went away.
func TestUploadThatWaitsInVainOrIsAbandonedIsNotLoggedAsAFailure(t *testing.T) {
	t.Parallel()
	request := func(w *uploadWorld, ctx context.Context) *httptest.ResponseRecorder {
		body, contentType := form(t, filePart("shirt.png", "image/png", picture(t, whiteShirt)))
		r := httptest.NewRequest(http.MethodPost, "http://app.example.uz"+itemsPath, strings.NewReader(body)).WithContext(ctx)
		r.Header.Set("Content-Type", contentType)
		r.Header.Set("X-Atlas-Client", "mobile")
		r.Header.Set("Authorization", "Bearer "+w.m.accessToken)
		rec := httptest.NewRecorder()
		w.handler.ServeHTTP(rec, r)
		return rec
	}
	busy := func(what string, w *uploadWorld, rec *httptest.ResponseRecorder) {
		t.Helper()
		if rec.Code != http.StatusServiceUnavailable || rec.Header().Get("Retry-After") != "15" || !strings.Contains(rec.Body.String(), `"AI_UNAVAILABLE"`) {
			t.Errorf("%s: %d %s", what, rec.Code, rec.Body.String())
		}
		if strings.Contains(w.logs(), "ran out of time") || strings.Contains(w.logs(), "internal error") {
			t.Errorf("%s is logged as a failure: %s", what, w.logs())
		}
		w.nothingLeft(what, 0, 0, 0, wardrobe.DailyUploads)
	}

	// Every slot taken for as long as this request has.
	processor := imaging.NewProcessor(1)
	waiting := newUploadWorld(t, apiOptions{processor: processor})
	release := processor.Hold()
	ctx, cancel := context.WithTimeout(context.Background(), 300*time.Millisecond)
	rec := request(waiting, ctx)
	cancel()
	release()
	busy("no slot in time", waiting, rec)

	// The client leaves while a file is stored.
	local, err := storage.NewLocal(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	ctx, leave := context.WithCancel(context.Background())
	defer leave()
	abandoned := newUploadWorld(t, apiOptions{images: leavingPuts{local, leave}})
	busy("a client that left", abandoned, request(abandoned, ctx))
}

// stalledAfterLeaving is a store whose write runs out of time of its own
// after the client has gone away.
type stalledAfterLeaving struct {
	storage.Store
	leave context.CancelFunc
}

func (s stalledAfterLeaving) Put(context.Context, string, []byte) error {
	s.leave()
	return fmt.Errorf("storage: write: the bucket did not answer: %w", context.DeadlineExceeded)
}

// A step that ran out of time is logged whoever is still waiting: that the
// client has left makes a stalled storage no less ours to know.
func TestUploadThatRunsOutOfTimeIsLoggedAlthoughTheClientLeft(t *testing.T) {
	t.Parallel()
	local, err := storage.NewLocal(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	ctx, leave := context.WithCancel(context.Background())
	defer leave()
	w := newUploadWorld(t, apiOptions{images: stalledAfterLeaving{local, leave}})
	body, contentType := form(t, filePart("shirt.png", "image/png", picture(t, whiteShirt)))
	r := httptest.NewRequest(http.MethodPost, "http://app.example.uz"+itemsPath, strings.NewReader(body)).WithContext(ctx)
	r.Header.Set("Content-Type", contentType)
	r.Header.Set("X-Atlas-Client", "mobile")
	r.Header.Set("Authorization", "Bearer "+w.m.accessToken)
	w.handler.ServeHTTP(httptest.NewRecorder(), r)
	if ctx.Err() == nil {
		t.Fatal("the client did not leave")
	}
	for _, want := range []string{`"level":"ERROR","msg":"an upload ran out of time"`, "the bucket did not answer", `"userId":"` + w.user + `"`} {
		if !strings.Contains(w.logs(), want) {
			t.Errorf("the log lacks %q: %s", want, w.logs())
		}
	}
	w.nothingLeft("out of time after the client left", 0, 0, 0, wardrobe.DailyUploads)
}
