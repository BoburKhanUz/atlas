import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import 'tab_reselect.dart';

/// Top-level tab page: its [header] card (each tab's own, as in the
/// mockups), then [slivers] (or a single [body] filling the rest). There is
/// no title bar, so no Material back arrow either. Tapping the active tab
/// again scrolls it back to the top.
class AtlasPage extends StatefulWidget {
  const AtlasPage({
    super.key,
    required this.title,
    required this.header,
    this.slivers,
    this.body,
    this.onRefresh,
    this.floatingActionButton,
    this.fabBackground = false,
    this.backdrop,
  }) : assert((slivers == null) != (body == null), 'Provide either slivers or body');

  /// The name of the page for screen readers (read with [header]).
  final String title;
  final List<Widget>? slivers;
  final Widget? body;

  /// Pull-to-refresh.
  final Future<void> Function()? onRefresh;
  final Widget? floatingActionButton;

  /// The [floatingActionButton] stands on the page background, faded in
  /// from above it, so the content it would cover (a row of clothes) passes
  /// under the background instead. The page leaves [fabRoom] under its end,
  /// so its last row scrolls clear of it. Taps on the background reach
  /// nothing behind it.
  final bool fabBackground;

  /// The room a page with a floating button leaves under its end: the
  /// button's 56 and its 16 margin, and the fade above them.
  static const fabRoom = AtlasSpacing.lg + 56 + 16;

  /// The page's header card (Home's greeting, the other tabs' title card).
  final Widget header;

  /// A gradient behind the whole page (Home); otherwise the plain background.
  final Gradient? backdrop;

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
        // Keeps the status bar readable over scrolled content; over a
        // backdrop it takes the backdrop's top colour, so no band shows.
        SliverAppBar(
          pinned: true,
          toolbarHeight: 0,
          automaticallyImplyLeading: false,
          backgroundColor: widget.backdrop?.colors.first,
          surfaceTintColor: widget.backdrop == null ? null : Colors.transparent,
        ),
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
        child: Stack(
          children: [
            Positioned.fill(
              child: onRefresh == null ? scrollView : RefreshIndicator(onRefresh: onRefresh, child: scrollView),
            ),
            if (fab != null && widget.fabBackground)
              Positioned(
                key: const Key('page.fabBackground'),
                left: 0,
                right: 0,
                bottom: 0,
                height: media.padding.bottom + AtlasPage.fabRoom,
                child: Column(
                  children: [
                    // The fade lets touches through to the page; the solid
                    // part does not, so no hidden row can be opened.
                    IgnorePointer(
                      child: SizedBox(
                        height: AtlasSpacing.lg,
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
                    Expanded(
                      child: SizedBox(
                        width: double.infinity,
                        child: ColoredBox(color: context.palette.background),
                      ),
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
