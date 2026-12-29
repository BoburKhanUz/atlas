import 'dart:io';

import 'package:atlas_mobile/core/media/photo_picker.dart';
import 'package:atlas_mobile/core/media/selfie_marker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';

/// The selfie mark, in memory.
class _Mark implements SelfieMarker {
  bool on = false;

  /// Every call fails (no space, no access).
  bool broken = false;

  void _check() {
    if (broken) throw const FileSystemException('no access');
  }

  @override
  Future<bool> isSet() async {
    _check();
    return on;
  }

  @override
  Future<void> set() async {
    _check();
    on = true;
  }

  @override
  Future<void> clear() async {
    _check();
    on = false;
  }
}

/// image_picker's own answers, from files in a temporary folder.
class _Picker extends Fake implements ImagePicker {
  List<XFile> chosen = [];
  LostDataResponse lost = LostDataResponse.empty();
  PlatformException? refusal;
  final limits = <int?>[];

  /// What the camera or the gallery returns, told when it opens.
  Future<XFile?> Function(ImageSource source, CameraDevice camera)? open;

  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) => open!(source, preferredCameraDevice);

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
  late _Mark mark;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('picker_test');
    addTearDown(() => dir.deleteSync(recursive: true));
    picker = _Picker();
    mark = _Mark();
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
      final choice = await PlatformPhotoPicker(picker, false, mark).pickGallery(limit: 10);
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
      final choice = await PlatformPhotoPicker(picker, false, mark).pickGallery(limit: 2);
      expect(choice.photos.map((p) => p.name), ['p0.jpg', 'p1.jpg']);
      expect(choice.dropped, 2);
      expect(picker.chosen.map(exists), [true, true, false, false]);
    });

    test('access refused: PhotoAccessDenied for the gallery; another platform error is passed on', () async {
      picker.refusal = PlatformException(code: 'photo_access_denied');
      await expectLater(
        PlatformPhotoPicker(picker, false, mark).pickGallery(limit: 10),
        throwsA(isA<PhotoAccessDenied>().having((e) => e.source, 'source', PhotoSource.gallery)),
      );
      picker.refusal = PlatformException(code: 'multiple_request');
      await expectLater(
        PlatformPhotoPicker(picker, false, mark).pickGallery(limit: 10),
        throwsA(isA<PlatformException>()),
      );
    });
  });

  group('a choice lost when Android stopped the app', () {
    test('several photos: the first comes back (its copy deleted), the other copies are deleted', () async {
      final files = [copy('a.jpg', 1), copy('b.jpg', 2), copy('c.jpg', 3)];
      picker.lost = LostDataResponse(files: files, type: RetrieveType.image);
      final photo = await PlatformPhotoPicker(picker, true, mark).recoverLost();
      expect(photo?.name, 'a.jpg');
      expect(photo?.bytes, [1, 1, 1]);
      expect(files.map(exists), [false, false, false]);
    });

    test('one photo comes back as before; nothing lost is null; not on Android, not asked', () async {
      final one = copy('one.jpg', 7);
      picker.lost = LostDataResponse(file: one, type: RetrieveType.image);
      expect((await PlatformPhotoPicker(picker, false, mark).recoverLost()), isNull);
      expect(exists(one), isTrue);
      expect((await PlatformPhotoPicker(picker, true, mark).recoverLost())?.bytes, [7, 7, 7]);
      expect(exists(one), isFalse);
      picker.lost = LostDataResponse.empty();
      expect(await PlatformPhotoPicker(picker, true, mark).recoverLost(), isNull);
    });
  });

  group('a selfie never becomes a garment photo', () {
    test('it is marked while the camera or the gallery is open, and only then', () async {
      for (final (source, camera) in [
        (PhotoSource.camera, CameraDevice.front),
        (PhotoSource.gallery, CameraDevice.front),
      ]) {
        final selfie = copy('selfie.jpg', 5);
        picker.open = (_, device) async {
          expect(device, camera);
          expect(mark.on, isTrue, reason: 'marked before $source opens');
          return selfie;
        };
        final photo = await PlatformPhotoPicker(picker, true, mark).pick(source, selfie: true);
        expect(photo?.bytes, [5, 5, 5]);
        expect(mark.on, isFalse);
        expect(exists(selfie), isFalse);
      }
    });

    test('cancelled, refused or failed: the mark goes too', () async {
      final platform = PlatformPhotoPicker(picker, true, mark);
      picker.open = (_, _) async => null;
      expect(await platform.pick(PhotoSource.camera, selfie: true), isNull);
      expect(mark.on, isFalse);
      picker.open = (_, _) async => throw PlatformException(code: 'camera_access_denied');
      await expectLater(platform.pick(PhotoSource.camera, selfie: true), throwsA(isA<PhotoAccessDenied>()));
      expect(mark.on, isFalse);
      picker.open = (_, _) async => throw PlatformException(code: 'no_available_camera');
      await expectLater(platform.pick(PhotoSource.camera, selfie: true), throwsA(isA<PlatformException>()));
      expect(mark.on, isFalse);
    });

    test('Android stopped the app over the camera: the selfie is deleted unread, and only that one', () async {
      mark.on = true;
      final selfie = copy('selfie.jpg', 5);
      picker.lost = LostDataResponse(file: selfie, type: RetrieveType.image);
      final platform = PlatformPhotoPicker(picker, true, mark);
      expect(await platform.recoverLost(), isNull);
      expect(exists(selfie), isFalse);
      expect(mark.on, isFalse);
      final shirt = copy('shirt.jpg', 6);
      picker.lost = LostDataResponse(file: shirt, type: RetrieveType.image);
      expect((await platform.recoverLost())?.bytes, [6, 6, 6]);
    });

    test('nothing delivered yet: the mark stays; the next garment photo clears it', () async {
      mark.on = true;
      final platform = PlatformPhotoPicker(picker, true, mark);
      expect(await platform.recoverLost(), isNull);
      expect(mark.on, isTrue);
      picker.open = (_, device) async {
        expect(device, CameraDevice.rear);
        expect(mark.on, isFalse, reason: 'cleared before the camera opens');
        return null;
      };
      await platform.pick(PhotoSource.camera);
      mark.on = true;
      await platform.pickGallery(limit: 10);
      expect(mark.on, isFalse);
    });

    test('a selfie Android kept is deleted at the start of the app, and before the next photo', () async {
      final platform = PlatformPhotoPicker(picker, true, mark);
      mark.on = true;
      final first = copy('first.jpg', 5);
      picker.lost = LostDataResponse(file: first, type: RetrieveType.image);
      await platform.discardLostSelfie();
      expect(exists(first), isFalse);
      expect(mark.on, isFalse);
      for (final selfie in [true, false]) {
        mark.on = true;
        final kept = copy('kept.jpg', 6);
        picker.lost = LostDataResponse(file: kept, type: RetrieveType.image);
        picker.open = (_, _) async {
          expect(exists(kept), isFalse, reason: 'the picker forgets it once a new photo is asked for');
          expect(mark.on, selfie);
          return null;
        };
        await platform.pick(PhotoSource.camera, selfie: selfie);
      }
    });

    test('at the start: not delivered yet, the mark stays; a garment photo is left for its own screen', () async {
      final platform = PlatformPhotoPicker(picker, true, mark);
      mark.on = true;
      await platform.discardLostSelfie();
      expect(mark.on, isTrue);
      mark.on = false;
      final shirt = copy('shirt.jpg', 6);
      picker.lost = LostDataResponse(file: shirt, type: RetrieveType.image);
      await platform.discardLostSelfie();
      expect(exists(shirt), isTrue);
    });

    test('at the start: handed over late, it is deleted by the second try; one being taken is left alone', () async {
      final platform = PlatformPhotoPicker(picker, true, mark);
      const again = Duration(milliseconds: 20);
      mark.on = true;
      final kept = copy('late.jpg', 5);
      final start = platform.discardLostSelfieAtStart(again: again);
      await pumpEventQueue();
      expect(mark.on, isTrue);
      picker.lost = LostDataResponse(file: kept, type: RetrieveType.image);
      await start;
      expect(exists(kept), isFalse);
      expect(mark.on, isFalse);

      picker.lost = LostDataResponse.empty();
      final live = copy('live.jpg', 6);
      final other = PlatformPhotoPicker(picker, true, mark);
      final second = other.discardLostSelfieAtStart(again: again);
      await pumpEventQueue();
      picker.open = (_, _) async {
        picker.lost = LostDataResponse(file: live, type: RetrieveType.image);
        await second;
        expect(exists(live), isTrue, reason: 'being taken now');
        return live;
      };
      expect((await platform.pick(PhotoSource.camera, selfie: true))?.bytes, [6, 6, 6]);
    });

    test('a mark that cannot be kept: no selfie is taken; a lost photo counts as one', () async {
      mark.broken = true;
      final platform = PlatformPhotoPicker(picker, true, mark);
      picker.open = (_, _) async => fail('the camera opened');
      await expectLater(platform.pick(PhotoSource.camera, selfie: true), throwsA(isA<FileSystemException>()));
      final lost = copy('lost.jpg', 7);
      picker.lost = LostDataResponse(file: lost, type: RetrieveType.image);
      expect(await platform.recoverLost(), isNull);
      expect(exists(lost), isFalse);
      final shirt = copy('shirt.jpg', 8);
      picker.open = (_, _) async => shirt;
      expect((await platform.pick(PhotoSource.camera))?.bytes, [8, 8, 8], reason: 'a garment photo works all the same');
    });

    test('elsewhere than on Android nothing is lost, so nothing is marked', () async {
      final selfie = copy('selfie.jpg', 5);
      picker.open = (_, _) async {
        expect(mark.on, isFalse);
        return selfie;
      };
      expect((await PlatformPhotoPicker(picker, false, mark).pick(PhotoSource.camera, selfie: true))?.bytes, [5, 5, 5]);
    });
  });

  test('the mark is a file of the app: set, seen by a new instance, cleared', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => '${dir.path}/support');
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    expect(await const FileSelfieMarker().isSet(), isFalse);
    await const FileSelfieMarker().clear();
    await const FileSelfieMarker().set();
    expect(await const FileSelfieMarker().isSet(), isTrue);
    await const FileSelfieMarker().clear();
    expect(await const FileSelfieMarker().isSet(), isFalse);
  });
}
