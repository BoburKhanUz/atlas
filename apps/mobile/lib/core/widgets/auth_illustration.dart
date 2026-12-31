import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import 'form_scaffold.dart';
import 'lucide_icon.dart';

/// The picture above the title of a page of the sign-in and the profile's
/// steps: a 3D violet object on a lavender circle with sparkles at either
/// side, cut from the owner's mockups (`tool/design/circle_illustration.py`,
/// 384×264; owner, 2026-12-31: the finished pictures, not plain icons). A
/// message and a letter have pictures of their own; any other [glyph] is drawn
/// in the pictures' violet on the same circle. Smaller on a short phone or at
/// large text. Both sides are given, so its place is kept while it decodes.
/// Decoration only: a screen reader skips it.
class AuthIllustration extends StatelessWidget {
  const AuthIllustration(this.glyph, {super.key, this.pictureKey});

  final LucideGlyph glyph;

  /// The key of the whole picture.
  final Key? pictureKey;

  /// The picture cut whole from a mockup, if [glyph] has one: the SMS code's
  /// chat bubble (`design/m8-sms-code-error.jpg`) and the envelope
  /// (`design/m8-password-reset-code.jpg`).
  static String? pictureOf(LucideGlyph glyph) => switch (glyph) {
    LucideGlyph.messageCircle => 'assets/illustrations/sms_bubble.webp',
    LucideGlyph.mail => 'assets/illustrations/envelope.webp',
    _ => null,
  };

  /// The SMS mockup's circle and sparkles without the bubble.
  static const sparkles = 'assets/illustrations/circle_sparkles.webp';

  @override
  Widget build(BuildContext context) {
    final width = AuthFormScaffold.compact(context) ? 132.0 : 176.0;
    // The pictures are 384×264.
    final height = width * 264 / 384;
    final picture = pictureOf(glyph);
    return SizedBox(
      key: pictureKey,
      width: width,
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Image.asset(
            picture ?? sparkles,
            width: width,
            height: height,
            excludeFromSemantics: true,
            filterQuality: FilterQuality.medium,
          ),
          if (picture == null)
            // The mockups' objects: bright violet at the top, deep at the bottom.
            ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [context.palette.accentVivid, context.palette.accent],
              ).createShader,
              child: LucideIcon(glyph, size: width * 0.3, color: context.palette.onAccent),
            ),
        ],
      ),
    );
  }
}
