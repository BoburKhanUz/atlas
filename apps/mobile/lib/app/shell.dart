import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/design/palette.dart';
import '../core/design/tokens.dart';
import '../core/l10n/l10n.dart';
import '../core/navigation/routes.dart';
import '../core/widgets/lookly_tab_bar.dart';
import '../core/widgets/lucide_icon.dart';
import '../core/widgets/network_banner.dart';
import '../core/widgets/tab_reselect.dart';
import '../features/buying/providers.dart' show buyingOnProvider;
import '../features/update/presentation/optional_update_sheet.dart';
import 'add_sheet.dart';

/// Order matches the router branches.
List<LooklyTab> atlasTabs(AppLocalizations l) => [
  // Lucide icons chosen by the owner (2026-12-02): house, shirt (Lucide has no
  // hanger), layers, sparkles.
  LooklyTab(label: l.tabHome, icon: LucideGlyph.house),
  LooklyTab(label: l.wardrobeTitle, icon: LucideGlyph.shirt),
  LooklyTab(label: l.outfitsTitle, icon: LucideGlyph.layers),
  LooklyTab(label: l.stylistTitle, icon: LucideGlyph.sparkles),
];

/// The floating tab bar ([LooklyTabBar]) around the tab branches, on the
/// page background, with the "+" that adds clothes from any tab; the pages leave room for it at their bottom. Each tab
/// keeps its own stack.
/// * Tapping the active tab returns it to its root and scrolls to the top.
/// * Android back: inside a tab, pops that tab's stack; on another tab's
///   root, goes to Home; on Home, leaves the app.
class AtlasShell extends ConsumerStatefulWidget {
  const AtlasShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AtlasShell> createState() => _AtlasShellState();
}

class _AtlasShellState extends ConsumerState<AtlasShell> {
  final _reselect = ValueNotifier<int>(0);

  @override
  void dispose() {
    _reselect.dispose();
    super.dispose();
  }

  void _select(int index) {
    final shell = widget.navigationShell;
    final again = index == shell.currentIndex;
    shell.goBranch(index, initialLocation: again);
    if (again) _reselect.value++;
  }

  /// "+": adds clothes; while the buying check is on, asks which of the two.
  Future<void> _add() async {
    final route = ref.read(buyingOnProvider) ? await showAddSheet(context) : AtlasRoutes.wardrobeAdd;
    if (route != null && mounted) await context.push(route);
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.navigationShell;
    final onHome = shell.currentIndex == 0;
    return PopScope(
      canPop: onHome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !onHome) shell.goBranch(0);
      },
      child: Scaffold(
        extendBody: true,
        body: OptionalUpdatePrompt(
          child: TabReselect(taps: _reselect, child: shell),
        ),
        // The bar and the offline banner stand on the page background, from
        // a short fade above them down to the bottom edge: no page content
        // shows beside, between or under them. The pages leave this much room
        // at their bottom (Scaffold.extendBody passes its height on).
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IgnorePointer(
              child: SizedBox(
                height: AtlasSpacing.md,
                width: double.infinity,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [context.palette.backgroundClear, context.palette.background],
                    ),
                  ),
                ),
              ),
            ),
            ColoredBox(
              key: const Key('shell.barBackground'),
              color: context.palette.background,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const NetworkBanner(),
                  LooklyTabBar(
                    items: atlasTabs(context.l10n),
                    selectedIndex: shell.currentIndex,
                    onSelected: _select,
                    addLabel: context.l10n.wardrobeAddItem,
                    onAdd: () => unawaited(_add()),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
