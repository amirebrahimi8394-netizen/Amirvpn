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
/// - Android: MethodChannel -> CoreService (VpnService + gomobile core.aar + hev-socks5-tunnel)
/// - Windows/Linux: spawns `amirvpn-core -app -data <dataDir>` and reads `local-api.token`
class CoreBridge {
  static const MethodChannel _androidChannel =
      MethodChannel('com.amirvpn.app/android');

  Process? _desktopCoreProcess;

  bool get isAndroid => !kIsWeb && Platform.isAndroid;
  bool get isDesktop =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  Future<CoreEndpoint> ensureCoreStarted() async {
    if (isAndroid) {
      await _androidChannel.invokeMethod<bool>('startCore');
      final address =
          await _androidChannel.invokeMethod<String>('dashboardAddress') ?? '';
      final token =
          await _androidChannel.invokeMethod<String>('localToken') ?? '';
      final baseUrl = address.isNotEmpty ? address : 'http://127.0.0.1:19850';
      return CoreEndpoint(baseUrl: baseUrl, localToken: token);
    }

    if (isDesktop) {
      final dataDir = _defaultDesktopDataDir();
      await _startDesktopCoreIfPresent(dataDir);
      final token = await _readLocalToken(dataDir);
      return CoreEndpoint(
        baseUrl: 'http://127.0.0.1:19850',
        localToken: token,
      );
    }

    return const CoreEndpoint(
      baseUrl: 'http://127.0.0.1:19850',
      localToken: '',
    );
  }

  Future<void> setAndroidVpnPower({required bool on}) async {
    if (!isAndroid) return;
    await _androidChannel.invokeMethod<void>('setOn', <String, dynamic>{
      'on': on,
    });
  }

  Future<void> setAndroidExcludedApps(List<String> packages) async {
    if (!isAndroid) return;
    await _androidChannel.invokeMethod<void>('setExcludedApps', <String, dynamic>{
      'packages': packages,
    });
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

  Future<void> _startDesktopCoreIfPresent(String dataDir) async {
    if (_desktopCoreProcess != null) return;
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final binaryName = Platform.isWindows ? 'amirvpn-core.exe' : 'amirvpn-core';
    final candidate = File('$exeDir${Platform.pathSeparator}$binaryName');
    if (!await candidate.exists()) {
      return;
    }
    try {
      await Directory(dataDir).create(recursive: true);
      _desktopCoreProcess = await Process.start(
        candidate.path,
        <String>['-app', '-data', dataDir],
      );
    } catch (_) {
      _desktopCoreProcess = null;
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
}
