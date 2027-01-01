import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/core/images/saved_photo.dart';

void main() {
  test('only our storage and the sign-in photo hosts are trusted', () {
    const server = 'https://api.example.com';
    bool trusted(String url) => isTrustedPhoto(Uri.parse(url), server: server);
    for (final url in [
      '$server/storage/v1/object/public/avatars/public/u/avatar_1.jpg',
      'https://lh3.googleusercontent.com/a/abc=s96-c',
      'https://graph.facebook.com/123/picture?type=large',
      'https://platform-lookaside.fbsbx.com/platform/profilepic/?asid=1',
      'https://scontent-mex1-1.xx.fbcdn.net/v/1.jpg',
    ]) {
      expect(trusted(url), isTrue, reason: url);
    }
    for (final url in [
      'https://evil.test/a.jpg',
      'http://api.example.com/storage/v1/object/public/a.jpg',
      '$server:8443/storage/v1/object/public/a.jpg',
      '$server.evil.test/storage/v1/object/public/a.jpg',
      'https://api.example.com@evil.test/storage/v1/object/public/a.jpg',
      '$server/auth/v1/authorize?redirect_to=https://evil.test',
      '$server/storage/v1/object/public/../../../../auth/v1/authorize',
      'http://lh3.googleusercontent.com/a',
      'https://lh3.googleusercontent.com:8443/a',
      'https://4.3.2.1.bc.googleusercontent.com/a.jpg',
      'https://lh3.googleusercontent.com.evil.test/a',
      'https://evilfbcdn.net/a.jpg',
      'file:///etc/hosts',
      'photo.jpg',
      '',
    ]) {
      expect(trusted(url), isFalse, reason: url);
    }
  });

  test('another server is never contacted, not even by a redirect', () async {
    Future<HttpServer> serve(void Function(HttpRequest) answer) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) {
        answer(request);
        request.response.close();
      });
      return server;
    }

    var visits = 0;
    final other = await serve((_) => visits++);
    final elsewhere =
        'http://127.0.0.1:${other.port}'
        '/storage/v1/object/public/a.jpg';
    final own = await serve((request) {
      switch (request.uri.pathSegments.last) {
        case 'photo':
          request.response.add([1, 2, 3]);
        case 'moved':
          request.response
            ..statusCode = HttpStatus.found
            ..headers.set('location', 'photo');
        case 'loop':
          request.response
            ..statusCode = HttpStatus.found
            ..headers.set('location', 'loop');
        case 'away':
          request.response
            ..statusCode = HttpStatus.found
            ..headers.set('location', elsewhere);
      }
    });
    final server = 'http://127.0.0.1:${own.port}';
    Future<List<int>> get(String name) =>
        downloadPhoto('$server/storage/v1/object/public/$name', server: server);

    expect(await get('photo'), [1, 2, 3]);
    expect(await get('moved'), [1, 2, 3]);
    await expectLater(get('loop'), throwsA(isA<HttpException>()));
    await expectLater(get('away'), throwsA(isA<HttpException>()));
    await expectLater(
      downloadPhoto(elsewhere, server: server),
      throwsA(isA<HttpException>()),
    );
    expect(visits, 0);
  });
}
