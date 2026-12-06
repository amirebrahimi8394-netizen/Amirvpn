# قرارداد API محلی و IPC — Amirvpn

این سند قرارداد رسمی ارتباط بین هسته Go (`core/`) و کلاینت Flutter (`app/`) در پلتفرم‌های Windows، Linux و Android است.

## ۱. حمل‌ونقل و امنیت (Transport & Auth)

- **آدرس شنود:** فقط روی Loopback (`127.0.0.1:<port>`، پیش‌فرض `127.0.0.1:19850` یا پورت پیکربندی‌شده در `config.json`).
- **احراز هویت اجباری:** تمام درخواست‌های API از کلاینت محلی باید هدر زیر را ارسال کنند:
  - `X-Local-Token: <hex-token>`
  - توکن در هر اجرای هسته به‌صورت تصادفی ۳۲ بایتی (64 کاراکتر hex) ساخته و با دسترسی صرفاً مالک کاربر (`securefile.WritePrivate`) در فایل `local-api.token` داخل پوشه داده ذخیره می‌شود.
- **نحوه اجرای هسته:**
  - **Windows / Linux:** کلاینت Flutter باینری `amirvpn-core -app -data <dataDir>` را اجرا می‌کند و از طریق `stdin` pipe چرخه حیات آن را نگه می‌دارد (بسته‌شدن اپ باعث خروج تمیز هسته می‌شود).
  - **Android:** هسته از طریق `gomobile` (`core.aar`، پکیج `mobile`) درون فرآیند سرویس VPN اجرا می‌شود (`mobile.Start(dataDir, on)`، `mobile.Stop()`، `mobile.DashboardAddress()`، `mobile.LocalToken()`، `mobile.SetTimeZone(name, offsetSeconds)`، `mobile.TunConfig()`).
- **امنیت توکن و رمز عبور:** رمز عبور کاربر هرگز به‌صورت متن ساده ذخیره یا لاگ نمی‌شود. لاگین اصلی از طریق WebView فایرفاکس (`OAuth`) انجام می‌شود و توکن‌ها فقط با دسترسی owner-only نگهداری می‌شوند.

## ۲. نقاط پایانی HTTP/JSON

تمام بدنه درخواست‌ها و پاسخ‌ها با `Content-Type: application/json; charset=utf-8` است.

### وضعیت و کنترل اتصال
| متد و مسیر | توضیح | بدنه / خروجی کلیدی |
| :--- | :--- | :--- |
| `GET /api/status` | وضعیت کامل هسته، پروکسی، سرور فعال، سهمیه، ترافیک، TUN و IP خروجی | `{ state, proxy, selection, active_account, accounts, exit, traffic, tun, version }` |
| `POST /api/power` | روشن یا خاموش کردن اتصال VPN | `{ "on": true \| false }` |
| `POST /api/proxy/restart` | ری‌استارت نشست اتصال فعلی | `{}` |
| `POST /api/test` | تست اتصال و بررسی IP خروجی | `{ ok, exit, latency_ms, error }` |
| `POST /api/app/exit` | خروج تمیز هسته و بازگردانی TUN/System Proxy | `{}` |

### سرورها، کشورها و پینگ
| متد و مسیر | توضیح | بدنه / خروجی کلیدی |
| :--- | :--- | :--- |
| `GET /api/locations` | لیست کشورها و شهرهای در دسترس سرورهای Fastly | `{ locations: [{ country_code, country_name, cities, latency_ms }] }` |
| `POST /api/locations/ping` | اجرای تست پینگ واقعی روی سرورها | `{ results: [{ country_code, latency_ms, ok }] }` |
| `POST /api/location` | انتخاب کشور مشخص یا حالت خودکار بهترین سرور (`fastest` / `recommended`) | `{ "country": "DE" \| "fastest" \| "" }` |

### مدیریت اکانت‌های فایرفاکس (چنداکانت + Failover خودکار)
| متد و مسیر | توضیح | بدنه / خروجی کلیدی |
| :--- | :--- | :--- |
| `GET /api/accounts` | لیست اکانت‌ها، وضعیت سهمیه (`usage`, `used_percent`) و اکانت فعال | `{ accounts: [...] }` |
| `POST /api/signin/browser` | تکمیل لاگین از طریق WebView (دریافت کد/نشست OAuth) | `{ ... }` |
| `POST /api/accounts/{id}/activate` | انتخاب دستی اکانت فعال | `{}` |
| `POST /api/accounts/{id}/enabled` | فعال/غیرفعال کردن اکانت در چرخه Failover | `{ "enabled": true \| false }` |
| `POST /api/accounts/order` | تعیین اولویت تعویض خودکار اکانت‌ها | `{ "order": ["id1", "id2"] }` |
| `DELETE /api/accounts/{id}` | حذف اکانت و پاک‌سازی توکن آن | `{}` |

### تنظیمات، Split Tunneling، پروتکل و DoH
| متد و مسیر | توضیح | بدنه / خروجی کلیدی |
| :--- | :--- | :--- |
| `GET /api/settings` | دریافت تنظیمات فعلی (`proxy.transport`: `h2`/`h3`/`h1`/`auto`، تنظیمات `dns`/DoH، `routing`، `tun`) | `{ ... }` |
| `PUT /api/settings` | ذخیره و اعمال تنظیمات جدید | `{ ... }` |
| `GET /api/routing` | قوانین فعلی Split Tunneling (لیست دامنه‌ها/IPهای استثنا مانند سایت‌های ایرانی و دلخواه) | `{ ... }` |
| `POST /api/routing/test` | تست این‌که یک دامنه/IP مستقیم می‌رود یا از VPN | `{ "target": "example.ir" }` |
| `POST /api/dns/test` | تست DNS و بررسی نبود نشت DNS (DoH / TUN) | `{ ok, resolver, latency_ms }` |
| `GET /api/tun/programs` | لیست برنامه‌های استثناشده روی TUN دسکتاپ | `{ programs: [...] }` |
| `GET /api/logs` | دریافت لاگ‌های اخیر (بدون هیچ توکن یا رمز عبور) | `{ lines: [...] }` |

## ۳. پل اندروید (`gomobile`)

کتابخانه `core.aar` (ساخته‌شده از `core/mobile`) توابع زیر را در اختیار لایه Kotlin (`VpnService`) قرار می‌دهد:
- `SetTimeZone(name string, offsetSeconds int32)`
- `Start(dataDir string, on bool) error`
- `Stop() error`
- `DashboardAddress() string`
- `LocalToken() string`
- `TunConfig() string` (تنظیمات YAML برای `hev-socks5-tunnel` شامل آدرس SOCKS5 محلی و DNS امن)
