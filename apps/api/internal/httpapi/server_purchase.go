package httpapi

import (
	"context"
	"errors"
	"net/http"
	"strconv"
	"time"
	"unicode"
	"unicode/utf8"

	"lookly/internal/advisor"
	"lookly/internal/ai"
	"lookly/internal/apierr"
	"lookly/internal/appsettings"
	"lookly/internal/engine"
	"lookly/internal/httpapi/contract"
	"lookly/internal/i18n"
	"lookly/internal/vision"
	"lookly/internal/wardrobe"
)

// The buying advisor's purchase checks (BA2, docs/plan/BA2.md).

var (
	// msgTooManyChecks: wardrobe.MaxChecksAnalysing of the user's checks
	// are analysing.
	msgTooManyChecks = i18n.T("Oldingi tekshiruvlaringiz hali tahlil qilinmoqda. Ulardan biri tugagach, yana urinib ko‘ring.",
		"Your earlier checks are still being analysed. Try again once one of them is done.",
		"Ваши предыдущие проверки ещё анализируются. Попробуйте снова, когда одна из них завершится.")
	// msgCheckAttempts: wardrobe.DailyCheckAttempts photos were processed
	// today without a check coming of them.
	msgCheckAttempts = i18n.P("Bugun %d ta rasm tekshiruvga o‘tmadi. Limit Toshkent vaqti bilan yarim tunda yangilanadi.",
		"Today %d photo did not make it to a check. The limit resets at midnight Tashkent time.",
		"Today %d photos did not make it to a check. The limit resets at midnight Tashkent time.",
		"Сегодня %d фото не прошло проверку. Лимит обновится в полночь по ташкентскому времени.",
		"Сегодня %d фото не прошли проверку. Лимит обновится в полночь по ташкентскому времени.",
		"Сегодня %d фото не прошли проверку. Лимит обновится в полночь по ташкентскому времени.").N(wardrobe.DailyCheckAttempts)
	msgCheckReplayGone = i18n.T("Bu so‘rov bilan yuborilgan tekshiruv o‘chirilgan",
		"The check sent with this request has been deleted", "Проверка, отправленная этим запросом, удалена")
	// msgCheckNotReady: a correction or "Sotib oldim" of a check that is
	// not ready.
	msgCheckNotReady = i18n.T("Kiyim hali tahlil qilinmagan.", "The garment has not been analysed yet.", "Вещь ещё не проанализирована.")
	// msgCheckAdded: a correction of a check added to the wardrobe.
	msgCheckAdded = i18n.T("Bu kiyim garderobingizga qo‘shilgan: uni garderobda tuzating.",
		"This garment is in your wardrobe now: correct it there.",
		"Эта вещь уже в вашем гардеробе: исправьте её там.")
	// msgCheckNotFailed: a retry of a check that is analysing, ready or
	// rejected.
	msgCheckNotFailed = i18n.T("Bu tekshiruv hozir tahlil qilinmoqda yoki allaqachon tugagan.",
		"This check is being analysed right now or is already finished.",
		"Эта проверка сейчас анализируется или уже завершена.")
	// msgCheckItemGone: "Sotib oldim" of a check whose item was deleted.
	msgCheckItemGone = i18n.T("Bu kiyim garderobga qo‘shilgan edi va keyin o‘chirilgan.",
		"This garment was added to the wardrobe and deleted from it since.",
		"Эта вещь была добавлена в гардероб и затем удалена.")
)

// adviceLocks are the Premium-only parts of a check's result the user is
// refused now, and whether the colour profile may be read at all.
func (s *Server) adviceLocks(ctx context.Context, userID string) (wardrobe.AdviceLocks, error) {
	a, err := s.access(ctx, userID)
	if err != nil {
		return wardrobe.AdviceLocks{}, err
	}
	if !s.features(ctx).ColorProfileOn {
		// Off for everybody: nothing is judged by a colour profile, and
		// nothing is offered as Premium.
		return wardrobe.AdviceLocks{Balance: a.Locked(appsettings.PremiumWardrobeInsights)}, nil
	}
	return wardrobe.AdviceLocks{
		ColorProfileUsed: true, ColorProfile: a.Locked(appsettings.PremiumColorProfile), Balance: a.Locked(appsettings.PremiumWardrobeInsights),
	}, nil
}

// CreatePurchaseCheck: a photo of a garment the user thinks of buying is
// stored and accepted as a check, whose analysis runs in the worker. Refused
// before a byte of the body is read while the feature is off, Premium-only
// for the user, or the vision AI is off; a retry with the same
// Idempotency-Key answers with that check as it is now.
func (s *Server) CreatePurchaseCheck(ctx context.Context, request contract.CreatePurchaseCheckRequestObject) (contract.CreatePurchaseCheckResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	features := s.features(ctx)
	if !features.BuyingAdvisorOn {
		return nil, apierr.New(apierr.FeatureDisabled)
	}
	if err := s.premiumOnly(ctx, id.UserID, appsettings.PremiumBuyingAdvisor); err != nil {
		return nil, err
	}
	// A check is never analysed without the vision AI (the analyzer also
	// refuses the rollout and the mock in production).
	if features.VisionAIOff {
		return nil, apierr.New(apierr.AiUnavailable)
	}
	leave, ok := s.uploads.enter(id.UserID)
	if !ok {
		return nil, serverBusy()
	}
	defer leave()
	form, refusal := readUploadForm(request.Body)
	if refusal != nil {
		return nil, refusal
	}
	switch {
	case form.file == nil:
		return nil, apierr.With(apierr.BadRequest, msgNoFile)
	case !isDeclaredImage(form.file.contentType):
		return nil, apierr.New(apierr.UnsupportedImageFormat)
	case form.file.tooLarge:
		return nil, apierr.With(apierr.PayloadTooLarge, msgImageTooLarge)
	}
	up := wardrobe.CheckUpload{
		UserID: id.UserID, File: form.file.data, FileName: form.file.name, HintName: form.file.name, Fields: form.fields,
	}
	if form.hint != "" {
		up.HintName = form.hint
	}
	if key := request.Params.IdempotencyKey; key != nil {
		up.IdempotencyKey = *key
	}
	created, err := s.s.Checks.Create(ctx, up)
	if err != nil {
		if stalled(err) {
			if info := infoFrom(ctx); info != nil {
				info.log.Error("a purchase check ran out of time", "requestId", info.id, "userId", id.UserID, "err", err.Error())
			}
		}
		return nil, checkError(err)
	}
	locks, err := s.adviceLocks(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	body, err := s.checkBody(ctx, id.UserID, created.Check, locks)
	if err != nil {
		return nil, err
	}
	return checkCreatedResponse{body: checkResponse{Check: body}, replayed: created.Replayed}, nil
}

// checkError is a refused check as the contract answers it: an upload's
// refusals, and the check's own.
func checkError(err error) error {
	var small *wardrobe.WardrobeTooSmallError
	var daily *wardrobe.DailyLimitError
	var failure *vision.Failure
	switch {
	case errors.As(err, &failure) && failure.Kind == vision.AIUnavailable:
		// Strict: the owner's switch, the rollout or the development mock
		// on a deployed server; no analysis will be made of it.
		return apierr.New(apierr.AiUnavailable)
	case errors.As(err, &small):
		e := apierr.New(apierr.WardrobeTooSmall)
		e.Details = []apierr.Detail{{Path: "minimum", Message: i18n.Same(strconv.Itoa(small.Min))}}
		return e
	case errors.Is(err, wardrobe.ErrTooManyChecks):
		e := apierr.With(apierr.RateLimited, msgTooManyChecks)
		e.RetryAfter = tooManyAnalysingWait
		return e
	case errors.As(err, &daily):
		e := apierr.With(apierr.AiQuotaExceeded, msgCheckAttempts)
		e.RetryAfter = daily.RetryAfter
		return e
	case errors.Is(err, wardrobe.ErrReplayGone):
		return apierr.With(apierr.NotFound, msgCheckReplayGone)
	}
	return uploadError(err)
}

// ListPurchaseChecks: the caller's checks of the last week, newest first.
// Readable whatever the switches say (the user's own data).
func (s *Server) ListPurchaseChecks(ctx context.Context, _ contract.ListPurchaseChecksRequestObject) (contract.ListPurchaseChecksResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	locks, err := s.adviceLocks(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	checks, err := s.s.Checks.List(ctx, id.UserID, locks)
	if err != nil {
		return nil, err
	}
	// The count is for showing: the list comes without it when it cannot be
	// read.
	var left *int
	if n, err := s.s.Quotas.Remaining(ctx, id.UserID, ai.PurchaseCheck); err == nil {
		left = &n
	} else if info := infoFrom(ctx); info != nil && !errors.Is(ctx.Err(), context.Canceled) { // the user did not just leave
		info.log.Error("today's remaining purchase checks could not be read", "requestId", info.id, "userId", id.UserID, "err", err.Error())
	}
	lang := i18n.FromContext(ctx)
	now := s.now()
	body := checkListBody{Checks: make([]checkSummaryBody, len(checks)), RemainingToday: left}
	for i, c := range checks {
		summary := checkSummaryBody{
			ID: c.ID, State: c.State, Image: s.imageBody(c.Image, now), AddedItemID: c.AddedItemID,
			CreatedAt: isoMillis(c.CreatedAt), ExpiresAt: isoMillis(c.ExpiresAt()),
		}
		if c.Garment != nil && c.Level != "" {
			level, label, name := c.Level, advisor.LevelLabel(c.Level).In(lang), garmentName(*c.Garment, lang)
			summary.Level, summary.LevelLabel, summary.Name = &level, &label, &name
		}
		body.Checks[i] = summary
	}
	return checkListResponse{body}, nil
}

// GetPurchaseCheck: one check of the caller's, its result worked out from
// the wardrobe as it is now.
func (s *Server) GetPurchaseCheck(ctx context.Context, request contract.GetPurchaseCheckRequestObject) (contract.GetPurchaseCheckResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	locks, err := s.adviceLocks(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	check, err := s.s.Checks.Get(ctx, id.UserID, itemID(request.Id), locks)
	if err != nil {
		return nil, wardrobeError(err)
	}
	body, err := s.checkBody(ctx, id.UserID, check, locks)
	if err != nil {
		return nil, err
	}
	return checkGetResponse{checkResponse{Check: body}}, nil
}

// DeletePurchaseCheck: a check of the caller's and its pictures (not those
// of a check added to the wardrobe).
func (s *Server) DeletePurchaseCheck(ctx context.Context, request contract.DeletePurchaseCheckRequestObject) (contract.DeletePurchaseCheckResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	if err := s.s.Checks.Delete(ctx, id.UserID, itemID(request.Id)); err != nil {
		return nil, wardrobeError(err)
	}
	return contract.DeletePurchaseCheck200JSONResponse{Ok: true}, nil
}

// CorrectPurchaseCheck: the user corrects the checked garment (its
// category, subcategory, colours and pattern); the result is worked out
// again at once, with no AI call. Allowed whatever the switches say: the
// check is the user's and no AI is used.
func (s *Server) CorrectPurchaseCheck(ctx context.Context, request contract.CorrectPurchaseCheckRequestObject) (contract.CorrectPurchaseCheckResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	b := request.Body
	patch := wardrobe.CheckPatch{Subcategory: itemField(b.Subcategory), Pattern: itemField(b.Pattern), Colors: texts(b.Colors)}
	if b.Category != nil {
		category := string(*b.Category)
		patch.Category = &category
	}
	locks, err := s.adviceLocks(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	check, err := s.s.Checks.Correct(ctx, id.UserID, itemID(request.Id), patch, locks)
	switch {
	case errors.Is(err, wardrobe.ErrNotReady):
		return nil, apierr.With(apierr.Conflict, msgCheckNotReady)
	case errors.Is(err, wardrobe.ErrCheckAdded):
		return nil, apierr.With(apierr.Conflict, msgCheckAdded)
	case err != nil:
		return nil, wardrobeError(err)
	}
	body, err := s.checkBody(ctx, id.UserID, check, locks)
	if err != nil {
		return nil, err
	}
	return checkCorrectedResponse{checkResponse{Check: body}}, nil
}

// RetryPurchaseCheck: a failed check is analysed again, for a new unit of
// the day's checks; refused as a new check is while the feature is off,
// Premium-only for the user or the vision AI is off.
func (s *Server) RetryPurchaseCheck(ctx context.Context, request contract.RetryPurchaseCheckRequestObject) (contract.RetryPurchaseCheckResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	features := s.features(ctx)
	if !features.BuyingAdvisorOn {
		return nil, apierr.New(apierr.FeatureDisabled)
	}
	if err := s.premiumOnly(ctx, id.UserID, appsettings.PremiumBuyingAdvisor); err != nil {
		return nil, err
	}
	if features.VisionAIOff {
		return nil, apierr.New(apierr.AiUnavailable)
	}
	check, err := s.s.Checks.Retry(ctx, id.UserID, itemID(request.Id))
	switch {
	case errors.Is(err, wardrobe.ErrNotFound):
		return nil, apierr.New(apierr.NotFound)
	case errors.Is(err, wardrobe.ErrCheckNotFailed):
		return nil, apierr.With(apierr.Conflict, msgCheckNotFailed)
	case err != nil:
		return nil, checkError(err)
	}
	locks, err := s.adviceLocks(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	body, err := s.checkBody(ctx, id.UserID, check, locks)
	if err != nil {
		return nil, err
	}
	return checkRetriedResponse{checkResponse{Check: body}}, nil
}

// AddPurchaseCheckToWardrobe ("Sotib oldim"): the checked garment becomes
// a wardrobe item with the check's pictures and attributes; no analysis and
// no unit of any limit. A repeat answers the item it became (200). Allowed
// whatever the switches say: no AI is used, and the wardrobe's limits hold.
func (s *Server) AddPurchaseCheckToWardrobe(ctx context.Context, request contract.AddPurchaseCheckToWardrobeRequestObject) (contract.AddPurchaseCheckToWardrobeResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	added, err := s.s.Checks.AddToWardrobe(ctx, id.UserID, itemID(request.Id))
	var tier *wardrobe.TierLimitError
	switch {
	case errors.Is(err, wardrobe.ErrNotFound):
		return nil, apierr.New(apierr.NotFound)
	case errors.Is(err, wardrobe.ErrNotReady):
		return nil, apierr.With(apierr.Conflict, msgCheckNotReady)
	case errors.Is(err, wardrobe.ErrAddedItemGone):
		return nil, apierr.With(apierr.Conflict, msgCheckItemGone)
	case errors.As(err, &tier), errors.Is(err, wardrobe.ErrWardrobeFull):
		return nil, uploadError(err)
	case err != nil:
		return nil, err
	}
	// The item can be deleted (another device) between the addition and
	// this read: NOT_FOUND, as any item gone.
	item, err := s.s.Wardrobe.Get(ctx, id.UserID, added.ItemID)
	if err != nil {
		return nil, wardrobeError(err)
	}
	return checkAddedResponse{body: wardrobeItemOnly{Item: s.itemBody(item)}, again: added.Again}, nil
}

// checkBody is a check of the user's in the contract's shape, in the
// request's language. A ready check read without its result (a replay)
// gets it here.
func (s *Server) checkBody(ctx context.Context, userID string, c wardrobe.Check, locks wardrobe.AdviceLocks) (checkBodyJSON, error) {
	if c.Garment != nil && c.Advice == nil {
		read, err := s.s.Checks.Get(ctx, userID, c.ID, locks)
		if err != nil {
			return checkBodyJSON{}, err
		}
		c = read
	}
	lang := i18n.FromContext(ctx)
	now := s.now()
	body := checkBodyJSON{
		ID: c.ID, State: c.State, Reason: c.Reason, Image: s.imageBody(c.Image, now), AddedItemID: c.AddedItemID,
		CreatedAt: isoMillis(c.CreatedAt), UpdatedAt: isoMillis(c.UpdatedAt), ExpiresAt: isoMillis(c.ExpiresAt()),
	}
	if c.Reason != nil {
		text, ok := uploadMessages[*c.Reason]
		if !ok {
			text = msgImageNotAnalysable
		}
		message := text.In(lang)
		body.Message = &message
	}
	if c.Garment != nil {
		g := c.Garment
		body.Garment = &checkGarmentBody{
			Name: garmentName(*g, lang), Category: g.Category, Subcategory: g.Subcategory, Colors: g.Colors, Pattern: g.Pattern,
			Material: g.Material, SleeveLength: g.SleeveLength, Fit: g.Fit, Style: g.Style, Season: g.Season, Gender: g.Gender,
			Formality: g.Formality, Confidences: g.Confidences, WasCorrected: g.WasCorrected, CorrectionLog: g.CorrectionLog,
		}
	}
	if c.Advice != nil {
		result := s.resultBody(*c.Advice, c, lang, now)
		body.Result = &result
	}
	return body, nil
}

// garmentName is what was recognised, in words: the item's name in lang,
// its first letter upper case.
func garmentName(g wardrobe.Item, lang i18n.Lang) string {
	name := engine.DisplayNameIn(wardrobe.GarmentItem(g), lang)
	r, size := utf8.DecodeRuneInString(name)
	if r == utf8.RuneError {
		return name
	}
	return string(unicode.ToUpper(r)) + name[size:]
}

// resultBody is a check's result in the contract's shape: the fixed text
// (no AI text is written before BA2.5), labels in lang, signed pictures.
func (s *Server) resultBody(a wardrobe.Advice, c wardrobe.Check, lang i18n.Lang, now time.Time) checkResultBody {
	r := a.Result
	body := checkResultBody{
		Verdict:     checkVerdictBody{Level: r.Level, Label: advisor.LevelLabel(r.Level).In(lang), Reasons: make([]checkReasonBody, len(r.Reasons))},
		Text:        checkTextBody{State: "none", Source: "rules", Text: advisor.Text(r).In(lang)},
		OutfitCount: min(r.Outfits, r.OutfitCap), OutfitsCapped: r.Capped, OutfitCap: r.OutfitCap,
		Outfits: make([]checkOutfitBody, len(r.Best)), Occasions: make([]checkOccasionBody, len(r.Occasions)),
		Missing: append([]string{}, r.Missing...), Similar: make([]checkSimilarBody, len(r.Similar)), SameKind: r.SameKind,
		ColorFit: checkColorFitBody{Locked: r.Color.Locked, HasProfile: r.Color.HasProfile},
		Style:    checkStyleBody{DislikedStyle: r.Style.DislikedStyle, DislikedColor: r.Style.DislikedColor, Matches: r.Style.Matches},
		Gaps:     make([]checkGapBody, len(r.Gaps)),
	}
	if r.Style.Matches {
		label := advisor.StyleMatchesLabel().In(lang)
		body.Style.Label = &label
		if matched := r.Style.MatchedStyle; matched != "" {
			body.Style.MatchedStyle = &matched
		}
	}
	if r.Slot != "" {
		slot := string(r.Slot)
		body.Slot = &slot
	}
	for i, reason := range r.Reasons {
		body.Verdict.Reasons[i] = checkReasonBody{Code: reason, Label: advisor.ReasonLabel(reason).In(lang)}
	}
	garmentImage := s.imageBody(c.Image, now)
	imageOf := func(itemID string) *imageBody {
		img, ok := a.Images[itemID]
		if !ok {
			return nil
		}
		b := s.imageBody(*img, now)
		return &b
	}
	for i, outfit := range r.Best {
		o := checkOutfitBody{Score: int(outfit.Score), Pieces: make([]checkPieceBody, len(outfit.Items))}
		for j, piece := range outfit.Items {
			p := checkPieceBody{Slot: string(piece.Slot)}
			if piece.Item.ID == engine.GarmentID {
				p.Garment, p.Image = true, &garmentImage
			} else {
				itemID := piece.Item.ID
				p.ItemID, p.Image = &itemID, imageOf(itemID)
			}
			o.Pieces[j] = p
		}
		body.Outfits[i] = o
	}
	for i, oc := range r.Occasions {
		body.Occasions[i] = checkOccasionBody{Occasion: oc.Occasion, Count: oc.Good}
	}
	for i, sim := range r.Similar {
		body.Similar[i] = checkSimilarBody{ItemID: sim.ItemID, Level: sim.Level, Label: advisor.SimilarityLabel(sim.Level).In(lang), Image: imageOf(sim.ItemID)}
	}
	if r.Color.Fit != "" {
		fit, label := r.Color.Fit, advisor.ColorFitLabel(r.Color.Fit).In(lang)
		body.ColorFit.Fit, body.ColorFit.Label = &fit, &label
	}
	for i, gap := range r.Gaps {
		body.Gaps[i] = checkGapBody{Kind: gap.Kind, Kinds: gap.Kinds}
	}
	if r.Balance != nil {
		body.Balance = &checkBalanceBody{Before: r.Balance.Before, After: r.Balance.After}
	}
	return body
}

type checkGarmentBody struct {
	Name          string                `json:"name"`
	Category      string                `json:"category"`
	Subcategory   *string               `json:"subcategory"`
	Colors        []string              `json:"colors"`
	Pattern       *string               `json:"pattern"`
	Material      *string               `json:"material"`
	SleeveLength  *string               `json:"sleeveLength"`
	Fit           *string               `json:"fit"`
	Style         *string               `json:"style"`
	Season        []string              `json:"season"`
	Gender        *string               `json:"gender"`
	Formality     *string               `json:"formality"`
	Confidences   map[string]float64    `json:"confidences"`
	WasCorrected  bool                  `json:"wasCorrected"`
	CorrectionLog []wardrobe.Correction `json:"correctionLog"`
}

type checkReasonBody struct {
	Code  string `json:"code"`
	Label string `json:"label"`
}

type checkVerdictBody struct {
	Level   string            `json:"level"`
	Label   string            `json:"label"`
	Reasons []checkReasonBody `json:"reasons"`
}

type checkTextBody struct {
	State  string `json:"state"`
	Source string `json:"source"`
	Text   string `json:"text"`
}

type checkPieceBody struct {
	Slot    string     `json:"slot"`
	Garment bool       `json:"garment"`
	ItemID  *string    `json:"itemId"`
	Image   *imageBody `json:"image"`
}

type checkOutfitBody struct {
	Score  int              `json:"score"`
	Pieces []checkPieceBody `json:"pieces"`
}

type checkOccasionBody struct {
	Occasion string `json:"occasion"`
	Count    int    `json:"count"`
}

type checkSimilarBody struct {
	ItemID string     `json:"itemId"`
	Level  string     `json:"level"`
	Label  string     `json:"label"`
	Image  *imageBody `json:"image"`
}

type checkColorFitBody struct {
	Fit        *string `json:"fit"`
	Label      *string `json:"label"`
	Locked     bool    `json:"locked"`
	HasProfile bool    `json:"hasProfile"`
}

type checkStyleBody struct {
	DislikedStyle bool    `json:"dislikedStyle"`
	DislikedColor bool    `json:"dislikedColor"`
	Matches       bool    `json:"matches"`
	MatchedStyle  *string `json:"matchedStyle,omitempty"`
	Label         *string `json:"label"`
}

type checkGapBody struct {
	Kind  string   `json:"kind"`
	Kinds []string `json:"kinds"`
}

type checkBalanceBody struct {
	Before int `json:"before"`
	After  int `json:"after"`
}

type checkResultBody struct {
	Verdict       checkVerdictBody    `json:"verdict"`
	Text          checkTextBody       `json:"text"`
	Slot          *string             `json:"slot"`
	OutfitCount   int                 `json:"outfitCount"`
	OutfitsCapped bool                `json:"outfitsCapped"`
	OutfitCap     int                 `json:"outfitCap"`
	Outfits       []checkOutfitBody   `json:"outfits"`
	Occasions     []checkOccasionBody `json:"occasions"`
	Missing       []string            `json:"missing"`
	Similar       []checkSimilarBody  `json:"similar"`
	SameKind      int                 `json:"sameKind"`
	ColorFit      checkColorFitBody   `json:"colorFit"`
	Style         checkStyleBody      `json:"style"`
	Gaps          []checkGapBody      `json:"gaps"`
	Balance       *checkBalanceBody   `json:"balance"`
}

type checkBodyJSON struct {
	ID          string            `json:"id"`
	State       string            `json:"state"`
	Reason      *string           `json:"reason"`
	Message     *string           `json:"message"`
	Image       imageBody         `json:"image"`
	Garment     *checkGarmentBody `json:"garment"`
	Result      *checkResultBody  `json:"result"`
	AddedItemID *string           `json:"addedItemId"`
	CreatedAt   string            `json:"createdAt"`
	UpdatedAt   string            `json:"updatedAt"`
	ExpiresAt   string            `json:"expiresAt"`
}

type checkResponse struct {
	Check checkBodyJSON `json:"check"`
}

type checkSummaryBody struct {
	ID          string    `json:"id"`
	State       string    `json:"state"`
	Level       *string   `json:"level"`
	LevelLabel  *string   `json:"levelLabel"`
	Name        *string   `json:"name"`
	Image       imageBody `json:"image"`
	AddedItemID *string   `json:"addedItemId"`
	CreatedAt   string    `json:"createdAt"`
	ExpiresAt   string    `json:"expiresAt"`
}

type checkListBody struct {
	Checks         []checkSummaryBody `json:"checks"`
	RemainingToday *int               `json:"remainingToday,omitempty"`
}

type checkCreatedResponse struct {
	body     checkResponse
	replayed bool
}

func (r checkCreatedResponse) VisitCreatePurchaseCheckResponse(w http.ResponseWriter) error {
	if r.replayed {
		w.Header().Set("Idempotent-Replayed", "true")
	}
	return writeJSON(w, http.StatusAccepted, r.body)
}

type checkGetResponse struct{ body checkResponse }

func (r checkGetResponse) VisitGetPurchaseCheckResponse(w http.ResponseWriter) error {
	return writeJSON(w, http.StatusOK, r.body)
}

type checkListResponse struct{ body checkListBody }

func (r checkListResponse) VisitListPurchaseChecksResponse(w http.ResponseWriter) error {
	return writeJSON(w, http.StatusOK, r.body)
}

type checkCorrectedResponse struct{ body checkResponse }

func (r checkCorrectedResponse) VisitCorrectPurchaseCheckResponse(w http.ResponseWriter) error {
	return writeJSON(w, http.StatusOK, r.body)
}

type checkRetriedResponse struct{ body checkResponse }

func (r checkRetriedResponse) VisitRetryPurchaseCheckResponse(w http.ResponseWriter) error {
	return writeJSON(w, http.StatusAccepted, r.body)
}

type checkAddedResponse struct {
	body  wardrobeItemOnly
	again bool
}

func (r checkAddedResponse) VisitAddPurchaseCheckToWardrobeResponse(w http.ResponseWriter) error {
	if r.again {
		return writeJSON(w, http.StatusOK, r.body)
	}
	return writeJSON(w, http.StatusCreated, r.body)
}
