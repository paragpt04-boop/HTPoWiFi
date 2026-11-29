import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:htpowifi/models/router_config.dart';
import 'package:htpowifi/services/mikrotik_api.dart';

void main() {
  test('solo solicita los campos necesarios y reutiliza las contraseñas',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requested = <Uri>[];
    final serving = server.listen((request) {
      requested.add(request.uri);
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(<Map<String, String>>[
        <String, String>{
          '.id': '*1', 'name': 'wifiL100001', 'password': '1234',
          'profile': 'default', 'uptime': '1m', 'limit-uptime': '1h',
        }
      ]));
      request.response.close();
    });
    final api = MikroTikApi(RouterConfig(
        host: '127.0.0.1', port: server.port,
        username: 'test', password: 'test'));
    try {
      expect((await api.getUsers()).single.name, 'wifiL100001');
      expect(await api.getUserNames(), contains('wifiL100001'));
      expect((await api.getUserPasswordMap())['wifiL100001'], '1234');
      await api.getUserPasswordMap();
      expect(requested.length, 3);
      expect(requested[0].queryParameters['.proplist'], contains('uptime'));
      expect(requested[1].queryParameters['.proplist'], 'name');
      expect(requested[2].queryParameters['.proplist'], 'name,password');
    } finally {
      api.dispose();
      await serving.cancel();
      await server.close(force: true);
    }
  });
}
