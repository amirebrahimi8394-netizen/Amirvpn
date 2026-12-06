import 'package:flutter/material.dart';

import '../../core/vpn_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';

class ServersPage extends StatelessWidget {
  const ServersPage({
    super.key,
    required this.controller,
  });

  final VpnController controller;

  Color _latencyColor(int? ms, ColorScheme scheme) {
    if (ms == null || ms <= 0) return scheme.onSurfaceVariant;
    if (ms < 120) return AppTheme.emeraldPrimary;
    if (ms < 250) return AppTheme.warningAmber;
    return AppTheme.dangerRed;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final selected = controller.status.selection;
    final locations = controller.locations;

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l10n.serversTitle,
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              FilledButton.icon(
                onPressed: controller.pinging ? null : controller.pingLocations,
                icon: controller.pinging
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.network_ping_rounded, size: 18),
                label: Text(
                  controller.pinging ? l10n.pinging : l10n.pingAllAction,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: controller.refreshLocations,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: <Widget>[
                SurfaceCard(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    children: <Widget>[
                      ListTile(
                        leading: Icon(Icons.bolt_rounded, color: scheme.primary),
                        title: Text(l10n.autoBestServer),
                        trailing: selected == 'fastest'
                            ? Icon(Icons.check_circle_rounded,
                                color: scheme.primary)
                            : null,
                        onTap: () => controller.selectLocation('fastest'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(Icons.auto_awesome_rounded,
                            color: scheme.secondary),
                        title: Text(l10n.recommendedServer),
                        trailing: selected.isEmpty
                            ? Icon(Icons.check_circle_rounded,
                                color: scheme.primary)
                            : null,
                        onTap: () => controller.selectLocation(''),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (locations.isEmpty)
                  SurfaceCard(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Text(
                          l10n.serversEmpty,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ),
                  )
                else
                  SurfaceCard(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      children: <Widget>[
                        for (int i = 0; i < locations.length; i++) ...<Widget>[
                          if (i > 0) const Divider(height: 1),
                          ListTile(
                            leading: CircleAvatar(
                              radius: 18,
                              backgroundColor: scheme.primaryContainer,
                              foregroundColor: scheme.onPrimaryContainer,
                              child: Text(
                                locations[i].countryCode,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            title: Text(
                              locations[i].countryName.isNotEmpty
                                  ? locations[i].countryName
                                  : locations[i].countryCode,
                            ),
                            subtitle: locations[i].cities.isNotEmpty
                                ? Text(
                                    locations[i].cities.take(3).join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  )
                                : null,
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Text(
                                  locations[i].latencyMs != null
                                      ? l10n.latencyMs(locations[i].latencyMs!)
                                      : l10n.latencyUnavailable,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelMedium
                                      ?.copyWith(
                                        color: _latencyColor(
                                          locations[i].latencyMs,
                                          scheme,
                                        ),
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                                const SizedBox(width: 8),
                                if (selected.toUpperCase() ==
                                    locations[i].countryCode)
                                  Icon(
                                    Icons.check_circle_rounded,
                                    color: scheme.primary,
                                  ),
                              ],
                            ),
                            onTap: () => controller
                                .selectLocation(locations[i].countryCode),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
