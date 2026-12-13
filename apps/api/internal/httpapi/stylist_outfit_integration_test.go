//go:build integration

package httpapi_test

import (
	"encoding/json"
	"net/http"
	"reflect"
	"strings"
	"sync"
	"testing"
	"time"

	"lookly/internal/httpapi"
	"lookly/internal/platform"
)

// The wardrobe items a stylist answer names, shown with the answer and saved
// as an outfit (docs/plan/G2.md), against PostgreSQL. The answers are stored
// here as the chat stores them, so that which items they name is known.

const answerOutfitContract = "/api/v1/stylist/messages/{id}/outfit"

func answerOutfitCall(m mobileSession, messageID string) call {
	return call{path: "/api/v1/stylist/messages/" + messageID + "/outfit", contract: answerOutfitContract, mobile: true, bearer: m.accessToken}
}

func conversationCall(m mobileSession, id string) call {
	return call{method: http.MethodGet, path: "/api/v1/stylist/conversations/" + id, contract: "/api/v1/stylist/conversations/{id}", mobile: true, bearer: m.accessToken}
}

// talk stores a conversation of the user's: a question and, for each list,
// an answer naming those items (nil: an answer stored before G2's time with
// no list at all). It returns the conversation's id and its answers' ids.
func (a *api) talk(user string, answers ...[]string) (string, []string) {
	a.t.Helper()
	conversation := platform.NewID()
	a.exec(`INSERT INTO "AiConversation" ("id","userId","title","contextJson","createdAt","updatedAt") VALUES ($1,$2,'Savol','{}',now(),now())`, conversation, user)
	var ids []string
	at := time.Date(2026, 11, 27, 9, 0, 0, 0, time.UTC)
	for i, items := range answers {
		a.exec(`INSERT INTO "AiMessage" ("id","conversationId","role","content","metadataJson","createdAt","replyState") VALUES ($1,$2,'user','Nima kiyay?','{}',$3,'answered')`,
			platform.NewID(), conversation, at.Add(time.Duration(2*i)*time.Second))
		meta := `{"provider":"openai","model":"gpt-test","promptVersion":"stylist-test"}`
		if items != nil {
			list, _ := json.Marshal(items)
			meta = `{"wardrobeItemCount":9,"weatherProvided":false,"eventProvided":false,"provider":"openai","model":"gpt-test","promptVersion":"stylist-test","referencedItemIds":` +
				string(list) + `,"needsMoreInfo":false}`
		}
		id := platform.NewID()
		a.exec(`INSERT INTO "AiMessage" ("id","conversationId","role","content","metadataJson","createdAt") VALUES ($1,$2,'assistant',$3,$4,$5)`,
			id, conversation, "Javob "+string(rune('A'+i))+": oq futbolka, ko‘k jinsi va oq krossovka.", meta, at.Add(time.Duration(2*i+1)*time.Second))
		ids = append(ids, id)
	}
	return conversation, ids
}

// shown is what an answer of the conversation shows: its items' ids, and
// its outfit member.
type shown struct {
	items  []string
	outfit map[string]any
}

func (a *api) shownIn(m mobileSession, conversation string) []shown {
	a.t.Helper()
	got := a.do(conversationCall(m, conversation))
	a.is(got, http.StatusOK, "")
	var out []shown
	for _, raw := range got.body["conversation"].(map[string]any)["messages"].([]any) {
		msg := raw.(map[string]any)
		s := shown{items: []string{}, outfit: msg["outfit"].(map[string]any)}
		for _, item := range msg["items"].([]any) {
			s.items = append(s.items, item.(map[string]any)["id"].(string))
		}
		out = append(out, s)
	}
	return out
}

func outfitOf(canSave bool, saved any) map[string]any {
	return map[string]any{"canSave": canSave, "savedOutfitId": saved}
}

func TestAnAnswerShowsTheItemsItNamesWithTheirImages(t *testing.T) {
	t.Parallel()
	now := outfitT0.Add(time.Hour)
	a, m, user := wearer(t, apiOptions{now: func() time.Time { return now }})
	key := func(name string) string { return "wardrobe/" + user + "/" + name + ".webp" }
	a.exec(`INSERT INTO "WardrobeImage" ("id","wardrobeItemId","storageKey","thumbnailKey","displayKey","isPrimary","width","height","createdAt")
		VALUES ('i-1','c-tee',$1,$2,NULL,false,800,1000,now()), ('i-2','c-tee',$3,$4,$5,true,1200,1600,now() + interval '1 second')`,
		key("tee-old"), key("tee-old-t"), key("tee"), key("tee-t"), key("tee-d"))
	conversation, _ := a.talk(user,
		[]string{"c-sneakers", "c-tee", "c-jeans", "c-bag"},    // one outfit, named shoes first
		[]string{"c-jeans", "c-chinos", "c-sneakers", "c-tee"}, // two trousers to choose from
		[]string{},                     // a general tip
		nil,                            // an answer stored before G2
		[]string{"c-gone", "c-oxford"}, // an item deleted since
		[]string{"c-tee", "c-tee", "c-jeans", "c-sneakers"}, // a repeated id counts once
	)
	got := a.shownIn(m, conversation)
	if len(got) != 12 {
		t.Fatalf("%d messages, want 12", len(got))
	}
	want := []shown{
		{[]string{}, outfitOf(false, nil)}, {[]string{"c-sneakers", "c-tee", "c-jeans", "c-bag"}, outfitOf(true, nil)},
		{[]string{}, outfitOf(false, nil)}, {[]string{"c-jeans", "c-chinos", "c-sneakers", "c-tee"}, outfitOf(false, nil)},
		{[]string{}, outfitOf(false, nil)}, {[]string{}, outfitOf(false, nil)},
		{[]string{}, outfitOf(false, nil)}, {[]string{}, outfitOf(false, nil)},
		{[]string{}, outfitOf(false, nil)}, {[]string{"c-oxford"}, outfitOf(false, nil)},
		{[]string{}, outfitOf(false, nil)}, {[]string{"c-tee", "c-jeans", "c-sneakers"}, outfitOf(true, nil)},
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("shown:\n got %v\nwant %v", got, want)
	}

	// One item, member by member: the primary image, signed.
	sign := func(k string) string {
		link, _ := a.media.Sign(k, now)
		return link
	}
	_, expires := a.media.Sign("x", now)
	body := a.do(conversationCall(m, conversation)).body
	items := body["conversation"].(map[string]any)["messages"].([]any)[1].(map[string]any)["items"].([]any)
	wantTee := map[string]any{
		"id": "c-tee", "category": "shirt", "subcategory": "tshirt", "colors": []any{"white"},
		"image": map[string]any{
			"id": "i-2", "url": sign(key("tee-d")), "thumbnailUrl": sign(key("tee-t")), "urlExpiresAt": expires.Format("2006-01-02T15:04:05.000Z"),
			"isPrimary": true, "width": 1200.0, "height": 1600.0,
		},
	}
	if !reflect.DeepEqual(items[1], wantTee) {
		t.Errorf("the tee: %v\nwant %v", items[1], wantTee)
	}
	if image := items[0].(map[string]any)["image"]; image != nil {
		t.Errorf("an item without images: image %v, want null", image)
	}

	// Another user's items are never shown, even when an answer names them.
	other := a.mobileRegister(nil)
	otherUser := a.userID(other.email)
	foreign, _ := a.talk(otherUser, []string{"c-tee", "c-jeans", "c-sneakers"})
	if got := a.shownIn(other, foreign); len(got[1].items) != 0 || got[1].outfit["canSave"] != false {
		t.Errorf("another user's answer shows %v", got[1])
	}
}

func TestAnAnswerIsSavedAsOneOutfit(t *testing.T) {
	t.Parallel()
	a, m, user := wearer(t, apiOptions{})
	conversation, answers := a.talk(user, []string{"c-sneakers", "c-tee", "c-jeans", "c-bag"})
	outfits := func() int {
		return query[int](a, `SELECT count(*)::int FROM "Outfit" WHERE "userId" = $1`, user)
	}

	first := a.do(answerOutfitCall(m, answers[0]))
	a.is(first, http.StatusCreated, "")
	outfit := first.body["outfit"].(map[string]any)
	id := outfit["id"].(string)
	if outfit["isSaved"] != true || outfit["name"] != nil || outfit["occasion"] != nil || outfit["score"] != nil ||
		outfit["explanation"] != "Javob A: oq futbolka, ko‘k jinsi va oq krossovka." {
		t.Errorf("the outfit: %v", outfit)
	}
	var roles [][2]string
	for _, item := range outfit["items"].([]any) {
		it := item.(map[string]any)
		roles = append(roles, [2]string{it["wardrobeItemId"].(string), it["role"].(string)})
	}
	if want := [][2]string{{"c-sneakers", "shoes"}, {"c-tee", "top"}, {"c-jeans", "bottom"}, {"c-bag", "accessory"}}; !reflect.DeepEqual(roles, want) {
		t.Errorf("items %v, want %v (the answer's order, each with its kind's role)", roles, want)
	}
	// Among the saved outfits.
	listed := a.do(outfitsCall(m, http.MethodGet, "saved=1", nil)).body["outfits"].([]any)
	if len(listed) != 1 || listed[0].(map[string]any)["id"] != id {
		t.Errorf("saved outfits %v", listed)
	}
	if got := a.shownIn(m, conversation)[1].outfit; !reflect.DeepEqual(got, outfitOf(false, id)) {
		t.Errorf("after saving: %v", got)
	}

	// Saved again: the same outfit, no copy.
	again := a.do(answerOutfitCall(m, answers[0]))
	a.is(again, http.StatusOK, "")
	if again.text("outfit", "id") != id || outfits() != 1 {
		t.Errorf("saved again: %s, %d outfits", again.raw, outfits())
	}

	// No longer saved: the answer can be saved again, as the same outfit.
	a.is(a.do(outfitCall(m, http.MethodPatch, id, map[string]any{"isSaved": false})), http.StatusOK, "")
	if got := a.shownIn(m, conversation)[1].outfit; !reflect.DeepEqual(got, outfitOf(true, nil)) {
		t.Errorf("after unsaving: %v", got)
	}
	resaved := a.do(answerOutfitCall(m, answers[0]))
	a.is(resaved, http.StatusOK, "")
	if resaved.text("outfit", "id") != id || resaved.body["outfit"].(map[string]any)["isSaved"] != true || outfits() != 1 {
		t.Errorf("saved after unsaving: %s, %d outfits", resaved.raw, outfits())
	}

	// Deleted: saving makes a new one.
	a.is(a.do(outfitCall(m, http.MethodDelete, id, nil)), http.StatusOK, "")
	if got := a.shownIn(m, conversation)[1].outfit; !reflect.DeepEqual(got, outfitOf(true, nil)) {
		t.Errorf("after deleting: %v", got)
	}
	renewed := a.do(answerOutfitCall(m, answers[0]))
	a.is(renewed, http.StatusCreated, "")
	if renewed.text("outfit", "id") == id || outfits() != 1 {
		t.Errorf("saved after deleting: %s, %d outfits", renewed.raw, outfits())
	}
	// The answer's other metadata is kept.
	var meta map[string]any
	if err := json.Unmarshal([]byte(query[string](a, `SELECT "metadataJson" FROM "AiMessage" WHERE "id" = $1`, answers[0])), &meta); err != nil {
		t.Fatal(err)
	}
	if meta["savedOutfitId"] != renewed.text("outfit", "id") || meta["provider"] != "openai" || len(meta["referencedItemIds"].([]any)) != 4 {
		t.Errorf("metadata %v", meta)
	}
}

func TestOnlyAnOutfitOfTheUsersOwnAnswerIsSaved(t *testing.T) {
	t.Parallel()
	a, m, user := wearer(t, apiOptions{})
	_, answers := a.talk(user,
		[]string{"c-jeans", "c-chinos", "c-sneakers", "c-tee"}, // two trousers
		[]string{}, // no items
		[]string{"c-tee", "c-jeans", "c-sneakers"}, // an outfit until the shoes go
		[]string{"c-tee", "c-chinos", "c-boots"},   // an outfit until the boots' kind is unknown
	)
	for _, id := range answers[:2] {
		got := a.do(answerOutfitCall(m, id))
		a.is(got, http.StatusBadRequest, "VALIDATION_ERROR")
		if got.text("error") == "" {
			t.Errorf("no reason: %s", got.raw)
		}
	}
	a.is(a.do(call{method: http.MethodDelete, path: "/api/v1/wardrobe/items/c-sneakers", contract: "/api/v1/wardrobe/items/{id}", mobile: true, bearer: m.accessToken}), http.StatusOK, "")
	a.is(a.do(answerOutfitCall(m, answers[2])), http.StatusBadRequest, "VALIDATION_ERROR")
	// A kind the app no longer knows (older data): no outfit, not a failure.
	a.exec(`UPDATE "WardrobeItem" SET "category" = 'no-such-kind' WHERE "id" = 'c-boots'`)
	a.is(a.do(answerOutfitCall(m, answers[3])), http.StatusBadRequest, "VALIDATION_ERROR")
	if n := query[int](a, `SELECT count(*)::int FROM "Outfit" WHERE "userId" = $1`, user); n != 0 {
		t.Errorf("%d outfits stored", n)
	}

	// Not the user's answer, the user's own message, no such message: not found.
	other := a.mobileRegister(nil)
	_, foreign := a.talk(a.userID(other.email), []string{"c-tee", "c-jeans", "c-boots"})
	question := query[string](a, `SELECT "id" FROM "AiMessage" WHERE "role" = 'user' AND "conversationId" = (SELECT "conversationId" FROM "AiMessage" WHERE "id" = $1) LIMIT 1`, answers[0])
	for _, id := range []string{foreign[0], question, "no-such-message"} {
		a.is(a.do(answerOutfitCall(m, id)), http.StatusNotFound, "NOT_FOUND")
	}
}

func TestAnOutfitNoLongerSavedIsSavedAgainOnlyWhileItIsOneOutfit(t *testing.T) {
	t.Parallel()
	a, m, user := wearer(t, apiOptions{})
	_, answers := a.talk(user, []string{"c-tee", "c-jeans", "c-sneakers"})
	first := a.do(answerOutfitCall(m, answers[0]))
	a.is(first, http.StatusCreated, "")
	id := first.text("outfit", "id")
	a.is(a.do(outfitCall(m, http.MethodPatch, id, map[string]any{"isSaved": false})), http.StatusOK, "")
	// Its shoes deleted: what is left is no outfit, so it is not saved again.
	a.is(a.do(call{method: http.MethodDelete, path: "/api/v1/wardrobe/items/c-sneakers", contract: "/api/v1/wardrobe/items/{id}", mobile: true, bearer: m.accessToken}), http.StatusOK, "")
	refused := a.do(answerOutfitCall(m, answers[0]))
	a.is(refused, http.StatusBadRequest, "VALIDATION_ERROR")
	if refused.text("error") == "" {
		t.Errorf("no reason: %s", refused.raw)
	}
	if saved := query[bool](a, `SELECT "isSaved" FROM "Outfit" WHERE "id" = $1`, id); saved {
		t.Error("the outfit without shoes was saved again")
	}
	if n := query[int](a, `SELECT count(*)::int FROM "Outfit" WHERE "userId" = $1`, user); n != 1 {
		t.Errorf("%d outfits, want the one", n)
	}
}

func TestSavingAnAnswerTwiceAtOnceMakesOneOutfit(t *testing.T) {
	t.Parallel()
	a, m, user := wearer(t, apiOptions{})
	_, answers := a.talk(user, []string{"c-tee", "c-jeans", "c-sneakers"})
	var wg sync.WaitGroup
	got := make([]answer, 4)
	for i := range got {
		wg.Add(1)
		go func() {
			defer wg.Done()
			got[i] = a.do(answerOutfitCall(m, answers[0]))
		}()
	}
	wg.Wait()
	created, ids := 0, map[string]bool{}
	for _, g := range got {
		if g.status == http.StatusCreated {
			created++
		} else if g.status != http.StatusOK {
			t.Fatalf("a save answered %d: %s", g.status, g.raw)
		}
		ids[g.text("outfit", "id")] = true
	}
	if n := query[int](a, `SELECT count(*)::int FROM "Outfit" WHERE "userId" = $1`, user); created != 1 || len(ids) != 1 || n != 1 {
		t.Errorf("%d created, %d ids, %d outfits; want one of each", created, len(ids), n)
	}
}

func TestSavingAnAnswerNeedsASessionConsentAndTheSameOrigin(t *testing.T) {
	t.Parallel()
	a, _, _ := wearer(t, apiOptions{})
	a.is(a.do(call{path: "/api/v1/stylist/messages/x/outfit", contract: answerOutfitContract, mobile: true}), http.StatusUnauthorized, "UNAUTHORIZED")

	s := a.webLogin()
	user := a.userID(s.email)
	for _, row := range closet() {
		row.ID = "w-" + row.ID
		a.insertItem(user, row)
	}
	_, answers := a.talk(user, []string{"w-c-tee", "w-c-jeans", "w-c-sneakers"})
	web := func(origin string) call {
		return call{path: "/api/v1/stylist/messages/" + answers[0] + "/outfit", contract: answerOutfitContract,
			cookies: map[string]string{httpapi.AccessCookie: s.at}, headers: map[string]string{"Origin": origin}}
	}
	a.is(a.do(web("https://evil.example")), http.StatusForbidden, "FORBIDDEN")
	a.is(a.do(web("http://app.example.uz")), http.StatusCreated, "")

	a.exec(`UPDATE "LegalConsent" SET "version" = $2 WHERE "userId" = $1`, user, outdatedVersion)
	got := a.do(web("http://app.example.uz"))
	a.is(got, http.StatusForbidden, "CONSENT_REQUIRED")
	if !strings.Contains(string(got.raw), "requestId") {
		t.Errorf("no request id: %s", got.raw)
	}
}

func TestAChatAnswerShowsTheItemsItNamed(t *testing.T) {
	t.Parallel()
	w := newChatWorld(t, chatOptions{}, grounded())
	first := w.chat(map[string]any{"message": "Bugun nima kiyay?"}, key(1))
	w.is(first, http.StatusOK, "")
	stored := w.messages(w.user)
	var meta struct {
		IDs []string `json:"referencedItemIds"`
	}
	if err := json.Unmarshal([]byte(stored[1].metadata), &meta); err != nil || len(meta.IDs) != 2 {
		t.Fatalf("answer metadata %s (%v)", stored[1].metadata, err)
	}
	answerID := query[string](w.api, `SELECT m."id" FROM "AiMessage" m JOIN "AiConversation" c ON c."id" = m."conversationId"
		WHERE c."userId" = $1 AND m."role" = 'assistant'`, w.user)
	if first.text("messageId") != answerID {
		t.Errorf("messageId %q, want the stored answer %q", first.text("messageId"), answerID)
	}
	var shownIDs []string
	for _, item := range first.body["items"].([]any) {
		it := item.(map[string]any)
		shownIDs = append(shownIDs, it["id"].(string))
		if want := query[string](w.api, `SELECT "category" FROM "WardrobeItem" WHERE "id" = $1`, it["id"]); it["category"] != want {
			t.Errorf("item %v: category %v, want %s", it["id"], it["category"], want)
		}
	}
	if !reflect.DeepEqual(shownIDs, meta.IDs) {
		t.Errorf("items %v, want the answer's %v in its order", shownIDs, meta.IDs)
	}
	// Two items are never an outfit (the closet has no dress).
	if got := first.body["outfit"]; !reflect.DeepEqual(got, outfitOf(false, nil)) {
		t.Errorf("outfit %v", got)
	}
	w.is(w.do(answerOutfitCall(w.m, answerID)), http.StatusBadRequest, "VALIDATION_ERROR")

	// The replay shows the same.
	replay := w.chat(map[string]any{"message": "Bugun nima kiyay?"}, key(1))
	w.is(replay, http.StatusOK, "")
	if !jsonEqual(replay.body, first.body) {
		t.Errorf("replay %s, want %s", replay.raw, first.raw)
	}
}
