String _asString(Object? value, [String fallback = '']) {
  if (value is String) return value;
  if (value == null) return fallback;
  if (value is num || value is bool) return value.toString();
  return fallback;
}

int _asInt(Object? value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

double _asDouble(Object? value, [double fallback = 0.0]) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim()) ?? fallback;
  return fallback;
}

bool _asBool(Object? value, [bool fallback = false]) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final lower = value.trim().toLowerCase();
    if (lower == 'true' || lower == '1') return true;
    if (lower == 'false' || lower == '0') return false;
  }
  return fallback;
}

Map<String, dynamic>? _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) {
    return value.map((Object? k, Object? v) => MapEntry(k.toString(), v));
  }
  return null;
}

List<dynamic> _asList(Object? value) {
  if (value is List<dynamic>) return value;
  return const <dynamic>[];
}

class ProxyInfo {
  const ProxyInfo({
    required this.listen,
    required this.upstream,
    required this.countryCode,
    required this.countryName,
    required this.cityName,
    required this.transport,
  });

  final String listen;
  final String upstream;
  final String countryCode;
  final String countryName;
  final String cityName;
  final String transport;

  factory ProxyInfo.fromJson(Map<String, dynamic> json) {
    return ProxyInfo(
      listen: _asString(json['listen']),
      upstream: _asString(json['upstream']),
      countryCode: _asString(json['country_code']),
      countryName: _asString(json['country_name']),
      cityName: _asString(json['city_name']),
      transport: _asString(json['transport'], 'h2'),
    );
  }
}

class ExitInfo {
  const ExitInfo({
    required this.ipv4,
    required this.ipv6,
    required this.countryCode,
    required this.countryName,
    required this.city,
    required this.latencyMs,
  });

  final String ipv4;
  final String ipv6;
  final String countryCode;
  final String countryName;
  final String city;
  final int latencyMs;

  factory ExitInfo.fromJson(Map<String, dynamic> json) {
    return ExitInfo(
      ipv4: _asString(json['ipv4'], _asString(json['exit_ipv4'])),
      ipv6: _asString(json['ipv6'], _asString(json['exit_ipv6'])),
      countryCode: _asString(json['country_code']),
      countryName: _asString(json['country_name']),
      city: _asString(json['city']),
      latencyMs: _asInt(json['latency_ms'], _asInt(json['total_ms'])),
    );
  }
}

class TrafficInfo {
  const TrafficInfo({
    required this.sentBytes,
    required this.receivedBytes,
    required this.uploadRate,
    required this.downloadRate,
    this.directUpBytes = 0,
    this.directDownBytes = 0,
  });

  final int sentBytes;
  final int receivedBytes;
  final int uploadRate;
  final int downloadRate;
  final int directUpBytes;
  final int directDownBytes;

  /// Parses Go core `proxy.Traffic` (`up`, `down`, `direct_up`, `direct_down`,
  /// `up_rate`, `down_rate`) with fallbacks for older field names.
  factory TrafficInfo.fromJson(Map<String, dynamic> json) {
    return TrafficInfo(
      sentBytes: _asInt(
        json['up'],
        _asInt(json['sent'], _asInt(json['tx_bytes'])),
      ),
      receivedBytes: _asInt(
        json['down'],
        _asInt(json['received'], _asInt(json['rx_bytes'])),
      ),
      uploadRate: _asInt(
        json['up_rate'],
        _asInt(json['upload_rate'], _asInt(json['tx_rate'])),
      ),
      downloadRate: _asInt(
        json['down_rate'],
        _asInt(json['download_rate'], _asInt(json['rx_rate'])),
      ),
      directUpBytes: _asInt(json['direct_up']),
      directDownBytes: _asInt(json['direct_down']),
    );
  }
}

class TunInfo {
  const TunInfo({
    this.state = 'off',
    this.code = '',
    this.message = '',
    this.serviceVersion = '',
    this.installed = false,
    this.programsSupported = false,
  });

  final String state;
  final String code;
  final String message;
  final String serviceVersion;
  final bool installed;
  final bool programsSupported;

  bool get isOn => state == 'on' || state == 'running';
  bool get isStarting => state == 'starting';
  bool get hasError => state == 'error';

  factory TunInfo.fromJson(Map<String, dynamic> json) {
    final stateVal = _asString(
      json['state'],
      _asBool(json['running']) || _asBool(json['active']) ? 'on' : 'off',
    );
    return TunInfo(
      state: stateVal,
      code: _asString(json['code']),
      message: _asString(json['message']),
      serviceVersion: _asString(json['service_version']),
      installed: _asBool(json['installed']),
      programsSupported: _asBool(json['programs_supported']),
    );
  }
}

class AccountItem {
  const AccountItem({
    required this.id,
    required this.name,
    required this.email,
    required this.position,
    required this.enabled,
    required this.active,
    required this.status,
    required this.usedPercent,
    this.reason = '',
    this.usedBytes = 0,
    this.limitBytes = 0,
  });

  final String id;
  final String name;
  final String email;
  final int position;
  final bool enabled;
  final bool active;
  final String status;
  final double usedPercent;
  final String reason;
  final int usedBytes;
  final int limitBytes;

  factory AccountItem.fromJson(Map<String, dynamic> json) {
    final usage = _asMap(json['usage']);
    return AccountItem(
      id: _asString(json['id']),
      name: _asString(json['name']),
      email: _asString(json['email']),
      position: _asInt(json['position']),
      enabled: _asBool(json['enabled'], true),
      active: _asBool(json['active']),
      status: _asString(json['status'], 'ready'),
      usedPercent: _asDouble(json['used_percent']),
      reason: _asString(json['reason']),
      usedBytes: _asInt(
        usage?['used'],
        _asInt(usage?['bytes_used'], _asInt(usage?['used_bytes'])),
      ),
      limitBytes: _asInt(
        usage?['limit'],
        _asInt(usage?['limit_bytes'], _asInt(usage?['bytes_limit'])),
      ),
    );
  }
}

class VpnStatus {
  const VpnStatus({
    required this.state,
    required this.selection,
    this.stateCode = '',
    this.stateMessage = '',
    this.selectionName = '',
    this.proxy,
    this.activeAccount,
    this.exit,
    this.traffic,
    this.accountCount = 0,
    this.dns = '',
    this.version = '',
    this.connectPending = false,
    this.connectFailure = '',
    this.tunSupported = false,
    this.tun = const TunInfo(),
    this.systemProxy = 'clear',
    this.systemProxySupported = false,
    this.connectionMode = 'auto',
    this.activeBackend = '',
    this.warpEndpoint = '',
    this.workerConfigured = false,
  });

  final String state;
  final String stateCode;
  final String stateMessage;
  final String selection;
  final String selectionName;
  final ProxyInfo? proxy;
  final AccountItem? activeAccount;
  final ExitInfo? exit;
  final TrafficInfo? traffic;
  final int accountCount;
  final String dns;
  final String version;
  final bool connectPending;
  final String connectFailure;
  final bool tunSupported;
  final TunInfo tun;
  final String systemProxy;
  final bool systemProxySupported;
  final String connectionMode;
  final String activeBackend;
  final String warpEndpoint;
  final bool workerConfigured;

  bool get tunActive => tun.isOn;
  bool get isConnected => state == 'running' || state == 'connected';
  bool get isConnecting =>
      connectPending || state == 'starting' || state == 'connecting';

  /// Only explicit Fastly mode requires a Firefox account.
  /// Direct WARP and Cloudflare Worker modes work without any account.
  bool get requiresFirefoxAccount => connectionMode == 'fastly';

  /// Parses Go core `GET /api/status` (`StatusView`) safely whether `state` is
  /// a Map (`{"phase": "running", "code": "...", "message": "..."}`) or a String.
  factory VpnStatus.fromJson(Map<String, dynamic> json) {
    final rawState = json['state'];
    final stateMap = _asMap(rawState);
    final phase = stateMap != null
        ? _asString(stateMap['phase'], 'off')
        : _asString(rawState, 'off');
    final stateCode = stateMap != null ? _asString(stateMap['code']) : '';
    final stateMessage = stateMap != null ? _asString(stateMap['message']) : '';

    final accountsMap = _asMap(json['accounts']);
    final activeAccMap = _asMap(json['active_account']);
    final totalAccounts = accountsMap != null
        ? _asInt(
            accountsMap['total'],
            _asInt(accountsMap['ready'], activeAccMap != null ? 1 : 0),
          )
        : (activeAccMap != null ? 1 : 0);

    final proxyMap = _asMap(json['proxy']);
    final exitMap = _asMap(json['exit']);
    final trafficMap = _asMap(json['traffic']);
    final tunMap = _asMap(json['tun']);

    return VpnStatus(
      state: phase,
      stateCode: stateCode,
      stateMessage: stateMessage,
      selection: _asString(json['selection']),
      selectionName: _asString(json['selection_name']),
      proxy: proxyMap != null ? ProxyInfo.fromJson(proxyMap) : null,
      activeAccount:
          activeAccMap != null ? AccountItem.fromJson(activeAccMap) : null,
      exit: exitMap != null ? ExitInfo.fromJson(exitMap) : null,
      traffic: trafficMap != null ? TrafficInfo.fromJson(trafficMap) : null,
      accountCount: totalAccounts,
      dns: _asString(json['dns']),
      version: _asString(json['version']),
      connectPending: _asBool(json['connect_pending']),
      connectFailure: _asString(json['connect_failure']),
      tunSupported: _asBool(json['tun_supported']),
      tun: tunMap != null ? TunInfo.fromJson(tunMap) : const TunInfo(),
      systemProxy: _asString(json['system_proxy'], 'clear'),
      systemProxySupported: _asBool(json['system_proxy_supported']),
      connectionMode: normalizeConnectionMode(
        _asString(json['connection_mode'], 'auto'),
      ),
      activeBackend: _asString(json['active_backend']).toLowerCase(),
      warpEndpoint: _asString(json['warp_endpoint']),
      workerConfigured: _asBool(json['worker_configured']),
    );
  }
}

String normalizeConnectionMode(String value) {
  switch (value.trim().toLowerCase()) {
    case 'fastly':
      return 'fastly';
    case 'warp':
      return 'warp';
    case 'worker':
      return 'worker';
    default:
      return 'auto';
  }
}

class WorkerConfigModel {
  const WorkerConfigModel({
    this.address = '',
    this.port = 443,
    this.host = '',
    this.uuid = '',
    this.path = '/?ed=2048',
    this.fragment = 'sni',
    this.fingerprint = 'chrome',
  });

  final String address;
  final int port;
  final String host;
  final String uuid;
  final String path;
  final String fragment;
  final String fingerprint;

  bool get isConfigured =>
      (host.trim().isNotEmpty || address.trim().isNotEmpty) &&
      uuid.trim().isNotEmpty;

  /// Masks UUID so secrets are never shown in plain text or logs.
  String get maskedUuid {
    final trimmed = uuid.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.length <= 8) return '••••••••';
    return '${trimmed.substring(0, 4)}••••••${trimmed.substring(trimmed.length - 4)}';
  }

  WorkerConfigModel copyWith({
    String? address,
    int? port,
    String? host,
    String? uuid,
    String? path,
    String? fragment,
    String? fingerprint,
  }) {
    return WorkerConfigModel(
      address: address ?? this.address,
      port: port ?? this.port,
      host: host ?? this.host,
      uuid: uuid ?? this.uuid,
      path: path ?? this.path,
      fragment: fragment ?? this.fragment,
      fingerprint: fingerprint ?? this.fingerprint,
    );
  }

  static String normalizeFragment(String value) {
    switch (value.trim().toLowerCase()) {
      case 'sni':
      case 'record':
      case 'first-byte':
      case 'off':
        return value.trim().toLowerCase();
      default:
        return 'sni';
    }
  }

  static String normalizeFingerprint(String value) {
    switch (value.trim().toLowerCase()) {
      case 'chrome':
      case 'firefox':
      case 'random':
      case 'go':
        return value.trim().toLowerCase();
      default:
        return 'chrome';
    }
  }

  factory WorkerConfigModel.fromJson(Map<String, dynamic> json) {
    final parsedPort = _asInt(json['port'], 443);
    final rawPath = _asString(json['path']).trim();
    return WorkerConfigModel(
      address: _asString(json['address']).trim(),
      port: parsedPort > 0 && parsedPort <= 65535 ? parsedPort : 443,
      host: _asString(json['host']).trim(),
      uuid: _asString(json['uuid']).trim(),
      path: rawPath.isNotEmpty ? rawPath : '/?ed=2048',
      fragment: normalizeFragment(_asString(json['fragment'], 'sni')),
      fingerprint: normalizeFingerprint(_asString(json['fingerprint'], 'chrome')),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'address': address.trim(),
      'port': port > 0 && port <= 65535 ? port : 443,
      'host': host.trim(),
      'uuid': uuid.trim(),
      'path': path.trim().isNotEmpty ? path.trim() : '/?ed=2048',
      'fragment': normalizeFragment(fragment),
      'fingerprint': normalizeFingerprint(fingerprint),
    };
  }

  @override
  String toString() =>
      'WorkerConfigModel(host: $host, address: $address, port: $port, '
      'fragment: $fragment, fingerprint: $fingerprint, configured: $isConfigured)';
}

class WarpScanEndpointResult {
  const WarpScanEndpointResult({
    required this.endpoint,
    required this.latencyMs,
    required this.ok,
    this.error = '',
  });

  final String endpoint;
  final int latencyMs;
  final bool ok;
  final String error;

  factory WarpScanEndpointResult.fromJson(Map<String, dynamic> json) {
    return WarpScanEndpointResult(
      endpoint: _asString(json['endpoint']),
      latencyMs: _asInt(json['latency_ms']),
      ok: _asBool(json['ok']),
      error: _asString(json['error']),
    );
  }
}

class WarpScanResult {
  const WarpScanResult({
    required this.ok,
    this.bestEndpoint = '',
    this.bestLatencyMs = 0,
    this.results = const <WarpScanEndpointResult>[],
  });

  final bool ok;
  final String bestEndpoint;
  final int bestLatencyMs;
  final List<WarpScanEndpointResult> results;

  factory WarpScanResult.fromJson(Map<String, dynamic> json) {
    final rawResults = _asList(json['results'])
        .map(_asMap)
        .whereType<Map<String, dynamic>>()
        .map(WarpScanEndpointResult.fromJson)
        .toList();
    return WarpScanResult(
      ok: _asBool(json['ok']),
      bestEndpoint: _asString(json['best_endpoint']),
      bestLatencyMs: _asInt(json['best_latency_ms']),
      results: rawResults,
    );
  }
}

class WorkerTestResult {
  const WorkerTestResult({
    required this.ok,
    this.ms = 0,
    this.ip = '',
    this.colo = '',
    this.coloCity = '',
    this.country = '',
    this.error = '',
  });

  final bool ok;
  final int ms;
  final String ip;
  final String colo;
  final String coloCity;
  final String country;
  final String error;

  factory WorkerTestResult.fromJson(Map<String, dynamic> json) {
    return WorkerTestResult(
      ok: _asBool(json['ok']),
      ms: _asInt(json['ms']),
      ip: _asString(json['ip']),
      colo: _asString(json['colo']),
      coloCity: _asString(json['colo_city']),
      country: _asString(json['country']),
      error: _asString(json['error']),
    );
  }
}

class ServerLocation {
  const ServerLocation({
    required this.countryCode,
    required this.countryName,
    this.cities = const <String>[],
    this.latencyMs,
    this.recommended = false,
    this.pingError = '',
  });

  final String countryCode;
  final String countryName;
  final List<String> cities;
  final int? latencyMs;
  final bool recommended;
  final String pingError;

  ServerLocation copyWith({int? latencyMs, String? pingError}) {
    return ServerLocation(
      countryCode: countryCode,
      countryName: countryName,
      cities: cities,
      latencyMs: latencyMs ?? this.latencyMs,
      recommended: recommended,
      pingError: pingError ?? this.pingError,
    );
  }

  /// Parses Go core `locationView`:
  /// `{code, name, city, server, recommended, ping_ms, ping_error}`
  /// as well as `{country_code, country_name, cities, latency_ms}`.
  factory ServerLocation.fromJson(Map<String, dynamic> json) {
    final parsedCities = <String>[];
    final singleCity = _asString(json['city']).trim();
    if (singleCity.isNotEmpty) {
      parsedCities.add(singleCity);
    }
    for (final item in _asList(json['cities'])) {
      final itemMap = _asMap(item);
      final name = itemMap != null
          ? _asString(itemMap['name']).trim()
          : _asString(item).trim();
      if (name.isNotEmpty && !parsedCities.contains(name)) {
        parsedCities.add(name);
      }
    }
    final rawLatency = _asInt(json['ping_ms'], _asInt(json['latency_ms'], -1));
    return ServerLocation(
      countryCode:
          _asString(json['code'], _asString(json['country_code'])).toUpperCase(),
      countryName: _asString(json['name'], _asString(json['country_name'])),
      cities: parsedCities,
      latencyMs: rawLatency > 0 ? rawLatency : null,
      recommended: _asBool(json['recommended']),
      pingError: _asString(json['ping_error']),
    );
  }
}

class PingResult {
  const PingResult({
    required this.countryCode,
    required this.latencyMs,
    required this.ok,
    this.error = '',
  });

  final String countryCode;
  final int latencyMs;
  final bool ok;
  final String error;

  /// Parses Go core `proxy.LocationPing`:
  /// `{code, ping_ms, error}` (or `{country_code, latency_ms, ok}`).
  factory PingResult.fromJson(Map<String, dynamic> json) {
    final ms = _asInt(json['ping_ms'], _asInt(json['latency_ms']));
    final err = _asString(json['error']);
    final hasExplicitOk = json['ok'] is bool;
    return PingResult(
      countryCode: _asString(
        json['code'],
        _asString(json['country_code'], _asString(json['country'])),
      ).toUpperCase(),
      latencyMs: ms,
      ok: hasExplicitOk ? _asBool(json['ok']) : (err.isEmpty && ms > 0),
      error: err,
    );
  }
}

class CoreSettingsModel {
  const CoreSettingsModel({
    this.transport = 'h2',
    this.dohUrl = 'https://cloudflare-dns.com/dns-query',
    this.bypassIran = false,
    this.customBypassDomains = const <String>[],
    this.bypassApps = const <String>[],
    this.connectionMode = 'auto',
    this.warpEndpoint = '',
    this.warpNoise = true,
    this.worker = const WorkerConfigModel(),
    this.rawConfig = const <String, dynamic>{},
  });

  final String transport;
  final String dohUrl;
  final bool bypassIran;
  final List<String> customBypassDomains;
  final List<String> bypassApps;
  final String connectionMode;
  final String warpEndpoint;
  final bool warpNoise;
  final WorkerConfigModel worker;
  final Map<String, dynamic> rawConfig;

  CoreSettingsModel copyWith({
    String? transport,
    String? dohUrl,
    bool? bypassIran,
    List<String>? customBypassDomains,
    List<String>? bypassApps,
    String? connectionMode,
    String? warpEndpoint,
    bool? warpNoise,
    WorkerConfigModel? worker,
  }) {
    return CoreSettingsModel(
      transport: transport ?? this.transport,
      dohUrl: dohUrl ?? this.dohUrl,
      bypassIran: bypassIran ?? this.bypassIran,
      customBypassDomains: customBypassDomains ?? this.customBypassDomains,
      bypassApps: bypassApps ?? this.bypassApps,
      connectionMode: connectionMode ?? this.connectionMode,
      warpEndpoint: warpEndpoint ?? this.warpEndpoint,
      warpNoise: warpNoise ?? this.warpNoise,
      worker: worker ?? this.worker,
      rawConfig: rawConfig,
    );
  }

  /// Parses Go core `GET /api/settings` (`settingsView`: `{config: {...}}`)
  /// or a direct `config` map.
  factory CoreSettingsModel.fromJson(Map<String, dynamic> json) {
    final configMap = _asMap(json['config']) ?? Map<String, dynamic>.from(json);

    final proxyMap = _asMap(configMap['proxy']);
    final dnsMap = _asMap(configMap['dns']);
    final routingMap = _asMap(configMap['routing']);
    final networkMap = _asMap(configMap['network']);
    final workerMap = _asMap(networkMap?['worker']);

    final firstServer = _asList(dnsMap?['servers'])
        .map((Object? e) => _asString(e).trim())
        .firstWhere((String e) => e.isNotEmpty, orElse: () => '');

    final dohUrl = firstServer.isNotEmpty
        ? firstServer
        : _asString(
            dnsMap?['doh_url'],
            _asString(
              dnsMap?['upstream'],
              'https://cloudflare-dns.com/dns-query',
            ),
          );

    final routingEnabled = _asBool(
      routingMap?['enabled'],
      _asBool(routingMap?['bypass_iran']),
    );
    final routingRegion = _asString(routingMap?['region'], 'ir');
    final bypassIran =
        routingEnabled && (routingRegion.isEmpty || routingRegion == 'ir');

    final rawDirect = _asList(routingMap?['direct']).isNotEmpty
        ? _asList(routingMap?['direct'])
        : _asList(routingMap?['bypass_domains']);
    final rawApps = _asList(routingMap?['bypass_apps']);

    final parsedTransport = _asString(proxyMap?['transport'], 'h2');
    final hasExplicitNoise = networkMap != null &&
        (networkMap.containsKey('warp_noise') ||
            networkMap.containsKey('warp_noise_count'));
    final warpNoise = hasExplicitNoise
        ? _asBool(networkMap['warp_noise'], true)
        : true;

    return CoreSettingsModel(
      transport: _normalizeTransport(parsedTransport),
      dohUrl: dohUrl,
      bypassIran: bypassIran,
      customBypassDomains: rawDirect
          .map((Object? e) => _asString(e).trim())
          .where((String e) => e.isNotEmpty)
          .toList(),
      bypassApps: rawApps
          .map((Object? e) => _asString(e).trim())
          .where((String e) => e.isNotEmpty)
          .toList(),
      connectionMode: normalizeConnectionMode(
        _asString(networkMap?['connection_mode'], 'auto'),
      ),
      warpEndpoint: _asString(networkMap?['warp_endpoint']).trim(),
      warpNoise: warpNoise,
      worker: workerMap != null
          ? WorkerConfigModel.fromJson(workerMap)
          : const WorkerConfigModel(),
      rawConfig: Map<String, dynamic>.from(configMap),
    );
  }

  static String _normalizeTransport(String value) {
    switch (value) {
      case 'h1':
      case 'h2':
      case 'h3':
        return value;
      default:
        return 'h2';
    }
  }

  /// Formats payload for Go core `PUT /api/settings`:
  /// `{"config": { ... }}` preserving all untouched daemon config fields.
  Map<String, dynamic> toPutPayload() {
    final merged = Map<String, dynamic>.from(rawConfig);

    final proxyMap = Map<String, dynamic>.from(
      _asMap(merged['proxy']) ?? <String, dynamic>{},
    );
    proxyMap['transport'] = _normalizeTransport(transport);
    merged['proxy'] = proxyMap;

    final dnsMap = Map<String, dynamic>.from(
      _asMap(merged['dns']) ?? <String, dynamic>{},
    );
    final trimmedDoh = dohUrl.trim();
    dnsMap['servers'] =
        trimmedDoh.isNotEmpty ? <String>[trimmedDoh] : <String>[];
    merged['dns'] = dnsMap;

    final routingMap = Map<String, dynamic>.from(
      _asMap(merged['routing']) ?? <String, dynamic>{},
    );
    routingMap['enabled'] = bypassIran || customBypassDomains.isNotEmpty;
    if (bypassIran) {
      routingMap['region'] = 'ir';
    } else if (_asString(routingMap['region']) == 'ir') {
      routingMap['region'] = '';
    }
    routingMap['direct'] = customBypassDomains;
    merged['routing'] = routingMap;

    final networkMap = Map<String, dynamic>.from(
      _asMap(merged['network']) ?? <String, dynamic>{},
    );
    networkMap['connection_mode'] = normalizeConnectionMode(connectionMode);
    networkMap['warp_endpoint'] = warpEndpoint.trim();
    networkMap['warp_noise'] = warpNoise;
    networkMap['worker'] = worker.toJson();
    merged['network'] = networkMap;

    return <String, dynamic>{'config': merged};
  }
}

class DnsTestResult {
  const DnsTestResult({
    required this.ok,
    required this.resolver,
    required this.latencyMs,
    this.error = '',
  });

  final bool ok;
  final String resolver;
  final int latencyMs;
  final String error;

  /// Parses Go core `POST /api/dns/test`:
  /// `{servers: [...], results: [{host, role, addrs, source, ms, error, filtered}]}`
  /// and also accepts `{ok, resolver, latency_ms, error}`.
  factory DnsTestResult.fromJson(Map<String, dynamic> json) {
    final rawResults = _asList(json['results']);
    if (rawResults.isNotEmpty) {
      final items = rawResults.map(_asMap).whereType<Map<String, dynamic>>().toList();
      final succeeded = items.where((Map<String, dynamic> item) {
        final addrs = _asList(item['addrs']);
        final err = _asString(item['error']);
        return err.isEmpty && addrs.isNotEmpty;
      }).toList();
      final totalMs = succeeded.fold<int>(
        0,
        (int sum, Map<String, dynamic> item) => sum + _asInt(item['ms']),
      );
      final avgMs =
          succeeded.isNotEmpty ? (totalMs / succeeded.length).round() : 0;
      final firstSource = succeeded
          .map((Map<String, dynamic> item) => _asString(item['source']))
          .firstWhere((String s) => s.isNotEmpty, orElse: () => '');
      final firstErr = items
          .map((Map<String, dynamic> item) => _asString(item['error']))
          .firstWhere((String e) => e.isNotEmpty, orElse: () => '');
      return DnsTestResult(
        ok: succeeded.isNotEmpty,
        resolver: firstSource,
        latencyMs: avgMs,
        error: succeeded.isNotEmpty ? '' : firstErr,
      );
    }

    return DnsTestResult(
      ok: _asBool(json['ok']),
      resolver: _asString(json['resolver']),
      latencyMs: _asInt(json['latency_ms']),
      error: _asString(json['error']),
    );
  }
}

class ConnectionTestResult {
  const ConnectionTestResult({
    required this.ok,
    required this.latencyMs,
    this.exit,
    this.error = '',
  });

  final bool ok;
  final int latencyMs;
  final ExitInfo? exit;
  final String error;

  /// Parses Go core `proxy.ConnectionTestResult` (`{ok, total_ms, exit_ipv4, ...}`)
  /// and also accepts `{ok, latency_ms, exit: {...}}`.
  factory ConnectionTestResult.fromJson(Map<String, dynamic> json) {
    ExitInfo? exit;
    final nestedExit = _asMap(json['exit']);
    if (nestedExit != null) {
      exit = ExitInfo.fromJson(nestedExit);
    } else if (_asString(json['exit_ipv4']).isNotEmpty ||
        _asString(json['exit_ipv6']).isNotEmpty) {
      exit = ExitInfo.fromJson(json);
    }
    return ConnectionTestResult(
      ok: _asBool(json['ok']),
      latencyMs: _asInt(json['total_ms'], _asInt(json['latency_ms'])),
      exit: exit,
      error: _asString(json['error']),
    );
  }
}

class RouteTestResult {
  const RouteTestResult({
    required this.target,
    required this.direct,
    required this.rule,
    this.note = '',
  });

  final String target;
  final bool direct;
  final String rule;
  final String note;

  /// Parses Go core `POST /api/routing/test` (`destinationTest`):
  /// `{host, port, route: "direct"|"proxy"|"block", rule, resolved, note}`.
  factory RouteTestResult.fromJson(Map<String, dynamic> json, String target) {
    final route = _asString(json['route'], _asString(json['action']));
    return RouteTestResult(
      target: _asString(json['host'], _asString(json['target'], target)),
      direct: json['direct'] is bool
          ? _asBool(json['direct'])
          : (route == 'direct'),
      rule: _asString(json['rule'], route),
      note: _asString(json['note']),
    );
  }
}

/// Sign-in session state returned by `POST /api/signin`, `POST /api/signin/browser`,
/// `GET /api/signin/{id}`, and `POST /api/signin/{id}`.
class SignInSessionState {
  const SignInSessionState({
    required this.id,
    required this.email,
    required this.step,
    this.message = '',
    this.error = '',
    this.errorCode = '',
    this.accountId = '',
  });

  final String id;
  final String email;
  final String step;
  final String message;
  final String error;
  final String errorCode;
  final String accountId;

  bool get isDone => step == 'done';
  bool get isFailed => step == 'failed';
  bool get isCancelled => step == 'cancelled';
  bool get isFinished => isDone || isFailed || isCancelled;
  bool get needsInput =>
      step == 'need_email_code' ||
      step == 'need_totp' ||
      step == 'need_unblock_code' ||
      step == 'need_captcha';

  factory SignInSessionState.fromJson(Map<String, dynamic> json) {
    return SignInSessionState(
      id: _asString(json['id']),
      email: _asString(json['email']),
      step: _asString(json['step'], 'working'),
      message: _asString(json['message']),
      error: _asString(json['error']),
      errorCode: _asString(json['error_code']),
      accountId: _asString(json['account_id']),
    );
  }
}
