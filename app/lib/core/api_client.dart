import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class ApiException implements Exception {
  const ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

/// Loopback-only HTTP/JSON client matched to Go core `core/internal/service`.
/// Default port is `127.0.0.1:10820`; always sends `X-Local-Token` when set
/// and never logs sensitive tokens or credentials.
class AmirvpnApiClient {
  AmirvpnApiClient({
    String baseUrl = 'http://127.0.0.1:10820',
    String localToken = '',
    http.Client? httpClient,
  })  : _httpClient = httpClient ?? http.Client(),
        _localToken = localToken,
        _baseUri = _validateLoopbackUri(baseUrl);

  final http.Client _httpClient;
  Uri _baseUri;
  String _localToken;

  Uri get baseUri => _baseUri;
  bool get hasToken => _localToken.isNotEmpty;

  void configure({required String baseUrl, required String localToken}) {
    _baseUri = _validateLoopbackUri(baseUrl);
    _localToken = localToken;
  }

  static Uri _validateLoopbackUri(String raw) {
    final normalized =
        raw.startsWith('http://') || raw.startsWith('https://')
            ? raw
            : 'http://$raw';
    final uri = Uri.parse(normalized);
    final host = uri.host.toLowerCase();
    if (host != '127.0.0.1' && host != 'localhost' && host != '::1') {
      throw ArgumentError(
        'Local API must bind to loopback (127.0.0.1/localhost), got: $host',
      );
    }
    return uri;
  }

  Map<String, String> _headers({required bool hasBody}) {
    final headers = <String, String>{
      'Accept': 'application/json',
    };
    if (hasBody) {
      headers['Content-Type'] = 'application/json; charset=utf-8';
    }
    if (_localToken.isNotEmpty) {
      headers['X-Local-Token'] = _localToken;
    }
    return headers;
  }

  Uri _endpoint(String path) => _baseUri.resolve(path);

  Future<Map<String, dynamic>> _decodeResponse(http.Response response) async {
    final text = utf8.decode(response.bodyBytes);
    Map<String, dynamic> decoded = <String, dynamic>{};
    if (text.trim().isNotEmpty) {
      final raw = jsonDecode(text);
      if (raw is Map<String, dynamic>) {
        decoded = raw;
      } else {
        decoded = <String, dynamic>{'data': raw};
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final errMsg = (decoded['error'] as String?) ??
          (decoded['message'] as String?) ??
          'HTTP ${response.statusCode}';
      throw ApiException(response.statusCode, errMsg);
    }
    return decoded;
  }

  Future<Map<String, dynamic>> _get(String path) async {
    final resp = await _httpClient.get(
      _endpoint(path),
      headers: _headers(hasBody: false),
    );
    return _decodeResponse(resp);
  }

  Future<Map<String, dynamic>> _post(
    String path, [
    Map<String, dynamic> body = const <String, dynamic>{},
  ]) async {
    final resp = await _httpClient.post(
      _endpoint(path),
      headers: _headers(hasBody: true),
      body: jsonEncode(body),
    );
    return _decodeResponse(resp);
  }

  Future<Map<String, dynamic>> _put(
    String path,
    Map<String, dynamic> body,
  ) async {
    final resp = await _httpClient.put(
      _endpoint(path),
      headers: _headers(hasBody: true),
      body: jsonEncode(body),
    );
    return _decodeResponse(resp);
  }

  Future<Map<String, dynamic>> _delete(String path) async {
    final resp = await _httpClient.delete(
      _endpoint(path),
      headers: _headers(hasBody: true),
      body: '{}',
    );
    return _decodeResponse(resp);
  }

  // --- Status & Connection ---

  Future<VpnStatus> getStatus() async {
    final data = await _get('/api/status');
    return VpnStatus.fromJson(data);
  }

  Future<void> setPower({required bool on}) async {
    await _post('/api/power', <String, dynamic>{'on': on});
  }

  /// Sets the primary VPN backend mode (`fastly`, `auto`, or `dnstt`).
  Future<String> setBackendMode(String mode) async {
    final normalized = normalizeConnectionMode(mode);
    final data = await _post(
      '/api/mode',
      <String, dynamic>{'mode': normalized},
    );
    return normalizeConnectionMode(
      (data['mode'] as String?) ?? normalized,
    );
  }

  /// Scans healthy UDP/DoH/DoT resolvers in parallel for DNSTT emergency tunnel.
  Future<DnsttScanResult> scanDnsttResolvers({String domain = ''}) async {
    final trimmed = domain.trim();
    final body = trimmed.isNotEmpty
        ? <String, dynamic>{'domain': trimmed}
        : const <String, dynamic>{};
    final data = await _post('/api/dnstt/scan', body);
    return DnsttScanResult.fromJson(data);
  }

  /// Parses and validates a one-line `dnstt://...` configuration URI.
  /// Never logs the URI or public key.
  Future<DnsttConfigModel> parseDnsttUri(String uri) async {
    final data = await _post(
      '/api/dnstt/parse',
      <String, dynamic>{'uri': uri.trim()},
    );
    return DnsttConfigModel.fromJson(data);
  }

  /// Tests DNS reachability and first Noise_NK packet to the DNSTT server.
  Future<DnsttTestResult> testDnstt({DnsttConfigModel? config}) async {
    final body =
        config != null ? config.toJson() : const <String, dynamic>{};
    final data = await _post('/api/dnstt/test', body);
    return DnsttTestResult.fromJson(data);
  }

  /// Sets the desktop connection mode: `"tun"` (system-wide TUN service),
  /// `"set"` (OS system proxy), or `"clear"` (local SOCKS5/HTTP proxy only).
  Future<void> setSystemProxy(String mode) async {
    await _post('/api/system-proxy', <String, dynamic>{'mode': mode});
  }

  Future<void> restartProxy() async {
    await _post('/api/proxy/restart');
  }

  Future<ConnectionTestResult> testConnection() async {
    final data = await _post('/api/test');
    return ConnectionTestResult.fromJson(data);
  }

  Future<void> requestAppExit() async {
    await _post('/api/app/exit');
  }

  // --- Locations & Ping ---

  Future<List<ServerLocation>> getLocations() async {
    final data = await _get('/api/locations');
    final rawList = (data['locations'] as List<dynamic>?) ??
        (data['countries'] as List<dynamic>?) ??
        const <dynamic>[];
    return rawList
        .whereType<Map<String, dynamic>>()
        .map(ServerLocation.fromJson)
        .toList();
  }

  Future<List<PingResult>> pingLocations({bool fresh = true}) async {
    final data = await _post(
      '/api/locations/ping',
      <String, dynamic>{'fresh': fresh, 'stream': false},
    );
    final rawList = (data['locations'] as List<dynamic>?) ??
        (data['results'] as List<dynamic>?) ??
        const <dynamic>[];
    return rawList
        .whereType<Map<String, dynamic>>()
        .map(PingResult.fromJson)
        .toList();
  }

  Future<void> selectLocation(String country) async {
    await _post('/api/location', <String, dynamic>{'country': country});
  }

  // --- Accounts & Browser Sign-In ---

  Future<List<AccountItem>> getAccounts() async {
    final data = await _get('/api/accounts');
    final rawList = (data['accounts'] as List<dynamic>?) ?? const <dynamic>[];
    return rawList
        .whereType<Map<String, dynamic>>()
        .map(AccountItem.fromJson)
        .toList();
  }

  Future<Map<String, dynamic>> completeBrowserSignIn(
    Map<String, dynamic> payload,
  ) async {
    return _post('/api/signin/browser', payload);
  }

  /// Arms the Go core's local sign-in proxy so the WebView can reach
  /// `accounts.firefox.com` even on filtered networks while the VPN is off.
  Future<String> openSignInProxy({int port = 0}) async {
    final data = await _post(
      '/api/signin/browser/proxy',
      <String, dynamic>{'port': port},
    );
    return (data['address'] as String?) ?? '';
  }

  /// Disarms the Go core's local sign-in proxy when the sign-in page closes.
  Future<void> closeSignInProxy() async {
    await _delete('/api/signin/browser/proxy');
  }

  /// Starts a browser sign-in session from the FxA WebChannel `email` and
  /// 64-hex `session_token` captured on `accounts.firefox.com`.
  Future<SignInSessionState> startBrowserSignIn({
    required String email,
    required String sessionToken,
  }) async {
    final data = await _post(
      '/api/signin/browser',
      <String, dynamic>{
        'email': email,
        'session_token': sessionToken,
      },
    );
    return SignInSessionState.fromJson(data);
  }

  /// Starts an interactive email/password sign-in session on the local core
  /// (fallback when embedded WebView is unavailable, e.g. Linux).
  Future<SignInSessionState> startPasswordSignIn({
    required String email,
    required String password,
  }) async {
    final data = await _post(
      '/api/signin',
      <String, dynamic>{
        'email': email,
        'password': password,
      },
    );
    return SignInSessionState.fromJson(data);
  }

  Future<SignInSessionState> getSignInState(String id) async {
    final data = await _get('/api/signin/${Uri.encodeComponent(id)}');
    return SignInSessionState.fromJson(data);
  }

  Future<SignInSessionState> answerSignIn(String id, String value) async {
    final data = await _post(
      '/api/signin/${Uri.encodeComponent(id)}',
      <String, dynamic>{'value': value},
    );
    return SignInSessionState.fromJson(data);
  }

  Future<void> cancelSignIn(String id) async {
    await _delete('/api/signin/${Uri.encodeComponent(id)}');
  }

  Future<void> activateAccount(String id) async {
    await _post('/api/accounts/${Uri.encodeComponent(id)}/activate');
  }

  Future<void> setAccountEnabled(String id, {required bool enabled}) async {
    await _post(
      '/api/accounts/${Uri.encodeComponent(id)}/enabled',
      <String, dynamic>{'enabled': enabled},
    );
  }

  /// Go core `handleAccountOrder` expects `{"ids": [...]}`.
  Future<void> reorderAccounts(List<String> ids) async {
    await _post('/api/accounts/order', <String, dynamic>{'ids': ids});
  }

  Future<void> removeAccount(String id) async {
    await _delete('/api/accounts/${Uri.encodeComponent(id)}');
  }

  // --- Settings, Routing & DNS ---

  Future<CoreSettingsModel> getSettings() async {
    final data = await _get('/api/settings');
    return CoreSettingsModel.fromJson(data);
  }

  Future<void> saveSettings(CoreSettingsModel settings) async {
    await _put('/api/settings', settings.toPutPayload());
  }

  Future<Map<String, dynamic>> getRouting() async {
    return _get('/api/routing');
  }

  Future<RouteTestResult> testRoute(String target) async {
    final data = await _post(
      '/api/routing/test',
      <String, dynamic>{'target': target},
    );
    return RouteTestResult.fromJson(data, target);
  }

  Future<DnsTestResult> testDns({List<String>? servers}) async {
    final body = servers != null
        ? <String, dynamic>{'servers': servers}
        : const <String, dynamic>{};
    final data = await _post('/api/dns/test', body);
    return DnsTestResult.fromJson(data);
  }

  void dispose() {
    _httpClient.close();
  }
}
