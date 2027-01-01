import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rivalfit/core/server_url.dart';
import 'package:uuid/uuid.dart';

/// A photo from the network that stays on the phone, so it also shows offline.
///
/// Every upload gets its own URL, so a replaced photo is a different file. An
/// account only reaches the photos whose URL appears in its own data.
@immutable
class SavedPhoto extends ImageProvider<SavedPhoto> {
  const SavedPhoto(this.url, {this.store});

  final String url;
  final PhotoStore? store;

  @override
  Future<SavedPhoto> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(SavedPhoto key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(
        codec: _load(key, decode),
        scale: 1,
        debugLabel: key.url,
      );

  Future<ui.Codec> _load(SavedPhoto key, ImageDecoderCallback decode) async {
    try {
      return await (key.store ?? PhotoStore.shared).open(
        key.url,
        (bytes) async => decode(await ui.ImmutableBuffer.fromUint8List(bytes)),
      );
    } catch (_) {
      // Like NetworkImage: a failure is not remembered, so it can be retried.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(key));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) => other is SavedPhoto && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

class PhotoStore {
  PhotoStore({
    this.root = getApplicationSupportDirectory,
    this.download = downloadPhoto,
    this.maxPhotos = 100,
  });

  static final shared = PhotoStore();

  final Future<Directory> Function() root;
  final Future<Uint8List> Function(String url) download;
  final int maxPhotos;
  var _writes = 0;

  Future<Directory> _directory() async =>
      Directory('${(await root()).path}/photos_v1');

  /// Reads the saved photo, or downloads and saves it. Only what [decode]
  /// accepts is kept: a network login page can answer instead of the photo.
  Future<T> open<T>(String url, Future<T> Function(Uint8List) decode) async {
    File? file;
    try {
      final name = const Uuid().v5(Namespace.url.value, url);
      file = File('${(await _directory()).path}/$name');
      if (await file.exists()) {
        final photo = await decode(await file.readAsBytes());
        unawaited(_markUsed(file));
        return photo;
      }
    } catch (_) {
      // Unreadable copy or no storage: the network still has the photo.
    }
    final bytes = await download(url);
    final photo = await decode(bytes);
    if (file != null) await _save(file, bytes);
    return photo;
  }

  Future<void> _markUsed(File file) async {
    try {
      await file.setLastModified(DateTime.now());
    } on FileSystemException {
      // It only orders the cleanup.
    }
  }

  Future<void> _save(File file, Uint8List bytes) async {
    try {
      await file.parent.create(recursive: true);
      final temporary = File('${file.path}.${_writes++}.tmp');
      await temporary.writeAsBytes(bytes, flush: true);
      await temporary.rename(file.path);
      await _removeOldest(file.parent);
    } on FileSystemException {
      // The photo is already on screen; it will be saved another time.
    }
  }

  Future<void> _removeOldest(Directory directory) async {
    final files = [
      await for (final entry in directory.list())
        if (entry is File) (entry, (await entry.stat()).modified),
    ];
    if (files.length <= maxPhotos) return;
    files.sort((a, b) => a.$2.compareTo(b.$2));
    for (final (file, _) in files.take(files.length - maxPhotos)) {
      await file.delete();
    }
  }

  Future<void> clear() async {
    final directory = await _directory();
    if (await directory.exists()) await directory.delete(recursive: true);
  }
}

final _client = HttpClient()..connectionTimeout = const Duration(seconds: 15);

/// Downloads a photo only from places the app trusts. People choose their own
/// photo URL, and any other server would learn who looks at them.
Future<Uint8List> downloadPhoto(String url, {String server = serverUrl}) async {
  var uri = Uri.parse(url);
  // Facebook sends its photos through a redirect: every stop is checked.
  for (var stop = 0; stop < 4; stop++) {
    if (!isTrustedPhoto(uri, server: server)) {
      throw HttpException('Photo from an unknown server: ${uri.host}');
    }
    final request = await _client.getUrl(uri)
      ..followRedirects = false;
    final response = await request.close();
    final next = response.headers.value(HttpHeaders.locationHeader);
    if (response.isRedirect && next != null) {
      await response.drain<void>();
      uri = uri.resolve(next);
      continue;
    }
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
      throw HttpException('Photo answered ${response.statusCode}');
    }
    return consolidateHttpClientResponseBytes(response)
        .timeout(const Duration(seconds: 30));
  }
  throw const HttpException('Too many redirects');
}

// Not all of googleusercontent.com: rented machines have names there too.
final _signInPhotoHosts = RegExp(
  r'^(lh\d+\.googleusercontent\.com|graph\.facebook\.com|'
  r'platform-lookaside\.fbsbx\.com|([a-z0-9-]+\.)+fbcdn\.net)$',
);

/// Photos uploaded to our server, or the ones that Google and Facebook give
/// when signing in. Apple gives none.
bool isTrustedPhoto(Uri uri, {String server = serverUrl}) {
  final own = Uri.parse(server);
  if (uri.scheme == own.scheme &&
      uri.host == own.host &&
      uri.port == own.port) {
    return uri.path.startsWith('/storage/v1/object/public/');
  }
  return uri.scheme == 'https' &&
      uri.port == 443 &&
      _signInPhotoHosts.hasMatch(uri.host);
}
