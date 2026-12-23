import 'package:atlas_mobile/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

/// After a failed save the words typed are still in the form; nothing was
/// saved anywhere. The messages must not say "saved" (M3 review).
void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final ru = lookupAppLocalizations(const Locale('ru'));

  test('a failed profile save: the changes are still in the form, not saved', () {
    expect(en.profileEditChangesKept('Couldn’t save.'), 'Couldn’t save. Your changes haven’t been lost.');
    expect(ru.profileEditChangesKept('Не удалось сохранить.'), 'Не удалось сохранить. Ваши изменения не потеряны.');
  });

  test('a message not sent: the text is still in the field, not saved', () {
    expect(en.chatDraftKept('Not sent.'), 'Not sent. Your text hasn’t been lost.');
    expect(ru.chatDraftKept('Не отправлено.'), 'Не отправлено. Ваш текст не потерян.');
    expect(en.chatLost, endsWith('Your text hasn’t been lost.'));
    expect(ru.chatLost, endsWith('Ваш текст не потерян.'));
    for (final m in [ru.profileEditChangesKept(''), ru.chatDraftKept(''), ru.chatLost]) {
      expect(m, isNot(contains('сохран')));
    }
  });
}
