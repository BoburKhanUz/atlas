import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/widgets/lookly_tab_bar.dart';
import '../core/widgets/network_banner.dart';
import '../core/widgets/tab_reselect.dart';

/// Order matches the router branches.
const atlasTabs = <LooklyTab>[
  LooklyTab(label: 'Bosh sahifa', icon: Icons.home_outlined, selectedIcon: Icons.home_rounded),
  LooklyTab(label: 'Garderob', icon: Icons.checkroom_outlined, selectedIcon: Icons.checkroom_rounded),
  LooklyTab(label: 'Obrazlar', icon: Icons.layers_outlined, selectedIcon: Icons.layers_rounded),
  LooklyTab(label: 'Stilist', icon: Icons.auto_awesome_outlined, selectedIcon: Icons.auto_awesome),
  LooklyTab(label: 'Profil', icon: Icons.person_outline_rounded, selectedIcon: Icons.person_rounded),
];

/// The floating tab bar ([LooklyTabBar]) around the tab branches; the pages
/// scroll under it. Each tab keeps its own stack.
/// * Tapping the active tab returns it to its root and scrolls to the top.
/// * Android back: inside a tab, pops that tab's stack; on another tab's
///   root, goes to Home; on Home, leaves the app.
class AtlasShell extends StatefulWidget {
  const AtlasShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  State<AtlasShell> createState() => _AtlasShellState();
}

class _AtlasShellState extends State<AtlasShell> {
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
        body: TabReselect(taps: _reselect, child: shell),
        bottomNavigationBar: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const NetworkBanner(),
            LooklyTabBar(items: atlasTabs, selectedIndex: shell.currentIndex, onSelected: _select),
          ],
        ),
      ),
    );
  }
}
