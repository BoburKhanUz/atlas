import Flutter
import UIKit
import XCTest

@testable import Runner

/// Background removal (SubjectCutout.swift). Vision's recognition itself
/// needs a real iPhone (TestFlight, device plan I17); these cover the rest.
class RunnerTests: XCTestCase {

  private func jpeg(width: Int, height: Int) throws -> Data {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
      UIColor.gray.setFill()
      context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    }
    return try XCTUnwrap(image.jpegData(compressionQuality: 0.9))
  }

  func testAnUnreadablePhotoIsAFailureNotAnEmptyAnswer() {
    XCTAssertThrowsError(try SubjectCutout.foreground(Data([1, 2, 3, 4])))
    XCTAssertThrowsError(try SubjectCutout.foreground(Data()))
  }

  /// On a simulator Vision may not run at all; either way no garment comes back.
  func testAPlainPhotoOrNoVisionGivesNoGarment() throws {
    let photo = try jpeg(width: 640, height: 480)
    XCTAssertNil(try? SubjectCutout.foreground(photo))
  }

  func testALargePhotoIsDecodedAtTheLimit() throws {
    let image = try XCTUnwrap(SubjectCutout.decode(try jpeg(width: 4096, height: 3072)))
    XCTAssertEqual(image.width, 2048)
    XCTAssertEqual(image.height, 1536)
  }

  func testATallPhotoIsLimitedByItsLongerSide() throws {
    let image = try XCTUnwrap(SubjectCutout.decode(try jpeg(width: 1000, height: 4000)))
    XCTAssertEqual(image.width, 512)
    XCTAssertEqual(image.height, 2048)
  }

  func testASmallPhotoIsNeverEnlarged() throws {
    let image = try XCTUnwrap(SubjectCutout.decode(try jpeg(width: 800, height: 600)))
    XCTAssertEqual(image.width, 800)
    XCTAssertEqual(image.height, 600)
  }

  func testNotAnImageDecodesToNothing() {
    XCTAssertNil(SubjectCutout.decode(Data([0xFF, 0xD8, 0x00])))
  }
}
