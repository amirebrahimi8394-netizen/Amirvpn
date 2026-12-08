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
  String connectionMode = 'auto',
  String activeBackend = 'fastly',
  String warpEndpoint = '',
  bool workerConfigured = false,
}) {
  var isOn = connected;
  var isConnecting = connecting;
  var mode = connectionMode;
  var backend = activeBackend;
  var endpoint = warpEndpoint;
  var workerReady = workerConfigured;
  return MockClient((http.Request request) async {
    calls.add('${request.method} ${request.url.path}');
    switch (request.url.path) {
      case '/api/status':
        return http.Response(
          jsonEncode(<String, dynamic>{
            'state': isConnecting
                ? 'connecting'
                : (isOn ? 'running' : 'off'),
            'selection': 'DE',
            'selection_name': 'Germany',
            'connection_mode': mode,
            'active_backend': backend,
            'warp_endpoint': endpoint,
            'worker_configured': workerReady,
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
      case '/api/mode':
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        mode = (body['mode'] as String?) ?? 'auto';
        backend = mode == 'auto' ? 'warp' : mode;
        return http.Response(
          jsonEncode(<String, dynamic>{'mode': mode, 'saved': true}),
          200,
        );
      case '/api/warp/scan':
        endpoint = '162.159.192.1:2408';
        return http.Response(
          jsonEncode(<String, dynamic>{
            'ok': true,
            'best_endpoint': endpoint,
            'best_latency_ms': 46,
            'results': <Map<String, dynamic>>[
              <String, dynamic>{
                'endpoint': endpoint,
                'latency_ms': 46,
                'ok': true,
              },
            ],
          }),
          200,
        );
      case '/api/worker/parse':
        return http.Response(
          jsonEncode(<String, dynamic>{
            'address': '104.16.132.229',
            'port': 443,
            'host': 'cf-worker.workers.dev',
            'uuid': '11111111-2222-3333-4444-555555555555',
            'path': '/?ed=2048',
            'fragment': 'sni',
            'fingerprint': 'chrome',
          }),
          200,
        );
      case '/api/worker/test':
        return http.Response(
          jsonEncode(<String, dynamic>{
            'ok': true,
            'ms': 95,
            'colo': 'AMS',
            'ip': '198.51.100.10',
          }),
          200,
        );
      case '/api/locations':
        return http.Response(
          jsonEncode(<String, dynamic>{
            'locations': <Map<String, dynamic>>[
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
          workerReady = true;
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
              'warp_endpoint': endpoint,
              'warp_noise': true,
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
      'selects Direct WARP mode without Firefox account and scans clean IP',
      (WidgetTester tester) async {
    final calls = <String>[];
    final api = AmirvpnApiClient(
      localToken: 'unit-token',
      httpClient: _buildMockCore(
        calls: calls,
        includeAccount: false,
        connectionMode: 'warp',
        activeBackend: 'warp',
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

    // No Firefox account warning in Direct WARP mode.
    expect(find.text('ورود'), findsNothing);
    expect(find.text('WARP مستقیم'), findsWidgets);

    // Scan clean IP via POST /api/warp/scan.
    final scanBtn = find.text('اسکن آی‌پی تمیز');
    await tester.ensureVisible(scanBtn);
    await tester.pumpAndSettle();
    await tester.tap(scanBtn);
    await tester.pumpAndSettle();
    expect(calls, contains('POST /api/warp/scan'));
    expect(find.textContaining('162.159.192.1:2408'), findsWidgets);

    // Scroll back to the top where the power button sits, then connect
    // without any Firefox account.
    await tester.drag(find.byType(ListView).first, const Offset(0, 500));
    await tester.pumpAndSettle();
    final connectBtn = find.text('اتصال');
    expect(connectBtn, findsOneWidget);
    await tester.tap(connectBtn);
    await tester.pumpAndSettle();
    expect(calls, contains('POST /api/power'));
    expect(find.text('قطع اتصال'), findsOneWidget);

    controller.dispose();
  });

  testWidgets('switches to Worker mode and tests Worker connection',
      (WidgetTester tester) async {
    final calls = <String>[];
    final api = AmirvpnApiClient(
      localToken: 'unit-token',
      httpClient: _buildMockCore(
        calls: calls,
        includeAccount: false,
        connectionMode: 'auto',
        activeBackend: 'warp',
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

    final workerModeChip = find.text('Worker ضد‌فیلتر').first;
    await tester.ensureVisible(workerModeChip);
    await tester.pumpAndSettle();
    await tester.tap(workerModeChip);
    await tester.pumpAndSettle();
    expect(calls, contains('POST /api/mode'));
    expect(controller.status.connectionMode, 'worker');

    final testWorkerBtn = find.text('تست اتصال Worker').first;
    await tester.ensureVisible(testWorkerBtn);
    await tester.pumpAndSettle();
    await tester.tap(testWorkerBtn);
    await tester.pumpAndSettle();
    expect(calls, contains('POST /api/worker/test'));
    expect(find.textContaining('AMS'), findsOneWidget);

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
