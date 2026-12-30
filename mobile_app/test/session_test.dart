import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hms_mobile/core/network/api_client.dart';
import 'package:hms_mobile/core/network/api_exception.dart';

void main() {
  group('session', () {
    late HttpServer server;
    late ApiClient api;
    var signedOut = false;

    setUp(() async {
      signedOut = false;
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) {
        r.response.statusCode = r.headers.value('authorization') == 'Bearer new' ? 200 : 401;
        r.response.headers.contentType = ContentType.json;
        r.response.write('{"ok":true}');
        r.response.close();
      });
      api = ApiClient()
        ..server = 'http://127.0.0.1:${server.port}'
        ..accessToken = 'old'
        ..onUnauthorized = () => signedOut = true;
    });
    tearDown(() => server.close(force: true));

    test('an expired access token is renewed without the person noticing', () async {
      api.onRefresh = () async {
        api.accessToken = 'new';
        return RefreshResult.renewed;
      };
      expect(await api.get<Map<String, dynamic>>('/x'), {'ok': true});
      expect(signedOut, isFalse);
    });

    test('losing the connection does not sign out', () async {
      api.onRefresh = () async => RefreshResult.unreachable;
      await expectLater(api.get<Map<String, dynamic>>('/x'),
          throwsA(isA<ApiException>().having((e) => e.message, 'message', contains('Cannot reach'))));
      expect(signedOut, isFalse);
    });

    test('a rejected session signs out', () async {
      api.onRefresh = () async => RefreshResult.rejected;
      await expectLater(api.get<Map<String, dynamic>>('/x'), throwsA(isA<ApiException>()));
      expect(signedOut, isTrue);
    });
  });
}
