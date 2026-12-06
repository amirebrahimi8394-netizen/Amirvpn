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
      transport: (json['transport'] as String?) ?? 'auto',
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
      ipv4: (json['ipv4'] as String?) ?? '',
      ipv6: (json['ipv6'] as String?) ?? '',
      countryCode: (json['country_code'] as String?) ?? '',
      countryName: (json['country_name'] as String?) ?? '',
      city: (json['city'] as String?) ?? '',
      latencyMs: (json['latency_ms'] as num?)?.toInt() ?? 0,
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
  });

  final String countryCode;
  final String countryName;
  final List<String> cities;
  final int? latencyMs;

  ServerLocation copyWith({int? latencyMs}) {
    return ServerLocation(
      countryCode: countryCode,
      countryName: countryName,
      cities: cities,
      latencyMs: latencyMs ?? this.latencyMs,
    );
  }

  factory ServerLocation.fromJson(Map<String, dynamic> json) {
    final rawCities = json['cities'] as List<dynamic>? ?? const <dynamic>[];
    final parsedCities = rawCities
        .map((item) => item is Map<String, dynamic>
            ? (item['name'] as String?) ?? ''
            : item.toString())
        .where((name) => name.isNotEmpty)
        .toList();
    final rawLatency = json['latency_ms'] as num?;
    return ServerLocation(
      countryCode: ((json['country_code'] as String?) ??
              (json['code'] as String?) ??
              '')
          .toUpperCase(),
      countryName: (json['country_name'] as String?) ??
          (json['name'] as String?) ??
          '',
      cities: parsedCities,
      latencyMs: rawLatency != null && rawLatency > 0 ? rawLatency.toInt() : null,
    );
  }
}

class PingResult {
  const PingResult({
    required this.countryCode,
    required this.latencyMs,
    required this.ok,
  });

  final String countryCode;
  final int latencyMs;
  final bool ok;

  factory PingResult.fromJson(Map<String, dynamic> json) {
    return PingResult(
      countryCode: ((json['country_code'] as String?) ??
              (json['country'] as String?) ??
              '')
          .toUpperCase(),
      latencyMs: (json['latency_ms'] as num?)?.toInt() ?? 0,
      ok: (json['ok'] as bool?) ?? ((json['latency_ms'] as num?) ?? 0) > 0,
    );
  }
}

class CoreSettingsModel {
  const CoreSettingsModel({
    this.transport = 'auto',
    this.dohUrl = 'https://cloudflare-dns.com/dns-query',
    this.bypassIran = true,
    this.customBypassDomains = const <String>[],
    this.bypassApps = const <String>[],
    this.raw = const <String, dynamic>{},
  });

  final String transport;
  final String dohUrl;
  final bool bypassIran;
  final List<String> customBypassDomains;
  final List<String> bypassApps;
  final Map<String, dynamic> raw;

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
      raw: raw,
    );
  }

  factory CoreSettingsModel.fromJson(Map<String, dynamic> json) {
    final proxyMap = json['proxy'] as Map<String, dynamic>?;
    final dnsMap = json['dns'] as Map<String, dynamic>?;
    final routingMap = json['routing'] as Map<String, dynamic>?;

    final rawDomains =
        (routingMap?['bypass_domains'] as List<dynamic>?) ??
        (routingMap?['direct_domains'] as List<dynamic>?) ??
        const <dynamic>[];
    final rawApps =
        (routingMap?['bypass_apps'] as List<dynamic>?) ?? const <dynamic>[];

    return CoreSettingsModel(
      transport: (proxyMap?['transport'] as String?) ?? 'auto',
      dohUrl: (dnsMap?['doh_url'] as String?) ??
          (dnsMap?['upstream'] as String?) ??
          'https://cloudflare-dns.com/dns-query',
      bypassIran: (routingMap?['bypass_iran'] as bool?) ??
          (routingMap?['direct_iran'] as bool?) ??
          true,
      customBypassDomains: rawDomains.map((e) => e.toString()).toList(),
      bypassApps: rawApps.map((e) => e.toString()).toList(),
      raw: Map<String, dynamic>.from(json),
    );
  }

  Map<String, dynamic> toJson() {
    final merged = Map<String, dynamic>.from(raw);
    final proxyMap = Map<String, dynamic>.from(
      (merged['proxy'] as Map<String, dynamic>?) ?? <String, dynamic>{},
    );
    proxyMap['transport'] = transport;
    merged['proxy'] = proxyMap;

    final dnsMap = Map<String, dynamic>.from(
      (merged['dns'] as Map<String, dynamic>?) ?? <String, dynamic>{},
    );
    dnsMap['doh_url'] = dohUrl;
    merged['dns'] = dnsMap;

    final routingMap = Map<String, dynamic>.from(
      (merged['routing'] as Map<String, dynamic>?) ?? <String, dynamic>{},
    );
    routingMap['bypass_iran'] = bypassIran;
    routingMap['bypass_domains'] = customBypassDomains;
    routingMap['bypass_apps'] = bypassApps;
    merged['routing'] = routingMap;
    return merged;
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

  factory DnsTestResult.fromJson(Map<String, dynamic> json) {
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

  factory ConnectionTestResult.fromJson(Map<String, dynamic> json) {
    return ConnectionTestResult(
      ok: (json['ok'] as bool?) ?? false,
      latencyMs: (json['latency_ms'] as num?)?.toInt() ?? 0,
      exit: json['exit'] is Map<String, dynamic>
          ? ExitInfo.fromJson(json['exit'] as Map<String, dynamic>)
          : null,
      error: (json['error'] as String?) ?? '',
    );
  }
}

class RouteTestResult {
  const RouteTestResult({
    required this.target,
    required this.direct,
    required this.rule,
  });

  final String target;
  final bool direct;
  final String rule;

  factory RouteTestResult.fromJson(Map<String, dynamic> json, String target) {
    return RouteTestResult(
      target: (json['target'] as String?) ?? target,
      direct: (json['direct'] as bool?) ??
          ((json['action'] as String?) == 'direct'),
      rule: (json['rule'] as String?) ?? (json['action'] as String?) ?? '',
    );
  }
}
