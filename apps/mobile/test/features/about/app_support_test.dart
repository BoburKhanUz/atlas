import 'package:atlas_mobile/features/about/data/app_support.dart';
import 'package:flutter_test/flutter_test.dart';

/// The app opens these links outside itself, so it takes only the kinds the
/// server promises (an https page, a plain address, a Telegram username),
/// even if a value that is not one ever reached it.
void main() {
  test('valid values become their links', () {
    const s = AppSupport(
      email: "o'neil+help@lookly.uz",
      telegram: 'lookly_support',
      faqUrl: 'https://lookly.uz/yordam?til=uz#savollar',
    );
    expect(s.emailLink, Uri(scheme: 'mailto', path: "o'neil+help@lookly.uz"));
    expect(s.telegramLink, Uri.parse('https://t.me/lookly_support'));
    expect(s.faqLink, Uri.parse('https://lookly.uz/yordam?til=uz#savollar'));
    expect(s.isEmpty, isFalse);
  });

  for (final faq in [
    'javascript:alert(1)',
    'intent://x#Intent;scheme=http;end',
    'file:///etc/hosts',
    'tel:123',
    'mailto:a@b.uz',
    'http://lookly.uz/',
    'https:///no-host',
    'https://user:pw@lookly.uz/',
    'https://lookly.uz/a b',
    'HTTPS://lookly.uz/',
  ]) {
    test('the FAQ link "$faq" is not opened', () {
      expect(AppSupport(faqUrl: faq).faqLink, isNull);
    });
  }

  for (final email in [
    'a%0Ab@lookly.uz',
    'a@lookly.uz?cc=x@y.uz',
    'Lookly <a@lookly.uz>',
    'a@lookly',
    '.a@lookly.uz',
    'a..b@lookly.uz',
    'a@b@lookly.uz',
    'a @lookly.uz',
  ]) {
    test('the address "$email" is not opened', () {
      expect(AppSupport(email: email).emailLink, isNull);
    });
  }

  for (final telegram in ['../evil', 'a/b', 'abc', 'lookly?start=1', '@lookly_support', 'a' * 33]) {
    test('the Telegram name "$telegram" is not opened', () {
      expect(AppSupport(telegram: telegram).telegramLink, isNull);
    });
  }

  test('values none of which can be opened count as nothing set (no empty card)', () {
    expect(const AppSupport(email: 'x', telegram: 'a/b', faqUrl: 'javascript:alert(1)').isEmpty, isTrue);
    expect(const AppSupport().isEmpty, isTrue);
  });
}
