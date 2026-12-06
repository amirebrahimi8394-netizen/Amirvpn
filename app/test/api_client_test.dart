import 'dart:convert';

import 'package:amirvpn/core/api_client.dart';
import 'package:amirvpn/core/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('AmirvpnApiClient', () {
    test('rejects non-loopback base URL', () {
      expect(
        () => AmirvpnApiClient(baseUrl: 'https://example.com:19850'),
        throwsArgumentError,
      );
    });

    test('sends X-Local-Token and parses /api/status', () async {
      late http.Request captured;
      final mockClient = MockClient((http.Request request) async {
        captured = request;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'state': 'running',
            'selection': 'DE',
            'selection_name': 'Germany',
            'proxy': <String, dynamic>{
              'listen': '127.0.0.1:10810',
              'upstream': 'fastly',
              'country_code': 'DE',
              'country_name': 'Germany',
              'city_name': 'Frankfurt',
              'transport': 'h3',
            },
            'active_account': <String, dynamic>{
              'id': 'acc-1',
              'name': 'Main',
              'email': 'user@example.com',
              'position': 0,
              'enabled': true,
              'active': true,
              'status': 'ready',
              'used_percent': 42.5,
            },
            'exit': <String, dynamic>{
              'ipv4': '203.0.113.10',
              'country_code': 'DE',
              'country_name': 'Germany',
              'latency_ms': 64,
            },
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      });

      final api = AmirvpnApiClient(
        baseUrl: 'http://127.0.0.1:19850',
        localToken: 'test-token-123',
        httpClient: mockClient,
      );

      final status = await api.getStatus();
      expect(captured.url.path, '/api/status');
      expect(captured.headers['X-Local-Token'], 'test-token-123');
      expect(status.isConnected, isTrue);
      expect(status.proxy?.transport, 'h3');
      expect(status.exit?.ipv4, '203.0.113.10');
      expect(status.activeAccount?.usedPercent, 42.5);
    });

    test('sends JSON content-type on POST/PUT/DELETE endpoints', () async {
      final recorded = <String>[];
      final mockClient = MockClient((http.Request request) async {
        expect(
          request.headers['Content-Type'],
          startsWith('application/json'),
        );
        expect(request.headers['X-Local-Token'], 'tok');
        recorded.add('${request.method} ${request.url.path}');
        if (request.url.path == '/api/locations/ping') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'results': <Map<String, dynamic>>[
                <String, dynamic>{
                  'country_code': 'DE',
                  'latency_ms': 55,
                  'ok': true,
                },
              ],
            }),
            200,
          );
        }
        if (request.url.path == '/api/dns/test') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'ok': true,
              'resolver': 'https://cloudflare-dns.com/dns-query',
              'latency_ms': 38,
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final api = AmirvpnApiClient(
        localToken: 'tok',
        httpClient: mockClient,
      );

      await api.setPower(on: true);
      await api.selectLocation('fastest');
      final pings = await api.pingLocations();
      expect(pings.single.countryCode, 'DE');
      expect(pings.single.latencyMs, 55);

      await api.completeBrowserSignIn(<String, dynamic>{'code': 'oauth-code'});
      await api.reorderAccounts(<String>['a1', 'a2']);
      await api.removeAccount('a2');
      await api.saveSettings(const CoreSettingsModel(transport: 'h2'));
      final dns = await api.testDns();
      expect(dns.ok, isTrue);
      await api.requestAppExit();

      expect(
        recorded,
        containsAll(<String>[
          'POST /api/power',
          'POST /api/location',
          'POST /api/locations/ping',
          'POST /api/signin/browser',
          'POST /api/accounts/order',
          'DELETE /api/accounts/a2',
          'PUT /api/settings',
          'POST /api/dns/test',
          'POST /api/app/exit',
        ]),
      );
    });
  });
}
