//go:build integration

package httpapi_test

import (
	"net/http"
	"strings"
	"testing"
	"time"

	"lookly/internal/ai"
	"lookly/internal/quota"
	"lookly/internal/wardrobe"
)

// insertUploads stores n uploads of the user in state, the newest made
// age before the clock, each older one an hour before it.
func (w *uploadWorld) insertUploads(prefix string, n int, state string, age time.Duration) {
	w.t.Helper()
	w.exec(`INSERT INTO "WardrobeUpload" ("id","userId","state","reason","storageKey","displayKey","thumbnailKey","width","height","mimeType","bytes","sha256","sample","hintName","createdAt","updatedAt")
		SELECT $2 || g, $1, $3, CASE WHEN $3 = 'analysing' THEN NULL ELSE 'ai_unavailable' END, 'k/' || $2 || g, 'k/' || $2 || g || 'd', 'k/' || $2 || g || 't', 1200, 1600, 'image/webp', 1000, 'abc', decode(repeat('00', 3072), 'hex'), 'shirt.jpg',
		       $4::timestamp - g * interval '1 hour', $4::timestamp - g * interval '1 hour'
		  FROM generate_series(1, $5::int) g`, w.user, prefix, state, w.t0.Add(-age), n)
}

// The list holds the user's own uploads not yet items, newest first, at
// most a hundred.
func TestTheUploadsListIsTheUsersOwnNewestFirst(t *testing.T) {
	t.Parallel()
	w := newUploadWorld(t, apiOptions{})
	good := picture(t, whiteShirt)
	empty := w.do(uploadsCall(w.m))
	w.is(empty, http.StatusOK, "")
	if len(empty.body["uploads"].([]any)) != 0 || empty.body["hasMore"] != false {
		t.Errorf("no uploads: %s", empty.raw)
	}
	older := w.accepted(good, "")
	w.clock(w.t0.Add(time.Minute))
	newer := w.accepted(good, "")
	theirs := w.mobileRegister(nil)
	w.is(w.do(uploadCall(t, theirs, "", filePart("shirt.png", "image/png", good))), http.StatusAccepted, "")
	// An analysed one is an item, not an upload.
	w.analyse(w.accepted(good, ""))

	got := w.do(uploadsCall(w.m))
	w.is(got, http.StatusOK, "")
	uploads := got.body["uploads"].([]any)
	if len(uploads) != 2 || uploads[0].(map[string]any)["id"] != newer || uploads[1].(map[string]any)["id"] != older || got.body["hasMore"] != false {
		t.Errorf("listed %s", got.raw)
	}

	// A hundred at most.
	w.insertUploads("old", 99, wardrobe.UploadFailed, time.Hour)
	full := w.do(uploadsCall(w.m))
	w.is(full, http.StatusOK, "")
	if n := len(full.body["uploads"].([]any)); n != wardrobe.MaxUploadsListed || full.body["hasMore"] != true || full.body["uploads"].([]any)[0].(map[string]any)["id"] != newer {
		t.Errorf("%d listed, more %v", n, full.body["hasMore"])
	}
	w.exec(`DELETE FROM "WardrobeUpload" WHERE "id" = 'old99'`)
	if all := w.do(uploadsCall(w.m)); len(all.body["uploads"].([]any)) != wardrobe.MaxUploadsListed || all.body["hasMore"] != false {
		t.Errorf("exactly a hundred: more %v", all.body["hasMore"])
	}

	anonymous := uploadsCall(w.m)
	anonymous.bearer = ""
	w.is(w.do(anonymous), http.StatusUnauthorized, "UNAUTHORIZED")
}

// Only a failed upload of the user's own is analysed again, and only with
// a unit of the day's analyses left.
func TestAFailedUploadIsRetriedOnlyByItsUser(t *testing.T) {
	t.Parallel()
	w, p := withProvider(t, nil, says(jeans()))
	id := w.accepted(garmentPhoto(t), "")
	refused := w.do(retryCall(w.m, id))
	w.is(refused, http.StatusConflict, "CONFLICT")
	if refused.text("error") != "Bu rasm hozir tahlil qilinmoqda yoki kiyim deb tanilmagan." {
		t.Errorf("message %q", refused.text("error"))
	}
	w.is(w.do(retryCall(w.m, "cnosuchupload000000000000")), http.StatusNotFound, "NOT_FOUND")

	w.exec(`UPDATE "WardrobeUpload" SET "state" = 'failed', "reason" = 'ai_unavailable', "chargedDay" = NULL WHERE "id" = $1`, id)
	w.exec(`UPDATE "AiUsage" SET "count" = 0 WHERE "userId" = $1`, w.user)
	theirs := w.mobileRegister(nil)
	w.is(w.do(retryCall(theirs, id)), http.StatusNotFound, "NOT_FOUND")

	// The day's analyses used up: refused, the upload left failed.
	limit, _ := quota.Limit(ai.ClothingAnalysis)
	w.exec(`UPDATE "AiUsage" SET "count" = $2 WHERE "userId" = $1`, w.user, limit)
	over := w.do(retryCall(w.m, id))
	w.is(over, http.StatusTooManyRequests, "AI_QUOTA_EXCEEDED")
	if u := w.listedUpload(id); u["state"] != "failed" || u["reason"] != "ai_unavailable" {
		t.Errorf("after the refusal: %v", u)
	}

	w.exec(`UPDATE "AiUsage" SET "count" = 0 WHERE "userId" = $1`, w.user)
	retried := w.do(retryCall(w.m, id))
	w.is(retried, http.StatusAccepted, "")
	if retried.text("upload", "state") != "analysing" || w.analysesToday() != 1 {
		t.Errorf("the retry: %s, %d counted", retried.raw, w.analysesToday())
	}
	// Analysing again: a second retry is refused.
	w.is(w.do(retryCall(w.m, id)), http.StatusConflict, "CONFLICT")
	w.analyse(id)
	if item := w.item(id); item["category"] != "pants" || len(p.asked()) != 1 {
		t.Errorf("item %v, asked %d times", item, len(p.asked()))
	}
}

// Deleting an upload removes it and its files at once, whatever its state;
// one still analysing keeps its unit used (the AI may be looking at it),
// and its job then writes nothing.
func TestDeletingAnUploadRemovesItAndItsFiles(t *testing.T) {
	t.Parallel()
	w, p := withProvider(t, nil, says(jeans()))
	const key = "upload-key-0001"
	id := w.accepted(garmentPhoto(t), key)
	// Not an item yet: it cannot be read or corrected as one.
	w.is(w.do(itemCall(w.m, http.MethodPatch, id, map[string]any{"category": "shirt"})), http.StatusNotFound, "NOT_FOUND")
	theirs := w.mobileRegister(nil)
	w.is(w.do(itemCall(theirs, http.MethodDelete, id, nil)), http.StatusNotFound, "NOT_FOUND")
	if w.uploads() != 1 || len(w.files()) != 3 {
		t.Fatalf("another user's delete: %d uploads, files %v", w.uploads(), w.files())
	}

	w.is(w.do(itemCall(w.m, http.MethodDelete, id, nil)), http.StatusOK, "")
	if w.uploads() != 0 || len(w.files()) != 0 || w.analysesToday() != 1 {
		t.Errorf("after the delete: %d uploads, files %v, %d counted", w.uploads(), w.files(), w.analysesToday())
	}
	w.analyse(id)
	if w.items() != 0 || len(p.asked()) != 0 {
		t.Errorf("the job after the delete: %d items, asked %d times", w.items(), len(p.asked()))
	}
	w.is(w.do(itemCall(w.m, http.MethodDelete, id, nil)), http.StatusNotFound, "NOT_FOUND")
	gone := w.do(uploadCall(t, w.m, key, filePart("my-jeans.png", "image/png", garmentPhoto(t))))
	w.is(gone, http.StatusNotFound, "NOT_FOUND")
	if gone.text("error") != "Bu so‘rov bilan yuklangan rasm o‘chirilgan" {
		t.Errorf("message %q", gone.text("error"))
	}

	// A failed or rejected one too.
	for state, reason := range map[string]string{wardrobe.UploadFailed: wardrobe.ReasonAIUnavailable, wardrobe.UploadRejected: "no_garment"} {
		id := w.accepted(garmentPhoto(t), "")
		w.exec(`UPDATE "WardrobeUpload" SET "state" = $2, "reason" = $3 WHERE "id" = $1`, id, state, reason)
		w.is(w.do(itemCall(w.m, http.MethodDelete, id, nil)), http.StatusOK, "")
		if w.uploads() != 0 || len(w.files()) != 0 {
			t.Errorf("%s: %d uploads, files %v", state, w.uploads(), w.files())
		}
	}
	if w.analysesToday() != 3 {
		t.Errorf("%d counted", w.analysesToday())
	}
}

// Ten of a user's photos analysing at once are the most: the eleventh is
// refused, as is a retry, until one of them ends. Nothing of the refused
// photo is kept, and the refused retry takes no unit.
func TestTenAnalysingUploadsAreTheLimit(t *testing.T) {
	t.Parallel()
	if wardrobe.MaxAnalysingPerUser != 10 {
		t.Fatalf("limit %d", wardrobe.MaxAnalysingPerUser)
	}
	w, p := withProvider(t, nil, says(jeans()))
	w.insertUploads("busy", 9, wardrobe.UploadAnalysing, time.Minute)
	w.insertUploads("down", 1, wardrobe.UploadFailed, time.Minute)
	tenth := w.accepted(garmentPhoto(t), "")
	files, left, today := len(w.files()), w.uploadsLeft(w.t0), w.analysesToday()

	const busy = "Oldingi rasmlaringiz hali tahlil qilinmoqda. Ulardan biri tugagach, yana qo‘shing."
	refused := w.send(garmentPhoto(t), "")
	w.is(refused, http.StatusTooManyRequests, "RATE_LIMITED")
	if refused.text("error") != busy || refused.header.Get("Retry-After") != "30" {
		t.Errorf("refused: %q, Retry-After %q", refused.text("error"), refused.header.Get("Retry-After"))
	}
	if w.uploads() != 11 || len(w.files()) != files || w.uploadsLeft(w.t0) != left || w.analysesToday() != today {
		t.Errorf("after the refusal: %d uploads, %d files, %d left, %d analyses", w.uploads(), len(w.files()), w.uploadsLeft(w.t0), w.analysesToday())
	}
	again := w.do(retryCall(w.m, "down1"))
	w.is(again, http.StatusTooManyRequests, "RATE_LIMITED")
	if u := w.listedUpload("down1"); u["state"] != "failed" || w.analysesToday() != today {
		t.Errorf("after the refused retry: %v, %d analyses", u, w.analysesToday())
	}

	// One ends: there is room again, for a photo and for a retry.
	w.analyse(tenth)
	w.is(w.send(garmentPhoto(t), ""), http.StatusAccepted, "")
	w.is(w.do(itemCall(w.m, http.MethodDelete, "busy1", nil)), http.StatusOK, "")
	w.is(w.do(retryCall(w.m, "down1")), http.StatusAccepted, "")
	if len(p.asked()) != 1 {
		t.Errorf("asked %d times", len(p.asked()))
	}
}

// A photo still analysing is not in the wardrobe yet: generation, the
// stylist and the statistics do not count it, and an outfit cannot be
// saved with it.
func TestAnAnalysingUploadIsNotInTheWardrobe(t *testing.T) {
	t.Parallel()
	w := newChatWorld(t, chatOptions{mock: true})
	m := w.mobileRegister(nil)
	user := w.userID(m.email)
	w.exec(`INSERT INTO "WardrobeUpload" ("id","userId","state","storageKey","displayKey","thumbnailKey","width","height","mimeType","bytes","sha256","sample","hintName")
		VALUES ('up1', $1, 'analysing', 'k/up1', 'k/up1d', 'k/up1t', 1200, 1600, 'image/webp', 1000, 'abc', decode(repeat('00', 3072), 'hex'), 'shirt.jpg')`, user)
	w.insertItem(user, garment("a-jeans", "pants", "jeans", []string{"blue"}, "casual", "casual", []string{"summer"}))
	w.insertItem(user, garment("a-sneakers", "shoes", "sneakers", []string{"white"}, "casual", "casual", []string{"summer"}))

	stats := w.do(statsCall(m))
	w.is(stats, http.StatusOK, "")
	if got := stats.body["stats"].(map[string]any)["itemCount"]; got != 2.0 {
		t.Errorf("statistics count %v items", got)
	}
	generated := w.do(generateCall(m, map[string]any{}))
	w.is(generated, http.StatusOK, "")
	if generated.body["wardrobeItemCount"] != 2.0 {
		t.Errorf("generation counted %v items", generated.body["wardrobeItemCount"])
	}
	w.is(w.sendAs(m, map[string]any{"message": "Salom"}), http.StatusAccepted, "")
	w.answerAll()
	if got := w.messages(user); len(got) != 2 || !strings.Contains(got[1].metadata, `"wardrobeItemCount":2,`) {
		t.Errorf("the stylist's answer %+v", got)
	}
	saved := w.do(outfitsCall(m, http.MethodPost, "", map[string]any{"items": pieces("up1", "top", "a-jeans", "bottom", "a-sneakers", "shoes")}))
	w.is(saved, http.StatusForbidden, "FORBIDDEN")
	if n := query[int](w.api, `SELECT count(*) FROM "Outfit"`); n != 0 {
		t.Errorf("%d outfits", n)
	}
}
