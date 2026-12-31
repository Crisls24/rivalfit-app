import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/core/images/saved_photo.dart';

final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late List<String> downloads;
  late bool offline;
  late Uint8List answer;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('rivalfit_photos');
    downloads = [];
    offline = false;
    answer = _png;
  });
  tearDown(() => root.delete(recursive: true));

  PhotoStore store({int maxPhotos = 100}) => PhotoStore(
    root: () async => root,
    maxPhotos: maxPhotos,
    download: (url) async {
      if (offline) throw const SocketException('offline');
      downloads.add(url);
      return answer;
    },
  );

  /// Loads as a new app start would, with nothing in memory.
  Future<bool> shows(String url, PhotoStore photos) {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    final result = Completer<bool>();
    SavedPhoto(url, store: photos)
        .resolve(ImageConfiguration.empty)
        .addListener(
          ImageStreamListener(
            (_, _) => result.complete(true),
            onError: (_, _) => result.complete(false),
          ),
        );
    return result.future;
  }

  List<File> saved() =>
      Directory('${root.path}/photos_v1').listSync().cast<File>();

  test('a photo seen once shows offline after a restart', () async {
    expect(await shows('https://x.test/a.png', store()), isTrue);
    offline = true;
    expect(await shows('https://x.test/a.png', store()), isTrue);
    expect(await shows('https://x.test/new.png', store()), isFalse);
    offline = false;
    expect(await shows('https://x.test/new.png', store()), isTrue);
    expect(downloads, ['https://x.test/a.png', 'https://x.test/new.png']);
  });

  test('an answer that is not a photo is never saved', () async {
    answer = utf8.encode('<html>Wi-Fi login</html>');
    expect(await shows('https://x.test/a.png', store()), isFalse);
    answer = _png;
    expect(await shows('https://x.test/a.png', store()), isTrue);
  });

  test('a damaged copy is downloaded again', () async {
    await shows('https://x.test/a.png', store());
    await saved().single.writeAsString('damaged');
    expect(await shows('https://x.test/a.png', store()), isTrue);
    expect(await saved().single.readAsBytes(), _png);
  });

  test('the least recently used photo leaves first', () async {
    final photos = store(maxPhotos: 2);
    for (final name in ['a', 'b']) {
      await shows('https://x.test/$name', photos);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await shows('https://x.test/a', photos);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    await shows('https://x.test/c', photos);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(saved(), hasLength(2));
    offline = true;
    expect(await shows('https://x.test/a', photos), isTrue);
    expect(await shows('https://x.test/b', photos), isFalse);
    await photos.clear();
    expect(await shows('https://x.test/a', photos), isFalse);
  });
}
