import 'app_localizations.dart';

class AppLocalizationsFa extends AppLocalizations {
  AppLocalizationsFa([super.locale = 'fa']);

  @override
  String get appTitle => 'Amirvpn';
  @override
  String get navHome => 'خانه';
  @override
  String get navServers => 'سرورها';
  @override
  String get navAccounts => 'اکانت‌ها';
  @override
  String get navSettings => 'تنظیمات';
  @override
  String get statusConnected => 'متصل';
  @override
  String get statusConnecting => 'در حال اتصال...';
  @override
  String get statusDisconnected => 'قطع';
  @override
  String get statusReconnecting => 'در حال اتصال مجدد...';
  @override
  String get statusError => 'خطای اتصال';
  @override
  String get connectAction => 'اتصال';
  @override
  String get disconnectAction => 'قطع اتصال';
  @override
  String get activeServerLabel => 'سرور فعال';
  @override
  String get autoBestServer => 'خودکار (سریع‌ترین)';
  @override
  String get recommendedServer => 'پیشنهادی';
  @override
  String get exitIpLabel => 'IP خروجی';
  @override
  String get protocolLabel => 'پروتکل';
  @override
  String get accountQuotaLabel => 'سهمیه اکانت';
  @override
  String get noAccountWarning =>
      'هنوز اکانت فایرفاکسی اضافه نشده است. برای اتصال وارد شوید.';
  @override
  String get signInAction => 'ورود';
  @override
  String get testConnection => 'تست اتصال';
  @override
  String get connectionTestPassed => 'اتصال تایید شد';
  @override
  String get connectionTestFailed => 'تست اتصال ناموفق بود';
  @override
  String get serversTitle => 'کشورها و سرورها';
  @override
  String get pingAllAction => 'تست پینگ همه';
  @override
  String get pinging => 'در حال تست پینگ...';
  @override
  String latencyMs(int ms) => '$ms میلی‌ثانیه';
  @override
  String get latencyUnavailable => 'نامشخص';
  @override
  String get serversEmpty =>
      'لیست سرورها هنوز دریافت نشده است. متصل شوید یا بروزرسانی کنید.';
  @override
  String get accountsTitle => 'اکانت‌های فایرفاکس';
  @override
  String get accountsSubtitle =>
      'ورود امن با OAuth موزیلا. رمز عبور هرگز به‌صورت متن ساده ذخیره نمی‌شود.';
  @override
  String get addAccountWebView => 'ورود با فایرفاکس (WebView)';
  @override
  String get failoverHint =>
      'در صورت پر شدن سهمیه، اکانت‌ها به ترتیب اولویت به‌صورت خودکار تعویض می‌شوند.';
  @override
  String get accountActiveBadge => 'فعال';
  @override
  String get accountEnabledLabel => 'تعویض خودکار';
  @override
  String get accountActivateAction => 'انتخاب به‌عنوان فعال';
  @override
  String get accountRemoveAction => 'حذف';
  @override
  String get accountRemoveConfirmTitle => 'حذف اکانت';
  @override
  String accountRemoveConfirmBody(String email) =>
      'اکانت $email حذف و توکن OAuth محلی آن پاک شود؟';
  @override
  String get cancelAction => 'انصراف';
  @override
  String get confirmAction => 'تایید';
  @override
  String get webViewSignInTitle => 'ورود به اکانت فایرفاکس';
  @override
  String get webViewDesktopHint =>
      'ورود OAuth را در مرورگر انجام دهید یا آدرس/کد بازگشتی را در کادر زیر وارد کنید.';
  @override
  String get oauthCallbackLabel => 'آدرس یا کد بازگشتی OAuth';
  @override
  String get completeSignInAction => 'تکمیل ورود';
  @override
  String get settingsTitle => 'تنظیمات';
  @override
  String get appearanceSection => 'ظاهر و زبان';
  @override
  String get themeModeLabel => 'پوسته';
  @override
  String get themeSystem => 'سیستم';
  @override
  String get themeLight => 'روشن';
  @override
  String get themeDark => 'تیره';
  @override
  String get languageLabel => 'زبان برنامه';
  @override
  String get languagePersian => 'فارسی (راست‌به‌چپ)';
  @override
  String get languageEnglish => 'English (LTR)';
  @override
  String get protocolSection => 'پروتکل انتقال';
  @override
  String get protocolAuto => 'خودکار (پیشنهادی)';
  @override
  String get protocolH1 => 'HTTP/1.1 (پایدار)';
  @override
  String get protocolH2 => 'HTTP/2 (uTLS فایرفاکس)';
  @override
  String get protocolH3 => 'HTTP/3 (QUIC)';
  @override
  String get dnsSection => 'DNS رمزنگاری‌شده (DoH)';
  @override
  String get dohUrlLabel => 'آدرس سرور DoH';
  @override
  String get testDnsAction => 'تست DNS و بررسی نشت';
  @override
  String get dnsTestPassed => 'DNS امن تایید شد';
  @override
  String get dnsTestFailed => 'تست DNS ناموفق بود';
  @override
  String get splitTunnelSection => 'مسیریابی استثنا (Split Tunneling)';
  @override
  String get bypassIranianSites => 'استثنا کردن سایت‌های ایرانی (.ir و داخلی)';
  @override
  String get customBypassDomainsLabel =>
      'دامنه‌های استثنای دلخواه (جداشده با کاما)';
  @override
  String get bypassAppsLabel => 'اپلیکیشن‌های مستثنی‌شده اندروید (شناسه پکیج)';
  @override
  String get testRouteLabel => 'تست مسیر دامنه یا IP';
  @override
  String get testRouteAction => 'تست';
  @override
  String get saveSettingsAction => 'ذخیره تنظیمات';
  @override
  String get settingsSaved => 'تنظیمات ذخیره شد';
  @override
  String get refreshAction => 'بروزرسانی';
  @override
  String get coreOfflineBanner =>
      'هسته محلی VPN در دسترس نیست. تلاش مجدد برای اتصال...';
  @override
  String get trafficUpDown => 'ترافیک';
  @override
  String get moveUpAction => 'انتقال به بالا';
  @override
  String get moveDownAction => 'انتقال به پایین';
  @override
  String usedPercentLabel(String percent) => '$percent٪ مصرف‌شده';
  @override
  String get connectionModeSection => 'حالت اتصال دسکتاپ';
  @override
  String get modeTun => 'TUN کل سیستم';
  @override
  String get modeSystemProxy => 'پروکسی سیستم';
  @override
  String get modeProxyOnly => 'فقط پروکسی';
  @override
  String get installEnableTunAction => 'نصب و فعال‌سازی TUN';
  @override
  String get tunStatusActive => 'TUN فعال';
  @override
  String get tunStatusStarting => 'در حال راه‌اندازی TUN...';
  @override
  String get tunStatusOff => 'TUN خاموش';
  @override
  String get tunStatusNotInstalled => 'سرویس TUN نصب نیست';
  @override
  String get tunInstallCancelled => 'نصب سرویس TUN لغو شد';
  @override
  String get uploadLabel => 'ارسال';
  @override
  String get downloadLabel => 'دریافت';
  @override
  String get updateSection => 'بروزرسانی برنامه';
  @override
  String currentVersionLabel(String version) => 'نسخه فعلی: $version';
  @override
  String updateAvailableTitle(String version) =>
      'نسخه جدید $version منتشر شد';
  @override
  String get upToDateLabel => 'برنامه روی آخرین نسخه است.';
  @override
  String get checkUpdateAction => 'بررسی بروزرسانی';
  @override
  String get checkingUpdateLabel => 'در حال بررسی...';
  @override
  String get downloadUpdateAction => 'بروزرسانی و دانلود';
  @override
  String get backendModeSection => 'حالت اتصال';
  @override
  String get backendModeFastly => 'موزیلا (سریع‌ترین)';
  @override
  String get backendModeDnstt => 'تونل اضطراری DNS (DNSTT)';
  @override
  String get dnsttSettingsSection => 'تونل اضطراری DNS (DNSTT)';
  @override
  String get dnsttImportUriLabel => 'پیست کانفیگ یک‌خطی (dnstt://...)';
  @override
  String get dnsttImportAction => 'اعمال';
  @override
  String get dnsttImportSuccess =>
      'کانفیگ DNSTT تجزیه شد. برای اعمال نهایی ذخیره کنید.';
  @override
  String get dnsttDomainLabel => 'دامنه تونل (Domain)';
  @override
  String get dnsttPubkeyLabel => 'کلید عمومی (Public Key Hex)';
  @override
  String get dnsttTransportLabel => 'نوع انتقال DNS';
  @override
  String get dnsttResolverLabel => 'آدرس Resolver';
  @override
  String get dnsttScanAction => 'اسکن Resolver سالم';
  @override
  String get dnsttScanningLabel => 'در حال اسکن Resolver...';
  @override
  String dnsttScanSuccess(String resolver, int ms) =>
      'سریع‌ترین Resolver: $resolver ($ms میلی‌ثانیه)';
  @override
  String get dnsttScanFailed => 'Resolver سالمی پیدا نشد.';
  @override
  String get dnsttTestAction => 'تست تونل DNS';
  @override
  String get dnsttTestingLabel => 'در حال تست تونل DNS...';
  @override
  String dnsttTestPassed(int ms, String transport) =>
      'تونل DNS تایید شد ($ms میلی‌ثانیه · $transport)';
  @override
  String get dnsttTestFailed => 'تست تونل DNS ناموفق بود';
  @override
  String get dnsttConfiguredBadge => 'پیکربندی‌شده';
  @override
  String get dnsttNotConfiguredBadge => 'تنظیم‌نشده';
  @override
  String get dnsttConfigureAction => 'تنظیم DNSTT';
}
