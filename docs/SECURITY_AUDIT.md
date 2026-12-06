# گزارش ممیزی کیفیت و امنیت فاز ۱ — پروژه Amirvpn

- **تاریخ ممیزی:** ۱۴۰۵/۰۹/۱۵ (۲۰۲۶-۱۲-۰۶)
- **محدوده:** بررسی استاتیک و تطابق بین‌لایه‌ای کدهای `core/`، `app/`، `.github/`، `scripts/` و `docs/API_CONTRACT.md`
- **نتیجه نهایی (رای):** **تایید فاز ۱ (Phase 1 Approved)** — هیچ ایراد مسدودکننده (Blocker) در سطح قراردادها، امنیت توکن‌ها، ساختار بیلد یا مکانیزم‌های ضد نشت DNS یافت نشد.

---

## ۱. تطابق بین‌لایه‌ای (Cross-layer Contract Check)

### ۱.۱. قرارداد API محلی (`docs/API_CONTRACT.md` ↔ `core/` ↔ `app/`)
- **قفل Loopback و احراز هویت:**
  - `core/internal/service/dashboard.go` (خطوط ۹۰ و ۶۵۰) سرور محلی را منحصراً روی `127.0.0.1` بایند می‌کند و برای مسیرهای `/api/` هدر `X-Local-Token` را الزام می‌نماید.
  - `app/lib/core/api_client.dart` (خط ۶۳) هدر `X-Local-Token` را در تمامی درخواست‌ها ارسال می‌کند.
- **تطابق مسیرها و ساختار JSON:**
  - تمامی مسیرهای اصلی مورد استفاده در کلاینت Flutter (`/api/status`, `/api/power`, `/api/proxy/restart`, `/api/test`, `/api/app/exit`, `/api/locations`, `/api/locations/ping`, `/api/location`, `/api/accounts`, `/api/signin/browser`, `/api/accounts/{id}/activate`, `/api/accounts/{id}/enabled`, `/api/accounts/order`, `/api/settings`, `/api/routing`, `/api/routing/test`, `/api/dns/test`) با هندلرهای ثبت‌شده در `core/internal/service/dashboard.go` (خطوط ۲۰۹ تا ۲۵۶) منطبق هستند.

### ۱.۲. پل `gomobile` اندروید (`core/mobile/mobile.go` ↔ `AmirvpnVpnService.kt`)
- متدهای Exportشده در `core/mobile/mobile.go` با فراخوانی‌های Kotlin در `app/android/app/src/main/kotlin/com/amirvpn/app/AmirvpnVpnService.kt` تطابق کامل دارند:
  - `SetTimeZone` ↔ `mobile.Mobile.setTimeZone(...)` (خط ۴۲)
  - `Running` ↔ `mobile.Mobile.running()` (خطوط ۴۶ و ۱۲۷)
  - `Start` ↔ `mobile.Mobile.start(...)` (خط ۴۷)
  - `SetOn` ↔ `mobile.Mobile.setOn(...)` (خطوط ۹۶ و ۱۲۸)
  - `TunMTU` ↔ `mobile.Mobile.tunMTU()` (خط ۹۸)
  - `TunConfig` ↔ `mobile.Mobile.tunConfig(...)` (خط ۹۹)

### ۱.۳. پایپلاین CI/CD و اسکریپت‌ها (`.github/workflows/` و `scripts/` ↔ `core/` و `app/`)
- **مسیرهای Go:** ورکفلوها و اسکریپت‌ها به‌درستی به `core/cmd/amirvpn-core`، `core/cmd/amirvpn-tun` و `core/mobile` اشاره می‌کنند (وجود هر سه فایل `main.go` / `mobile.go` در مخزن تایید شد).
- **نسخه برنامه:** مقدار `version: 0.1.0+1` در `app/pubspec.yaml` (خط ۴) با منطق استخراج نسخه در `ci.yml` و `release.yml` همخوانی دارد.
- **امضای اندروید:** `app/android/app/build.gradle.kts` (خطوط ۹ تا ۲۶) مشخصات امضا را منحصراً از `android/key.properties` یا متغیرهای محیطی (`AMIRVPN_STORE_FILE`, `AMIRVPN_STORE_PASSWORD`, `AMIRVPN_KEY_ALIAS`, `AMIRVPN_KEY_PASSWORD`) می‌خواند. `release.yml` در تگ‌های `v*` وجود هر ۴ Secret را اجباری کرده و فایل‌های موقت `release.jks` و `key.properties` را در `if: always()` پاک‌سازی می‌کند.

---

## ۲. ممیزی امنیتی و ضد نشت DNS (DNS Leak)

- **عدم وجود کلید یا رمز عبور در مخزن:** با جستجوی کامل مخزن، هیچ فایل `.jks`، `.keystore`، `.p12` یا `key.properties` در مخزن وجود ندارد و همه آن‌ها در `.gitignore` (خطوط ۹ تا ۱۴) مسدود شده‌اند.
- **عدم افشای توکن در لاگ‌ها:** در `api_client.dart` و `dashboard.go` توکن محلی و رمزهای عبور در لاگ‌ها چاپ نمی‌شوند.
- **جلوگیری از DNS Leak در سه پلتفرم:**
  - **ویندوز:** ترکیب `tunstack` (با `tun.DNSModeHijack` در `core/internal/tunstack/tunstack.go`) و فیلترهای WFP در `core/internal/wfp/wfp_windows.go` (مسدودسازی پورت ۵۳ خارج از آداپتور TUN و پشتیبانی از `BlockIPv6`).
  - **لینوکس:** جداسازی جدول مسیریابی و هدایت DNS به داخل TUN (`core/internal/tunstack/options_linux.go` و سرویس `amirvpn-tun`).
  - **اندروید:** پیکربندی `VpnService.Builder` در `AmirvpnVpnService.kt` (مسیر `0.0.0.0/0`، تنظیم `addDnsServer(TUN_DNS)`، استثنای خود اپ با `addDisallowedApplication` و اجرای `Tun2Socks.start` با `hev-socks5-tunnel`).

---

## ۳. تفکیک شفاف تست‌های انجام‌شده و تست‌های نیازمند CI

مطابق محدودیت سیستم محلی (نبود Go SDK، Flutter SDK و Android SDK و ممنوعیت نصب SDK سنگین):

| نوع بررسی / تست | وضعیت | توضیح |
| :--- | :--- | :--- |
| تطابق قرارداد API محلی (`API_CONTRACT.md` / Go / Dart) | **انجام‌شده (استاتیک)** | تطابق کامل مسیرها، هدر `X-Local-Token` و بایند `127.0.0.1` تایید شد. |
| تطابق پل `gomobile` و `AmirvpnVpnService.kt` | **انجام‌شده (استاتیک)** | امضای تمام متدهای فراخوانی‌شده تایید شد. |
| بررسی فایل‌های Keystore و `.gitignore` | **انجام‌شده (استاتیک)** | هیچ فایل حساس یا رمز هاردکدشده‌ای یافت نشد. |
| بررسی مکانیزم‌های ضد نشت DNS (WFP / TUN / VpnService) | **انجام‌شده (استاتیک)** | ساختارهای `wfp_windows.go`، `tunstack.go` و `AmirvpnVpnService.kt` بررسی شدند. |
| `go vet ./...` و `go test ./...` و `go test -tags with_gvisor ./internal/tunstack/` | **آماده اجرا در GitHub Actions** | به‌دلیل نبود Go SDK محلی، در `ci.yml` اجرا می‌شود. |
| `flutter pub get`، `flutter analyze` و `flutter test` | **آماده اجرا در GitHub Actions** | به‌دلیل نبود Flutter SDK محلی، در `ci.yml` اجرا می‌شود. |
| بیلد نهایی `.exe`، `.apk` و `.tar.gz` | **آماده اجرا در GitHub Actions** | پس از پوش مخزن در `release.yml` اجرا می‌شود. |
