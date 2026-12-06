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
}) {
  var isOn = connected;
  return MockClient((http.Request request) async {
    calls.add('${request.method} ${request.url.path}');
    switch (request.url.path) {
      case '/api/status':
        return http.Response(
          jsonEncode(<String, dynamic>{
            'state': isOn ? 'running' : 'off',
            'selection': 'DE',
            'selection_name': 'Germany',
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
        isOn = body['on'] == true;
        return http.Response('{}', 200);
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
            'accounts': <Map<String, dynamic>>[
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
            ],
          }),
          200,
        );
      case '/api/settings':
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
}
