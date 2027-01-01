import 'dart:convert';

import 'package:amirvpn/core/api_client.dart';
import 'package:amirvpn/core/update_checker.dart';
import 'package:amirvpn/core/vpn_controller.dart';
import 'package:amirvpn/features/accounts/firefox_webview_signin_page.dart';
import 'package:amirvpn/platform/core_bridge.dart';
import 'package:amirvpn/platform/tun_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('CoreBridge desktop launch contract', () {
    test('checks core/amirvpn-core.exe first then amirvpn-core.exe on Windows',
        () {
      final paths = CoreBridge.candidateCorePaths(
        r'C:\Program Files\Amirvpn',
        isWindows: true,
      );
      expect(paths, <String>[
        r'C:\Program Files\Amirvpn\core\amirvpn-core.exe',
        r'C:\Program Files\Amirvpn\amirvpn-core.exe',
      ]);
    });

    test('checks core/amirvpn-core first then amirvpn-core on Linux', () {
      final paths = CoreBridge.candidateCorePaths(
        '/opt/amirvpn',
        isWindows: false,
      );
      expect(paths, <String>[
        '/opt/amirvpn/core/amirvpn-core',
        '/opt/amirvpn/amirvpn-core',
      ]);
    });

    test('uses -app and -data-dir flags for Go core', () {
      expect(
        CoreBridge.desktopCoreArgs(r'C:\Users\Test\AppData\Roaming\Amirvpn'),
        <String>['-app', '-data-dir', r'C:\Users\Test\AppData\Roaming\Amirvpn'],
      );
    });
  });

  group('FxaWebChannel', () {
    test('builds Mozilla fx_desktop_v3 login URL', () {
      final url = FxaWebChannel.loginUrl(email: 'user@example.com');
      final uri = Uri.parse(url);
      expect(uri.host, 'accounts.firefox.com');
      expect(uri.queryParameters['context'], 'fx_desktop_v3');
      expect(uri.queryParameters['service'], 'sync');
      expect(uri.queryParameters['action'], 'email');
      expect(uri.queryParameters['email'], 'user@example.com');
    });

    test('replies to status checks and captures 64-hex sessionToken once', () {
      final replies = <String>[];
      final sessions = <(String, String)>[];
      final channel = FxaWebChannel(
        reply: replies.add,
        onSession: (String email, String token) =>
            sessions.add((email, token)),
      );

      channel.handle(
        jsonEncode(<String, dynamic>{
          'kind': 'webchannel',
          'detail': <String, dynamic>{
            'id': 'account_updates',
            'message': <String, dynamic>{
              'command': 'fxaccounts:fxa_status',
              'messageId': 'm1',
            },
          },
        }),
      );
      expect(replies, hasLength(1));
      expect(replies.first, contains('window.__amirvpnReply'));
      expect(replies.first, contains('fxaccounts:fxa_status'));

      const token =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
      final loginEvent = <String, dynamic>{
        'kind': 'webchannel',
        'detail': <String, dynamic>{
          'id': 'account_updates',
          'message': <String, dynamic>{
            'command': 'fxaccounts:login',
            'data': <String, dynamic>{
              'email': 'amir@example.com',
              'sessionToken': token,
            },
          },
        },
      };
      channel.handle(loginEvent);
      // Duplicate login event with same token must be ignored.
      channel.handle(loginEvent);
      expect(sessions, hasLength(1));
      expect(sessions.single.$1, 'amir@example.com');
      expect(sessions.single.$2, token);
    });
  });

  group('AmirvpnApiClient', () {
    test('defaults to loopback port 10820 and rejects non-loopback URLs', () {
      final api = AmirvpnApiClient();
      expect(api.baseUri.toString(), 'http://127.0.0.1:10820');
      api.dispose();

      expect(
        () => AmirvpnApiClient(baseUrl: 'https://example.com:10820'),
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
              'position': 1,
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
        localToken: 'test-token-123',
        httpClient: mockClient,
      );

      final status = await api.getStatus();
      expect(captured.url.toString(), 'http://127.0.0.1:10820/api/status');
      expect(captured.headers['X-Local-Token'], 'test-token-123');
      expect(status.isConnected, isTrue);
      expect(status.proxy?.transport, 'h3');
      expect(status.exit?.ipv4, '203.0.113.10');
      expect(status.activeAccount?.usedPercent, 42.5);
    });

    test('matches Go core JSON schemas for locations, accounts, settings & DNS',
        () async {
      final recorded = <String>[];
      Map<String, dynamic>? savedSettingsBody;
      Map<String, dynamic>? orderBody;

      final mockClient = MockClient((http.Request request) async {
        expect(request.headers['X-Local-Token'], 'tok');
        if (request.method != 'GET') {
          expect(
            request.headers['Content-Type'],
            startsWith('application/json'),
          );
        }
        recorded.add('${request.method} ${request.url.path}');

        switch (request.url.path) {
          case '/api/locations':
            return http.Response(
              jsonEncode(<String, dynamic>{
                'locations': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'code': 'DE',
                    'name': 'Germany',
                    'city': 'Frankfurt',
                    'recommended': true,
                    'ping_ms': 52,
                  },
                ],
              }),
              200,
            );
          case '/api/locations/ping':
            return http.Response(
              jsonEncode(<String, dynamic>{
                'locations': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'code': 'DE',
                    'ping_ms': 55,
                    'error': '',
                  },
                ],
              }),
              200,
            );
          case '/api/accounts/order':
            orderBody = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response('{"ok":true}', 200);
          case '/api/settings':
            if (request.method == 'GET') {
              return http.Response(
                jsonEncode(<String, dynamic>{
                  'config': <String, dynamic>{
                    'version': 2,
                    'proxy': <String, dynamic>{'transport': 'h2'},
                    'dns': <String, dynamic>{
                      'servers': <String>[
                        'https://cloudflare-dns.com/dns-query',
                      ],
                    },
                    'routing': <String, dynamic>{
                      'enabled': true,
                      'region': 'ir',
                      'direct': <String>['domain:example.ir'],
                    },
                  },
                }),
                200,
              );
            }
            savedSettingsBody =
                jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response('{"saved":true}', 200);
          case '/api/routing/test':
            return http.Response(
              jsonEncode(<String, dynamic>{
                'host': 'example.ir',
                'route': 'direct',
                'rule': 'geosite:ir',
              }),
              200,
            );
          case '/api/dns/test':
            return http.Response(
              jsonEncode(<String, dynamic>{
                'servers': <String>['https://cloudflare-dns.com/dns-query'],
                'results': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'host': 'api.accounts.firefox.com',
                    'addrs': <String>['34.117.1.1'],
                    'source': 'https://cloudflare-dns.com/dns-query',
                    'ms': 38,
                  },
                ],
              }),
              200,
            );
          default:
            return http.Response('{}', 200);
        }
      });

      final api = AmirvpnApiClient(
        localToken: 'tok',
        httpClient: mockClient,
      );

      final locs = await api.getLocations();
      expect(locs.single.countryCode, 'DE');
      expect(locs.single.cities, <String>['Frankfurt']);
      expect(locs.single.latencyMs, 52);

      await api.setPower(on: true);
      await api.selectLocation('fastest');

      final pings = await api.pingLocations();
      expect(pings.single.countryCode, 'DE');
      expect(pings.single.latencyMs, 55);
      expect(pings.single.ok, isTrue);

      await api.completeBrowserSignIn(<String, dynamic>{
        'email': 'u@example.com',
        'session_token': 'sess',
      });
      await api.reorderAccounts(<String>['a1', 'a2']);
      expect(orderBody?['ids'], <String>['a1', 'a2']);

      await api.removeAccount('a2');

      final settings = await api.getSettings();
      expect(settings.transport, 'h2');
      expect(settings.bypassIran, isTrue);
      expect(settings.customBypassDomains, <String>['domain:example.ir']);

      await api.saveSettings(settings.copyWith(transport: 'h3'));
      final putConfig = savedSettingsBody?['config'] as Map<String, dynamic>?;
      expect((putConfig?['proxy'] as Map<String, dynamic>?)?['transport'], 'h3');
      expect(
        (putConfig?['dns'] as Map<String, dynamic>?)?['servers'],
        <String>['https://cloudflare-dns.com/dns-query'],
      );

      final route = await api.testRoute('example.ir');
      expect(route.direct, isTrue);
      expect(route.rule, 'geosite:ir');

      final dns = await api.testDns();
      expect(dns.ok, isTrue);
      expect(dns.latencyMs, 38);

      await api.requestAppExit();

      expect(
        recorded,
        containsAll(<String>[
          'GET /api/locations',
          'POST /api/power',
          'POST /api/location',
          'POST /api/locations/ping',
          'POST /api/signin/browser',
          'POST /api/accounts/order',
          'DELETE /api/accounts/a2',
          'GET /api/settings',
          'PUT /api/settings',
          'POST /api/routing/test',
          'POST /api/dns/test',
          'POST /api/app/exit',
        ]),
      );
    });

    test(
        'parses real Go core /api/status (state Map, traffic, tun, accounts map)',
        () async {
      final mockClient = MockClient((http.Request request) async {
        if (request.url.path == '/api/status') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'state': <String, dynamic>{
                'phase': 'running',
                'code': '',
                'message': 'Proxy running',
                'updated_at': '2026-12-07T09:00:00Z',
              },
              'selection': 'MX',
              'selection_name': 'Mexico',
              'proxy': <String, dynamic>{
                'listen': '127.0.0.1:10810',
                'upstream': 'mx.m1.fastly-masque.net:443',
                'country_code': 'MX',
                'country_name': 'Mexico',
                'city_name': 'Mexico City',
                'transport': 'h2',
              },
              'active_account': <String, dynamic>{
                'id': 'acc-live-1',
                'name': 'Amir',
                'email': 'amir@example.com',
                'position': 1,
                'enabled': true,
                'active': true,
                'status': 'ready',
                'used_percent': 12.5,
                'usage': <String, dynamic>{
                  'used': 6442450944,
                  'limit_bytes': 53687091200,
                },
              },
              'exit': <String, dynamic>{
                'ipv4': '149.143.185.114',
                'country_code': 'MX',
                'country_name': 'Mexico',
                'city': 'Mexico City',
                'latency_ms': 870,
              },
              'accounts': <String, dynamic>{
                'total': 2,
                'ready': 1,
                'disabled': 1,
              },
              'traffic': <String, dynamic>{
                'up': 1048576,
                'down': 5242880,
                'direct_up': 4096,
                'direct_down': 8192,
                'up_rate': 12000,
                'down_rate': 96000,
              },
              'system_proxy': 'clear',
              'system_proxy_supported': true,
              'tun_supported': true,
              'tun': <String, dynamic>{
                'state': 'off',
                'code': '',
                'message': '',
                'service_version': '0.1.0',
                'installed': false,
                'programs_supported': true,
              },
              'dns': 'https://cloudflare-dns.com/dns-query',
              'version': '0.1.0',
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final api = AmirvpnApiClient(
        localToken: 'live-tok',
        httpClient: mockClient,
      );

      final status = await api.getStatus();
      expect(status.state, 'running');
      expect(status.stateMessage, 'Proxy running');
      expect(status.isConnected, isTrue);
      expect(status.accountCount, 2);
      expect(status.exit?.ipv4, '149.143.185.114');
      expect(status.traffic?.sentBytes, 1048576);
      expect(status.traffic?.receivedBytes, 5242880);
      expect(status.traffic?.uploadRate, 12000);
      expect(status.traffic?.downloadRate, 96000);
      expect(status.traffic?.directUpBytes, 4096);
      expect(status.traffic?.directDownBytes, 8192);
      expect(status.systemProxy, 'clear');
      expect(status.systemProxySupported, isTrue);
      expect(status.tunSupported, isTrue);
      expect(status.tun.state, 'off');
      expect(status.tun.installed, isFalse);
      expect(status.tun.programsSupported, isTrue);
      expect(status.tun.serviceVersion, '0.1.0');
    });

    test('installs amirvpn-tun then calls POST /api/system-proxy mode=tun',
        () async {
      expect(
        TunService.candidateTunPaths(
          r'C:\Program Files\Amirvpn',
          isWindows: true,
        ),
        <String>[
          r'C:\Program Files\Amirvpn\core\amirvpn-tun.exe',
          r'C:\Program Files\Amirvpn\amirvpn-tun.exe',
        ],
      );
      expect(
        TunService.candidateTunPaths('/opt/amirvpn', isWindows: false),
        <String>[
          '/opt/amirvpn/core/amirvpn-tun',
          '/opt/amirvpn/amirvpn-tun',
        ],
      );

      var installed = false;
      var mode = 'clear';
      var installCalled = 0;

      final mockClient = MockClient((http.Request request) async {
        if (request.url.path == '/api/system-proxy') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          mode = (body['mode'] as String?) ?? 'clear';
          return http.Response(jsonEncode(<String, String>{'mode': mode}), 200);
        }
        if (request.url.path == '/api/status') {
          return http.Response(
            jsonEncode(<String, dynamic>{
              'state': <String, dynamic>{'phase': 'running'},
              'selection': 'DE',
              'system_proxy': mode,
              'system_proxy_supported': true,
              'tun_supported': true,
              'tun': <String, dynamic>{
                'state': mode == 'tun' ? 'on' : 'off',
                'installed': installed,
              },
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      });

      final controller = VpnController(
        apiClient: AmirvpnApiClient(localToken: 't', httpClient: mockClient),
        enablePolling: false,
        tunInstaller: () async {
          installCalled++;
          installed = true;
          return const TunServiceDone();
        },
      );

      await controller.refreshStatus();
      expect(controller.status.tun.installed, isFalse);

      final result = await controller.setConnectionMode('tun');
      expect(result, isA<TunServiceDone>());
      expect(installCalled, 1);
      expect(controller.status.systemProxy, 'tun');
      expect(controller.status.tun.installed, isTrue);
      expect(controller.status.tun.isOn, isTrue);

      controller.dispose();
    });

    test('supports v0.4.0 DNSTT mode, resolver scan, parse, and tunnel test',
        () async {
      final recorded = <String>[];
      Map<String, dynamic>? savedPayload;
      const samplePubkey =
          '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

      final mockClient = MockClient((http.Request request) async {
        recorded.add('${request.method} ${request.url.path}');
        switch (request.url.path) {
          case '/api/mode':
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(
              jsonEncode(<String, dynamic>{
                'mode': body['mode'],
                'saved': true,
              }),
              200,
            );
          case '/api/dnstt/scan':
            return http.Response(
              jsonEncode(<String, dynamic>{
                'ok': true,
                'best_resolver': '8.8.8.8:53',
                'best_transport': 'udp',
                'best_latency_ms': 42,
                'results': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'resolver': '8.8.8.8:53',
                    'transport': 'udp',
                    'label': 'Google DNS',
                    'latency_ms': 42,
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
                'pubkey': samplePubkey,
                'transport': 'doh',
                'resolver': 'https://dns.google/dns-query',
                'mtu': 1232,
              }),
              200,
            );
          case '/api/dnstt/test':
            return http.Response(
              jsonEncode(<String, dynamic>{
                'ok': true,
                'ms': 88,
                'resolver': 'https://dns.google/dns-query',
                'transport': 'doh',
              }),
              200,
            );
          case '/api/status':
            return http.Response(
              jsonEncode(<String, dynamic>{
                'state': <String, dynamic>{'phase': 'running'},
                'selection': 'fastest',
                'connection_mode': 'dnstt',
                'active_backend': 'dnstt',
                'dnstt_configured': true,
              }),
              200,
            );
          case '/api/settings':
            if (request.method == 'GET') {
              return http.Response(
                jsonEncode(<String, dynamic>{
                  'config': <String, dynamic>{
                    'network': <String, dynamic>{
                      'connection_mode': 'dnstt',
                      'dnstt': <String, dynamic>{
                        'domain': 't.example.com',
                        'pubkey': samplePubkey,
                        'transport': 'udp',
                        'resolver': '8.8.8.8:53',
                        'mtu': 1232,
                      },
                    },
                  },
                }),
                200,
              );
            }
            savedPayload = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response('{"saved":true}', 200);
          default:
            return http.Response('{}', 200);
        }
      });

      final api = AmirvpnApiClient(localToken: 'tok', httpClient: mockClient);

      final mode = await api.setBackendMode('dnstt');
      expect(mode, 'dnstt');

      final status = await api.getStatus();
      expect(status.connectionMode, 'dnstt');
      expect(status.activeBackend, 'dnstt');
      expect(status.dnsttConfigured, isTrue);
      expect(status.requiresFirefoxAccount, isFalse);

      final scan = await api.scanDnsttResolvers(domain: 't.example.com');
      expect(scan.ok, isTrue);
      expect(scan.bestResolver, '8.8.8.8:53');
      expect(scan.bestTransport, 'udp');
      expect(scan.bestLatencyMs, 42);

      final parsed = await api.parseDnsttUri(
        'dnstt://$samplePubkey@t.example.com?transport=doh&resolver=https://dns.google/dns-query',
      );
      expect(parsed.domain, 't.example.com');
      expect(parsed.transport, 'doh');
      expect(parsed.isConfigured, isTrue);
      expect(parsed.maskedPubkey, '012345••••••cdef');
      expect(parsed.toString(), isNot(contains(samplePubkey)));

      final dnsttTest = await api.testDnstt(config: parsed);
      expect(dnsttTest.ok, isTrue);
      expect(dnsttTest.ms, 88);
      expect(dnsttTest.transport, 'doh');

      final settings = await api.getSettings();
      expect(settings.connectionMode, 'dnstt');
      expect(settings.dnstt.domain, 't.example.com');
      expect(settings.dnstt.resolver, '8.8.8.8:53');

      await api.saveSettings(
        settings.copyWith(
          dnstt: settings.dnstt.copyWith(transport: 'dot'),
        ),
      );
      final net = (savedPayload?['config']
          as Map<String, dynamic>?)?['network'] as Map<String, dynamic>?;
      expect(
        (net?['dnstt'] as Map<String, dynamic>?)?['transport'],
        'dot',
      );

      expect(
        recorded,
        containsAll(<String>[
          'POST /api/mode',
          'GET /api/status',
          'POST /api/dnstt/scan',
          'POST /api/dnstt/parse',
          'POST /api/dnstt/test',
          'GET /api/settings',
          'PUT /api/settings',
        ]),
      );

      api.dispose();
    });

    test('selects fastest and triggers background ping on initialize',
        () async {
      final recorded = <String>[];
      var selection = '';

      final mockClient = MockClient((http.Request request) async {
        recorded.add('${request.method} ${request.url.path}');
        switch (request.url.path) {
          case '/api/status':
            return http.Response(
              jsonEncode(<String, dynamic>{
                'state': <String, dynamic>{'phase': 'off'},
                'selection': selection,
                'connection_mode': 'fastly',
              }),
              200,
            );
          case '/api/location':
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            selection = (body['country'] as String?) ?? '';
            return http.Response('{"saved":true}', 200);
          case '/api/locations':
            return http.Response(
              jsonEncode(<String, dynamic>{
                'locations': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'code': 'DE',
                    'name': 'Germany',
                    'city': 'Frankfurt',
                  },
                ],
              }),
              200,
            );
          case '/api/locations/ping':
            return http.Response(
              jsonEncode(<String, dynamic>{
                'locations': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'code': 'DE',
                    'ping_ms': 61,
                    'error': '',
                  },
                ],
              }),
              200,
            );
          case '/api/accounts':
            return http.Response('{"accounts":[]}', 200);
          case '/api/settings':
            return http.Response('{"config":{}}', 200);
          default:
            return http.Response('{}', 200);
        }
      });

      final controller = VpnController(
        apiClient: AmirvpnApiClient(localToken: 'tok', httpClient: mockClient),
        enablePolling: true,
        enableUpdateCheck: false,
      );

      await controller.initialize();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(selection, 'fastest');
      expect(controller.status.selection, 'fastest');
      expect(recorded, contains('POST /api/location'));
      expect(recorded, contains('POST /api/locations/ping'));
      expect(controller.locations.single.latencyMs, 61);

      controller.dispose();
    });
  });

  group('UpdateChecker', () {
    test('compares SemVer versions accurately', () {
      expect(UpdateChecker.normalizeVersion('v0.2.0+5'), '0.2.0');
      expect(UpdateChecker.isNewerVersion('v0.2.0', '0.1.0'), isTrue);
      expect(UpdateChecker.isNewerVersion('0.10.0', '0.2.0'), isTrue);
      expect(UpdateChecker.isNewerVersion('0.1.0', '0.1.0'), isFalse);
      expect(UpdateChecker.isNewerVersion('0.0.9', '0.1.0'), isFalse);
    });

    test('parses latest GitHub Release and selects platform asset', () async {
      final mockClient = MockClient((http.Request request) async {
        expect(
          request.url.toString(),
          'https://api.github.com/repos/amirebrahimi8394-netizen/Amirvpn/releases/latest',
        );
        return http.Response(
          jsonEncode(<String, dynamic>{
            'tag_name': 'v0.2.0',
            'name': 'Amirvpn v0.2.0',
            'html_url':
                'https://github.com/amirebrahimi8394-netizen/Amirvpn/releases/tag/v0.2.0',
            'body': 'New Glassmorphism UI and TUN fixes.',
            'assets': <Map<String, dynamic>>[
              <String, dynamic>{
                'name': 'Amirvpn-0.2.0-Windows-x64.zip',
                'browser_download_url':
                    'https://github.com/amirebrahimi8394-netizen/Amirvpn/releases/download/v0.2.0/Amirvpn-0.2.0-Windows-x64.zip',
              },
              <String, dynamic>{
                'name': 'Amirvpn-0.2.0-Android-universal.apk',
                'browser_download_url':
                    'https://github.com/amirebrahimi8394-netizen/Amirvpn/releases/download/v0.2.0/Amirvpn-0.2.0-Android-universal.apk',
              },
              <String, dynamic>{
                'name': 'Amirvpn-0.2.0-Linux-amd64.tar.gz',
                'browser_download_url':
                    'https://github.com/amirebrahimi8394-netizen/Amirvpn/releases/download/v0.2.0/Amirvpn-0.2.0-Linux-amd64.tar.gz',
              },
            ],
          }),
          200,
        );
      });

      final checker = UpdateChecker(httpClient: mockClient);

      final winRelease = await checker.checkForUpdate(
        currentVersion: '0.1.0',
        platformOverride: 'windows',
      );
      expect(winRelease, isNotNull);
      expect(winRelease!.version, '0.2.0');
      expect(winRelease.bestUrl, endsWith('Amirvpn-0.2.0-Windows-x64.zip'));

      final androidRelease = await checker.checkForUpdate(
        currentVersion: '0.1.0',
        platformOverride: 'android',
      );
      expect(
        androidRelease!.bestUrl,
        endsWith('Amirvpn-0.2.0-Android-universal.apk'),
      );

      final linuxFallbackRelease = await checker.checkForUpdate(
        currentVersion: '0.1.0',
        platformOverride: 'linux',
      );
      expect(
        linuxFallbackRelease!.bestUrl,
        endsWith('Amirvpn-0.2.0-Linux-amd64.tar.gz'),
      );

      final upToDate = await checker.checkForUpdate(
        currentVersion: '0.2.0',
        platformOverride: 'linux',
      );
      expect(upToDate, isNull);

      checker.dispose();
    });

    test('prefers .deb over .tar.gz for Linux releases when both exist',
        () async {
      final mockClient = MockClient((http.Request request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'tag_name': 'v0.3.2',
            'name': 'Amirvpn v0.3.2',
            'html_url':
                'https://github.com/amirebrahimi8394-netizen/Amirvpn/releases/tag/v0.3.2',
            'body': 'Ubuntu .deb package and desktop icon support.',
            'assets': <Map<String, dynamic>>[
              <String, dynamic>{
                'name': 'Amirvpn-0.3.2-Linux-amd64.tar.gz',
                'browser_download_url':
                    'https://github.com/amirebrahimi8394-netizen/Amirvpn/releases/download/v0.3.2/Amirvpn-0.3.2-Linux-amd64.tar.gz',
              },
              <String, dynamic>{
                'name': 'Amirvpn-0.3.2-Linux-amd64.deb',
                'browser_download_url':
                    'https://github.com/amirebrahimi8394-netizen/Amirvpn/releases/download/v0.3.2/Amirvpn-0.3.2-Linux-amd64.deb',
              },
            ],
          }),
          200,
        );
      });

      final checker = UpdateChecker(httpClient: mockClient);

      final linuxRelease = await checker.checkForUpdate(
        currentVersion: '0.3.1',
        platformOverride: 'linux',
      );
      expect(linuxRelease, isNotNull);
      expect(linuxRelease!.version, '0.3.2');
      expect(
        linuxRelease.bestUrl,
        endsWith('Amirvpn-0.3.2-Linux-amd64.deb'),
      );

      checker.dispose();
    });

    test('prefers arm64-v8a over universal APK for Android when both exist',
        () async {
      final mockClient = MockClient((http.Request request) async {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'tag_name': 'v0.4.1',
            'name': 'Amirvpn v0.4.1',
            'html_url':
                'https://github.com/amirebrahimi8394-netizen/Amirvpn/releases/tag/v0.4.1',
            'body': 'Default Android update to lightweight arm64-v8a APK.',
            'assets': <Map<String, dynamic>>[
              <String, dynamic>{
                'name': 'Amirvpn-0.4.1-Android-universal.apk',
                'browser_download_url':
                    'https://github.com/amirebrahimi8394-netizen/Amirvpn/releases/download/v0.4.1/Amirvpn-0.4.1-Android-universal.apk',
              },
              <String, dynamic>{
                'name': 'Amirvpn-0.4.1-Android-arm64-v8a.apk',
                'browser_download_url':
                    'https://github.com/amirebrahimi8394-netizen/Amirvpn/releases/download/v0.4.1/Amirvpn-0.4.1-Android-arm64-v8a.apk',
              },
            ],
          }),
          200,
        );
      });

      final checker = UpdateChecker(httpClient: mockClient);

      final androidRelease = await checker.checkForUpdate(
        currentVersion: '0.4.0',
        platformOverride: 'android',
      );
      expect(androidRelease, isNotNull);
      expect(androidRelease!.version, '0.4.1');
      expect(
        androidRelease.bestUrl,
        endsWith('Amirvpn-0.4.1-Android-arm64-v8a.apk'),
      );

      checker.dispose();
    });
  });
}
