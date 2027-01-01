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
  late String _dnsttTransport;
  late int _dnsttMtu;

  late final TextEditingController _dohController;
  late final TextEditingController _domainsController;
  late final TextEditingController _appsController;
  late final TextEditingController _routeTestController;
  late final TextEditingController _dnsttImportController;
  late final TextEditingController _dnsttDomainController;
  late final TextEditingController _dnsttPubkeyController;
  late final TextEditingController _dnsttResolverController;

  @override
  void initState() {
    super.initState();
    final s = widget.controller.settings;
    _transport = s.transport;
    _bypassIran = s.bypassIran;
    _connectionMode = s.connectionMode == 'dnstt' ? 'dnstt' : 'fastly';
    _dnsttTransport = s.dnstt.transport;
    _dnsttMtu = s.dnstt.mtu;
    _dohController = TextEditingController(text: s.dohUrl);
    _domainsController =
        TextEditingController(text: s.customBypassDomains.join(', '));
    _appsController = TextEditingController(text: s.bypassApps.join(', '));
    _routeTestController = TextEditingController();
    _dnsttImportController = TextEditingController();
    _dnsttDomainController = TextEditingController(text: s.dnstt.domain);
    _dnsttPubkeyController = TextEditingController(text: s.dnstt.pubkey);
    _dnsttResolverController = TextEditingController(text: s.dnstt.resolver);
  }

  @override
  void dispose() {
    _dohController.dispose();
    _domainsController.dispose();
    _appsController.dispose();
    _routeTestController.dispose();
    _dnsttImportController.dispose();
    _dnsttDomainController.dispose();
    _dnsttPubkeyController.dispose();
    _dnsttResolverController.dispose();
    super.dispose();
  }

  List<String> _splitCsv(String input) {
    return input
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  DnsttConfigModel _buildDnsttConfig() {
    return DnsttConfigModel(
      domain: _dnsttDomainController.text.trim(),
      pubkey: _dnsttPubkeyController.text.trim(),
      transport: _dnsttTransport,
      resolver: _dnsttResolverController.text.trim(),
      mtu: _dnsttMtu,
    );
  }

  Future<void> _importDnsttUri() async {
    final raw = _dnsttImportController.text.trim();
    if (raw.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final parsed = await widget.controller.parseDnsttUri(raw);
    if (!mounted) return;
    if (parsed == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(widget.controller.lastError ?? 'Invalid DNSTT URI'),
        ),
      );
      return;
    }
    setState(() {
      _dnsttDomainController.text = parsed.domain;
      _dnsttPubkeyController.text = parsed.pubkey;
      _dnsttTransport = parsed.transport;
      _dnsttResolverController.text = parsed.resolver;
      _dnsttMtu = parsed.mtu;
      _dnsttImportController.clear();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.dnsttImportSuccess)),
    );
  }

  Future<void> _scanDnstt() async {
    final res = await widget.controller.scanDnsttResolvers(
      domain: _dnsttDomainController.text.trim(),
    );
    if (!mounted) return;
    if (res != null && res.ok && res.bestResolver.isNotEmpty) {
      setState(() {
        _dnsttResolverController.text = res.bestResolver;
        _dnsttTransport = res.bestTransport;
      });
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
      dnstt: _buildDnsttConfig(),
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

        // Emergency DNS Tunnel (DNSTT) & Connection Mode
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                l10n.dnsttSettingsSection,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.backendModeSection,
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SegmentedButton<String>(
                  segments: <ButtonSegment<String>>[
                    ButtonSegment<String>(
                      value: 'fastly',
                      label: Text(l10n.backendModeFastly),
                    ),
                    ButtonSegment<String>(
                      value: 'dnstt',
                      label: Text(l10n.backendModeDnstt),
                    ),
                  ],
                  selected: <String>{
                    ctrl.status.connectionMode == 'dnstt' ? 'dnstt' : 'fastly',
                  },
                  onSelectionChanged: ctrl.busy
                      ? null
                      : (Set<String> selection) async {
                          final next = selection.first;
                          setState(() => _connectionMode = next);
                          await ctrl.setBackendMode(next);
                        },
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _dnsttImportController,
                      enableSuggestions: false,
                      autocorrect: false,
                      decoration: InputDecoration(
                        labelText: l10n.dnsttImportUriLabel,
                        hintText: 'dnstt://<pubkey>@t.example.com?transport=udp',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: ctrl.parsingDnsttUri || ctrl.busy
                        ? null
                        : _importDnsttUri,
                    child: Text(l10n.dnsttImportAction),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _dnsttDomainController,
                enableSuggestions: false,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: l10n.dnsttDomainLabel,
                  hintText: 't.example.com',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _dnsttPubkeyController,
                enableSuggestions: false,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: l10n.dnsttPubkeyLabel,
                  hintText: '64-hex public key',
                ),
              ),
              const SizedBox(height: 12),
              Text(
                l10n.dnsttTransportLabel,
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(value: 'udp', label: Text('UDP')),
                  ButtonSegment<String>(value: 'doh', label: Text('DoH')),
                  ButtonSegment<String>(value: 'dot', label: Text('DoT')),
                ],
                selected: <String>{
                  const <String>{'udp', 'doh', 'dot'}.contains(_dnsttTransport)
                      ? _dnsttTransport
                      : 'udp',
                },
                onSelectionChanged: (Set<String> selection) {
                  setState(() => _dnsttTransport = selection.first);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _dnsttResolverController,
                enableSuggestions: false,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: l10n.dnsttResolverLabel,
                  hintText: '8.8.8.8:53',
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  OutlinedButton.icon(
                    onPressed:
                        ctrl.scanningDnstt || ctrl.busy ? null : _scanDnstt,
                    icon: ctrl.scanningDnstt
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.radar_rounded, size: 18),
                    label: Text(
                      ctrl.scanningDnstt
                          ? l10n.dnsttScanningLabel
                          : l10n.dnsttScanAction,
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: ctrl.testingDnstt || ctrl.busy
                        ? null
                        : () => ctrl.testDnstt(config: _buildDnsttConfig()),
                    icon: ctrl.testingDnstt
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.network_check_rounded, size: 18),
                    label: Text(
                      ctrl.testingDnstt
                          ? l10n.dnsttTestingLabel
                          : l10n.dnsttTestAction,
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: ctrl.busy ? null : _save,
                    icon: const Icon(Icons.save_rounded, size: 18),
                    label: Text(l10n.saveSettingsAction),
                  ),
                ],
              ),
              if (ctrl.lastDnsttScan != null) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  ctrl.lastDnsttScan!.ok
                      ? l10n.dnsttScanSuccess(
                          ctrl.lastDnsttScan!.bestResolver,
                          ctrl.lastDnsttScan!.bestLatencyMs,
                        )
                      : l10n.dnsttScanFailed,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: ctrl.lastDnsttScan!.ok
                            ? scheme.primary
                            : scheme.error,
                      ),
                ),
              ],
              if (ctrl.lastDnsttTest != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  ctrl.lastDnsttTest!.ok
                      ? l10n.dnsttTestPassed(
                          ctrl.lastDnsttTest!.ms,
                          ctrl.lastDnsttTest!.transport.isNotEmpty
                              ? ctrl.lastDnsttTest!.transport.toUpperCase()
                              : _dnsttTransport.toUpperCase(),
                        )
                      : (ctrl.lastDnsttTest!.error.isNotEmpty
                          ? ctrl.lastDnsttTest!.error
                          : l10n.dnsttTestFailed),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: ctrl.lastDnsttTest!.ok
                            ? scheme.primary
                            : scheme.error,
                      ),
                ),
              ],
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
