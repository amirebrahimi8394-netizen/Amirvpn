import 'app_localizations.dart';

class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([super.locale = 'en']);

  @override
  String get appTitle => 'Amirvpn';
  @override
  String get navHome => 'Home';
  @override
  String get navServers => 'Servers';
  @override
  String get navAccounts => 'Accounts';
  @override
  String get navSettings => 'Settings';
  @override
  String get statusConnected => 'Connected';
  @override
  String get statusConnecting => 'Connecting...';
  @override
  String get statusDisconnected => 'Disconnected';
  @override
  String get statusReconnecting => 'Reconnecting...';
  @override
  String get statusError => 'Connection Error';
  @override
  String get connectAction => 'Connect';
  @override
  String get disconnectAction => 'Disconnect';
  @override
  String get activeServerLabel => 'Active Server';
  @override
  String get autoBestServer => 'Automatic (Fastest)';
  @override
  String get recommendedServer => 'Recommended';
  @override
  String get exitIpLabel => 'Exit IP';
  @override
  String get protocolLabel => 'Protocol';
  @override
  String get accountQuotaLabel => 'Account Quota';
  @override
  String get noAccountWarning =>
      'No Firefox account added yet. Sign in to connect.';
  @override
  String get signInAction => 'Sign in';
  @override
  String get testConnection => 'Test Connection';
  @override
  String get connectionTestPassed => 'Connection verified';
  @override
  String get connectionTestFailed => 'Connection test failed';
  @override
  String get serversTitle => 'Servers & Countries';
  @override
  String get pingAllAction => 'Ping All';
  @override
  String get pinging => 'Testing ping...';
  @override
  String latencyMs(int ms) => '$ms ms';
  @override
  String get latencyUnavailable => 'N/A';
  @override
  String get serversEmpty => 'No servers loaded yet. Connect or refresh.';
  @override
  String get accountsTitle => 'Firefox Accounts';
  @override
  String get accountsSubtitle =>
      'Sign in with Mozilla OAuth. Passwords are never stored in plain text.';
  @override
  String get addAccountWebView => 'Sign in with Firefox (WebView)';
  @override
  String get failoverHint =>
      'Accounts are tried in order when quota runs low.';
  @override
  String get accountActiveBadge => 'Active';
  @override
  String get accountEnabledLabel => 'Auto-Failover';
  @override
  String get accountActivateAction => 'Set Active';
  @override
  String get accountRemoveAction => 'Remove';
  @override
  String get accountRemoveConfirmTitle => 'Remove Account';
  @override
  String accountRemoveConfirmBody(String email) =>
      'Remove $email and clear its local OAuth token?';
  @override
  String get cancelAction => 'Cancel';
  @override
  String get confirmAction => 'Confirm';
  @override
  String get webViewSignInTitle => 'Firefox Sign-In';
  @override
  String get webViewDesktopHint =>
      'Complete OAuth sign-in in your browser or paste the callback code below.';
  @override
  String get oauthCallbackLabel => 'OAuth Callback URL or Code';
  @override
  String get completeSignInAction => 'Complete Sign-In';
  @override
  String get settingsTitle => 'Settings';
  @override
  String get appearanceSection => 'Appearance & Language';
  @override
  String get themeModeLabel => 'Theme';
  @override
  String get themeSystem => 'System';
  @override
  String get themeLight => 'Light';
  @override
  String get themeDark => 'Dark';
  @override
  String get languageLabel => 'Language';
  @override
  String get languagePersian => 'فارسی (RTL)';
  @override
  String get languageEnglish => 'English (LTR)';
  @override
  String get protocolSection => 'Transport Protocol';
  @override
  String get protocolAuto => 'Auto (Recommended)';
  @override
  String get protocolH1 => 'HTTP/1.1 (Stable)';
  @override
  String get protocolH2 => 'HTTP/2 (uTLS Firefox)';
  @override
  String get protocolH3 => 'HTTP/3 (QUIC)';
  @override
  String get dnsSection => 'Encrypted DNS (DoH)';
  @override
  String get dohUrlLabel => 'DoH Resolver URL';
  @override
  String get testDnsAction => 'Test DNS & Leak Check';
  @override
  String get dnsTestPassed => 'Secure DNS verified';
  @override
  String get dnsTestFailed => 'DNS test failed';
  @override
  String get splitTunnelSection => 'Split Tunneling';
  @override
  String get bypassIranianSites => 'Bypass Iranian sites (.ir & local)';
  @override
  String get customBypassDomainsLabel =>
      'Custom bypass domains (comma-separated)';
  @override
  String get bypassAppsLabel => 'Excluded Android apps (package IDs)';
  @override
  String get testRouteLabel => 'Test domain or IP route';
  @override
  String get testRouteAction => 'Test';
  @override
  String get saveSettingsAction => 'Save Settings';
  @override
  String get settingsSaved => 'Settings saved';
  @override
  String get refreshAction => 'Refresh';
  @override
  String get coreOfflineBanner =>
      'Local VPN core is offline. Retrying connection...';
  @override
  String get trafficUpDown => 'Traffic';
  @override
  String get moveUpAction => 'Move Up';
  @override
  String get moveDownAction => 'Move Down';
  @override
  String usedPercentLabel(String percent) => '$percent% used';
  @override
  String get connectionModeSection => 'Desktop Connection Mode';
  @override
  String get modeTun => 'System TUN';
  @override
  String get modeSystemProxy => 'System Proxy';
  @override
  String get modeProxyOnly => 'Proxy Only';
  @override
  String get installEnableTunAction => 'Install & Enable TUN';
  @override
  String get tunStatusActive => 'TUN Active';
  @override
  String get tunStatusStarting => 'TUN Starting...';
  @override
  String get tunStatusOff => 'TUN Off';
  @override
  String get tunStatusNotInstalled => 'TUN Not Installed';
  @override
  String get tunInstallCancelled => 'TUN installation cancelled';
  @override
  String get uploadLabel => 'Upload';
  @override
  String get downloadLabel => 'Download';
  @override
  String get updateSection => 'App Updates';
  @override
  String currentVersionLabel(String version) => 'Current version: $version';
  @override
  String updateAvailableTitle(String version) =>
      'Version $version is available';
  @override
  String get upToDateLabel => 'You are on the latest version.';
  @override
  String get checkUpdateAction => 'Check for Updates';
  @override
  String get checkingUpdateLabel => 'Checking...';
  @override
  String get downloadUpdateAction => 'Update & Download';
  @override
  String get backendModeSection => 'Connection Mode';
  @override
  String get backendModeAuto => 'Auto';
  @override
  String get backendModeFastly => 'Mozilla / Fastly';
  @override
  String get backendModeWarp => 'Direct WARP';
  @override
  String get backendModeWorker => 'Anti-Censorship Worker';
  @override
  String get activeBackendLabel => 'Active Engine';
  @override
  String get noAccountNotRequiredHint =>
      'No Firefox account required in this mode.';
  @override
  String get warpSettingsSection => 'Direct WARP (MASQUE + Noise)';
  @override
  String get warpEndpointLabel => 'Clean WARP Endpoint (optional IP:port)';
  @override
  String get warpCurrentEndpointLabel => 'Selected Endpoint';
  @override
  String get warpScanAction => 'Scan Clean IP';
  @override
  String get warpScanningLabel => 'Scanning clean IPs...';
  @override
  String warpScanSuccess(String endpoint, int ms) =>
      'Best IP: $endpoint ($ms ms)';
  @override
  String get warpScanFailed => 'No healthy WARP endpoint found.';
  @override
  String get warpNoiseLabel => 'Enable UDP Noise (Anti-DPI)';
  @override
  String get workerSettingsSection =>
      'Cloudflare Worker / Pages (VLESS+WS+Fragment)';
  @override
  String get workerImportUriLabel => 'Paste vless:// link for quick import';
  @override
  String get workerImportAction => 'Import';
  @override
  String get workerImportSuccess =>
      'VLESS link imported. Press Save to apply.';
  @override
  String get workerAddressLabel => 'Clean Cloudflare IP / Address';
  @override
  String get workerPortLabel => 'Port';
  @override
  String get workerHostLabel => 'Host / SNI (Worker or Pages domain)';
  @override
  String get workerUuidLabel => 'UUID';
  @override
  String get workerPathLabel => 'WebSocket Path';
  @override
  String get workerFragmentLabel => 'TLS Fragment';
  @override
  String get workerFingerprintLabel => 'uTLS Fingerprint';
  @override
  String get workerSaveAction => 'Save Worker';
  @override
  String get workerTestAction => 'Test Worker';
  @override
  String get workerTestingLabel => 'Testing Worker...';
  @override
  String get workerConfiguredBadge => 'Configured';
  @override
  String get workerNotConfiguredBadge => 'Not Configured';
  @override
  String get workerConfigureAction => 'Configure Worker';
  @override
  String workerTestPassed(int ms, String colo) =>
      'Worker OK ($ms ms · $colo)';
  @override
  String get workerTestFailed => 'Worker test failed';
}
