import 'dart:async';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../network/media_url.dart';
import '../network/providers.dart';
import '../session/providers.dart';
import 'lucide_icon.dart';
import 'skeleton.dart';

/// Which rendition of a stored image.
enum ImageVariant { display, thumbnail }

/// A signed image reference from an API response (`ImageObject`).
@immutable
class SignedImageRef {
  const SignedImageRef({
    required this.imageId,
    required this.url,
    required this.expiresAt,
    this.variant = ImageVariant.display,
  });

  /// Cache identity together with [variant]. For a generated outfit item
  /// (only a bare `imageUrl`) it is `item:<wardrobe item id>`.
  final String imageId;
  final String url;

  /// Null when the API gives no expiry (generated outfit items): the URL is
  /// then tried, and a rejection asks the owner for a fresh one.
  final DateTime? expiresAt;
  final ImageVariant variant;

  /// Never prints the URL (it is a credential until it expires).
  @override
  String toString() => 'SignedImageRef($imageId, ${variant.name})';
}

/// Loads the bytes of a signed media URL (GET, no Bearer, no cookies).
typedef MediaFetcher = Future<Uint8List> Function(String url);

/// The signed URL could not be loaded (expired, tampered, missing).
/// Carries the status only — never the URL.
class SignedImageLoadException implements Exception {
  const SignedImageLoadException(this.statusCode);
  final int? statusCode;

  /// The URL is no longer valid: get a fresh one by reloading the item.
  bool get urlRejected => statusCode == 400 || statusCode == 403 || statusCode == 404;

  @override
  String toString() => 'SignedImageLoadException(${statusCode ?? 'network'})';
}

/// The media fetcher used by [SignedImage] (the shared Dio: the public media
/// operation has no security requirement, so no Authorization is ever added;
/// relative URLs resolve against the configured API origin; the logging
/// interceptor never logs query strings).
final mediaFetcherProvider = Provider<MediaFetcher>((ref) {
  final dio = ref.watch(dioProvider);
  return (url) async {
    final response = await dio.get<List<int>>(url, options: Options(responseType: ResponseType.bytes));
    return Uint8List.fromList(response.data ?? const []);
  };
});

/// Cache identity: image id + variant. The URL (and its signature) is NOT
/// part of it, so a refreshed URL reuses the decoded image.
@immutable
class SignedImageKey {
  const SignedImageKey(this.imageId, this.variant);
  final String imageId;
  final ImageVariant variant;
  @override
  bool operator ==(Object other) => other is SignedImageKey && other.imageId == imageId && other.variant == variant;
  @override
  int get hashCode => Object.hash(imageId, variant);
  @override
  String toString() => 'SignedImageKey($imageId, ${variant.name})';
}

/// In-memory only (Flutter's ImageCache); nothing is written to disk.
class SignedImageProvider extends ImageProvider<SignedImageKey> {
  const SignedImageProvider(this.ref, this.fetch);
  final SignedImageRef ref;
  final MediaFetcher fetch;

  SignedImageKey get key => SignedImageKey(ref.imageId, ref.variant);

  @override
  Future<SignedImageKey> obtainKey(ImageConfiguration configuration) => SynchronousFuture(key);

  @override
  ImageStreamCompleter loadImage(SignedImageKey key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(key, decode), scale: 1);

  Future<ui.Codec> _load(SignedImageKey key, ImageDecoderCallback decode) async {
    try {
      final bytes = await fetch(ref.url);
      if (bytes.isEmpty) throw const SignedImageLoadException(null);
      return await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    } on SignedImageLoadException {
      _evict(key);
      rethrow;
    } on Object catch (e) {
      _evict(key);
      // Never rethrow the original: Dio errors carry the request URL.
      throw SignedImageLoadException(_statusOf(e));
    }
  }

  static int? _statusOf(Object e) => e is DioException ? e.response?.statusCode : null;

  static void _evict(SignedImageKey key) {
    // A failed load must not stay cached: the next (fresh) URL loads again.
    scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
  }

  @override
  bool operator ==(Object other) => other is SignedImageProvider && other.key == key;
  @override
  int get hashCode => key.hashCode;
  @override
  String toString() => 'SignedImageProvider(${ref.imageId}, ${ref.variant.name})';
}

/// Shows a signed image. When its URL has expired (60 s margin) or the
/// server rejects it, [onExpired] asks the owner to reload the item for a
/// fresh URL; an already decoded image (same id + variant) keeps showing.
///
/// Without a [semanticLabel] the image is decorative (a thumbnail next to
/// its own text label): it and its placeholders are left out of semantics.
class SignedImage extends ConsumerStatefulWidget {
  const SignedImage({
    super.key,
    required this.image,
    this.onExpired,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.semanticLabel,
  });

  final SignedImageRef image;
  final VoidCallback? onExpired;
  final BoxFit fit;

  /// Where the image sits in its box when [fit] leaves room (Home's stage:
  /// the bottom, so clothes stand on the podium).
  final Alignment alignment;
  final String? semanticLabel;

  @override
  ConsumerState<SignedImage> createState() => _SignedImageState();
}

class _SignedImageState extends ConsumerState<SignedImage> {
  bool _reported = false;

  @override
  void didUpdateWidget(SignedImage old) {
    super.didUpdateWidget(old);
    if (old.image.url != widget.image.url) _reported = false;
  }

  void _expired() {
    if (_reported || widget.onExpired == null) return;
    _reported = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onExpired!();
    });
  }

  @override
  Widget build(BuildContext context) {
    final image = _image();
    return widget.semanticLabel == null ? ExcludeSemantics(child: image) : image;
  }

  Widget _image() {
    final provider = SignedImageProvider(widget.image, ref.watch(mediaFetcherProvider));
    final cached = PaintingBinding.instance.imageCache.containsKey(provider.key);
    final expiresAt = widget.image.expiresAt;
    final offset = ref.watch(serverClockOffsetProvider);
    if (!cached && expiresAt != null && !SignedMediaUrl.isUsable(expiresAt, serverClockOffset: offset)) {
      _expired();
      return const _Placeholder(loading: true);
    }
    return Image(
      // A new URL is a new Image: the provider compares by image id (one
      // cache entry per image), so the same Image would neither fetch a fresh
      // URL after a rejection nor drop the old URL's error. A hash, never the
      // signed URL, so it cannot show up in widget dumps.
      key: ValueKey(widget.image.url.hashCode),
      image: provider,
      fit: widget.fit,
      alignment: widget.alignment,
      semanticLabel: widget.semanticLabel,
      gaplessPlayback: true,
      frameBuilder: (context, child, frame, sync) => frame == null && !sync
          ? const _Placeholder(loading: true)
          : CutoutStage._of(context)
          ? _OnStage(child: child)
          : child,
      errorBuilder: (context, error, stack) {
        if (error is SignedImageLoadException && error.urlRejected) _expired();
        return const _Placeholder(loading: false);
      },
    );
  }
}

/// Under it stands the garment pictures' own backdrop (`palette.cutout`):
/// a [SignedImage] drops the backdrop baked into its picture, so garments
/// side by side never cover one another with it.
class CutoutStage extends InheritedWidget {
  const CutoutStage({super.key, required super.child});

  static bool _of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<CutoutStage>() != null;

  @override
  bool updateShouldNotify(CutoutStage oldWidget) => false;
}

/// Draws a picture multiplied into what is under it, its backdrop colour
/// first turned white: over the same backdrop only the garment is seen, in
/// its own colours.
class _OnStage extends SingleChildRenderObjectWidget {
  const _OnStage({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderOnStage();
}

class _RenderOnStage extends RenderProxyBox {
  static final _paint = Paint()
    ..blendMode = BlendMode.multiply
    ..colorFilter = ColorFilter.matrix(<double>[
      1 / AtlasColors.cutout.r, 0, 0, 0, 0, //
      0, 1 / AtlasColors.cutout.g, 0, 0, 0, //
      0, 0, 1 / AtlasColors.cutout.b, 0, 0, //
      0, 0, 0, 1, 0,
    ]);

  @override
  void paint(PaintingContext context, Offset offset) {
    context.canvas.saveLayer(offset & size, _paint);
    super.paint(context, offset);
    context.canvas.restore();
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.loading});
  final bool loading;

  @override
  Widget build(BuildContext context) {
    if (loading) return const Skeleton(height: double.infinity, radius: 0);
    return ColoredBox(
      color: context.palette.skeleton,
      child: Center(child: LucideIcon(LucideGlyph.imageOff, color: context.palette.textSecondary)),
    );
  }
}
