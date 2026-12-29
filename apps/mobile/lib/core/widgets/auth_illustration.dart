import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import 'form_scaffold.dart';
import 'lucide_icon.dart';

/// The auth screens' picture above the title: a 3D violet object on a
/// lavender circle with sparkles at either side, cut from the owner's
/// mockups (`tool/design/circle_illustration.py`, 384×264). Smaller on a
/// short phone or at large text. Both sides are given, so its place is kept
/// while it decodes. Decoration only: a screen reader skips it.
class AuthIllustration extends StatelessWidget {
  /// A picture cut whole from a mockup ([smsBubble], [envelope]).
  const AuthIllustration(this.asset, {super.key, this.pictureKey}) : glyph = null;

  /// A screen with no mockup of its own: [glyph] drawn in the mockups'
  /// violet on the SMS mockup's circle and sparkles.
  const AuthIllustration.glyph(LucideGlyph this.glyph, {super.key, this.pictureKey}) : asset = sparkles;

  /// The SMS code's chat bubble (`design/m8-sms-code-error.jpg`).
  static const smsBubble = 'assets/illustrations/sms_bubble.webp';

  /// The envelope of everything e-mailed (cut from the owner's mockup of the
  /// former password reset, `design/m8-password-reset-code.jpg`).
  static const envelope = 'assets/illustrations/envelope.webp';

  /// The SMS mockup's circle and sparkles without the bubble.
  static const sparkles = 'assets/illustrations/circle_sparkles.webp';

  final String asset;
  final LucideGlyph? glyph;

  /// The key of the picture: the image itself, or the glyph's whole stack.
  final Key? pictureKey;

  @override
  Widget build(BuildContext context) {
    final width = AuthFormScaffold.compact(context) ? 132.0 : 176.0;
    // The pictures are 384×264.
    final height = width * 264 / 384;
    final glyph = this.glyph;
    final image = Image.asset(
      asset,
      key: glyph == null ? pictureKey : null,
      width: width,
      height: height,
      excludeFromSemantics: true,
      filterQuality: FilterQuality.medium,
    );
    if (glyph == null) return image;
    return SizedBox(
      key: pictureKey,
      width: width,
      height: height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          image,
          // The mockups' objects: bright violet at the top, deep at the bottom.
          ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: context.palette.violetPill.createShader,
            child: LucideIcon(glyph, size: width * 0.3, color: context.palette.onAccent),
          ),
        ],
      ),
    );
  }
}
