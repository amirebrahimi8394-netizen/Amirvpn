import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/vpn_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/tun_service.dart';
import '../../theme/app_theme.dart';

class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.controller,
    required this.onOpenServers,
    required this.onOpenAccounts,
  });

  final VpnController controller;
  final VoidCallback onOpenServers;
  final VoidCallback onOpenAccounts;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final status = controller.status;
    final isConnected = status.isConnected;
    final isConnecting = status.isConnecting;

    final statusText = isConnected
        ? l10n.statusConnected
        : isConnecting
            ? l10n.statusConnecting
            : status.connectFailure.isNotEmpty
                ? l10n.statusError
                : l10n.statusDisconnected;

    final serverLabel = status.proxy?.countryName.isNotEmpty == true
        ? '${status.proxy!.countryName}${status.proxy!.cityName.isNotEmpty ? ' · ${status.proxy!.cityName}' : ''}'
        : status.selectionName.isNotEmpty
            ? status.selectionName
            : status.selection == 'fastest'
                ? l10n.autoBestServer
                : l10n.recommendedServer;

    final activeAccount = status.activeAccount;

    return RefreshIndicator(
      onRefresh: controller.refreshAll,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: <Widget>[
              if (controller.availableUpdate != null &&
                  !controller.updateDismissed)
                SurfaceCard(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.system_update_alt_rounded,
                        color: AppTheme.emeraldLight,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l10n.updateAvailableTitle(
                            controller.availableUpdate!.version,
                          ),
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: controller.openAvailableUpdate,
                        child: Text(l10n.downloadUpdateAction),
                      ),
                      IconButton(
                        onPressed: controller.dismissUpdateBanner,
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ],
                  ),
                ),
              if (!controller.coreReachable)
                SurfaceCard(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: <Widget>[
                      const Icon(
                        Icons.cloud_off_rounded,
                        color: AppTheme.warningAmber,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l10n.coreOfflineBanner,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                ),
              if (controller.coreReachable &&
                  status.accountCount == 0 &&
                  activeAccount == null)
                SurfaceCard(
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    children: <Widget>[
                      Icon(Icons.person_add_alt_1_rounded,
                          color: scheme.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l10n.noAccountWarning,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: onOpenAccounts,
                        child: Text(l10n.signInAction),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Center(
                child: _PowerButton(
                  isConnected: isConnected,
                  isConnecting: isConnecting || controller.busy,
                  label:
                      isConnected ? l10n.disconnectAction : l10n.connectAction,
                  onPressed: controller.busy ? null : controller.togglePower,
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: Column(
                  children: <Widget>[
                    Text(
                      statusText,
                      style:
                          Theme.of(context).textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: isConnected
                                    ? (isDark
                                        ? AppTheme.cyanNeon
                                        : AppTheme.emeraldDark)
                                    : status.connectFailure.isNotEmpty
                                        ? scheme.error
                                        : scheme.onSurface,
                                shadows: isConnected && isDark
                                    ? <Shadow>[
                                        Shadow(
                                          color: AppTheme.cyanNeon
                                              .withAlpha(150),
                                          blurRadius: 18,
                                        ),
                                      ]
                                    : null,
                              ),
                    ),
                    if (status.connectFailure.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 4),
                      Text(
                        status.connectFailure,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: scheme.error),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _ActiveServerCard(
                controller: controller,
                status: status,
                serverLabel: serverLabel,
                onOpenServers: onOpenServers,
              ),
              if (controller.bridge.isDesktop ||
                  status.systemProxySupported ||
                  status.tunSupported) ...<Widget>[
                const SizedBox(height: 16),
                _DesktopConnectionModeCard(
                  controller: controller,
                  status: status,
                ),
              ],
              const SizedBox(height: 16),
              _AccountQuotaCard(activeAccount: activeAccount),
            ],
          ),
        ),
      ),
    );
  }
}

class _PowerButton extends StatelessWidget {
  const _PowerButton({
    required this.isConnected,
    required this.isConnecting,
    required this.label,
    required this.onPressed,
  });

  final bool isConnected;
  final bool isConnecting;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          width: 170,
          height: 170,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: isConnected
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Color(0xFF60A5FA),
                      AppTheme.cyanNeon,
                      AppTheme.emeraldLight,
                    ],
                  )
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      isConnecting
                          ? AppTheme.warningAmber
                          : Colors.white.withAlpha(isDark ? 65 : 180),
                      isConnecting
                          ? AppTheme.goldAccent
                          : scheme.outline.withAlpha(140),
                    ],
                  ),
            boxShadow: isConnected
                ? <BoxShadow>[
                    BoxShadow(
                      color: AppTheme.cyanNeon.withAlpha(115),
                      blurRadius: 34,
                      spreadRadius: 3,
                    ),
                    BoxShadow(
                      color: AppTheme.emeraldPrimary.withAlpha(90),
                      blurRadius: 52,
                      spreadRadius: 6,
                    ),
                  ]
                : <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withAlpha(isDark ? 95 : 22),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
          ),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: isConnected
                  ? const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: <Color>[
                        Color(0xFF2563EB),
                        Color(0xFF0891B2),
                        Color(0xFF06B6D4),
                      ],
                    )
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isDark
                          ? const <Color>[
                              Color(0xFF152542),
                              Color(0xFF0D182C),
                            ]
                          : const <Color>[
                              Color(0xFFFFFFFF),
                              Color(0xFFE7F5EF),
                            ],
                    ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                if (isConnecting)
                  SizedBox(
                    width: 38,
                    height: 38,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: isConnected ? Colors.white : scheme.primary,
                    ),
                  )
                else
                  Icon(
                    Icons.power_settings_new_rounded,
                    size: 46,
                    color: isConnected
                        ? Colors.white
                        : (isDark ? AppTheme.cyanNeon : AppTheme.emeraldDark),
                  ),
                const SizedBox(height: 8),
                Text(
                  label,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isConnected ? Colors.white : scheme.onSurface,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveServerCard extends StatelessWidget {
  const _ActiveServerCard({
    required this.controller,
    required this.status,
    required this.serverLabel,
    required this.onOpenServers,
  });

  final VpnController controller;
  final VpnStatus status;
  final String serverLabel;
  final VoidCallback onOpenServers;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final exitIp =
        status.exit?.ipv4.isNotEmpty == true ? status.exit!.ipv4 : '—';
    final protocol =
        (status.proxy?.transport ?? controller.settings.transport).toUpperCase();
    final downloadText = status.traffic != null
        ? _formatTraffic(
            status.traffic!.receivedBytes,
            status.traffic!.downloadRate,
          )
        : '—';
    final uploadText = status.traffic != null
        ? _formatTraffic(
            status.traffic!.sentBytes,
            status.traffic!.uploadRate,
          )
        : '—';

    final testButton = _GlowingCyanButton(
      label: l10n.testConnection,
      icon: Icons.speed_rounded,
      onPressed: controller.busy ? null : controller.runConnectionTest,
    );

    final testResultWidget = controller.lastConnectionTest != null
        ? Text(
            controller.lastConnectionTest!.ok
                ? '${l10n.connectionTestPassed} (${l10n.latencyMs(controller.lastConnectionTest!.latencyMs)})'
                : l10n.connectionTestFailed,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: controller.lastConnectionTest!.ok
                      ? (isDark ? AppTheme.cyanNeon : AppTheme.emeraldDark)
                      : scheme.error,
                ),
          )
        : null;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final wide = constraints.maxWidth >= 560;
        return SurfaceCard(
          padding: const EdgeInsets.all(20),
          child: wide
              ? Column(
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        // Start column: Exit IP + Download
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              _MetricTile(
                                label: l10n.exitIpLabel,
                                value: exitIp,
                              ),
                              const SizedBox(height: 14),
                              _MetricTile(
                                label: l10n.downloadLabel,
                                value: downloadText,
                              ),
                            ],
                          ),
                        ),
                        // Middle column: Protocol + Upload
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              _MetricTile(
                                label: l10n.protocolLabel,
                                value: protocol,
                              ),
                              const SizedBox(height: 14),
                              _MetricTile(
                                label: l10n.uploadLabel,
                                value: uploadText,
                              ),
                            ],
                          ),
                        ),
                        // End column: Active server selector
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: onOpenServers,
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Row(
                                children: <Widget>[
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AppTheme.cyanAccent.withAlpha(42),
                                      border: Border.all(
                                        color: AppTheme.cyanNeon.withAlpha(140),
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.public_rounded,
                                      color: AppTheme.cyanNeon,
                                      size: 22,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: <Widget>[
                                        Text(
                                          l10n.activeServerLabel,
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: scheme.onSurfaceVariant,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          serverLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: isDark
                                                    ? AppTheme.emeraldLight
                                                    : AppTheme.emeraldDeep,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: <Widget>[
                        testButton,
                        if (testResultWidget != null) ...<Widget>[
                          const SizedBox(width: 14),
                          Expanded(child: testResultWidget),
                        ],
                      ],
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: onOpenServers,
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppTheme.cyanAccent.withAlpha(42),
                              border: Border.all(
                                color: AppTheme.cyanNeon.withAlpha(140),
                              ),
                            ),
                            child: const Icon(
                              Icons.public_rounded,
                              color: AppTheme.cyanNeon,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  l10n.activeServerLabel,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(
                                          color: scheme.onSurfaceVariant),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  serverLabel,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: isDark
                                            ? AppTheme.emeraldLight
                                            : AppTheme.emeraldDeep,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                    ),
                    const Divider(height: 24),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: _MetricTile(
                            label: l10n.exitIpLabel,
                            value: exitIp,
                          ),
                        ),
                        Expanded(
                          child: _MetricTile(
                            label: l10n.protocolLabel,
                            value: protocol,
                          ),
                        ),
                      ],
                    ),
                    if (status.traffic != null) ...<Widget>[
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _MetricTile(
                              label: l10n.downloadLabel,
                              value: downloadText,
                            ),
                          ),
                          Expanded(
                            child: _MetricTile(
                              label: l10n.uploadLabel,
                              value: uploadText,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        testButton,
                        if (testResultWidget != null) testResultWidget,
                      ],
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _GlowingCyanButton extends StatelessWidget {
  const _GlowingCyanButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: <Color>[AppTheme.cyanAccent, Color(0xFF0284C7)],
        ),
        boxShadow: isDark && onPressed != null
            ? <BoxShadow>[
                BoxShadow(
                  color: AppTheme.cyanNeon.withAlpha(110),
                  blurRadius: 18,
                  spreadRadius: 1,
                ),
              ]
            : const <BoxShadow>[],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(icon, size: 18, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: Theme.of(context)
              .textTheme
              .labelSmall
              ?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: Theme.of(context)
              .textTheme
              .bodyLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _DesktopConnectionModeCard extends StatelessWidget {
  const _DesktopConnectionModeCard({
    required this.controller,
    required this.status,
  });

  final VpnController controller;
  final VpnStatus status;

  Future<void> _selectMode(BuildContext context, String mode) async {
    final l10n = AppLocalizations.of(context);
    final result = await controller.setConnectionMode(mode);
    if (!context.mounted) return;
    if (result is TunServiceCancelled) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.tunInstallCancelled)),
      );
    } else if (result is TunServiceFailed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.error)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentMode =
        const <String>{'tun', 'set', 'clear'}.contains(status.systemProxy)
            ? status.systemProxy
            : 'clear';
    final tun = status.tun;
    final tunLabel = !tun.installed
        ? l10n.tunStatusNotInstalled
        : tun.isOn
            ? l10n.tunStatusActive
            : tun.isStarting
                ? l10n.tunStatusStarting
                : l10n.tunStatusOff;
    final tunColor = tun.isOn
        ? AppTheme.emeraldLight
        : tun.hasError
            ? scheme.error
            : scheme.onSurfaceVariant;

    return SurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.lan_outlined, color: scheme.onSurfaceVariant, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.connectionModeSection,
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                tunLabel,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: tunColor,
                      fontWeight: FontWeight.w700,
                      shadows: tun.isOn && isDark
                          ? <Shadow>[
                              Shadow(
                                color: AppTheme.emeraldPrimary.withAlpha(140),
                                blurRadius: 12,
                              ),
                            ]
                          : null,
                    ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              _ModeCapsuleBar(
                currentMode: currentMode,
                enabled: !controller.busy,
                tunLabel: l10n.modeTun,
                proxyLabel: l10n.modeSystemProxy,
                clearLabel: l10n.modeProxyOnly,
                onSelect: (String mode) => _selectMode(context, mode),
              ),
              if (!tun.installed)
                FilledButton.icon(
                  onPressed: controller.busy
                      ? null
                      : () => _selectMode(context, 'tun'),
                  icon: const Icon(Icons.security_rounded, size: 18),
                  label: Text(l10n.installEnableTunAction),
                ),
            ],
          ),
          if (tun.hasError && tun.message.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              tun.message,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: scheme.error),
            ),
          ],
          if (controller.tunInstallError != null &&
              controller.tunInstallError!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              controller.tunInstallError!,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: scheme.error),
            ),
          ],
        ],
      ),
    );
  }
}

class _ModeCapsuleBar extends StatelessWidget {
  const _ModeCapsuleBar({
    required this.currentMode,
    required this.enabled,
    required this.tunLabel,
    required this.proxyLabel,
    required this.clearLabel,
    required this.onSelect,
  });

  final String currentMode;
  final bool enabled;
  final String tunLabel;
  final String proxyLabel;
  final String clearLabel;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final items = <({String id, String label})>[
      (id: 'tun', label: tunLabel),
      (id: 'set', label: proxyLabel),
      (id: 'clear', label: clearLabel),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF0A1426).withAlpha(190)
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: isDark ? Colors.white.withAlpha(32) : scheme.outlineVariant,
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final item in items)
              _ModeCapsuleOption(
                label: item.label,
                selected: currentMode == item.id,
                isTun: item.id == 'tun',
                onTap: enabled ? () => onSelect(item.id) : null,
              ),
          ],
        ),
      ),
    );
  }
}

class _ModeCapsuleOption extends StatelessWidget {
  const _ModeCapsuleOption({
    required this.label,
    required this.selected,
    required this.isTun,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isTun;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: selected
                ? LinearGradient(
                    colors: isTun
                        ? const <Color>[
                            AppTheme.emeraldPrimary,
                            AppTheme.emeraldDark,
                          ]
                        : const <Color>[
                            AppTheme.cyanAccent,
                            Color(0xFF0284C7),
                          ],
                  )
                : null,
            boxShadow: selected && isDark
                ? <BoxShadow>[
                    BoxShadow(
                      color: (isTun
                              ? AppTheme.emeraldPrimary
                              : AppTheme.cyanAccent)
                          .withAlpha(110),
                      blurRadius: 14,
                    ),
                  ]
                : const <BoxShadow>[],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (selected && isTun) ...<Widget>[
                const Icon(Icons.check_rounded, size: 16, color: Colors.white),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? Colors.white : scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountQuotaCard extends StatelessWidget {
  const _AccountQuotaCard({required this.activeAccount});

  final AccountItem? activeAccount;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final progress = activeAccount != null
        ? (activeAccount!.usedPercent / 100.0).clamp(0.0, 1.0)
        : 0.0;

    return SurfaceCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.shield_outlined,
                  color: scheme.onSurfaceVariant, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.accountQuotaLabel,
                  style: Theme.of(context)
                      .textTheme
                      .titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (activeAccount != null)
                Text(
                  l10n.usedPercentLabel(
                    activeAccount!.usedPercent.toStringAsFixed(0),
                  ),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            height: 8,
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              gradient: LinearGradient(
                colors: <Color>[
                  AppTheme.goldAccent.withAlpha(isDark ? 190 : 140),
                  const Color(0xFFEAB308).withAlpha(isDark ? 185 : 135),
                  AppTheme.emeraldLight.withAlpha(isDark ? 185 : 145),
                ],
              ),
              boxShadow: isDark
                  ? <BoxShadow>[
                      BoxShadow(
                        color: AppTheme.goldAccent.withAlpha(65),
                        blurRadius: 10,
                      ),
                    ]
                  : const <BoxShadow>[],
            ),
            child: progress > 0
                ? FractionallySizedBox(
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: progress,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        gradient: const LinearGradient(
                          colors: <Color>[
                            AppTheme.emeraldLight,
                            AppTheme.cyanNeon,
                          ],
                        ),
                      ),
                    ),
                  )
                : null,
          ),
          const SizedBox(height: 10),
          Text(
            activeAccount?.email.isNotEmpty == true
                ? activeAccount!.email
                : l10n.noAccountWarning,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

String _formatTraffic(int totalBytes, int rateBytesPerSec) {
  final total = _formatBytes(totalBytes);
  if (rateBytesPerSec > 0) {
    return '$total (${_formatBytes(rateBytesPerSec)}/s)';
  }
  return total;
}

String _formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = <String>['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  final formatted = value >= 100 || unitIndex == 0
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return '$formatted ${units[unitIndex]}';
}
