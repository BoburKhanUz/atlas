import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../links/link_launcher.dart';
import '../logging/app_log.dart';
import '../widgets/lucide_icon.dart';
import 'app_support.dart';

/// One way to reach Lookly that can be opened.
typedef SupportLink = ({String name, LucideGlyph glyph, String label, Uri link});

/// The ways to reach Lookly that are set, in the order screens list them.
/// [SupportLink.name] is stable (keys of the rows).
List<SupportLink> supportLinks(AppSupport support) => [
  if (support.telegramLink case final link?)
    (name: 'telegram', glyph: LucideGlyph.send, label: AppStrings.current.supportTelegram, link: link),
  if (support.emailLink case final link?)
    (name: 'email', glyph: LucideGlyph.mail, label: AppStrings.current.supportEmail, link: link),
  if (support.faqLink case final link?)
    (name: 'faq', glyph: LucideGlyph.circleHelp, label: AppStrings.current.supportFaq, link: link),
];

/// Opens [link] outside the app; says so when nothing on the phone could.
Future<void> openSupportLink(BuildContext context, WidgetRef ref, Uri link) async {
  bool opened;
  try {
    opened = await ref.read(linkLauncherProvider)(link);
  } on Object catch (error) {
    // The type only: the link itself holds the support address.
    AppLog.warn('a support link did not open (${error.runtimeType})');
    opened = false;
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l10n.supportLinkFailed)));
  }
}
