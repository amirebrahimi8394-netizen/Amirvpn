import 'package:flutter/material.dart';

import '../../core/vpn_controller.dart';
import '../../l10n/app_localizations.dart';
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
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: <Widget>[
          if (!controller.coreReachable)
            SurfaceCard(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                  Icon(Icons.person_add_alt_1_rounded, color: scheme.primary),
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
          const SizedBox(height: 12),
          Center(
            child: _PowerButton(
              isConnected: isConnected,
              isConnecting: isConnecting || controller.busy,
              label: isConnected ? l10n.disconnectAction : l10n.connectAction,
              onPressed: controller.busy ? null : controller.togglePower,
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Column(
              children: <Widget>[
                Text(
                  statusText,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isConnected
                            ? scheme.primary
                            : status.connectFailure.isNotEmpty
                                ? scheme.error
                                : scheme.onSurface,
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
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onOpenServers,
                  child: Row(
                    children: <Widget>[
                      CircleAvatar(
                        backgroundColor: scheme.primaryContainer,
                        foregroundColor: scheme.onPrimaryContainer,
                        child: const Icon(Icons.public_rounded),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              l10n.activeServerLabel,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              serverLabel,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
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
                        value: status.exit?.ipv4.isNotEmpty == true
                            ? status.exit!.ipv4
                            : '—',
                      ),
                    ),
                    Expanded(
                      child: _MetricTile(
                        label: l10n.protocolLabel,
                        value: (status.proxy?.transport ??
                                controller.settings.transport)
                            .toUpperCase(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    OutlinedButton.icon(
                      onPressed: controller.busy
                          ? null
                          : controller.runConnectionTest,
                      icon: const Icon(Icons.speed_rounded, size: 18),
                      label: Text(l10n.testConnection),
                    ),
                    const SizedBox(width: 12),
                    if (controller.lastConnectionTest != null)
                      Expanded(
                        child: Text(
                          controller.lastConnectionTest!.ok
                              ? '${l10n.connectionTestPassed} (${l10n.latencyMs(controller.lastConnectionTest!.latencyMs)})'
                              : l10n.connectionTestFailed,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(
                                color: controller.lastConnectionTest!.ok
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
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(Icons.shield_outlined, color: scheme.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        l10n.accountQuotaLabel,
                        style: Theme.of(context)
                            .textTheme
                            .titleSmall
                            ?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    if (activeAccount != null)
                      Text(
                        l10n.usedPercentLabel(
                          activeAccount.usedPercent.toStringAsFixed(0),
                        ),
                        style: Theme.of(context)
                            .textTheme
                            .labelLarge
                            ?.copyWith(color: scheme.primary),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    minHeight: 8,
                    value: activeAccount != null
                        ? (activeAccount.usedPercent / 100.0).clamp(0.0, 1.0)
                        : 0.0,
                    backgroundColor: scheme.surfaceContainerHighest,
                  ),
                ),
                const SizedBox(height: 8),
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
          ),
        ],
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
    final scheme = Theme.of(context).colorScheme;
    final ringColor = isConnected
        ? AppTheme.emeraldPrimary
        : isConnecting
            ? AppTheme.warningAmber
            : scheme.outline;

    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          width: 156,
          height: 156,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isConnected
                ? AppTheme.emeraldPrimary
                : scheme.surfaceContainerHighest,
            border: Border.all(color: ringColor, width: 4),
            boxShadow: isConnected
                ? <BoxShadow>[
                    BoxShadow(
                      color: AppTheme.emeraldPrimary.withAlpha(90),
                      blurRadius: 28,
                      spreadRadius: 4,
                    ),
                  ]
                : const <BoxShadow>[],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (isConnecting)
                SizedBox(
                  width: 36,
                  height: 36,
                  child: CircularProgressIndicator(
                    strokeWidth: 3,
                    color: isConnected ? Colors.white : scheme.primary,
                  ),
                )
              else
                Icon(
                  Icons.power_settings_new_rounded,
                  size: 48,
                  color: isConnected ? Colors.white : scheme.primary,
                ),
              const SizedBox(height: 8),
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isConnected ? Colors.white : scheme.onSurface,
                    ),
              ),
            ],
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
        const SizedBox(height: 2),
        Text(
          value,
          style: Theme.of(context)
              .textTheme
              .bodyLarge
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
