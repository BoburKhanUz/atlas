import 'package:flutter/widgets.dart';

/// Builds everything below it again when the app's language changes, its
/// state kept. Texts made outside widgets ([AppStrings], the labels of
/// domain values) are read in builds that do not depend on the
/// `Localizations`; without this they would stay in the old language until
/// something else rebuilt them. A language change is rare, so one full
/// rebuild is cheap.
class LanguageRebuild extends StatefulWidget {
  const LanguageRebuild({super.key, required this.child});

  final Widget child;

  @override
  State<LanguageRebuild> createState() => _LanguageRebuildState();
}

class _LanguageRebuildState extends State<LanguageRebuild> {
  Locale? _locale;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context);
    if (_locale != null && locale != _locale) {
      void rebuild(Element element) {
        element.markNeedsBuild();
        element.visitChildren(rebuild);
      }

      (context as Element).visitChildren(rebuild);
    }
    _locale = locale;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
