import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/vpn_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/tun_service.dart';
import '../../theme/app_theme.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.controller,
  });

  final VpnController controller;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late String _transport;
  late bool _bypassIran;
  late String _connectionMode;
  late bool _warpNoise;
  late String _workerFragment;
  late String _workerFingerprint;
  bool _showWorkerUuid = false;

  late final TextEditingController _dohController;
  late final TextEditingController _domainsController;
  late final TextEditingController _appsController;
  late final TextEditingController _routeTestController;
  late final TextEditingController _warpEndpointController;
  late final TextEditingController _vlessImportController;
  late final TextEditingController _workerAddressController;
  late final TextEditingController _workerPortController;
  late final TextEditingController _workerHostController;
  late final TextEditingController _workerUuidController;
  late final TextEditingController _workerPathController;

  @override
  void initState() {
    super.initState();
    final s = widget.controller.settings;
    _transport = s.transport;
    _bypassIran = s.bypassIran;
    _connectionMode = s.connectionMode;
    _warpNoise = s.warpNoise;
    _workerFragment = s.worker.fragment;
    _workerFingerprint = s.worker.fingerprint;
    _dohController = TextEditingController(text: s.dohUrl);
    _domainsController =
        TextEditingController(text: s.customBypassDomains.join(', '));
    _appsController = TextEditingController(text: s.bypassApps.join(', '));
    _routeTestController = TextEditingController();
    _warpEndpointController = TextEditingController(text: s.warpEndpoint);
    _vlessImportController = TextEditingController();
    _workerAddressController = TextEditingController(text: s.worker.address);
    _workerPortController =
        TextEditingController(text: s.worker.port.toString());
    _workerHostController = TextEditingController(text: s.worker.host);
    _workerUuidController = TextEditingController(text: s.worker.uuid);
    _workerPathController = TextEditingController(text: s.worker.path);
  }

  @override
  void dispose() {
    _dohController.dispose();
    _domainsController.dispose();
    _appsController.dispose();
    _routeTestController.dispose();
    _warpEndpointController.dispose();
    _vlessImportController.dispose();
    _workerAddressController.dispose();
    _workerPortController.dispose();
    _workerHostController.dispose();
    _workerUuidController.dispose();
    _workerPathController.dispose();
    super.dispose();
  }

  List<String> _splitCsv(String input) {
    return input
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  WorkerConfigModel _buildWorkerConfig() {
    final parsedPort = int.tryParse(_workerPortController.text.trim()) ?? 443;
    return WorkerConfigModel(
      address: _workerAddressController.text.trim(),
      port: parsedPort > 0 && parsedPort <= 65535 ? parsedPort : 443,
      host: _workerHostController.text.trim(),
      uuid: _workerUuidController.text.trim(),
      path: _workerPathController.text.trim().isNotEmpty
          ? _workerPathController.text.trim()
          : '/?ed=2048',
      fragment: _workerFragment,
      fingerprint: _workerFingerprint,
    );
  }

  Future<void> _importVlessUri() async {
    final raw = _vlessImportController.text.trim();
    if (raw.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final parsed = await widget.controller.parseWorkerUri(raw);
    if (!mounted) return;
    if (parsed == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.controller.lastError ?? 'Invalid VLESS URI'),
        ),
      );
      return;
    }
    setState(() {
      _workerAddressController.text = parsed.address;
      _workerPortController.text = parsed.port.toString();
      _workerHostController.text = parsed.host;
      _workerUuidController.text = parsed.uuid;
      _workerPathController.text = parsed.path;
      _workerFragment = parsed.fragment;
      _workerFingerprint = parsed.fingerprint;
      _vlessImportController.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.workerImportSuccess)),
    );
  }

  Future<void> _scanWarp() async {
    final res = await widget.controller.scanWarpEndpoints();
    if (!mounted) return;
    if (res != null && res.ok && res.bestEndpoint.isNotEmpty) {
      if (_warpEndpointController.text.trim().isEmpty) {
        setState(() {
          _warpEndpointController.text = res.bestEndpoint;
        });
      }
    }
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context);
    final updated = CoreSettingsModel(
      transport: _transport,
      dohUrl: _dohController.text.trim(),
      bypassIran: _bypassIran,
      customBypassDomains: _splitCsv(_domainsController.text),
      bypassApps: _splitCsv(_appsController.text),
      connectionMode: _connectionMode,
      warpEndpoint: _warpEndpointController.text.trim(),
      warpNoise: _warpNoise,
      worker: _buildWorkerConfig(),
      rawConfig: widget.controller.settings.rawConfig,
    );
    final ok = await widget.controller.saveSettings(updated);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok ? l10n.settingsSaved : (widget.controller.lastError ?? 'Error'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final ctrl = widget.controller;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: <Widget>[
        Text(
          l10n.settingsTitle,
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 16),

        // Appearance & Language
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.appearanceSection,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.themeModeLabel,
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 8),
              SegmentedButton<ThemeMode>(
                segments: <ButtonSegment<ThemeMode>>[
                  ButtonSegment<ThemeMode>(
                    value: ThemeMode.system,
                    label: Text(l10n.themeSystem),
                  ),
                  ButtonSegment<ThemeMode>(
                    value: ThemeMode.light,
                    label: Text(l10n.themeLight),
                  ),
                  ButtonSegment<ThemeMode>(
                    value: ThemeMode.dark,
                    label: Text(l10n.themeDark),
                  ),
                ],
                selected: <ThemeMode>{ctrl.themeMode},
                onSelectionChanged: (Set<ThemeMode> selection) {
                  ctrl.setThemeMode(selection.first);
                },
              ),
              const SizedBox(height: 16),
              Text(
                l10n.languageLabel,
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: <ButtonSegment<String>>[
                  ButtonSegment<String>(
                    value: 'fa',
                    label: Text(l10n.languagePersian),
                  ),
                  ButtonSegment<String>(
                    value: 'en',
                    label: Text(l10n.languageEnglish),
                  ),
                ],
                selected: <String>{ctrl.locale.languageCode},
                onSelectionChanged: (Set<String> selection) {
                  ctrl.setLocale(Locale(selection.first));
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // VPN Backend Connection Mode (Auto / Fastly / WARP / Worker)
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.backendModeSection,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <({String id, String label})>[
                  (id: 'auto', label: l10n.backendModeAuto),
                  (id: 'fastly', label: l10n.backendModeFastly),
                  (id: 'warp', label: l10n.backendModeWarp),
                  (id: 'worker', label: l10n.backendModeWorker),
                ].map((({String id, String label}) item) {
                  final active = ctrl.status.connectionMode == item.id;
                  return ChoiceChip(
                    label: Text(item.label),
                    selected: active,
                    onSelected: ctrl.busy
                        ? null
                        : (bool selected) async {
                            if (!selected) return;
                            setState(() => _connectionMode = item.id);
                            await ctrl.setBackendMode(item.id);
                          },
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Direct WARP Settings (Clean IP Scanner + UDP Noise)
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.warpSettingsSection,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.warpNoiseLabel),
                value: _warpNoise,
                onChanged: (bool value) => setState(() => _warpNoise = value),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _warpEndpointController,
                decoration: InputDecoration(
                  labelText: l10n.warpEndpointLabel,
                  hintText: '162.159.192.1:2408',
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed:
                        ctrl.scanningWarp || ctrl.busy ? null : _scanWarp,
                    icon: ctrl.scanningWarp
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.radar_rounded, size: 18),
                    label: Text(
                      ctrl.scanningWarp
                          ? l10n.warpScanningLabel
                          : l10n.warpScanAction,
                    ),
                  ),
                  if (ctrl.lastWarpScan != null)
                    Text(
                      ctrl.lastWarpScan!.ok
                          ? l10n.warpScanSuccess(
                              ctrl.lastWarpScan!.bestEndpoint,
                              ctrl.lastWarpScan!.bestLatencyMs,
                            )
                          : l10n.warpScanFailed,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: ctrl.lastWarpScan!.ok
                                ? scheme.primary
                                : scheme.error,
                          ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Cloudflare Worker / Pages (VLESS+WS+Fragment)
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.workerSettingsSection,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _vlessImportController,
                      decoration: InputDecoration(
                        labelText: l10n.workerImportUriLabel,
                        hintText: 'vless://uuid@clean-ip:443?...',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: ctrl.parsingWorkerUri || ctrl.busy
                        ? null
                        : _importVlessUri,
                    child: Text(l10n.workerImportAction),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _workerAddressController,
                      decoration: InputDecoration(
                        labelText: l10n.workerAddressLabel,
                        hintText: '104.16.132.229',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 1,
                    child: TextField(
                      controller: _workerPortController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: l10n.workerPortLabel,
                        hintText: '443',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _workerHostController,
                decoration: InputDecoration(
                  labelText: l10n.workerHostLabel,
                  hintText: 'my-worker.workers.dev',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _workerUuidController,
                obscureText: !_showWorkerUuid,
                enableSuggestions: false,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: l10n.workerUuidLabel,
                  hintText: 'xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx',
                  suffixIcon: IconButton(
                    onPressed: () =>
                        setState(() => _showWorkerUuid = !_showWorkerUuid),
                    icon: Icon(
                      _showWorkerUuid
                          ? Icons.visibility_off_rounded
                          : Icons.visibility_rounded,
                      size: 20,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _workerPathController,
                decoration: InputDecoration(
                  labelText: l10n.workerPathLabel,
                  hintText: '/?ed=2048',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _workerFragment,
                      decoration: InputDecoration(
                        labelText: l10n.workerFragmentLabel,
                      ),
                      items: const <DropdownMenuItem<String>>[
                        DropdownMenuItem<String>(
                          value: 'sni',
                          child: Text('sni'),
                        ),
                        DropdownMenuItem<String>(
                          value: 'record',
                          child: Text('record'),
                        ),
                        DropdownMenuItem<String>(
                          value: 'first-byte',
                          child: Text('first-byte'),
                        ),
                        DropdownMenuItem<String>(
                          value: 'off',
                          child: Text('off'),
                        ),
                      ],
                      onChanged: (String? value) {
                        if (value != null) {
                          setState(() => _workerFragment = value);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _workerFingerprint,
                      decoration: InputDecoration(
                        labelText: l10n.workerFingerprintLabel,
                      ),
                      items: const <DropdownMenuItem<String>>[
                        DropdownMenuItem<String>(
                          value: 'chrome',
                          child: Text('chrome'),
                        ),
                        DropdownMenuItem<String>(
                          value: 'firefox',
                          child: Text('firefox'),
                        ),
                        DropdownMenuItem<String>(
                          value: 'random',
                          child: Text('random'),
                        ),
                        DropdownMenuItem<String>(
                          value: 'go',
                          child: Text('go'),
                        ),
                      ],
                      onChanged: (String? value) {
                        if (value != null) {
                          setState(() => _workerFingerprint = value);
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: ctrl.busy ? null : _save,
                    icon: const Icon(Icons.save_rounded, size: 18),
                    label: Text(l10n.workerSaveAction),
                  ),
                  OutlinedButton.icon(
                    onPressed: ctrl.testingWorker || ctrl.busy
                        ? null
                        : () => ctrl.testWorker(config: _buildWorkerConfig()),
                    icon: ctrl.testingWorker
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.network_check_rounded, size: 18),
                    label: Text(
                      ctrl.testingWorker
                          ? l10n.workerTestingLabel
                          : l10n.workerTestAction,
                    ),
                  ),
                  if (ctrl.lastWorkerTest != null)
                    Text(
                      ctrl.lastWorkerTest!.ok
                          ? l10n.workerTestPassed(
                              ctrl.lastWorkerTest!.ms,
                              ctrl.lastWorkerTest!.colo.isNotEmpty
                                  ? ctrl.lastWorkerTest!.colo
                                  : 'CF',
                            )
                          : (ctrl.lastWorkerTest!.error.isNotEmpty
                              ? ctrl.lastWorkerTest!.error
                              : l10n.workerTestFailed),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: ctrl.lastWorkerTest!.ok
                                ? scheme.primary
                                : scheme.error,
                          ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Transport Protocol (HTTP/1.1, HTTP/2 & HTTP/3)
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.protocolSection,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<String>(
                  segments: <ButtonSegment<String>>[
                    ButtonSegment<String>(
                      value: 'auto',
                      label: Text(l10n.protocolAuto),
                    ),
                    ButtonSegment<String>(
                      value: 'h1',
                      label: Text(l10n.protocolH1),
                    ),
                    ButtonSegment<String>(
                      value: 'h2',
                      label: Text(l10n.protocolH2),
                    ),
                    ButtonSegment<String>(
                      value: 'h3',
                      label: Text(l10n.protocolH3),
                    ),
                  ],
                  selected: <String>{
                    const <String>{'auto', 'h1', 'h2', 'h3'}
                            .contains(_transport)
                        ? _transport
                        : 'auto',
                  },
                  onSelectionChanged: (Set<String> selection) {
                    setState(() => _transport = selection.first);
                  },
                ),
              ),
            ],
          ),
        ),
        if (ctrl.bridge.isDesktop ||
            ctrl.status.systemProxySupported ||
            ctrl.status.tunSupported) ...<Widget>[
          const SizedBox(height: 16),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  l10n.connectionModeSection,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: <ButtonSegment<String>>[
                    ButtonSegment<String>(
                      value: 'tun',
                      label: Text(l10n.modeTun),
                    ),
                    ButtonSegment<String>(
                      value: 'set',
                      label: Text(l10n.modeSystemProxy),
                    ),
                    ButtonSegment<String>(
                      value: 'clear',
                      label: Text(l10n.modeProxyOnly),
                    ),
                  ],
                  selected: <String>{
                    const <String>{'tun', 'set', 'clear'}
                            .contains(ctrl.status.systemProxy)
                        ? ctrl.status.systemProxy
                        : 'clear',
                  },
                  onSelectionChanged: ctrl.busy
                      ? null
                      : (Set<String> selection) async {
                          final res =
                              await ctrl.setConnectionMode(selection.first);
                          if (!context.mounted) return;
                          if (res is TunServiceCancelled) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(l10n.tunInstallCancelled)),
                            );
                          } else if (res is TunServiceFailed) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(res.error)),
                            );
                          }
                        },
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),

        // Encrypted DNS (DoH)
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.dnsSection,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _dohController,
                decoration: InputDecoration(
                  labelText: l10n.dohUrlLabel,
                  hintText: 'https://cloudflare-dns.com/dns-query',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: ctrl.busy ? null : ctrl.runDnsTest,
                    icon: const Icon(Icons.dns_rounded, size: 18),
                    label: Text(l10n.testDnsAction),
                  ),
                  const SizedBox(width: 12),
                  if (ctrl.lastDnsTest != null)
                    Expanded(
                      child: Text(
                        ctrl.lastDnsTest!.ok
                            ? '${l10n.dnsTestPassed} (${l10n.latencyMs(ctrl.lastDnsTest!.latencyMs)})'
                            : l10n.dnsTestFailed,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: ctrl.lastDnsTest!.ok
                                  ? scheme.primary
                                  : scheme.error,
                            ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Split Tunneling
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.splitTunnelSection,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.bypassIranianSites),
                value: _bypassIran,
                onChanged: (bool value) => setState(() => _bypassIran = value),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _domainsController,
                decoration: InputDecoration(
                  labelText: l10n.customBypassDomainsLabel,
                  hintText: 'example.ir, bank.ir',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _appsController,
                decoration: InputDecoration(
                  labelText: l10n.bypassAppsLabel,
                  hintText: 'ir.divar, com.sibche.aspardproject.app',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _routeTestController,
                      decoration: InputDecoration(
                        labelText: l10n.testRouteLabel,
                        hintText: 'example.ir',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: ctrl.busy
                        ? null
                        : () => ctrl.runRouteTest(_routeTestController.text),
                    child: Text(l10n.testRouteAction),
                  ),
                ],
              ),
              if (ctrl.lastRouteTest != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  '${ctrl.lastRouteTest!.target}: ${ctrl.lastRouteTest!.direct ? 'DIRECT' : 'VPN'} (${ctrl.lastRouteTest!.rule})',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.primary),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: ctrl.busy ? null : _save,
          icon: const Icon(Icons.save_rounded),
          label: Text(l10n.saveSettingsAction),
        ),
        const SizedBox(height: 16),
        // App Updates (GitHub Releases)
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    Icons.system_update_alt_rounded,
                    color: scheme.primary,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l10n.updateSection,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    l10n.currentVersionLabel(ctrl.currentVersion),
                    style: Theme.of(context)
                        .textTheme
                        .labelMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (ctrl.availableUpdate != null) ...<Widget>[
                Text(
                  l10n.updateAvailableTitle(ctrl.availableUpdate!.version),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppTheme.emeraldLight,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                if (ctrl.availableUpdate!.notes.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    ctrl.availableUpdate!.notes,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ] else
                Text(
                  l10n.upToDateLabel,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              if (ctrl.updateCheckError != null) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  ctrl.updateCheckError!,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.error),
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed: ctrl.checkingUpdate
                        ? null
                        : () => ctrl.checkForUpdates(silent: false),
                    icon: ctrl.checkingUpdate
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(
                      ctrl.checkingUpdate
                          ? l10n.checkingUpdateLabel
                          : l10n.checkUpdateAction,
                    ),
                  ),
                  if (ctrl.availableUpdate != null)
                    FilledButton.icon(
                      onPressed: ctrl.openAvailableUpdate,
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: Text(l10n.downloadUpdateAction),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
