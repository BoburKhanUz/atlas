import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../widgets/form_scaffold.dart';
import 'providers.dart';
import 'support_links.dart';

/// The ways to reach Lookly as links, for a notice that sends the user to
/// support (a blocked account, docs/plan/B8.md D5). Reads them from the
/// server when it is shown; nothing while they load or when none is set, a
/// retry when they could not be read.
class SupportContactLinks extends ConsumerWidget {
  const SupportContactLinks({super.key, required this.keyPrefix});

  /// Keys of the links: `<keyPrefix>.telegram`, `.email`, `.faq`, `.retry`.
  final String keyPrefix;

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (ref.watch(appSupportProvider)) {
    AsyncData(:final value) => Wrap(
      children: [
        for (final row in supportLinks(value))
          AuthTextLink(
            key: Key('$keyPrefix.${row.name}'),
            label: row.label,
            tight: true,
            onPressed: () => openSupportLink(context, ref, row.link),
          ),
      ],
    ),
    AsyncError(:final isLoading) => AuthTextLink(
      key: Key('$keyPrefix.retry'),
      label: context.l10n.aboutHelpFailed,
      tight: true,
      onPressed: isLoading ? null : () => ref.invalidate(appSupportProvider),
    ),
    _ => const SizedBox.shrink(),
  };
}
