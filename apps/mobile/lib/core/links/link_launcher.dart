import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a link outside the app (mail, Telegram, a web page); false when
/// nothing on the phone could open it.
typedef LinkLauncher = Future<bool> Function(Uri link);

final linkLauncherProvider = Provider<LinkLauncher>(
  (ref) =>
      (link) => launchUrl(link, mode: LaunchMode.externalApplication),
);
