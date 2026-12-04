import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import 'tab_reselect.dart';

/// Top-level tab page: large left-aligned title that collapses into a compact
/// app bar on scroll, then [slivers] (or a single [body] filling the rest).
/// Tapping the active tab again scrolls it back to the top.
class AtlasPage extends StatefulWidget {
  const AtlasPage({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.slivers,
    this.body,
    this.onRefresh,
    this.floatingActionButton,
    this.header,
    this.backdrop,
  }) : assert((slivers == null) != (body == null), 'Provide either slivers or body');

  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final List<Widget>? slivers;
  final Widget? body;

  /// Pull-to-refresh.
  final Future<void> Function()? onRefresh;
  final Widget? floatingActionButton;

  /// Replaces the large title (Home's greeting); [title] stays the name of
  /// the page for screen readers.
  final Widget? header;

  /// A gradient behind the whole page (Home); otherwise the plain background.
  final Gradient? backdrop;

  @override
  State<AtlasPage> createState() => _AtlasPageState();
}

/// A floating button's height (a pill is at least 48) and its margin above
/// the tab bar, plus a gap.
const double _fabRoom = 48 + kFloatingActionButtonMargin + AtlasSpacing.xs;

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
    final text = Theme.of(context).textTheme;
    final AtlasPage(:title, :subtitle, :actions, :slivers, :body, :onRefresh) = widget;
    final scrollView = CustomScrollView(
      controller: _scroll,
      slivers: [
        if (widget.header case final header?) ...[
          // Keeps the status bar readable over scrolled content; over a
          // backdrop it takes the backdrop's top colour, so no band shows.
          SliverAppBar(
            pinned: true,
            toolbarHeight: 0,
            backgroundColor: widget.backdrop?.colors.first,
            surfaceTintColor: widget.backdrop == null ? null : Colors.transparent,
          ),
          SliverToBoxAdapter(
            child: Semantics(header: true, label: title, child: header),
          ),
        ] else
          SliverAppBar.large(
            title: Text(title),
            actions: [
              ...actions,
              const SizedBox(width: AtlasSpacing.xs),
            ],
            toolbarHeight: 48,
            expandedHeight: subtitle == null ? 104 : 124,
            flexibleSpace: subtitle == null
                ? null
                : FlexibleSpaceBar(
                    titlePadding: const EdgeInsetsDirectional.only(start: AtlasSpacing.screen, bottom: AtlasSpacing.sm),
                    expandedTitleScale: 1,
                    title: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: text.headlineMedium),
                        Text(subtitle, style: text.bodyMedium),
                      ],
                    ),
                  ),
          ),
        ...?slivers,
        // The body fills the rest of the viewport and handles its own
        // scrolling (state views are scrollable for pull-to-refresh).
        if (body != null) SliverFillRemaining(child: body),
        // Room for the floating tab bar, which the page scrolls under, and
        // for a floating button above it, so the end of the page (a retry,
        // the last row) scrolls clear of both.
        SliverToBoxAdapter(
          child: SizedBox(
            height: MediaQuery.paddingOf(context).bottom + (widget.floatingActionButton == null ? 0 : _fabRoom),
          ),
        ),
      ],
    );
    // Inside the tab shell the floating tab bar covers the bottom of the
    // page: it shows as extra bottom padding (Scaffold.extendBody), which a
    // floating button does not take into account by itself.
    final media = MediaQuery.of(context);
    final underBar = (media.padding.bottom - media.viewPadding.bottom).clamp(0.0, double.infinity);
    final fab = widget.floatingActionButton;
    return Scaffold(
      floatingActionButton: fab == null || underBar == 0
          ? fab
          : Padding(
              padding: EdgeInsets.only(bottom: underBar),
              child: fab,
            ),
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: widget.backdrop),
        child: onRefresh == null ? scrollView : RefreshIndicator(onRefresh: onRefresh, child: scrollView),
      ),
    );
  }
}
