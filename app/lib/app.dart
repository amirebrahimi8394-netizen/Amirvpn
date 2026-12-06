import 'package:flutter/material.dart';

import 'core/vpn_controller.dart';
import 'features/accounts/accounts_page.dart';
import 'features/home/home_page.dart';
import 'features/servers/servers_page.dart';
import 'features/settings/settings_page.dart';
import 'l10n/app_localizations.dart';
import 'theme/app_theme.dart';

class AmirvpnApp extends StatefulWidget {
  const AmirvpnApp({
    super.key,
    required this.controller,
  });

  final VpnController controller;

  @override
  State<AmirvpnApp> createState() => _AmirvpnAppState();
}

class _AmirvpnAppState extends State<AmirvpnApp> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (BuildContext context, _) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          onGenerateTitle: (BuildContext ctx) =>
              AppLocalizations.of(ctx).appTitle,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: widget.controller.themeMode,
          locale: widget.controller.locale,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: _MainShell(
            controller: widget.controller,
            selectedIndex: _selectedIndex,
            onSelectIndex: (int index) =>
                setState(() => _selectedIndex = index),
          ),
        );
      },
    );
  }
}

class _MainShell extends StatelessWidget {
  const _MainShell({
    required this.controller,
    required this.selectedIndex,
    required this.onSelectIndex,
  });

  final VpnController controller;
  final int selectedIndex;
  final ValueChanged<int> onSelectIndex;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isWide = MediaQuery.of(context).size.width >= 720;

    final pages = <Widget>[
      HomePage(
        controller: controller,
        onOpenServers: () => onSelectIndex(1),
        onOpenAccounts: () => onSelectIndex(2),
      ),
      ServersPage(controller: controller),
      AccountsPage(controller: controller),
      SettingsPage(controller: controller),
    ];

    final navItems = <({IconData icon, IconData selectedIcon, String label})>[
      (
        icon: Icons.shield_outlined,
        selectedIcon: Icons.shield_rounded,
        label: l10n.navHome,
      ),
      (
        icon: Icons.public_outlined,
        selectedIcon: Icons.public_rounded,
        label: l10n.navServers,
      ),
      (
        icon: Icons.manage_accounts_outlined,
        selectedIcon: Icons.manage_accounts_rounded,
        label: l10n.navAccounts,
      ),
      (
        icon: Icons.tune_outlined,
        selectedIcon: Icons.tune_rounded,
        label: l10n.navSettings,
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: <Widget>[
            Icon(
              Icons.verified_user_rounded,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Text(
              l10n.appTitle,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: l10n.refreshAction,
            onPressed: controller.refreshAll,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: isWide
          ? Row(
              children: <Widget>[
                NavigationRail(
                  selectedIndex: selectedIndex,
                  onDestinationSelected: onSelectIndex,
                  labelType: NavigationRailLabelType.all,
                  destinations: <NavigationRailDestination>[
                    for (final item in navItems)
                      NavigationRailDestination(
                        icon: Icon(item.icon),
                        selectedIcon: Icon(item.selectedIcon),
                        label: Text(item.label),
                      ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: IndexedStack(
                    index: selectedIndex,
                    children: pages,
                  ),
                ),
              ],
            )
          : IndexedStack(
              index: selectedIndex,
              children: pages,
            ),
      bottomNavigationBar: isWide
          ? null
          : NavigationBar(
              selectedIndex: selectedIndex,
              onDestinationSelected: onSelectIndex,
              destinations: <NavigationDestination>[
                for (final item in navItems)
                  NavigationDestination(
                    icon: Icon(item.icon),
                    selectedIcon: Icon(item.selectedIcon),
                    label: item.label,
                  ),
              ],
            ),
    );
  }
}
