import 'dart:io';
import 'dart:typed_data';

import 'package:atlas_mobile/core/share/share_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';

/// The shared outfit picture shows the user's own clothes: it is on the
/// phone only while the share sheet is open, and whatever is left is
/// deleted when the session ends.
void main() {
  late Directory tmp;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('share_sheet_test');
    addTearDown(() => tmp.deleteSync(recursive: true));
  });

  final png = Uint8List.fromList([137, 80, 78, 71]);

  test('the picture exists while the sheet is open and is deleted once it closes', () async {
    String? sharedPath;
    var existedWhileOpen = false;
    String? text;
    final sheet = PlatformShareSheet(
      temporaryDirectory: () async => tmp,
      share: (params) async {
        sharedPath = params.files!.single.path;
        existedWhileOpen = File(sharedPath!).existsSync() && File(sharedPath!).readAsBytesSync().length == 4;
        text = params.text;
      },
    );
    await sheet.sharePng(png, fileName: 'lookly-outfit.png', text: 'Bugungi obrazim');
    expect(existedWhileOpen, isTrue);
    expect(sharedPath, endsWith('$shareFolder/lookly-outfit.png'));
    expect(text, 'Bugungi obrazim');
    expect(File(sharedPath!).existsSync(), isFalse);
  });

  test('a picture left by an earlier share the app never saw end goes with the next share', () async {
    final left = File('${tmp.path}/$shareFolder/old.png')..createSync(recursive: true);
    await PlatformShareSheet(
      temporaryDirectory: () async => tmp,
      share: (_) async {},
    ).sharePng(png, fileName: 'lookly-outfit.png', text: 't');
    expect(left.existsSync(), isFalse);
    expect(Directory('${tmp.path}/$shareFolder').listSync(), isEmpty);
  });

  test('a sheet that fails still leaves no picture behind', () async {
    String? sharedPath;
    final sheet = PlatformShareSheet(
      temporaryDirectory: () async => tmp,
      share: (params) async {
        sharedPath = params.files!.single.path;
        throw StateError('no sheet');
      },
    );
    await expectLater(sheet.sharePng(png, fileName: 'lookly-outfit.png', text: 't'), throwsStateError);
    expect(File(sharedPath!).existsSync(), isFalse);
  });

  test('the end of a session deletes a picture left behind and share_plus\'s copy, nothing else', () async {
    final left = File('${tmp.path}/$shareFolder/lookly-outfit.png')..createSync(recursive: true);
    final copy = File('${tmp.path}/$sharePlusFolder/lookly-outfit.png')..createSync(recursive: true);
    // The name older versions used (before M3) goes with its folder too.
    final older = File('${tmp.path}/$shareFolder/lookly-obraz.png')..createSync(recursive: true);
    final other = File('${tmp.path}/other.jpg')..createSync();
    await clearSharedPictures(temporaryDirectory: () async => tmp);
    expect(left.existsSync(), isFalse);
    expect(copy.existsSync(), isFalse);
    expect(older.existsSync(), isFalse);
    expect(other.existsSync(), isTrue);
    // Nothing to delete, or no temporary directory at all: no error.
    await clearSharedPictures(temporaryDirectory: () async => tmp);
    await clearSharedPictures(temporaryDirectory: () async => throw const FileSystemException('none'));
  });

  test('the share parameters carry the picture as a PNG', () async {
    ShareParams? seen;
    await PlatformShareSheet(
      temporaryDirectory: () async => tmp,
      share: (p) async => seen = p,
    ).sharePng(png, fileName: 'a.png', text: 't');
    expect(seen!.files!.single.mimeType, 'image/png');
  });
}
