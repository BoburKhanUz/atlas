import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

/// The purchase check of these tests.
const checkId = 'chk-1';

/// A contract picture of [id] (the paths `ScreensApp` serves garment
/// drawings at).
Map<String, Object?> checkImage(String id) => {
  'id': 'img-$id',
  'url': 'http://api.test/api/v1/media/users/u1/$id.webp?exp=4070908800&sig=a',
  'thumbnailUrl': 'http://api.test/api/v1/media/users/u1/${id}_thumb.webp?exp=4070908800&sig=b',
  'urlExpiresAt': '2099-01-01T00:00:00.000Z',
  'isPrimary': true,
  'width': 800,
  'height': 1000,
};

Map<String, Object?> garmentJson({
  String name = 'Kulrang palto',
  String category = 'outerwear',
  String? subcategory = 'coat',
  List<String> colors = const ['gray'],
  String? pattern = 'solid',
  String? style = 'classic',
  Map<String, num> confidences = const {},
  List<Map<String, Object?>> correctionLog = const [],
}) => {
  'name': name,
  'category': category,
  'subcategory': subcategory,
  'colors': colors,
  'pattern': pattern,
  'material': 'wool',
  'sleeveLength': 'long',
  'fit': 'regular',
  'style': style,
  'season': ['autumn', 'winter'],
  'gender': 'female',
  'formality': 'smart_casual',
  'confidences': confidences,
  'wasCorrected': correctionLog.isNotEmpty,
  'correctionLog': correctionLog,
};

/// One outfit of the garment ([checkId]'s picture) and owned [items], as
/// (slot, item id).
Map<String, Object?> outfitJson(String garmentImage, String garmentSlot, List<(String, String)> items) => {
  'score': 88,
  'pieces': [
    {'slot': garmentSlot, 'garment': true, 'itemId': null, 'image': checkImage(garmentImage)},
    for (final (slot, id) in items) {'slot': slot, 'garment': false, 'itemId': id, 'image': checkImage(id)},
  ],
};

/// A check's result; the default is the approved "Olsa arziydi" screen's.
Map<String, Object?> resultJson({
  String level = 'worth_it',
  String label = 'Olsa arziydi',
  List<(String, String)> reasons = const [('many_outfits', 'Ko‘p obraz beradi')],
  String text = 'Bu kiyim garderobingiz bilan 7 ta obraz beradi.',
  String textState = 'none',
  String textSource = 'rules',
  String? slot = 'outerwear',
  int outfitCount = 7,
  List<Map<String, Object?>>? outfits,
  List<(String, int)> occasions = const [('work', 4), ('date', 3), ('casual', 5)],
  List<String> missing = const [],
  List<Map<String, Object?>> similar = const [],
  int sameKind = 0,
  bool matches = true,
  String? matchedStyle = 'classic',
  List<Map<String, Object?>> gaps = const [
    {
      'kind': 'season',
      'kinds': ['outerwear'],
    },
  ],
}) => {
  'verdict': {
    'level': level,
    'label': label,
    'reasons': [
      for (final (code, l) in reasons) {'code': code, 'label': l},
    ],
  },
  'text': {'state': textState, 'source': textSource, 'text': text},
  'slot': slot,
  'outfitCount': outfitCount,
  'outfitsCapped': false,
  'outfitCap': 20,
  'outfits':
      outfits ??
      [
        outfitJson('coat1', 'outerwear', [('top', 'top1'), ('bottom', 'bottom1'), ('footwear', 'shoes1')]),
        outfitJson('coat1', 'outerwear', [('top', 'top1'), ('bottom', 'bottom1'), ('footwear', 'shoes1')]),
        outfitJson('coat1', 'outerwear', [('dress', 'dress1'), ('footwear', 'shoes1')]),
      ],
  'occasions': [
    for (final (o, n) in occasions) {'occasion': o, 'count': n},
  ],
  'missing': missing,
  'similar': similar,
  'sameKind': sameKind,
  'colorFit': {'fit': null, 'label': null, 'locked': false, 'hasProfile': false},
  'style': {
    'dislikedStyle': false,
    'dislikedColor': false,
    'matches': matches,
    if (matches) 'matchedStyle': ?matchedStyle,
    'label': matches ? 'Uslubingizga mos' : null,
  },
  'gaps': gaps,
  'balance': null,
};

Map<String, Object?> similarJson(String id, {String level = 'near_duplicate', String label = 'Deyarli bir xil'}) => {
  'itemId': id,
  'level': level,
  'label': label,
  'image': checkImage(id),
};

/// "O‘ylab ko‘ring": a shirt and no shoes to wear with it.
Map<String, Object?> thinkResultJson({List<String> missing = const ['shoes']}) => resultJson(
  level: 'think',
  label: 'O‘ylab ko‘ring',
  reasons: const [('missing_pieces', 'Yana kiyim kerak bo‘ladi')],
  text: 'Bu kiyim bilan obraz tuzish uchun sizga poyabzal ham kerak bo‘ladi.',
  slot: 'top',
  outfitCount: 0,
  outfits: const [],
  occasions: const [],
  missing: missing,
  gaps: const [],
);

/// "Shart emas": a sweater almost like an owned one.
Map<String, Object?> skipResultJson() => resultJson(
  level: 'skip',
  label: 'Shart emas',
  reasons: const [('near_duplicate', 'Deyarli bir xil kiyim bor')],
  text: 'Sizda deyarli bir xil kiyim bor, yana bittasi shart emas.',
  slot: 'top',
  similar: [similarJson('top1')],
  sameKind: 3,
  gaps: const [],
);

/// A contract check: ready and worth it unless told otherwise.
Map<String, Object?> checkJson({
  String id = checkId,
  String state = 'ready',
  String? reason,
  String? message,
  String image = 'coat1',
  Map<String, Object?>? garment,
  Map<String, Object?>? result,
  String? addedItemId,
}) => {
  'id': id,
  'state': state,
  'reason': reason,
  'message': message,
  'image': checkImage(image),
  'garment': state == 'ready' ? garment ?? garmentJson() : null,
  'result': state == 'ready' ? result ?? resultJson() : null,
  'addedItemId': addedItemId,
  'createdAt': '2026-10-05T09:59:00.000Z',
  'updatedAt': '2026-10-05T10:00:00.000Z',
  'expiresAt': '2026-10-12T09:59:00.000Z',
};

Map<String, Object?> thinkJson({List<String> missing = const ['shoes']}) => checkJson(
  image: 'top1',
  garment: garmentJson(name: 'Oq ko‘ylak', category: 'shirt', subcategory: 'oxford_shirt', colors: const ['white']),
  result: thinkResultJson(missing: missing),
);

Map<String, Object?> skipJson() => checkJson(
  image: 'top1',
  garment: garmentJson(
    name: 'Krem trikotaj',
    category: 'shirt',
    subcategory: 'knit',
    colors: const ['cream'],
    style: 'casual',
  ),
  result: skipResultJson(),
);

Map<String, Object?> summaryJson(
  String id, {
  String state = 'ready',
  String? level = 'skip',
  String? label = 'Shart emas',
  String? name = 'Krem trikotaj',
  String image = 'top1',
  String createdAt = '2026-10-04T12:00:00.000Z',
}) => {
  'id': id,
  'state': state,
  'level': state == 'ready' ? level : null,
  'levelLabel': state == 'ready' ? label : null,
  'name': state == 'ready' ? name : null,
  'image': checkImage(image),
  'addedItemId': null,
  'createdAt': createdAt,
  'expiresAt': '2026-10-12T09:59:00.000Z',
};

/// The approved start screen's two checks.
List<Map<String, Object?>> recentJson() => [
  summaryJson('chk-2'),
  summaryJson(
    'chk-3',
    level: 'think',
    label: 'O‘ylab ko‘ring',
    name: 'Oq ko‘ylak',
    createdAt: '2026-10-03T09:00:00.000Z',
  ),
];

JsonReply checksReply(List<Map<String, Object?>> checks, {int? left = 4}) =>
    JsonReply(200, {'checks': checks, 'remainingToday': ?left});

JsonReply checkReply(Map<String, Object?> check, [int status = 200]) => JsonReply(status, {'check': check});

JsonReply refusal(int status, String code, {String error = 'Server matni', Map<String, String> headers = const {}}) =>
    JsonReply(status, {'code': code, 'error': error, 'requestId': 'r1'}, headers: headers);

extension BuyingBackend on FakeBackend {
  /// Every call to [id]'s page answers from [script] (GET) or [on] (others).
  void check(List<FakeReply> script, {String id = checkId, FakeReply Function(SentRequest)? on}) {
    var reads = 0;
    handlers[P.check(id)] = (r) {
      if (r.method != 'GET') return on?.call(r) ?? JsonReply(200, {'ok': true});
      return script[reads < script.length ? reads++ : script.length - 1];
    };
  }

  /// POST answers [create]; the list answers [list].
  void checks({FakeReply Function(SentRequest)? create, JsonReply? list}) {
    handlers[P.checks] = (r) => r.method == 'POST' ? create!(r) : list ?? checksReply(const []);
  }
}
