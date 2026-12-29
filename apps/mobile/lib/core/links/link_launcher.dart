import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../logging/app_log.dart';

/// Opens a link outside the app (mail, Telegram, a web page); false when
/// nothing on the phone could open it.
typedef LinkLauncher = Future<bool> Function(Uri link);

final linkLauncherProvider = Provider<LinkLauncher>(
  (ref) =>
      (link) => launchUrl(link, mode: LaunchMode.externalApplication),
);

/// Opens [link] with [launch]: false, never an exception, when it did not open.
Future<bool> openLink(LinkLauncher launch, Uri link) async {
  try {
    return await launch(link);
  } on Object catch (e) {
    AppLog.info('a link was not opened (${e.runtimeType})');
    return false;
  }
}
