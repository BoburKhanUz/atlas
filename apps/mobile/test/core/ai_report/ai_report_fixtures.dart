import '../../support/fake_http.dart';

/// `AiReportResponse` (POST /api/v1/ai-reports, 201 or 200).
Map<String, Object?> aiReportJson({
  String id = 'r1',
  String kind = 'stylist_answer',
  String reason = 'offensive',
  String createdAt = '2026-12-23T10:00:00.000Z',
}) => {
  'report': {'id': id, 'kind': kind, 'reason': reason, 'createdAt': createdAt},
};

/// The server's answers to a report: a new one (201), or the one it
/// already had (200).
FakeReply reportStored({String kind = 'stylist_answer', String reason = 'offensive'}) =>
    JsonReply(201, aiReportJson(kind: kind, reason: reason));

FakeReply reportAlreadyThere({String kind = 'stylist_answer'}) => JsonReply(200, aiReportJson(kind: kind));

/// NOT_FOUND with the server's one message for every refusal of the object.
FakeReply reportGone() => JsonReply(404, errorBody('NOT_FOUND', error: 'Shikoyat qilinadigan javob topilmadi.'));

/// RATE_LIMITED, with the wait the server named when [retryAfter] is given.
FakeReply reportLimited({int? retryAfter}) => JsonReply(
  429,
  errorBody('RATE_LIMITED', error: 'Juda ko‘p shikoyat.'),
  headers: {'Retry-After': ?retryAfter?.toString()},
);

/// VALIDATION_ERROR on the note (a pasted control character).
FakeReply reportBadNote() => JsonReply(
  400,
  errorBody(
    'VALIDATION_ERROR',
    error: 'So‘rov noto‘g‘ri.',
    details: [
      {'path': 'note', 'message': 'Izohda ruxsat etilmagan belgi bor.'},
    ],
  ),
);
