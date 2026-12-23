import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../format/wait_text.dart';
import '../l10n/l10n.dart';

/// "Kodni qayta yuborish" under the code boxes (the owner's mockup
/// `design/m8-email-code.jpg`): while a new code may not yet be asked for,
/// the words in grey with the time left in bold ("Kodni qayta yuborish
/// 0:45"), counting down each second; then a violet link that calls
/// [onResend]. [onResend] null (a request runs) keeps the link off. At least
/// 48 pt to tap, like the other auth links.
class ResendCodeLink extends StatefulWidget {
  const ResendCodeLink({super.key, required this.resendAt, required this.now, required this.onResend});

  /// From when a new code may be asked for; null: at once.
  final DateTime? resendAt;

  /// The clock the countdown is measured with (tests use a fixed one).
  final DateTime Function() now;

  final VoidCallback? onResend;

  static String get label => AppStrings.current.codeResend;

  /// The time left as the mockup shows it: "1:00", "0:45" (rounded up, so
  /// it never shows 0:00 while the wait still runs).
  static String clock(Duration d) {
    final s = d.inSeconds + (d.inMilliseconds % 1000 == 0 ? 0 : 1);
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  State<ResendCodeLink> createState() => _ResendCodeLinkState();
}

class _ResendCodeLinkState extends State<ResendCodeLink> {
  Timer? _tick;

  Duration get _wait => timeLeft(widget.resendAt, widget.now());

  @override
  void initState() {
    super.initState();
    _startTicking();
  }

  @override
  void didUpdateWidget(ResendCodeLink old) {
    super.didUpdateWidget(old);
    if (old.resendAt != widget.resendAt) _startTicking();
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  /// Redraws every second while the countdown runs.
  void _startTicking() {
    _tick?.cancel();
    if (_wait == Duration.zero) return;
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() {});
      if (_wait == Duration.zero) t.cancel();
    });
  }

  @override
  Widget build(BuildContext context) {
    final wait = _wait;
    final counting = wait > Duration.zero;
    final style = Theme.of(context).textTheme.bodyLarge;
    return Center(
      child: TextButton(
        onPressed: counting ? null : widget.onResend,
        style: TextButton.styleFrom(
          foregroundColor: context.palette.accent,
          disabledForegroundColor: counting ? context.palette.textSecondary : context.palette.textDisabled,
          minimumSize: const Size(kAtlasMinTouchTarget, kAtlasMinTouchTarget),
          textStyle: style?.copyWith(fontWeight: counting ? FontWeight.w500 : FontWeight.w700),
        ),
        child: counting
            ? Text.rich(
                TextSpan(
                  children: [
                    TextSpan(text: '${ResendCodeLink.label} '),
                    TextSpan(
                      text: ResendCodeLink.clock(wait),
                      style: TextStyle(fontWeight: FontWeight.w700, color: context.palette.ink),
                    ),
                  ],
                ),
                textAlign: TextAlign.center,
              )
            : Text(ResendCodeLink.label, textAlign: TextAlign.center),
      ),
    );
  }
}
