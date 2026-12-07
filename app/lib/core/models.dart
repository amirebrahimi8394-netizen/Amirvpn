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
      listen: (json['listen'] as String?) ?? '',
      upstream: (json['upstream'] as String?) ?? '',
      countryCode: (json['country_code'] as String?) ?? '',
      countryName: (json['country_name'] as String?) ?? '',
      cityName: (json['city_name'] as String?) ?? '',
      transport: (json['transport'] as String?) ?? 'h2',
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
      ipv4: (json['ipv4'] as String?) ?? (json['exit_ipv4'] as String?) ?? '',
      ipv6: (json['ipv6'] as String?) ?? (json['exit_ipv6'] as String?) ?? '',
      countryCode: (json['country_code'] as String?) ?? '',
      countryName: (json['country_name'] as String?) ?? '',
      city: (json['city'] as String?) ?? '',
      latencyMs: (json['latency_ms'] as num?)?.toInt() ??
          (json['total_ms'] as num?)?.toInt() ??
          0,
    );
  }
}

class TrafficInfo {
  const TrafficInfo({
    required this.sentBytes,
    required this.receivedBytes,
    required this.uploadRate,
    required this.downloadRate,
  });

  final int sentBytes;
  final int receivedBytes;
  final int uploadRate;
  final int downloadRate;

  factory TrafficInfo.fromJson(Map<String, dynamic> json) {
    return TrafficInfo(
      sentBytes: (json['sent'] as num?)?.toInt() ??
          (json['tx_bytes'] as num?)?.toInt() ??
          0,
      receivedBytes: (json['received'] as num?)?.toInt() ??
          (json['rx_bytes'] as num?)?.toInt() ??
          0,
      uploadRate: (json['upload_rate'] as num?)?.toInt() ??
          (json['tx_rate'] as num?)?.toInt() ??
          0,
      downloadRate: (json['download_rate'] as num?)?.toInt() ??
          (json['rx_rate'] as num?)?.toInt() ??
          0,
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
    final usage = json['usage'] as Map<String, dynamic>?;
    return AccountItem(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      position: (json['position'] as num?)?.toInt() ?? 0,
      enabled: (json['enabled'] as bool?) ?? true,
      active: (json['active'] as bool?) ?? false,
      status: (json['status'] as String?) ?? 'ready',
      usedPercent: (json['used_percent'] as num?)?.toDouble() ?? 0.0,
      reason: (json['reason'] as String?) ?? '',
      usedBytes: (usage?['used'] as num?)?.toInt() ??
          (usage?['bytes_used'] as num?)?.toInt() ??
          0,
      limitBytes: (usage?['limit'] as num?)?.toInt() ??
          (usage?['limit_bytes'] as num?)?.toInt() ??
          (usage?['bytes_limit'] as num?)?.toInt() ??
          0,
    );
  }
}

class VpnStatus {
  const VpnStatus({
    required this.state,
    required this.selection,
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
    this.tunActive = false,
  });

  final String state;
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
  final bool tunActive;

  bool get isConnected => state == 'running' || state == 'connected';
  bool get isConnecting =>
      connectPending || state == 'starting' || state == 'connecting';

  factory VpnStatus.fromJson(Map<String, dynamic> json) {
    final accountsMap = json['accounts'] as Map<String, dynamic>?;
    final totalAccounts = (accountsMap?['total'] as num?)?.toInt() ??
        (accountsMap?['ready'] as num?)?.toInt() ??
        (json['active_account'] != null ? 1 : 0);
    final tunMap = json['tun'] as Map<String, dynamic>?;
    return VpnStatus(
      state: (json['state'] as String?) ?? 'off',
      selection: (json['selection'] as String?) ?? '',
      selectionName: (json['selection_name'] as String?) ?? '',
      proxy: json['proxy'] is Map<String, dynamic>
          ? ProxyInfo.fromJson(json['proxy'] as Map<String, dynamic>)
          : null,
      activeAccount: json['active_account'] is Map<String, dynamic>
          ? AccountItem.fromJson(json['active_account'] as Map<String, dynamic>)
          : null,
      exit: json['exit'] is Map<String, dynamic>
          ? ExitInfo.fromJson(json['exit'] as Map<String, dynamic>)
          : null,
      traffic: json['traffic'] is Map<String, dynamic>
          ? TrafficInfo.fromJson(json['traffic'] as Map<String, dynamic>)
          : null,
      accountCount: totalAccounts,
      dns: (json['dns'] as String?) ?? '',
      version: (json['version'] as String?) ?? '',
      connectPending: (json['connect_pending'] as bool?) ?? false,
      connectFailure: (json['connect_failure'] as String?) ?? '',
      tunActive: (tunMap?['running'] as bool?) ??
          (tunMap?['active'] as bool?) ??
          false,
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
    final singleCity = (json['city'] as String?)?.trim() ?? '';
    if (singleCity.isNotEmpty) {
      parsedCities.add(singleCity);
    }
    final rawCities = json['cities'] as List<dynamic>? ?? const <dynamic>[];
    for (final item in rawCities) {
      final name = item is Map<String, dynamic>
          ? ((item['name'] as String?) ?? '').trim()
          : item.toString().trim();
      if (name.isNotEmpty && !parsedCities.contains(name)) {
        parsedCities.add(name);
      }
    }
    final rawLatency =
        (json['ping_ms'] as num?) ?? (json['latency_ms'] as num?);
    return ServerLocation(
      countryCode: ((json['code'] as String?) ??
              (json['country_code'] as String?) ??
              '')
          .toUpperCase(),
      countryName: (json['name'] as String?) ??
          (json['country_name'] as String?) ??
          '',
      cities: parsedCities,
      latencyMs:
          rawLatency != null && rawLatency > 0 ? rawLatency.toInt() : null,
      recommended: (json['recommended'] as bool?) ?? false,
      pingError: (json['ping_error'] as String?) ?? '',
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
    final ms = (json['ping_ms'] as num?)?.toInt() ??
        (json['latency_ms'] as num?)?.toInt() ??
        0;
    final err = (json['error'] as String?) ?? '';
    final explicitOk = json['ok'] as bool?;
    return PingResult(
      countryCode: ((json['code'] as String?) ??
              (json['country_code'] as String?) ??
              (json['country'] as String?) ??
              '')
          .toUpperCase(),
      latencyMs: ms,
      ok: explicitOk ?? (err.isEmpty && ms > 0),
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
    this.rawConfig = const <String, dynamic>{},
  });

  final String transport;
  final String dohUrl;
  final bool bypassIran;
  final List<String> customBypassDomains;
  final List<String> bypassApps;
  final Map<String, dynamic> rawConfig;

  CoreSettingsModel copyWith({
    String? transport,
    String? dohUrl,
    bool? bypassIran,
    List<String>? customBypassDomains,
    List<String>? bypassApps,
  }) {
    return CoreSettingsModel(
      transport: transport ?? this.transport,
      dohUrl: dohUrl ?? this.dohUrl,
      bypassIran: bypassIran ?? this.bypassIran,
      customBypassDomains: customBypassDomains ?? this.customBypassDomains,
      bypassApps: bypassApps ?? this.bypassApps,
      rawConfig: rawConfig,
    );
  }

  /// Parses Go core `GET /api/settings` (`settingsView`: `{config: {...}}`)
  /// or a direct `config` map.
  factory CoreSettingsModel.fromJson(Map<String, dynamic> json) {
    final configMap = json['config'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(json['config'] as Map<String, dynamic>)
        : Map<String, dynamic>.from(json);

    final proxyMap = configMap['proxy'] as Map<String, dynamic>?;
    final dnsMap = configMap['dns'] as Map<String, dynamic>?;
    final routingMap = configMap['routing'] as Map<String, dynamic>?;

    final rawServers =
        (dnsMap?['servers'] as List<dynamic>?) ?? const <dynamic>[];
    final firstServer = rawServers
        .map((e) => e.toString().trim())
        .firstWhere((e) => e.isNotEmpty, orElse: () => '');

    final dohUrl = firstServer.isNotEmpty
        ? firstServer
        : ((dnsMap?['doh_url'] as String?) ??
            (dnsMap?['upstream'] as String?) ??
            'https://cloudflare-dns.com/dns-query');

    final routingEnabled = (routingMap?['enabled'] as bool?) ??
        (routingMap?['bypass_iran'] as bool?) ??
        false;
    final routingRegion = (routingMap?['region'] as String?) ?? 'ir';
    final bypassIran =
        routingEnabled && (routingRegion.isEmpty || routingRegion == 'ir');

    final rawDirect = (routingMap?['direct'] as List<dynamic>?) ??
        (routingMap?['bypass_domains'] as List<dynamic>?) ??
        const <dynamic>[];
    final rawApps =
        (routingMap?['bypass_apps'] as List<dynamic>?) ?? const <dynamic>[];

    final parsedTransport = (proxyMap?['transport'] as String?) ?? 'h2';
    return CoreSettingsModel(
      transport: _normalizeTransport(parsedTransport),
      dohUrl: dohUrl,
      bypassIran: bypassIran,
      customBypassDomains: rawDirect.map((e) => e.toString()).toList(),
      bypassApps: rawApps.map((e) => e.toString()).toList(),
      rawConfig: configMap,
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
      (merged['proxy'] as Map<String, dynamic>?) ?? <String, dynamic>{},
    );
    proxyMap['transport'] = _normalizeTransport(transport);
    merged['proxy'] = proxyMap;

    final dnsMap = Map<String, dynamic>.from(
      (merged['dns'] as Map<String, dynamic>?) ?? <String, dynamic>{},
    );
    final trimmedDoh = dohUrl.trim();
    dnsMap['servers'] =
        trimmedDoh.isNotEmpty ? <String>[trimmedDoh] : <String>[];
    merged['dns'] = dnsMap;

    final routingMap = Map<String, dynamic>.from(
      (merged['routing'] as Map<String, dynamic>?) ?? <String, dynamic>{},
    );
    routingMap['enabled'] = bypassIran || customBypassDomains.isNotEmpty;
    if (bypassIran) {
      routingMap['region'] = 'ir';
    } else if ((routingMap['region'] as String?) == 'ir') {
      routingMap['region'] = '';
    }
    routingMap['direct'] = customBypassDomains;
    merged['routing'] = routingMap;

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
    final rawResults = json['results'];
    if (rawResults is List<dynamic> && rawResults.isNotEmpty) {
      final items = rawResults.whereType<Map<String, dynamic>>().toList();
      final succeeded = items.where((item) {
        final addrs = item['addrs'] as List<dynamic>?;
        final err = (item['error'] as String?) ?? '';
        return err.isEmpty && addrs != null && addrs.isNotEmpty;
      }).toList();
      final totalMs = succeeded.fold<int>(
        0,
        (sum, item) => sum + ((item['ms'] as num?)?.toInt() ?? 0),
      );
      final avgMs =
          succeeded.isNotEmpty ? (totalMs / succeeded.length).round() : 0;
      final firstSource = succeeded
          .map((item) => (item['source'] as String?) ?? '')
          .firstWhere((s) => s.isNotEmpty, orElse: () => '');
      final firstErr = items
          .map((item) => (item['error'] as String?) ?? '')
          .firstWhere((e) => e.isNotEmpty, orElse: () => '');
      return DnsTestResult(
        ok: succeeded.isNotEmpty,
        resolver: firstSource,
        latencyMs: avgMs,
        error: succeeded.isNotEmpty ? '' : firstErr,
      );
    }

    return DnsTestResult(
      ok: (json['ok'] as bool?) ?? false,
      resolver: (json['resolver'] as String?) ?? '',
      latencyMs: (json['latency_ms'] as num?)?.toInt() ?? 0,
      error: (json['error'] as String?) ?? '',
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
    if (json['exit'] is Map<String, dynamic>) {
      exit = ExitInfo.fromJson(json['exit'] as Map<String, dynamic>);
    } else if (((json['exit_ipv4'] as String?)?.isNotEmpty ?? false) ||
        ((json['exit_ipv6'] as String?)?.isNotEmpty ?? false)) {
      exit = ExitInfo.fromJson(json);
    }
    return ConnectionTestResult(
      ok: (json['ok'] as bool?) ?? false,
      latencyMs: (json['total_ms'] as num?)?.toInt() ??
          (json['latency_ms'] as num?)?.toInt() ??
          0,
      exit: exit,
      error: (json['error'] as String?) ?? '',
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
    final route = (json['route'] as String?) ?? (json['action'] as String?) ?? '';
    return RouteTestResult(
      target: (json['host'] as String?) ?? (json['target'] as String?) ?? target,
      direct: (json['direct'] as bool?) ?? (route == 'direct'),
      rule: (json['rule'] as String?) ?? route,
      note: (json['note'] as String?) ?? '',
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
      id: (json['id'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      step: (json['step'] as String?) ?? 'working',
      message: (json['message'] as String?) ?? '',
      error: (json['error'] as String?) ?? '',
      errorCode: (json['error_code'] as String?) ?? '',
      accountId: (json['account_id'] as String?) ?? '',
    );
  }
}
