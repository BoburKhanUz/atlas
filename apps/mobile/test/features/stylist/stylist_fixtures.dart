/// A wardrobe item a stylist answer names, as the API sends it.
Map<String, Object?> stylistItemJson(
  String id, {
  String category = 'shirt',
  String? subcategory = 'tshirt',
  List<String> colors = const ['white'],
  bool image = true,
}) => {
  'id': id,
  'category': category,
  'subcategory': subcategory,
  'colors': colors,
  'image': image
      ? {
          'id': 'img-$id',
          'url': 'https://media.test/$id.webp',
          'thumbnailUrl': 'https://media.test/$id-t.webp',
          'urlExpiresAt': '2099-01-01T00:00:00.000Z',
          'isPrimary': true,
          'width': 800,
          'height': 1000,
        }
      : null,
};

/// Whether an answer can be saved, as the API sends it.
Map<String, Object?> answerOutfitJson({bool canSave = false, String? saved}) => {
  'canSave': canSave,
  'savedOutfitId': saved,
};

/// The three items of one outfit (shoes, a top, trousers).
List<Map<String, Object?>> outfitItemsJson() => [
  stylistItemJson('w-tee'),
  stylistItemJson('w-jeans', category: 'pants', subcategory: 'jeans', colors: const ['navy']),
  stylistItemJson('w-shoes', category: 'shoes', subcategory: 'sneakers', image: false),
];

/// An outfit saved from an answer, as the save answers it.
Map<String, Object?> savedOutfitJson(String id) => {
  'outfit': {
    'id': id,
    'name': null,
    'occasion': null,
    'score': null,
    'explanation': 'Shu obraz.',
    'isSaved': true,
    'createdAt': '2026-10-05T10:00:00.000Z',
    'updatedAt': '2026-10-05T10:00:00.000Z',
    'items': [
      {'id': 'oi1', 'role': 'top', 'wardrobeItemId': 'w-tee'},
    ],
  },
};

/// The answer to `POST /stylist/chat` (and to a retry, 202): the user's
/// message as stored, its answer [replyState].
Map<String, Object?> sentJson(
  String conversationId, {
  String messageId = 'u-new',
  String content = 'Nima kiyay?',
  String replyState = 'answering',
  String createdAt = '2026-10-05T10:09:00.000Z',
}) => {
  'conversationId': conversationId,
  'message': {'id': messageId, 'content': content, 'createdAt': createdAt, 'replyState': replyState},
};

/// One message of a conversation as the API sends it; a user message's
/// answer state is [state] (`answered` by default), an answer has none.
Map<String, Object?> messageJson(
  String id,
  String role,
  String content, {
  String? state,
  List<Map<String, Object?>> items = const [],
  Map<String, Object?>? outfit,
  String createdAt = '2026-10-05T10:00:00.000Z',
  bool reported = false,
}) => {
  'id': id,
  'role': role,
  'content': content,
  'createdAt': createdAt,
  'items': items,
  'outfit': outfit ?? answerOutfitJson(),
  'replyState': role == 'user' ? state ?? 'answered' : null,
  'reported': reported,
};

/// A conversation as `GET /stylist/conversations/{id}` answers it.
Map<String, Object?> conversationOf(String id, List<Map<String, Object?>> messages, {String? title = 'Bugun ishga'}) =>
    {
      'conversation': {
        'id': id,
        'title': title,
        'createdAt': '2026-10-05T10:00:00.000Z',
        'updatedAt': '2026-10-05T10:05:00.000Z',
        'messages': messages,
      },
    };

/// [shown] gives the messages (by their index) that show clothes, with
/// their items and outfit; [states] the answer states of user messages (by
/// their index; the others are `answered`). [ids] replaces the messages'
/// ids (by their index; the others are `m<index>`). [reported] gives the answers
/// the user reported (by their index).
Map<String, Object?> conversationJson(
  String id,
  List<(String, String)> messages, {
  String? title = 'Bugun ishga',
  Map<int, (List<Map<String, Object?>>, Map<String, Object?>)> shown = const {},
  Map<int, String> states = const {},
  Map<int, String> ids = const {},
  Set<int> reported = const {},
}) => conversationOf(id, title: title, [
  for (final (i, (role, content)) in messages.indexed)
    messageJson(
      ids[i] ?? 'm$i',
      role,
      content,
      state: states[i],
      items: shown[i]?.$1 ?? const [],
      outfit: shown[i]?.$2,
      createdAt: '2026-10-05T10:${i.toString().padLeft(2, '0')}:00.000Z',
      reported: reported.contains(i),
    ),
]);

Map<String, Object?> conversationsJson(List<String> ids, {String updatedAt = '2026-10-05T10:00:00.000Z'}) => {
  'conversations': [
    for (final id in ids)
      {
        'id': id,
        'title': 'Suhbat $id',
        'lastMessage': 'Oxirgi xabar $id',
        'lastRole': 'assistant',
        'updatedAt': updatedAt,
      },
  ],
};
