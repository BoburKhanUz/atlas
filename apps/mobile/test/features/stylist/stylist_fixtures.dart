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

Map<String, Object?> chatJson(
  String conversationId, {
  String answer = 'Ko‘k shim va oq ko‘ylak mos keladi.',
  int items = 6,
  bool weather = false,
  bool event = false,
  String messageId = 'a-new',
  List<Map<String, Object?>> shown = const [],
  Map<String, Object?>? outfit,
}) => {
  'conversationId': conversationId,
  'assistantMessage': answer,
  'contextSummary': {'wardrobeItemCount': items, 'weatherProvided': weather, 'eventProvided': event},
  'messageId': messageId,
  'items': shown,
  'outfit': outfit ?? answerOutfitJson(),
};

/// [shown] gives the messages (by their index) that show clothes, with
/// their items and outfit.
Map<String, Object?> conversationJson(
  String id,
  List<(String, String)> messages, {
  String? title = 'Bugun ishga',
  Map<int, (List<Map<String, Object?>>, Map<String, Object?>)> shown = const {},
}) => {
  'conversation': {
    'id': id,
    'title': title,
    'createdAt': '2026-10-05T10:00:00.000Z',
    'updatedAt': '2026-10-05T10:05:00.000Z',
    'messages': [
      for (final (i, (role, content)) in messages.indexed)
        {
          'id': 'm$i',
          'role': role,
          'content': content,
          'createdAt': '2026-10-05T10:0$i:00.000Z',
          'items': shown[i]?.$1 ?? const <Object>[],
          'outfit': shown[i]?.$2 ?? answerOutfitJson(),
        },
    ],
  },
};

Map<String, Object?> conversationsJson(List<String> ids) => {
  'conversations': [
    for (final id in ids)
      {
        'id': id,
        'title': 'Suhbat $id',
        'lastMessage': 'Oxirgi xabar $id',
        'lastRole': 'assistant',
        'updatedAt': '2026-10-05T10:00:00.000Z',
      },
  ],
};
