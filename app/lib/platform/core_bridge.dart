import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class CoreEndpoint {
  const CoreEndpoint({
    required this.baseUrl,
    required this.localToken,
  });

  final String baseUrl;
  final String localToken;
}

/// Platform bridge connecting Flutter UI to the native Go core:
/// - Android: MethodChannel -> AmirvpnVpnService (VpnService + gomobile core.aar + hev-socks5-tunnel)
/// - Windows/Linux: spawns `amirvpn-core -app -data-dir <dataDir>`, waits for
///   `local-api.token`, and resolves the real dashboard address (`127.0.0.1:10820`
///   by default, or from `dashboard.addr` / `config.json`).
class CoreBridge {
  static const String defaultBaseUrl = 'http://127.0.0.1:10820';

  static const MethodChannel _androidChannel =
      MethodChannel('com.amirvpn.app/android');

  Process? _desktopCoreProcess;
  String? _desktopDataDir;

  bool get isAndroid => !kIsWeb && Platform.isAndroid;
  bool get isDesktop =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  /// Candidate binary paths for `amirvpn-core` relative to the app executable
  /// directory. Release builds place the binary under `core/amirvpn-core(.exe)`
  /// while dev/flat layouts may place it directly beside `amirvpn(.exe)`.
  static List<String> candidateCorePaths(
    String executableDir, {
    required bool isWindows,
  }) {
    final sep = isWindows ? r'\' : '/';
    final binaryName = isWindows ? 'amirvpn-core.exe' : 'amirvpn-core';
    return <String>[
      '$executableDir${sep}core$sep$binaryName',
      '$executableDir$sep$binaryName',
    ];
  }

  /// CLI arguments passed to `amirvpn-core` when launched by the desktop app.
  static List<String> desktopCoreArgs(String dataDir) => <String>[
        '-app',
        '-data-dir',
        dataDir,
      ];

  Future<CoreEndpoint> ensureCoreStarted() async {
    if (isAndroid) {
      await _androidChannel.invokeMethod<bool>('startCore');
      final address =
          await _androidChannel.invokeMethod<String>('dashboardAddress') ?? '';
      final token =
          await _androidChannel.invokeMethod<String>('localToken') ?? '';
      final baseUrl = _normalizeDashboardUrl(address);
      return CoreEndpoint(baseUrl: baseUrl, localToken: token);
    }

    if (isDesktop) {
      final dataDir = _desktopDataDir ??= _defaultDesktopDataDir();
      final started = await _startDesktopCoreIfPresent(dataDir);
      final token = await _waitForLocalToken(
        dataDir,
        timeout: started
            ? const Duration(seconds: 8)
            : const Duration(milliseconds: 500),
      );
      final baseUrl = await _resolveDashboardUrl(dataDir);
      return CoreEndpoint(baseUrl: baseUrl, localToken: token);
    }

    return const CoreEndpoint(
      baseUrl: defaultBaseUrl,
      localToken: '',
    );
  }

  /// Re-reads the current endpoint and `local-api.token` without respawning.
  Future<CoreEndpoint> refreshEndpoint() async {
    if (isAndroid) {
      final address =
          await _androidChannel.invokeMethod<String>('dashboardAddress') ?? '';
      final token =
          await _androidChannel.invokeMethod<String>('localToken') ?? '';
      return CoreEndpoint(
        baseUrl: _normalizeDashboardUrl(address),
        localToken: token,
      );
    }
    if (isDesktop) {
      final dataDir = _desktopDataDir ??= _defaultDesktopDataDir();
      final token = await _readLocalToken(dataDir);
      final baseUrl = await _resolveDashboardUrl(dataDir);
      return CoreEndpoint(baseUrl: baseUrl, localToken: token);
    }
    return const CoreEndpoint(baseUrl: defaultBaseUrl, localToken: '');
  }

  Future<void> setAndroidVpnPower({required bool on}) async {
    if (!isAndroid) return;
    await _androidChannel.invokeMethod<void>('setOn', <String, dynamic>{
      'on': on,
    });
  }

  Future<void> setAndroidExcludedApps(List<String> packages) async {
    if (!isAndroid) return;
    await _androidChannel.invokeMethod<void>(
      'setExcludedApps',
      <String, dynamic>{'packages': packages},
    );
  }

  /// Routes Android WebView traffic through the core's local sign-in proxy
  /// (or clears the override when [address] is null).
  Future<bool> setAndroidWebViewProxy(String? address) async {
    if (!isAndroid) return false;
    try {
      final result = await _androidChannel.invokeMethod<bool>(
        'setWebViewProxy',
        <String, dynamic>{'address': address},
      );
      return result == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// Safely opens an `https://` URL (e.g. GitHub Release download) in the OS
  /// browser on Windows, Linux, macOS, or Android.
  Future<bool> openExternalUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return false;
    }
    final safeUrl = uri.toString();
    if (isAndroid) {
      try {
        final ok = await _androidChannel.invokeMethod<bool>(
          'openUrl',
          <String, dynamic>{'url': safeUrl},
        );
        return ok == true;
      } catch (_) {
        return false;
      }
    }
    try {
      if (Platform.isWindows) {
        await Process.start(
          'rundll32',
          <String>['url.dll,FileProtocolHandler', safeUrl],
          mode: ProcessStartMode.detached,
        );
        return true;
      }
      if (Platform.isLinux) {
        await Process.start(
          'xdg-open',
          <String>[safeUrl],
          mode: ProcessStartMode.detached,
        );
        return true;
      }
      if (Platform.isMacOS) {
        await Process.start(
          'open',
          <String>[safeUrl],
          mode: ProcessStartMode.detached,
        );
        return true;
      }
    } catch (_) {
      return false;
    }
    return false;
  }

  Future<void> stopDesktopCore() async {
    final proc = _desktopCoreProcess;
    _desktopCoreProcess = null;
    if (proc != null) {
      try {
        await proc.stdin.close();
      } catch (_) {}
      proc.kill();
    }
  }

  String _defaultDesktopDataDir() {
    if (Platform.isWindows) {
      final appData = Platform.environment['APPDATA'] ?? '.';
      return '$appData${Platform.pathSeparator}Amirvpn';
    }
    final home = Platform.environment['HOME'] ?? '.';
    return '$home${Platform.pathSeparator}.local${Platform.pathSeparator}share${Platform.pathSeparator}amirvpn';
  }

  Future<bool> _startDesktopCoreIfPresent(String dataDir) async {
    if (_desktopCoreProcess != null) return false;
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final candidates = candidateCorePaths(
      exeDir,
      isWindows: Platform.isWindows,
    );
    File? binary;
    for (final path in candidates) {
      final candidate = File(path);
      if (await candidate.exists()) {
        binary = candidate;
        break;
      }
    }
    if (binary == null) {
      return false;
    }

    try {
      await Directory(dataDir).create(recursive: true);
      final proc = await Process.start(
        binary.path,
        desktopCoreArgs(dataDir),
        workingDirectory: binary.parent.path,
      );
      _desktopCoreProcess = proc;
      // Drain pipes so the child process never blocks on stdout/stderr.
      proc.stdout.listen((_) {});
      proc.stderr.listen((_) {});
      unawaited(
        proc.exitCode.then((_) {
          if (identical(_desktopCoreProcess, proc)) {
            _desktopCoreProcess = null;
          }
        }),
      );
      return true;
    } catch (_) {
      _desktopCoreProcess = null;
      return false;
    }
  }

  Future<String> _waitForLocalToken(
    String dataDir, {
    required Duration timeout,
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      final token = await _readLocalToken(dataDir);
      if (token.isNotEmpty) return token;
      if (DateTime.now().isAfter(deadline)) return '';
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
  }

  Future<String> _readLocalToken(String dataDir) async {
    final tokenFile = File('$dataDir${Platform.pathSeparator}local-api.token');
    if (!await tokenFile.exists()) return '';
    try {
      return (await tokenFile.readAsString()).trim();
    } catch (_) {
      return '';
    }
  }

  Future<String> _resolveDashboardUrl(String dataDir) async {
    // 1. Prefer explicit dashboard.addr if written by the core.
    final addrFile = File('$dataDir${Platform.pathSeparator}dashboard.addr');
    if (await addrFile.exists()) {
      try {
        final raw = (await addrFile.readAsString()).trim();
        if (raw.isNotEmpty) {
          return _normalizeDashboardUrl(raw);
        }
      } catch (_) {}
    }

    // 2. Fallback to config.json -> dashboard.listen.
    final configFile = File('$dataDir${Platform.pathSeparator}config.json');
    if (await configFile.exists()) {
      try {
        final decoded = jsonDecode(await configFile.readAsString());
        if (decoded is Map<String, dynamic>) {
          final dashboard = decoded['dashboard'];
          if (dashboard is Map<String, dynamic>) {
            final listen = (dashboard['listen'] as String?)?.trim() ?? '';
            if (listen.isNotEmpty) {
              return _normalizeDashboardUrl(listen);
            }
          }
        }
      } catch (_) {}
    }

    return defaultBaseUrl;
  }

  static String _normalizeDashboardUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return defaultBaseUrl;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith(':')) {
      return 'http://127.0.0.1$trimmed';
    }
    if (trimmed.startsWith('0.0.0.0:')) {
      return 'http://127.0.0.1:${trimmed.substring('0.0.0.0:'.length)}';
    }
    return 'http://$trimmed';
  }
}
