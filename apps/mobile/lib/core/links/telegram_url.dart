/// [text] as a link into Telegram; null when it is not a plain
/// `https://t.me/…`, the only kind the app opens for its bot.
Uri? telegramUrl(String text) {
  final url = Uri.tryParse(text);
  return url != null && url.isScheme('https') && url.host == 't.me' && url.port == 443 && url.userInfo.isEmpty
      ? url
      : null;
}
