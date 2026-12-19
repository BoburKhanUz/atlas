import 'dart:io';

import 'package:atlas_mobile/core/media/photo_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

/// image_picker's own answers, from files in a temporary folder.
class _Picker extends Fake implements ImagePicker {
  List<XFile> chosen = [];
  LostDataResponse lost = LostDataResponse.empty();
  PlatformException? refusal;
  final limits = <int?>[];

  @override
  Future<List<XFile>> pickMultiImage({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    int? limit,
    bool requestFullMetadata = true,
  }) async {
    limits.add(limit);
    if (refusal case final e?) throw e;
    return chosen;
  }

  @override
  Future<LostDataResponse> retrieveLostData() async => lost;
}

void main() {
  late Directory dir;
  late _Picker picker;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('picker_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    picker = _Picker();
  });

  /// A picker's temporary copy named [name] holding [n].
  XFile copy(String name, int n) {
    final f = File('${dir.path}/$name')..writeAsBytesSync([n, n, n]);
    return XFile(f.path, name: name);
  }

  bool exists(XFile f) => File(f.path).existsSync();

  group('several photos from the gallery', () {
    test('asks for at most the limit; each photo is read on demand and its copy deleted then', () async {
      picker.chosen = [copy('a.jpg', 1), copy('b.jpg', 2)];
      final choice = await PlatformPhotoPicker(picker, false).pickGallery(limit: 10);
      expect(picker.limits, [10]);
      expect(choice.dropped, 0);
      expect(choice.photos.map((p) => p.name), ['a.jpg', 'b.jpg']);
      expect(picker.chosen.map(exists), [true, true], reason: 'nothing read yet');
      final first = await choice.photos.first.read();
      expect(first.name, 'a.jpg');
      expect(first.bytes, [1, 1, 1]);
      expect(picker.chosen.map(exists), [false, true]);
      await choice.photos.last.discard();
      expect(exists(picker.chosen.last), isFalse);
    });

    test('a system picker that ignores the limit: the extra photos are counted and their copies deleted', () async {
      picker.chosen = [for (var i = 0; i < 4; i++) copy('p$i.jpg', i)];
      final choice = await PlatformPhotoPicker(picker, false).pickGallery(limit: 2);
      expect(choice.photos.map((p) => p.name), ['p0.jpg', 'p1.jpg']);
      expect(choice.dropped, 2);
      expect(picker.chosen.map(exists), [true, true, false, false]);
    });

    test('access refused: PhotoAccessDenied for the gallery; another platform error is passed on', () async {
      picker.refusal = PlatformException(code: 'photo_access_denied');
      await expectLater(
        PlatformPhotoPicker(picker, false).pickGallery(limit: 10),
        throwsA(isA<PhotoAccessDenied>().having((e) => e.source, 'source', PhotoSource.gallery)),
      );
      picker.refusal = PlatformException(code: 'multiple_request');
      await expectLater(PlatformPhotoPicker(picker, false).pickGallery(limit: 10), throwsA(isA<PlatformException>()));
    });
  });

  group('a choice lost when Android stopped the app', () {
    test('several photos: the first comes back (its copy deleted), the other copies are deleted', () async {
      final files = [copy('a.jpg', 1), copy('b.jpg', 2), copy('c.jpg', 3)];
      picker.lost = LostDataResponse(files: files, type: RetrieveType.image);
      final photo = await PlatformPhotoPicker(picker, true).recoverLost();
      expect(photo?.name, 'a.jpg');
      expect(photo?.bytes, [1, 1, 1]);
      expect(files.map(exists), [false, false, false]);
    });

    test('one photo comes back as before; nothing lost is null; not on Android, not asked', () async {
      final one = copy('one.jpg', 7);
      picker.lost = LostDataResponse(file: one, type: RetrieveType.image);
      expect((await PlatformPhotoPicker(picker, false).recoverLost()), isNull);
      expect(exists(one), isTrue);
      expect((await PlatformPhotoPicker(picker, true).recoverLost())?.bytes, [7, 7, 7]);
      expect(exists(one), isFalse);
      picker.lost = LostDataResponse.empty();
      expect(await PlatformPhotoPicker(picker, true).recoverLost(), isNull);
    });
  });
}
