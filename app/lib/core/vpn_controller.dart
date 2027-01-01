import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/core_bridge.dart';
import '../platform/tun_service.dart';
import 'api_client.dart';
import 'models.dart';
import 'update_checker.dart';

class VpnController extends ChangeNotifier {
  VpnController({
    required AmirvpnApiClient apiClient,
    CoreBridge? coreBridge,
    UpdateChecker? updateChecker,
    bool enablePolling = true,
    bool enableUpdateCheck = true,
    Future<TunServiceResult> Function()? tunInstaller,
  })  : _api = apiClient,
        _bridge = coreBridge ?? CoreBridge(),
        _updateChecker = updateChecker ?? UpdateChecker(),
        _enablePolling = enablePolling,
        _enableUpdateCheck = enableUpdateCheck,
        _tunInstaller = tunInstaller;

  static const String _prefThemeKey = 'amirvpn_theme_mode';
  static const String _prefLocaleKey = 'amirvpn_locale';

  final AmirvpnApiClient _api;
  final CoreBridge _bridge;
  final UpdateChecker _updateChecker;
  final bool _enablePolling;
  final bool _enableUpdateCheck;
  final Future<TunServiceResult> Function()? _tunInstaller;

  Timer? _pollTimer;
  bool _disposed = false;

  ThemeMode _themeMode = ThemeMode.dark;
  Locale _locale = const Locale('fa');

  VpnStatus _status = const VpnStatus(state: 'off', selection: 'fastest');
  List<ServerLocation> _locations = const <ServerLocation>[];
  List<AccountItem> _accounts = const <AccountItem>[];
  CoreSettingsModel _settings = const CoreSettingsModel();

  bool _coreReachable = false;
  bool _busy = false;
  bool _pinging = false;
  bool _scanningDnstt = false;
  bool _testingDnstt = false;
  bool _parsingDnsttUri = false;
  String? _lastError;
  String? _tunInstallError;
  ConnectionTestResult? _lastConnectionTest;
  DnsTestResult? _lastDnsTest;
  RouteTestResult? _lastRouteTest;
  DnsttScanResult? _lastDnsttScan;
  DnsttTestResult? _lastDnsttTest;
  AppReleaseInfo? _availableUpdate;
  bool _checkingUpdate = false;
  bool _updateDismissed = false;
  String? _updateCheckError;

  AmirvpnApiClient get api => _api;
  CoreBridge get bridge => _bridge;
  ThemeMode get themeMode => _themeMode;
  Locale get locale => _locale;
  VpnStatus get status => _status;
  List<ServerLocation> get locations => _locations;
  List<AccountItem> get accounts => _accounts;
  CoreSettingsModel get settings => _settings;
  bool get coreReachable => _coreReachable;
  bool get busy => _busy;
  bool get pinging => _pinging;
  bool get scanningDnstt => _scanningDnstt;
  bool get testingDnstt => _testingDnstt;
  bool get parsingDnsttUri => _parsingDnsttUri;
  String? get lastError => _lastError;
  String? get tunInstallError => _tunInstallError;
  ConnectionTestResult? get lastConnectionTest => _lastConnectionTest;
  DnsTestResult? get lastDnsTest => _lastDnsTest;
  RouteTestResult? get lastRouteTest => _lastRouteTest;
  DnsttScanResult? get lastDnsttScan => _lastDnsttScan;
  DnsttTestResult? get lastDnsttTest => _lastDnsttTest;
  AppReleaseInfo? get availableUpdate => _availableUpdate;
  bool get checkingUpdate => _checkingUpdate;
  bool get updateDismissed => _updateDismissed;
  String? get updateCheckError => _updateCheckError;
  String get currentVersion => _status.version.isNotEmpty
      ? UpdateChecker.normalizeVersion(_status.version)
      : UpdateChecker.builtAppVersion;

  Future<void> initialize() async {
    await _loadPreferences();
    try {
      final endpoint = await _bridge.ensureCoreStarted();
      _api.configure(
        baseUrl: endpoint.baseUrl,
        localToken: endpoint.localToken,
      );
    } catch (_) {
      // Core may not be running yet; polling will recover automatically.
    }
    await refreshAll();
    if (_coreReachable && _enablePolling && !_disposed) {
      if (_status.selection.isEmpty) {
        await selectLocation('fastest');
      }
      if (!_disposed) {
        unawaited(pingLocations());
      }
    }
    if (_enablePolling && !_disposed) {
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(
        const Duration(seconds: 4),
        (_) => refreshStatus(),
      );
    }
    if (_enableUpdateCheck && !_disposed) {
      unawaited(checkForUpdates(silent: true));
    }
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final themeStr = prefs.getString(_prefThemeKey);
      if (themeStr == 'light') {
        _themeMode = ThemeMode.light;
      } else if (themeStr == 'dark') {
        _themeMode = ThemeMode.dark;
      } else {
        _themeMode = ThemeMode.system;
      }
      final lang = prefs.getString(_prefLocaleKey);
      if (lang == 'en' || lang == 'fa') {
        _locale = Locale(lang!);
      }
      _safeNotify();
    } catch (_) {}
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    _safeNotify();
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };
      await prefs.setString(_prefThemeKey, value);
    } catch (_) {}
  }

  Future<void> setLocale(Locale locale) async {
    _locale = locale;
    _safeNotify();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefLocaleKey, locale.languageCode);
    } catch (_) {}
  }

  Future<void> refreshAll() async {
    await refreshStatus();
    if (_coreReachable) {
      await Future.wait<void>(<Future<void>>[
        refreshLocations(),
        refreshAccounts(),
        refreshSettings(),
      ]);
    }
  }

  Future<void> refreshStatus() async {
    final wasReachable = _coreReachable;
    try {
      _status = await _api.getStatus();
      _coreReachable = true;
      _lastError = null;
    } catch (e) {
      // If the core just finished starting and wrote a fresh token or port,
      // refresh the local endpoint once and retry.
      try {
        final endpoint = await _bridge.refreshEndpoint();
        if (endpoint.localToken.isNotEmpty) {
          _api.configure(
            baseUrl: endpoint.baseUrl,
            localToken: endpoint.localToken,
          );
          _status = await _api.getStatus();
          _coreReachable = true;
          _lastError = null;
        } else {
          _coreReachable = false;
          _lastError = e.toString();
        }
      } catch (_) {
        _coreReachable = false;
        _lastError = e.toString();
      }
    }
    _safeNotify();
    if (!wasReachable && _coreReachable) {
      await Future.wait<void>(<Future<void>>[
        refreshLocations(),
        refreshAccounts(),
        refreshSettings(),
      ]);
    }
  }

  Future<void> togglePower() async {
    final nextOn = !_status.isConnected && !_status.isConnecting;
    await setPower(on: nextOn);
  }

  Future<void> setPower({required bool on}) async {
    _busy = true;
    _lastError = null;
    _safeNotify();
    try {
      if (_bridge.isAndroid) {
        await _bridge.setAndroidVpnPower(on: on);
      }
      await _api.setPower(on: on);
      await refreshStatus();
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  /// Switches primary VPN backend mode (`fastly` or `dnstt`).
  Future<bool> setBackendMode(String mode) async {
    _busy = true;
    _lastError = null;
    _safeNotify();
    try {
      final savedMode = await _api.setBackendMode(mode);
      _settings = _settings.copyWith(connectionMode: savedMode);
      await refreshStatus();
      return true;
    } catch (e) {
      _lastError = e.toString();
      return false;
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  /// Scans healthy UDP/DoH/DoT DNS resolvers for the DNSTT emergency tunnel.
  Future<DnsttScanResult?> scanDnsttResolvers({String domain = ''}) async {
    if (_scanningDnstt) return _lastDnsttScan;
    _scanningDnstt = true;
    _lastError = null;
    _safeNotify();
    try {
      final res = await _api.scanDnsttResolvers(domain: domain);
      _lastDnsttScan = res;
      if (res.ok && res.bestResolver.isNotEmpty) {
        _settings = _settings.copyWith(
          dnstt: _settings.dnstt.copyWith(
            resolver: res.bestResolver,
            transport: res.bestTransport,
          ),
        );
      }
      return res;
    } catch (e) {
      _lastError = e.toString();
      return null;
    } finally {
      _scanningDnstt = false;
      _safeNotify();
    }
  }

  /// Parses a one-line `dnstt://...` URI through the Go core without logging secrets.
  Future<DnsttConfigModel?> parseDnsttUri(String uri) async {
    if (uri.trim().isEmpty) return null;
    _parsingDnsttUri = true;
    _lastError = null;
    _safeNotify();
    try {
      return await _api.parseDnsttUri(uri);
    } catch (e) {
      _lastError = e.toString();
      return null;
    } finally {
      _parsingDnsttUri = false;
      _safeNotify();
    }
  }

  /// Tests DNS reachability and first Noise_NK packet to the DNSTT server.
  Future<DnsttTestResult?> testDnstt({DnsttConfigModel? config}) async {
    if (_testingDnstt) return _lastDnsttTest;
    _testingDnstt = true;
    _lastError = null;
    _safeNotify();
    try {
      final res = await _api.testDnstt(config: config);
      _lastDnsttTest = res;
      return res;
    } catch (e) {
      _lastError = e.toString();
      return null;
    } finally {
      _testingDnstt = false;
      _safeNotify();
    }
  }

  /// Switches desktop connection mode (`tun`, `set`, or `clear`).
  /// When selecting `tun` and `amirvpn-tun` is not installed yet, runs
  /// `amirvpn-tun install` first and then activates `POST /api/system-proxy`
  /// with `{"mode": "tun"}`.
  Future<TunServiceResult> setConnectionMode(String mode) async {
    _busy = true;
    _lastError = null;
    _tunInstallError = null;
    _safeNotify();
    try {
      final needsInstall = mode == 'tun' &&
          (!_status.tun.installed ||
              _status.tun.code == 'missing' ||
              _status.tun.code == 'outdated');
      if (needsInstall) {
        final installResult = await _installTunService();
        if (installResult is! TunServiceDone) {
          if (installResult is TunServiceFailed) {
            _lastError = installResult.error;
            _tunInstallError = installResult.error;
          }
          return installResult;
        }
      }
      await _api.setSystemProxy(mode);
      if (needsInstall) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      await refreshStatus();
      return const TunServiceDone();
    } catch (e) {
      _lastError = e.toString();
      if (mode == 'tun') {
        _tunInstallError = e.toString();
      }
      return TunServiceFailed(e.toString());
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  Future<void> checkForUpdates({bool silent = false}) async {
    if (_checkingUpdate) return;
    _checkingUpdate = true;
    if (!silent) {
      _updateCheckError = null;
      _updateDismissed = false;
    }
    _safeNotify();
    try {
      final release = await _updateChecker.checkForUpdate(
        currentVersion: currentVersion,
      );
      _availableUpdate = release;
      _updateCheckError = null;
    } catch (e) {
      if (!silent) {
        _updateCheckError = e.toString();
      }
    } finally {
      _checkingUpdate = false;
      _safeNotify();
    }
  }

  void dismissUpdateBanner() {
    _updateDismissed = true;
    _safeNotify();
  }

  Future<bool> openAvailableUpdate() async {
    final update = _availableUpdate;
    if (update == null) return false;
    return _bridge.openExternalUrl(update.bestUrl);
  }

  Future<TunServiceResult> _installTunService() async {
    if (_tunInstaller != null) {
      return _tunInstaller();
    }
    final service = TunService.findBesideApp();
    if (service == null) {
      return const TunServiceFailed('amirvpn-tun binary not found');
    }
    return service.install();
  }

  Future<void> runConnectionTest() async {
    _busy = true;
    _lastError = null;
    _safeNotify();
    try {
      _lastConnectionTest = await _api.testConnection();
      await refreshStatus();
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  Future<void> refreshLocations() async {
    try {
      _locations = await _api.getLocations();
      _safeNotify();
    } catch (e) {
      _lastError = e.toString();
      _safeNotify();
    }
  }

  Future<void> pingLocations() async {
    _pinging = true;
    _lastError = null;
    _safeNotify();
    try {
      final results = await _api.pingLocations();
      final byCode = <String, int>{
        for (final r in results)
          if (r.ok && r.latencyMs > 0) r.countryCode: r.latencyMs,
      };
      _locations = _locations
          .map((loc) => loc.copyWith(latencyMs: byCode[loc.countryCode]))
          .toList()
        ..sort((a, b) {
          final la = a.latencyMs ?? 999999;
          final lb = b.latencyMs ?? 999999;
          return la.compareTo(lb);
        });
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _pinging = false;
      _safeNotify();
    }
  }

  Future<void> selectLocation(String countryCode) async {
    _busy = true;
    _lastError = null;
    _safeNotify();
    try {
      await _api.selectLocation(countryCode);
      await refreshStatus();
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  Future<void> refreshAccounts() async {
    try {
      _accounts = await _api.getAccounts();
      _safeNotify();
    } catch (e) {
      _lastError = e.toString();
      _safeNotify();
    }
  }

  Future<bool> completeBrowserSignIn(String callbackInput) async {
    _busy = true;
    _lastError = null;
    _safeNotify();
    try {
      final trimmed = callbackInput.trim();
      final payload = trimmed.startsWith('http')
          ? <String, dynamic>{'url': trimmed}
          : <String, dynamic>{'code': trimmed};
      await _api.completeBrowserSignIn(payload);
      await refreshAccounts();
      await refreshStatus();
      return true;
    } catch (e) {
      _lastError = e.toString();
      return false;
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  Future<void> activateAccount(String id) async {
    _busy = true;
    _safeNotify();
    try {
      await _api.activateAccount(id);
      await refreshAccounts();
      await refreshStatus();
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  Future<void> setAccountEnabled(String id, {required bool enabled}) async {
    try {
      await _api.setAccountEnabled(id, enabled: enabled);
      await refreshAccounts();
    } catch (e) {
      _lastError = e.toString();
      _safeNotify();
    }
  }

  Future<void> moveAccount(int oldIndex, int newIndex) async {
    if (oldIndex < 0 ||
        oldIndex >= _accounts.length ||
        newIndex < 0 ||
        newIndex >= _accounts.length) {
      return;
    }
    final reordered = List<AccountItem>.from(_accounts);
    final item = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, item);
    _accounts = reordered;
    _safeNotify();
    try {
      await _api.reorderAccounts(reordered.map((a) => a.id).toList());
      await refreshAccounts();
    } catch (e) {
      _lastError = e.toString();
      _safeNotify();
    }
  }

  Future<void> removeAccount(String id) async {
    _busy = true;
    _safeNotify();
    try {
      await _api.removeAccount(id);
      await refreshAccounts();
      await refreshStatus();
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  Future<void> refreshSettings() async {
    try {
      _settings = await _api.getSettings();
      _safeNotify();
    } catch (e) {
      _lastError = e.toString();
      _safeNotify();
    }
  }

  Future<bool> saveSettings(CoreSettingsModel updated) async {
    _busy = true;
    _lastError = null;
    _safeNotify();
    try {
      await _api.saveSettings(updated);
      if (_bridge.isAndroid) {
        await _bridge.setAndroidExcludedApps(updated.bypassApps);
      }
      _settings = updated;
      await refreshStatus();
      return true;
    } catch (e) {
      _lastError = e.toString();
      return false;
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  Future<void> runDnsTest() async {
    _busy = true;
    _lastError = null;
    _safeNotify();
    try {
      _lastDnsTest = await _api.testDns();
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  Future<void> runRouteTest(String target) async {
    if (target.trim().isEmpty) return;
    _busy = true;
    _lastError = null;
    _safeNotify();
    try {
      _lastRouteTest = await _api.testRoute(target.trim());
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _busy = false;
      _safeNotify();
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pollTimer?.cancel();
    _api.dispose();
    _updateChecker.dispose();
    super.dispose();
  }
}
