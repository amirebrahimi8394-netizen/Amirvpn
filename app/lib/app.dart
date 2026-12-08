import 'dart:ui';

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

class _NavItem {
  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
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
        onOpenSettings: () => onSelectIndex(3),
      ),
      ServersPage(controller: controller),
      AccountsPage(controller: controller),
      SettingsPage(controller: controller),
    ];

    final navItems = <_NavItem>[
      _NavItem(
        icon: Icons.shield_outlined,
        selectedIcon: Icons.shield_rounded,
        label: l10n.navHome,
      ),
      _NavItem(
        icon: Icons.public_outlined,
        selectedIcon: Icons.public_rounded,
        label: l10n.navServers,
      ),
      _NavItem(
        icon: Icons.manage_accounts_outlined,
        selectedIcon: Icons.manage_accounts_rounded,
        label: l10n.navAccounts,
      ),
      _NavItem(
        icon: Icons.tune_outlined,
        selectedIcon: Icons.tune_rounded,
        label: l10n.navSettings,
      ),
    ];

    if (isWide) {
      return AmbientBackground(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Row(
            children: <Widget>[
              _GlassSidebar(
                title: l10n.appTitle,
                items: navItems,
                selectedIndex: selectedIndex,
                onSelect: onSelectIndex,
              ),
              Expanded(
                child: Column(
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: <Widget>[
                          IconButton(
                            tooltip: l10n.refreshAction,
                            onPressed: controller.refreshAll,
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: IndexedStack(
                        index: selectedIndex,
                        children: pages,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return AmbientBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Row(
            children: <Widget>[
              const Icon(
                Icons.verified_user_rounded,
                color: AppTheme.emeraldLight,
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
        body: IndexedStack(
          index: selectedIndex,
          children: pages,
        ),
        bottomNavigationBar: NavigationBar(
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
      ),
    );
  }
}

class _GlassSidebar extends StatelessWidget {
  const _GlassSidebar({
    required this.title,
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
  });

  final String title;
  final List<_NavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final panelColor = isDark
        ? const Color(0xFF0C182D).withAlpha(196)
        : scheme.surface.withAlpha(225);
    final borderColor = isDark
        ? Colors.white.withAlpha(32)
        : scheme.outlineVariant;

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          width: 112,
          decoration: BoxDecoration(
            color: panelColor,
            border: BorderDirectional(
              end: BorderSide(color: borderColor, width: 1),
            ),
          ),
          child: SafeArea(
            child: Column(
              children: <Widget>[
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      const Icon(
                        Icons.verified_user_rounded,
                        size: 20,
                        color: AppTheme.emeraldLight,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          title,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                for (int i = 0; i < items.length; i++)
                  _SidebarNavButton(
                    item: items[i],
                    selected: i == selectedIndex,
                    onTap: () => onSelect(i),
                  ),
                const Spacer(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarNavButton extends StatelessWidget {
  const _SidebarNavButton({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: selected
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: isDark
                          ? <Color>[
                              AppTheme.goldAccent.withAlpha(115),
                              AppTheme.emeraldPrimary.withAlpha(95),
                            ]
                          : <Color>[
                              AppTheme.emeraldSoft,
                              AppTheme.cyanAccent.withAlpha(55),
                            ],
                    )
                  : null,
              border: selected
                  ? Border.all(
                      color: isDark
                          ? AppTheme.emeraldLight.withAlpha(140)
                          : AppTheme.emeraldDark.withAlpha(80),
                    )
                  : null,
              boxShadow: selected && isDark
                  ? <BoxShadow>[
                      BoxShadow(
                        color: AppTheme.emeraldPrimary.withAlpha(75),
                        blurRadius: 16,
                      ),
                    ]
                  : const <BoxShadow>[],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  selected ? item.selectedIcon : item.icon,
                  size: 22,
                  color: selected
                      ? (isDark ? Colors.white : AppTheme.emeraldDeep)
                      : scheme.onSurfaceVariant,
                ),
                const SizedBox(height: 5),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected
                            ? (isDark ? Colors.white : AppTheme.emeraldDeep)
                            : scheme.onSurfaceVariant,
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
