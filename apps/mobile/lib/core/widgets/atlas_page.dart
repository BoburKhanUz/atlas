import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import 'tab_reselect.dart';

/// Top-level tab page: its [header] (each tab's own, as in the
/// mockups), then [slivers] (or a single [body] filling the rest). There is
/// no title bar, so no Material back arrow either. Tapping the active tab
/// again scrolls it back to the top.
class AtlasPage extends StatefulWidget {
  const AtlasPage({super.key, required this.title, required this.header, this.slivers, this.body, this.onRefresh})
    : assert((slivers == null) != (body == null), 'Provide either slivers or body');

  /// The name of the page for screen readers (read with [header]).
  final String title;
  final List<Widget>? slivers;
  final Widget? body;

  /// Pull-to-refresh.
  final Future<void> Function()? onRefresh;

  /// The page's header (Home's greeting, the other tabs' title card).
  final Widget header;

  @override
  State<AtlasPage> createState() => _AtlasPageState();
}

class _AtlasPageState extends State<AtlasPage> {
  final _scroll = ScrollController();
  ValueNotifier<int>? _taps;
  bool _tabActive = true;
  bool _animate = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final taps = TabReselect.maybeOf(context);
    if (!identical(taps, _taps)) {
      _taps?.removeListener(_onReselect);
      _taps = taps?..addListener(_onReselect);
    }
    _tabActive = TickerMode.valuesOf(context).enabled;
    _animate = AtlasMotion.enabled(context);
  }

  void _onReselect() {
    final isTop = ModalRoute.of(context)?.isCurrent ?? true;
    if (!_tabActive || !isTop || !_scroll.hasClients) return;
    if (_animate) {
      _scroll.animateTo(0, duration: AtlasMotion.slow, curve: AtlasMotion.curve);
    } else {
      _scroll.jumpTo(0);
    }
  }

  @override
  void dispose() {
    _taps?.removeListener(_onReselect);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AtlasPage(:title, :header, :slivers, :body, :onRefresh) = widget;
    final scrollView = CustomScrollView(
      controller: _scroll,
      slivers: [
        // Keeps the status bar readable over scrolled content.
        const SliverAppBar(pinned: true, toolbarHeight: 0, automaticallyImplyLeading: false),
        SliverToBoxAdapter(
          child: Semantics(header: true, label: title, child: header),
        ),
        ...?slivers,
        // The body fills the rest of the viewport and handles its own
        // scrolling (state views are scrollable for pull-to-refresh).
        if (body != null) SliverFillRemaining(child: body),
        // Room for the tab bar, which stands over the page's bottom.
        SliverToBoxAdapter(child: SizedBox(height: MediaQuery.paddingOf(context).bottom)),
      ],
    );
    return Scaffold(
      body: onRefresh == null ? scrollView : RefreshIndicator(onRefresh: onRefresh, child: scrollView),
    );
  }
}
