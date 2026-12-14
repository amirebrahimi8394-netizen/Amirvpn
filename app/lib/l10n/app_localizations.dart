import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_fa.dart';

abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fa'),
  ];

  String get appTitle;
  String get navHome;
  String get navServers;
  String get navAccounts;
  String get navSettings;
  String get statusConnected;
  String get statusConnecting;
  String get statusDisconnected;
  String get statusReconnecting;
  String get statusError;
  String get connectAction;
  String get disconnectAction;
  String get activeServerLabel;
  String get autoBestServer;
  String get recommendedServer;
  String get exitIpLabel;
  String get protocolLabel;
  String get accountQuotaLabel;
  String get noAccountWarning;
  String get signInAction;
  String get testConnection;
  String get connectionTestPassed;
  String get connectionTestFailed;
  String get serversTitle;
  String get pingAllAction;
  String get pinging;
  String latencyMs(int ms);
  String get latencyUnavailable;
  String get serversEmpty;
  String get accountsTitle;
  String get accountsSubtitle;
  String get addAccountWebView;
  String get failoverHint;
  String get accountActiveBadge;
  String get accountEnabledLabel;
  String get accountActivateAction;
  String get accountRemoveAction;
  String get accountRemoveConfirmTitle;
  String accountRemoveConfirmBody(String email);
  String get cancelAction;
  String get confirmAction;
  String get webViewSignInTitle;
  String get webViewDesktopHint;
  String get oauthCallbackLabel;
  String get completeSignInAction;
  String get settingsTitle;
  String get appearanceSection;
  String get themeModeLabel;
  String get themeSystem;
  String get themeLight;
  String get themeDark;
  String get languageLabel;
  String get languagePersian;
  String get languageEnglish;
  String get protocolSection;
  String get protocolAuto;
  String get protocolH1;
  String get protocolH2;
  String get protocolH3;
  String get dnsSection;
  String get dohUrlLabel;
  String get testDnsAction;
  String get dnsTestPassed;
  String get dnsTestFailed;
  String get splitTunnelSection;
  String get bypassIranianSites;
  String get customBypassDomainsLabel;
  String get bypassAppsLabel;
  String get testRouteLabel;
  String get testRouteAction;
  String get saveSettingsAction;
  String get settingsSaved;
  String get refreshAction;
  String get coreOfflineBanner;
  String get trafficUpDown;
  String get moveUpAction;
  String get moveDownAction;
  String usedPercentLabel(String percent);
  String get connectionModeSection;
  String get modeTun;
  String get modeSystemProxy;
  String get modeProxyOnly;
  String get installEnableTunAction;
  String get tunStatusActive;
  String get tunStatusStarting;
  String get tunStatusOff;
  String get tunStatusNotInstalled;
  String get tunInstallCancelled;
  String get uploadLabel;
  String get downloadLabel;
  String get updateSection;
  String currentVersionLabel(String version);
  String updateAvailableTitle(String version);
  String get upToDateLabel;
  String get checkUpdateAction;
  String get checkingUpdateLabel;
  String get downloadUpdateAction;
  String get backendModeSection;
  String get backendModeAuto;
  String get backendModeFastly;
  String get backendModeWarp;
  String get backendModeWorker;
  String get activeBackendLabel;
  String get noAccountNotRequiredHint;
  String get warpSettingsSection;
  String get warpEndpointLabel;
  String get warpCurrentEndpointLabel;
  String get warpScanAction;
  String get warpScanningLabel;
  String warpScanSuccess(String endpoint, int ms);
  String get warpScanFailed;
  String get warpNoiseLabel;
  String get workerSettingsSection;
  String get workerImportUriLabel;
  String get workerImportAction;
  String get workerImportSuccess;
  String get workerAddressLabel;
  String get workerPortLabel;
  String get workerHostLabel;
  String get workerUuidLabel;
  String get workerPathLabel;
  String get workerFragmentLabel;
  String get workerFingerprintLabel;
  String get workerSaveAction;
  String get workerTestAction;
  String get workerTestingLabel;
  String get workerConfiguredBadge;
  String get workerNotConfiguredBadge;
  String get workerConfigureAction;
  String workerTestPassed(int ms, String colo);
  String get workerTestFailed;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'fa'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fa':
      return AppLocalizationsFa();
  }
  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale".',
  );
}
