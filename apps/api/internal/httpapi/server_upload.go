package httpapi

import (
	"context"
	"errors"
	"io"
	"mime"
	"mime/multipart"
	"net/http"
	"strconv"
	"strings"
	"sync"
	"time"

	"lookly/internal/apierr"
	"lookly/internal/httpapi/contract"
	"lookly/internal/i18n"
	"lookly/internal/idempotency"
	"lookly/internal/imaging"
	"lookly/internal/subscriptions"
	"lookly/internal/vision"
	"lookly/internal/wardrobe"
)

// The upload's limits, the Next.js API's: the whole request, and the
// picture in it.
const (
	UploadBodyLimit = 10 << 20
	MaxImageBytes   = imaging.MaxBytes
	// UploadTimeout is the upload's time: receiving the picture (a phone
	// on a slow connection), waiting for a processing slot, processing.
	UploadTimeout = 90 * time.Second
)

// The upload's own messages (the Next.js API's, but for the limits and the
// busy server, which it did not have).
var (
	msgNoContentLength = i18n.T("So‘rov hajmi ko‘rsatilmagan", "The request size is not given", "Размер запроса не указан")
	msgNotMultipart    = i18n.T("multipart/form-data kutilgan", "multipart/form-data expected", "Ожидается multipart/form-data")
	msgBadForm         = i18n.T("Yaroqsiz forma ma’lumotlari", "Invalid form data", "Некорректные данные формы")
	msgNoFile          = i18n.T("Rasm fayli topilmadi", "No image file found", "Файл изображения не найден")
	msgImageTooLarge   = i18n.T("Rasm hajmi 8 MB dan oshmasligi kerak", "The image must not exceed 8 MB", "Размер изображения не должен превышать 8 МБ")
	msgReplayGone      = i18n.T("Bu so‘rov bilan yuklangan rasm o‘chirilgan",
		"The image uploaded with this request has been deleted", "Изображение, загруженное этим запросом, удалено")
	msgBusy = i18n.T("Server hozir band. Birozdan so‘ng qayta urinib ko‘ring.",
		"The server is busy right now. Please try again shortly.", "Сервер сейчас занят. Повторите попытку чуть позже.")

	msgWardrobeFull = i18n.P("Garderobingizda %d ta kiyim bor. Yangisini qo‘shish uchun avval keraksizlarini o‘chiring.",
		"Your wardrobe has %d item. To add a new one, first delete the ones you no longer need.",
		"Your wardrobe has %d items. To add a new one, first delete the ones you no longer need.",
		"В вашем гардеробе %d вещь. Чтобы добавить новую, сначала удалите ненужные.",
		"В вашем гардеробе %d вещи. Чтобы добавить новую, сначала удалите ненужные.",
		"В вашем гардеробе %d вещей. Чтобы добавить новую, сначала удалите ненужные.").N(wardrobe.MaxItems)
	msgDailyUploads = i18n.P("Bugun %d ta rasm yukladingiz. Limit Toshkent vaqti bilan yarim tunda yangilanadi.",
		"You have uploaded %d photo today. The limit resets at midnight Tashkent time.",
		"You have uploaded %d photos today. The limit resets at midnight Tashkent time.",
		"Сегодня вы загрузили %d фото. Лимит обновится в полночь по ташкентскому времени.",
		"Сегодня вы загрузили %d фото. Лимит обновится в полночь по ташкентскому времени.",
		"Сегодня вы загрузили %d фото. Лимит обновится в полночь по ташкентскому времени.").N(wardrobe.DailyUploads)
)

// busyRetryAfter is what a client is told to wait when the server could
// not take or process its picture now.
const busyRetryAfter = 15 * time.Second

// How many uploads are received and processed at a time. An upload holds
// its picture in memory from the first byte of the body to the answer, so
// the number of them is bounded before a body is read: the whole server's,
// and one user's (a phone sends one picture at a time; the second is a retry
// that overtook its first).
const (
	MaxUploadsInFlight = 16
	MaxUploadsPerUser  = 2
)

// inFlight counts the uploads being served.
type inFlight struct {
	mu      sync.Mutex
	total   int
	perUser map[string]int
}

// enter takes a place for an upload of the user's, if there is one; the
// caller leaves with the returned function.
func (f *inFlight) enter(userID string) (leave func(), ok bool) {
	f.mu.Lock()
	defer f.mu.Unlock()
	if f.total >= MaxUploadsInFlight || f.perUser[userID] >= MaxUploadsPerUser {
		return nil, false
	}
	if f.perUser == nil {
		f.perUser = map[string]int{}
	}
	f.total++
	f.perUser[userID]++
	return func() {
		f.mu.Lock()
		defer f.mu.Unlock()
		f.total--
		if f.perUser[userID]--; f.perUser[userID] == 0 {
			delete(f.perUser, userID)
		}
	}, true
}

func serverBusy() *apierr.Error {
	e := apierr.With(apierr.AiUnavailable, msgBusy)
	e.RetryAfter = busyRetryAfter
	return e
}

// declaredImageTypes are the types a picture may be sent as. What it is is
// decided by its bytes; HEIC, HEIF and AVIF are converted by the client.
var declaredImageTypes = []string{"image/jpeg", "image/jpg", "image/png", "image/webp"}

// UploadHeaders judges the headers of an upload before its body is read, in
// the Next.js API's order: the Idempotency-Key, the declared length (there
// must be one, within the limit), the form's type.
func UploadHeaders(r *http.Request) *apierr.Error {
	key, present, refusal := IdempotencyKey(r)
	if refusal != nil {
		return refusal
	}
	if present {
		r.Header.Set("Idempotency-Key", key) // as it counts: without the white space around it
	}
	return FormHeaders(r)
}

// FormHeaders judges the headers of a form with a picture before its body
// is read, as the Next.js parseForm does: the declared length (there must
// be one, within the limit), then the form's type.
func FormHeaders(r *http.Request) *apierr.Error {
	switch {
	case r.ContentLength < 0:
		return apierr.With(apierr.PayloadTooLarge, msgNoContentLength)
	case r.ContentLength > UploadBodyLimit:
		return apierr.New(apierr.PayloadTooLarge)
	}
	if !strings.HasPrefix(strings.ToLower(r.Header.Get("Content-Type")), "multipart/form-data") {
		return apierr.With(apierr.UnsupportedMediaType, msgNotMultipart)
	}
	// A form of another type, or one whose parts cannot be told apart, is
	// no form.
	if mediaType, params, err := mime.ParseMediaType(r.Header.Get("Content-Type")); err != nil || mediaType != "multipart/form-data" || params["boundary"] == "" {
		return apierr.With(apierr.BadRequest, msgBadForm)
	}
	return nil
}

// CreateWardrobeItem: an uploaded picture is stored and accepted as an
// upload, whose garment analysis runs in the worker (docs/plan/B12.md). A
// retry with the same Idempotency-Key answers with that upload as it is now.
func (s *Server) CreateWardrobeItem(ctx context.Context, request contract.CreateWardrobeItemRequestObject) (contract.CreateWardrobeItemResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	// Before a byte of the body is read.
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
	up := wardrobe.Upload{
		UserID: id.UserID, File: form.file.data, FileName: form.file.name, HintName: form.file.name, Fields: form.fields,
	}
	if form.hint != "" {
		up.HintName = form.hint
	}
	if key := request.Params.IdempotencyKey; key != nil {
		up.IdempotencyKey = *key
	}
	created, err := s.s.Uploads.Create(ctx, up)
	if err != nil {
		if stalled(err) {
			if info := infoFrom(ctx); info != nil {
				info.log.Error("an upload ran out of time", "requestId", info.id, "userId", id.UserID, "err", err.Error())
			}
		}
		return nil, uploadError(err)
	}
	return uploadResponse{body: acceptedResponse{Upload: s.acceptedBody(created.Upload, i18n.FromContext(ctx))}, replayed: created.Replayed}, nil
}

// ListWardrobeUploads: the caller's uploads that are not items yet.
func (s *Server) ListWardrobeUploads(ctx context.Context, _ contract.ListWardrobeUploadsRequestObject) (contract.ListWardrobeUploadsResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	uploads, more, err := s.s.Uploads.List(ctx, id.UserID)
	if err != nil {
		return nil, err
	}
	body := uploadListBody{Uploads: make([]acceptedBody, len(uploads)), HasMore: more}
	for i, up := range uploads {
		body.Uploads[i] = s.acceptedBody(up, i18n.FromContext(ctx))
	}
	return uploadListResponse{body}, nil
}

// RetryWardrobeUpload: a failed upload of the caller's analysed again.
func (s *Server) RetryWardrobeUpload(ctx context.Context, request contract.RetryWardrobeUploadRequestObject) (contract.RetryWardrobeUploadResponseObject, error) {
	id, ok := identityFrom(ctx)
	if !ok {
		return nil, apierr.New(apierr.Unauthorized)
	}
	retried, err := s.s.Uploads.Retry(ctx, id.UserID, itemID(request.Id))
	var failure *vision.Failure
	switch {
	case err == nil:
		return retryResponse{acceptedResponse{Upload: s.acceptedBody(retried, i18n.FromContext(ctx))}}, nil
	case errors.Is(err, wardrobe.ErrNotFound):
		return nil, apierr.New(apierr.NotFound)
	case errors.Is(err, wardrobe.ErrNotFailed):
		return nil, apierr.With(apierr.Conflict, msgNotFailed)
	case errors.Is(err, wardrobe.ErrTooManyAnalysing):
		return nil, tooManyAnalysingError()
	case errors.As(err, &failure):
		return nil, analysisError(failure)
	}
	return nil, err
}

// msgNotFailed: a retry of an upload that is analysing or rejected.
var msgNotFailed = i18n.T("Bu rasm hozir tahlil qilinmoqda yoki kiyim deb tanilmagan.",
	"This photo is being analysed right now or was not recognised as a garment.",
	"Это фото сейчас анализируется или не было распознано как вещь.")

// uploadMessages say what became of a failed or rejected upload.
var uploadMessages = map[string]i18n.Text{
	wardrobe.ReasonAIUnavailable: i18n.T("Kiyimni hozir tahlil qilib bo‘lmadi. Birozdan so‘ng qayta urinib ko‘ring.",
		"The garment could not be analysed right now. Please try again shortly.",
		"Сейчас не удалось проанализировать вещь. Повторите попытку чуть позже."),
	wardrobe.ReasonImageRejected: msgImageNotAnalysable,
	vision.MultipleGarments:      notAGarmentMessages[vision.MultipleGarments],
	vision.NoGarment:             notAGarmentMessages[vision.NoGarment],
	vision.Unclear:               notAGarmentMessages[vision.Unclear],
}

// acceptedBody is an upload in the contract's shape.
type acceptedBody struct {
	ID        string    `json:"id"`
	State     string    `json:"state"`
	Reason    *string   `json:"reason"`
	Message   *string   `json:"message"`
	Image     imageBody `json:"image"`
	CreatedAt string    `json:"createdAt"`
	UpdatedAt string    `json:"updatedAt"`
}

// acceptedBody is the upload, its failure's message in lang.
func (s *Server) acceptedBody(up wardrobe.Accepted, lang i18n.Lang) acceptedBody {
	body := acceptedBody{
		ID: up.ID, State: up.State, Reason: up.Reason, Image: s.imageBody(up.Image, s.now()),
		CreatedAt: isoMillis(up.CreatedAt), UpdatedAt: isoMillis(up.UpdatedAt),
	}
	if up.Reason != nil {
		text, ok := uploadMessages[*up.Reason]
		if !ok {
			text = msgImageNotAnalysable
		}
		message := text.In(lang)
		body.Message = &message
	}
	return body
}

type acceptedResponse struct {
	Upload acceptedBody `json:"upload"`
}

type uploadListBody struct {
	Uploads []acceptedBody `json:"uploads"`
	HasMore bool           `json:"hasMore"`
}

func isDeclaredImage(contentType string) bool {
	declared := strings.ToLower(contentType)
	for _, t := range declaredImageTypes {
		if declared == t {
			return true
		}
	}
	return false
}

// notAGarmentMessages say what a photo shows when it is not one garment.
var notAGarmentMessages = map[string]i18n.Text{
	vision.MultipleGarments: i18n.T("Rasmda bir nechta kiyim bor. Har bir kiyimni alohida suratga oling.",
		"There are several garments in the photo. Take a separate photo of each one.",
		"На фото несколько вещей. Сфотографируйте каждую вещь отдельно."),
	vision.NoGarment: i18n.T("Rasmda kiyim topilmadi. Kiyim, poyabzal, sumka yoki aksessuarni suratga oling.",
		"No garment was found in the photo. Take a photo of clothing, shoes, a bag or an accessory.",
		"На фото не найдено вещей. Сфотографируйте одежду, обувь, сумку или аксессуар."),
	vision.Unclear: i18n.T("Rasm aniq emas. Kiyimni yorug‘ joyda, aniq qilib suratga oling.",
		"The photo is not clear. Take a sharp photo of the garment in good light.",
		"Фото нечёткое. Сфотографируйте вещь чётко, при хорошем освещении."),
}

// msgImageNotAnalysable: a picture that could not be prepared, or that the
// provider refused.
var msgImageNotAnalysable = i18n.T("Bu rasmni tahlil qilib bo‘lmadi. Boshqa rasm tanlang.",
	"This photo could not be analysed. Please choose another one.", "Это фото не удалось проанализировать. Выберите другое.")

// msgTooManyAnalysing: wardrobe.MaxAnalysingPerUser of the user's photos
// are analysing.
var msgTooManyAnalysing = i18n.T("Oldingi rasmlaringiz hali tahlil qilinmoqda. Ulardan biri tugagach, yana qo‘shing.",
	"Your earlier photos are still being analysed. Add more once one of them is done.",
	"Ваши предыдущие фото ещё анализируются. Добавьте новые, когда один из анализов завершится.")

// tooManyAnalysingWait is the wait a client is told when too many of its
// photos are analysing (about one analysis).
const tooManyAnalysingWait = 30 * time.Second

func tooManyAnalysingError() *apierr.Error {
	e := apierr.With(apierr.RateLimited, msgTooManyAnalysing)
	e.RetryAfter = tooManyAnalysingWait
	return e
}

// analysisError is a failed analysis as the contract answers it.
func analysisError(f *vision.Failure) *apierr.Error {
	switch f.Kind {
	case vision.QuotaExceeded:
		e := apierr.New(apierr.AiQuotaExceeded)
		e.RetryAfter = f.RetryAfter
		return e
	case vision.NotAGarment:
		e := apierr.With(apierr.NotAGarment, notAGarmentMessages[f.Subject])
		e.Details = []apierr.Detail{{Path: "subject", Message: i18n.Same(f.Subject)}}
		return e
	}
	return apierr.With(apierr.InvalidImage, msgImageNotAnalysable)
}

func uploadError(err error) error {
	var daily *wardrobe.DailyLimitError
	var busy *idempotency.InProgressError
	var failure *vision.Failure
	var tier *wardrobe.TierLimitError
	switch {
	case errors.As(err, &tier):
		// The free wardrobe is full (B11): what it holds stays. The limit
		// goes in `limit` too, for a client that writes its own text.
		e := apierr.With(apierr.WardrobeLimitReached, subscriptions.MsgWardrobeLimit.N(tier.Limit))
		e.Details = []apierr.Detail{{Path: "limit", Message: i18n.Same(strconv.Itoa(tier.Limit))}}
		return e
	case errors.As(err, &failure):
		return analysisError(failure)
	case errors.Is(err, imaging.ErrUnsupported):
		return apierr.New(apierr.UnsupportedImageFormat)
	case errors.Is(err, imaging.ErrDimensions):
		return apierr.New(apierr.ImageDimensions)
	case errors.Is(err, imaging.ErrInvalid):
		return apierr.New(apierr.InvalidImage)
	case errors.Is(err, wardrobe.ErrWardrobeFull):
		// The contract has no code of its own for a full wardrobe; the
		// apps show a validation error's message as it is.
		return apierr.Validation(msgWardrobeFull)
	case errors.Is(err, wardrobe.ErrTooManyAnalysing):
		return tooManyAnalysingError()
	case errors.As(err, &daily):
		e := apierr.With(apierr.AiQuotaExceeded, msgDailyUploads)
		e.RetryAfter = daily.RetryAfter
		return e
	case errors.Is(err, idempotency.ErrMismatch):
		return apierr.New(apierr.IdempotencyKeyMismatch)
	case errors.As(err, &busy):
		e := apierr.New(apierr.IdempotencyInProgress)
		e.RetryAfter = busy.RetryAfter
		return e
	case errors.Is(err, idempotency.ErrClaimLost):
		// Another request with the key took this one's place while it
		// ran: that one answers; this one created nothing.
		e := apierr.New(apierr.IdempotencyInProgress)
		e.RetryAfter = 5 * time.Second
		return e
	case errors.Is(err, wardrobe.ErrReplayGone):
		return apierr.With(apierr.NotFound, msgReplayGone)
	case errors.Is(err, wardrobe.ErrNoUser):
		// The account was deleted after the gate let the request in.
		return apierr.New(apierr.Unauthorized)
	case errors.Is(err, wardrobe.ErrOutcomeUnknown):
		// Whatever its cause, not "nothing happened, try again": the
		// server's error, logged where it arose. (A retry with the same
		// key still finds the item if it was created.)
		return err
	case errors.Is(err, imaging.ErrBusy), outOfTime(err):
		// The picture could not be processed within the request's time
		// (every slot busy), a step ran out of time, or the request ended
		// first: the client tries again, with the same key.
		return serverBusy()
	}
	return err
}

func outOfTime(err error) bool {
	return errors.Is(err, context.DeadlineExceeded) || errors.Is(err, context.Canceled)
}

// stalled: a step of the upload ran out of time where it should not (the
// storage, the database). It is answered "try again" like a busy server,
// and is ours to know. The everyday ends are not: no processing slot in
// time, and a step cut short because the client left (the error is the
// cancellation itself; a step with time of its own that still ran out is
// stalled whoever is waiting). An unknown outcome is logged where it arose.
func stalled(err error) bool {
	return outOfTime(err) && !errors.Is(err, context.Canceled) &&
		!errors.Is(err, imaging.ErrBusy) && !errors.Is(err, wardrobe.ErrOutcomeUnknown)
}

// uploadedFile is the picture of an upload form.
type uploadedFile struct {
	name        string // as sent (the file name of the form's part)
	contentType string // as declared for the part
	data        []byte
	tooLarge    bool // over MaxImageBytes; data is not kept then
}

type uploadForm struct {
	// file is the form's "file" when that is a file (nil when the form has
	// none, or a text field of that name comes first).
	file *uploadedFile
	// fields are the text fields but those named "file"; of a repeated one,
	// the last (they are part of the request's identity).
	fields map[string]string
	// hint is the form's "filename" as the Next.js API reads it: the first
	// field of that name, when it is text.
	hint string
}

// formText is a name or a file name of a form's part as the Fetch API's
// FormData gives it: a browser writes a quote and the two line ends as
// percent escapes, those three only.
var formText = strings.NewReplacer("%22", `"`, "%0A", "\n", "%0a", "\n", "%0D", "\r", "%0d", "\r")

// readUploadForm reads a multipart form as the Fetch API's FormData reads
// it: a part with a file name is a file, any other a text field, each as
// its bytes are (no transfer encoding is undone). A part must have a name.
// (Go's reader takes some spellings of a part's header that the Next.js API
// refused as a bad form: an unquoted name, a backslash-escaped quote,
// filename*. No client of ours writes them.)
func readUploadForm(reader *multipart.Reader) (uploadForm, *apierr.Error) {
	form := uploadForm{fields: map[string]string{}}
	bad := apierr.With(apierr.BadRequest, msgBadForm)
	seenFile, seenHint := false, false
	for {
		part, err := reader.NextRawPart()
		if err == io.EOF { // the end of the form itself (a body that breaks off wraps it: not errors.Is)
			return form, nil
		}
		if err != nil {
			return uploadForm{}, bad
		}
		mediaType, params, err := mime.ParseMediaType(part.Header.Get("Content-Disposition"))
		name, named := params["name"]
		if err != nil || mediaType != "form-data" || !named {
			return uploadForm{}, bad
		}
		name = formText.Replace(name)
		filename, isFile := params["filename"]
		switch {
		case isFile && name == "file" && !seenFile:
			seenFile = true
			data, err := io.ReadAll(io.LimitReader(part, MaxImageBytes+1))
			if err != nil {
				return uploadForm{}, bad
			}
			form.file = &uploadedFile{name: formText.Replace(filename), contentType: part.Header.Get("Content-Type"), data: data}
			if len(data) > MaxImageBytes {
				form.file.tooLarge, form.file.data = true, nil
			}
		case isFile:
			// Another file: not part of this request's meaning.
			if name == "filename" {
				seenHint = true // the first "filename" is no text: no hint
			}
		default:
			value, err := io.ReadAll(part) // within the request's body limit
			if err != nil {
				return uploadForm{}, bad
			}
			// As the Fetch API reads text: without a leading byte order mark.
			text := strings.TrimPrefix(strings.ToValidUTF8(string(value), "�"), "\ufeff")
			if name == "file" {
				seenFile = true // the form's "file" is text: there is no picture
			} else {
				form.fields[name] = text
			}
			if name == "filename" && !seenHint {
				seenHint, form.hint = true, text
			}
		}
		if _, err := io.Copy(io.Discard, part); err != nil {
			return uploadForm{}, bad
		}
	}
}

type uploadResponse struct {
	body     acceptedResponse
	replayed bool
}

func (r uploadResponse) VisitCreateWardrobeItemResponse(w http.ResponseWriter) error {
	if r.replayed {
		w.Header().Set("Idempotent-Replayed", "true")
	}
	return writeJSON(w, http.StatusAccepted, r.body)
}

type uploadListResponse struct{ body uploadListBody }

func (r uploadListResponse) VisitListWardrobeUploadsResponse(w http.ResponseWriter) error {
	return writeJSON(w, http.StatusOK, r.body)
}

type retryResponse struct{ body acceptedResponse }

func (r retryResponse) VisitRetryWardrobeUploadResponse(w http.ResponseWriter) error {
	return writeJSON(w, http.StatusAccepted, r.body)
}
