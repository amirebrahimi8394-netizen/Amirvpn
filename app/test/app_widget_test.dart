import 'dart:convert';

import 'package:amirvpn/app.dart';
import 'package:amirvpn/core/api_client.dart';
import 'package:amirvpn/core/vpn_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

MockClient _buildMockCore({
  required List<String> calls,
  bool connected = false,
  bool connecting = false,
  bool includeAccount = true,
  String connectionMode = 'fastly',
  String activeBackend = 'fastly',
  bool dnsttConfigured = false,
  String selection = 'DE',
}) {
  var isOn = connected;
  var isConnecting = connecting;
  var mode = connectionMode;
  var backend = activeBackend;
  var dnsttReady = dnsttConfigured;
  var selected = selection;
  return MockClient((http.Request request) async {
    calls.add('${request.method} ${request.url.path}');
    switch (request.url.path) {
      case '/api/status':
        return http.Response(
          jsonEncode(<String, dynamic>{
            'state': isConnecting
                ? 'connecting'
                : (isOn ? 'running' : 'off'),
            'selection': selected,
            'selection_name': selected == 'DE' ? 'Germany' : '',
            'connection_mode': mode,
            'active_backend': backend,
            'dnstt_configured': dnsttReady,
            if (includeAccount)
              'active_account': <String, dynamic>{
                'id': 'acc-1',
                'name': 'Primary',
                'email': 'amir@example.com',
                'position': 0,
                'enabled': true,
                'active': true,
                'status': 'ready',
                'used_percent': 25,
              },
          }),
          200,
        );
      case '/api/power':
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        isConnecting = false;
        isOn = body['on'] == true;
        return http.Response('{}', 200);
      case '/api/location':
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        selected = (body['country'] as String?) ?? '';
        return http.Response('{"saved":true}', 200);
      case '/api/mode':
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        mode = (body['mode'] as String?) ?? 'fastly';
        backend = mode == 'dnstt' ? 'dnstt' : 'fastly';
        return http.Response(
          jsonEncode(<String, dynamic>{'mode': mode, 'saved': true}),
          200,
        );
      case '/api/dnstt/scan':
        return http.Response(
          jsonEncode(<String, dynamic>{
            'ok': true,
            'best_resolver': '8.8.8.8:53',
            'best_transport': 'udp',
            'best_latency_ms': 44,
            'results': <Map<String, dynamic>>[
              <String, dynamic>{
                'resolver': '8.8.8.8:53',
                'transport': 'udp',
                'label': 'Google',
                'latency_ms': 44,
                'ok': true,
              },
            ],
          }),
          200,
        );
      case '/api/dnstt/parse':
        return http.Response(
          jsonEncode(<String, dynamic>{
            'domain': 't.example.com',
            'pubkey':
                '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
            'transport': 'udp',
            'resolver': '8.8.8.8:53',
            'mtu': 1232,
          }),
          200,
        );
      case '/api/dnstt/test':
        return http.Response(
          jsonEncode(<String, dynamic>{
            'ok': true,
            'ms': 92,
            'resolver': '8.8.8.8:53',
            'transport': 'udp',
          }),
          200,
        );
      case '/api/locations':
        return http.Response(
          jsonEncode(<String, dynamic>{
            'locations': <Map<String, dynamic>>[
              <String, dynamic>{
                'code': 'REC',
                'name': 'Recommended',
                'recommended': true,
              },
              <String, dynamic>{
                'country_code': 'DE',
                'country_name': 'Germany',
                'cities': <String>['Frankfurt'],
                'latency_ms': 72,
              },
            ],
          }),
          200,
        );
      case '/api/accounts':
        return http.Response(
          jsonEncode(<String, dynamic>{
            'accounts': includeAccount
                ? <Map<String, dynamic>>[
                    <String, dynamic>{
                      'id': 'acc-1',
                      'name': 'Primary',
                      'email': 'amir@example.com',
                      'position': 0,
                      'enabled': true,
                      'active': true,
                      'status': 'ready',
                      'used_percent': 25,
                    },
                  ]
                : <Map<String, dynamic>>[],
          }),
          200,
        );
      case '/api/settings':
        if (request.method == 'PUT') {
          dnsttReady = true;
          return http.Response('{"saved":true}', 200);
        }
        return http.Response(
          jsonEncode(<String, dynamic>{
            'proxy': <String, dynamic>{'transport': 'h2'},
            'dns': <String, dynamic>{
              'doh_url': 'https://cloudflare-dns.com/dns-query',
            },
            'routing': <String, dynamic>{
              'bypass_iran': true,
              'bypass_domains': <String>['example.ir'],
            },
            'network': <String, dynamic>{
              'connection_mode': mode,
              'dnstt': <String, dynamic>{
                'domain': 't.example.com',
                'pubkey': '',
                'transport': 'udp',
                'resolver': '',
                'mtu': 1232,
              },
            },
          }),
          200,
        );
      default:
        return http.Response('{}', 200);
    }
  });
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('renders Amirvpn in Persian RTL and toggles VPN power',
      (WidgetTester tester) async {
    final calls = <String>[];
    final api = AmirvpnApiClient(
      localToken: 'unit-token',
      httpClient: _buildMockCore(calls: calls),
    );
    final controller = VpnController(
      apiClient: api,
      enablePolling: false,
    );
    await controller.refreshAll();

    await tester.pumpWidget(AmirvpnApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('Amirvpn'), findsOneWidget);
    expect(find.text('اتصال'), findsOneWidget);
    expect(find.text('Germany'), findsOneWidget);

    final dir = Directionality.of(tester.element(find.text('Amirvpn')));
    expect(dir, TextDirection.rtl);

    await tester.tap(find.text('اتصال'));
    await tester.pumpAndSettle();

    expect(calls, contains('POST /api/power'));
    expect(find.text('قطع اتصال'), findsOneWidget);

    controller.dispose();
  });

  testWidgets('switches language to English LTR and dark theme in Settings',
      (WidgetTester tester) async {
    final calls = <String>[];
    final api = AmirvpnApiClient(
      localToken: 'unit-token',
      httpClient: _buildMockCore(calls: calls),
    );
    final controller = VpnController(
      apiClient: api,
      enablePolling: false,
    );
    await controller.refreshAll();

    await tester.pumpWidget(AmirvpnApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('تنظیمات'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('English (LTR)'));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsWidgets);
    final dir = Directionality.of(tester.element(find.text('Amirvpn')));
    expect(dir, TextDirection.ltr);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(controller.themeMode, ThemeMode.dark);

    controller.dispose();
  });

  testWidgets(
      'shows unified automatic fastest server without REC duplicate in ServersPage',
      (WidgetTester tester) async {
    final calls = <String>[];
    final api = AmirvpnApiClient(
      localToken: 'unit-token',
      httpClient: _buildMockCore(calls: calls, selection: ''),
    );
    final controller = VpnController(
      apiClient: api,
      enablePolling: false,
      enableUpdateCheck: false,
    );
    await controller.refreshAll();

    await tester.pumpWidget(AmirvpnApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('سرورها'));
    await tester.pumpAndSettle();

    expect(find.text('خودکار (سریع‌ترین)'), findsOneWidget);
    expect(find.text('پیشنهادی'), findsNothing);
    expect(find.text('REC'), findsNothing);
    expect(find.text('Germany'), findsOneWidget);

    await tester.tap(find.text('خودکار (سریع‌ترین)'));
    await tester.pumpAndSettle();
    expect(calls, contains('POST /api/location'));
    expect(controller.status.selection, 'fastest');

    controller.dispose();
  });

  testWidgets('configures and tests Emergency DNS Tunnel (DNSTT) in Settings',
      (WidgetTester tester) async {
    final calls = <String>[];
    final api = AmirvpnApiClient(
      localToken: 'unit-token',
      httpClient: _buildMockCore(
        calls: calls,
        includeAccount: false,
        connectionMode: 'fastly',
        activeBackend: 'fastly',
      ),
    );
    final controller = VpnController(
      apiClient: api,
      enablePolling: false,
      enableUpdateCheck: false,
    );
    await controller.refreshAll();

    await tester.pumpWidget(AmirvpnApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('تنظیمات'));
    await tester.pumpAndSettle();

    final dnsttSegment = find.descendant(
      of: find.byType(SegmentedButton<String>),
      matching: find.text('تونل اضطراری DNS (DNSTT)'),
    );
    await tester.ensureVisible(dnsttSegment);
    await tester.pumpAndSettle();
    await tester.tap(dnsttSegment);
    await tester.pumpAndSettle();
    expect(calls, contains('POST /api/mode'));
    expect(controller.status.connectionMode, 'dnstt');

    final scanBtn = find.text('اسکن Resolver سالم');
    await tester.ensureVisible(scanBtn);
    await tester.pumpAndSettle();
    await tester.tap(scanBtn);
    await tester.pumpAndSettle();
    expect(calls, contains('POST /api/dnstt/scan'));
    expect(find.textContaining('8.8.8.8:53'), findsWidgets);

    final testBtn = find.text('تست تونل DNS');
    await tester.ensureVisible(testBtn);
    await tester.pumpAndSettle();
    await tester.tap(testBtn);
    await tester.pumpAndSettle();
    expect(calls, contains('POST /api/dnstt/test'));
    expect(find.textContaining('UDP'), findsWidgets);

    controller.dispose();
  });

  testWidgets('renders connecting animation state cleanly without hanging',
      (WidgetTester tester) async {
    final calls = <String>[];
    final api = AmirvpnApiClient(
      localToken: 'unit-token',
      httpClient: _buildMockCore(
        calls: calls,
        connecting: true,
      ),
    );
    final controller = VpnController(
      apiClient: api,
      enablePolling: false,
      enableUpdateCheck: false,
    );
    await controller.refreshAll();

    await tester.pumpWidget(AmirvpnApp(controller: controller));
    await tester.pumpAndSettle();

    expect(find.text('در حال اتصال...'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);

    controller.dispose();
  });
}
