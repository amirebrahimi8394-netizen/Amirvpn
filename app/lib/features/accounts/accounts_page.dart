import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../core/vpn_controller.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import 'firefox_webview_signin_page.dart';

class AccountsPage extends StatelessWidget {
  const AccountsPage({
    super.key,
    required this.controller,
  });

  final VpnController controller;

  Future<void> _openWebViewSignIn(BuildContext context) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => FirefoxWebViewSignInPage(controller: controller),
      ),
    );
  }

  Future<void> _confirmRemove(
    BuildContext context,
    AccountItem account,
  ) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        title: Text(l10n.accountRemoveConfirmTitle),
        content: Text(l10n.accountRemoveConfirmBody(account.email)),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancelAction),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.confirmAction),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.removeAccount(account.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final accounts = controller.accounts;

    return RefreshIndicator(
      onRefresh: controller.refreshAccounts,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: <Widget>[
          Text(
            l10n.accountsTitle,
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            l10n.accountsSubtitle,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _openWebViewSignIn(context),
            icon: const Icon(Icons.login_rounded),
            label: Text(l10n.addAccountWebView),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.failoverHint,
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          for (int i = 0; i < accounts.length; i++)
            SurfaceCard(
              margin: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      CircleAvatar(
                        backgroundColor: accounts[i].active
                            ? scheme.primary
                            : scheme.surfaceContainerHighest,
                        foregroundColor: accounts[i].active
                            ? scheme.onPrimary
                            : scheme.onSurface,
                        child: Text('${i + 1}'),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              accounts[i].email.isNotEmpty
                                  ? accounts[i].email
                                  : accounts[i].name,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              l10n.usedPercentLabel(
                                accounts[i].usedPercent.toStringAsFixed(0),
                              ),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      if (accounts[i].active)
                        Chip(
                          label: Text(l10n.accountActiveBadge),
                          backgroundColor: scheme.primaryContainer,
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      minHeight: 6,
                      value: (accounts[i].usedPercent / 100.0).clamp(0.0, 1.0),
                      backgroundColor: scheme.surfaceContainerHighest,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(l10n.accountEnabledLabel),
                          Switch(
                            value: accounts[i].enabled,
                            onChanged: (bool val) =>
                                controller.setAccountEnabled(
                              accounts[i].id,
                              enabled: val,
                            ),
                          ),
                        ],
                      ),
                      if (!accounts[i].active)
                        OutlinedButton(
                          onPressed: () =>
                              controller.activateAccount(accounts[i].id),
                          child: Text(l10n.accountActivateAction),
                        ),
                      IconButton(
                        tooltip: l10n.moveUpAction,
                        onPressed: i > 0
                            ? () => controller.moveAccount(i, i - 1)
                            : null,
                        icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                      ),
                      IconButton(
                        tooltip: l10n.moveDownAction,
                        onPressed: i < accounts.length - 1
                            ? () => controller.moveAccount(i, i + 1)
                            : null,
                        icon:
                            const Icon(Icons.arrow_downward_rounded, size: 18),
                      ),
                      IconButton(
                        tooltip: l10n.accountRemoveAction,
                        onPressed: () => _confirmRemove(context, accounts[i]),
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: scheme.error,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
