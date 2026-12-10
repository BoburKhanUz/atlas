import CoreImage
import Flutter
import ImageIO
import UIKit
import Vision

/// Background removal for wardrobe photos on the phone, iOS 17 and later
/// (Vision's foreground instance mask). Answers the garment on a transparent
/// background (PNG); the Dart side (StudioCutout) places it on the cut-out
/// colour with its shadow and crops it, the same as on Android (ADR 0015).
/// Below iOS 17, or when nothing is recognised, it answers nil; a failure
/// answers an error with its kind. Either way the Dart side keeps the
/// original photo.
enum SubjectCutout {
  static let channelName = "uz.lookly.app/subject_cutout"
  /// Recognition input: large enough for a sharp result, small enough for memory.
  static let maxSide = 2048

  enum Failure: Error {
    case unreadablePhoto
    case notRendered
  }

  /// Creating a Core Image context is costly: one for the app.
  private static let context = CIContext()
  private static let work = DispatchQueue(
    label: "uz.lookly.app.subject_cutout", qos: .userInitiated, autoreleaseFrequency: .workItem)

  /// The channel the Dart side calls (AppDelegate). The messenger keeps the
  /// handler; the channel object itself need not be kept.
  static func attach(_ messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: channelName, binaryMessenger: messenger).setMethodCallHandler { call, result in
      guard call.method == "foreground" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let photo = call.arguments as? FlutterStandardTypedData else {
        result(FlutterError(code: "arguments", message: "expected the photo's bytes", details: nil))
        return
      }
      // Off the main thread: decoding and recognition take a moment.
      work.async {
        let answer: Any?
        do {
          answer = try foreground(photo.data).map { FlutterStandardTypedData(bytes: $0) }
        } catch {
          // The kind of failure only: never the photo.
          answer = FlutterError(code: "vision", message: String(describing: error), details: nil)
        }
        DispatchQueue.main.async { result(answer) }
      }
    }
  }

  /// The garment of [photo] (an upright JPEG from the image preparer) on a
  /// transparent background, at most [maxSide] on its longer side; nil when
  /// nothing is recognised or recognition is not available (below iOS 17).
  static func foreground(_ photo: Data) throws -> Data? {
    guard #available(iOS 17.0, *) else { return nil }
    guard let source = decode(photo) else { throw Failure.unreadablePhoto }
    let request = VNGenerateForegroundInstanceMaskRequest()
    let handler = VNImageRequestHandler(cgImage: source, orientation: .up)
    try handler.perform([request])
    guard let observation = request.results?.first, !observation.allInstances.isEmpty else { return nil }
    let masked = try observation.generateMaskedImage(
      ofInstances: observation.allInstances, from: handler, croppedToInstancesExtent: false)
    let image = CIImage(cvPixelBuffer: masked)
    guard let cg = context.createCGImage(image, from: image.extent),
      let png = UIImage(cgImage: cg).pngData()
    else { throw Failure.notRendered }
    return png
  }

  /// [photo] decoded at most [maxSide] on its longer side (never enlarged),
  /// without first decoding it whole; nil when it is not an image.
  static func decode(_ photo: Data) -> CGImage? {
    guard let source = CGImageSourceCreateWithData(photo as CFData, nil),
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = properties[kCGImagePropertyPixelWidth] as? Int,
      let height = properties[kCGImagePropertyPixelHeight] as? Int
    else { return nil }
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceShouldCacheImmediately: true,
      kCGImageSourceThumbnailMaxPixelSize: min(maxSide, max(width, height)),
    ]
    return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
  }
}
