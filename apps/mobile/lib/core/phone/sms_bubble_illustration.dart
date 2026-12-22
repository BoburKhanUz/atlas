import 'package:material_ui/material_ui.dart';

import '../widgets/form_scaffold.dart';

/// The SMS steps' picture (`design/m8-sms-code-error.jpg`): the 3D violet
/// chat bubble on its lavender circle with the sparkles, cut from the mockup
/// (`tool/design/sms_bubble.py`). Smaller on a short phone or at large text.
/// Both sides are given, so its place is kept while it decodes. Decoration
/// only: a screen reader skips it.
class SmsBubbleIllustration extends StatelessWidget {
  const SmsBubbleIllustration({super.key, this.pictureKey});

  /// The key of the picture itself (`code.illustration`, `phone.illustration`).
  final Key? pictureKey;

  static const asset = 'assets/illustrations/sms_bubble.webp';

  @override
  Widget build(BuildContext context) {
    final width = AuthFormScaffold.compact(context) ? 132.0 : 176.0;
    return Image.asset(
      asset,
      key: pictureKey,
      width: width,
      // The picture is 384×264.
      height: width * 264 / 384,
      excludeFromSemantics: true,
      filterQuality: FilterQuality.medium,
    );
  }
}
