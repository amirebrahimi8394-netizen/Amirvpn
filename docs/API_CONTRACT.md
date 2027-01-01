# قرارداد API محلی و IPC — Amirvpn

این سند قرارداد دقیق و منطبق با پیاده‌سازی واقعی هسته Go (`core/`) و کلاینت Flutter (`app/`) در پلتفرم‌های Windows، Linux و Android است.

## ۱. اجرا، مسیر باینری و احراز هویت (Lifecycle & Auth)

- **مسیر باینری در دسکتاپ:**
  - **Windows:** اسکریپت بیلد (`scripts/build-windows.ps1`) باینری هسته را در `core/amirvpn-core.exe` (نسبت به پوشه `amirvpn.exe`) قرار می‌دهد؛ کلاینت باید هر دو مسیر `core/amirvpn-core.exe` و `amirvpn-core.exe` (کنار فایل اجرایی) را بررسی کند.
  - **Linux:** هر دو مسیر `core/amirvpn-core` و `amirvpn-core` بررسی شوند.
- **فلگ‌های خط فرمان (`core/cmd/amirvpn-core/main.go`):**
  - اجرای دسکتاپ: `amirvpn-core -app -data-dir <dataDir>` (فلگ دقیق `-data-dir` است، نه `-data`).
  - چرخه حیات: هسته در حالت `-app` بدون آیکون tray اجرا می‌شود و با `POST /api/app/exit` یا بسته‌شدن `stdin` pipe کلاینت به‌صورت تمیز خارج می‌شود.
- **آدرس و پورت داشبورد (`core/internal/config/config.go`):**
  - پیش‌فرض: `127.0.0.1:10820` (`DefaultDashboardListen`).
  - در صورت تغییر پورت توسط کاربر، مقدار واقعی از کلید `dashboard.listen` در فایل `<dataDir>/config.json` خوانده می‌شود (در صورت نبود، fallback به `127.0.0.1:10820`).
  - **Android (`gomobile`):** هسته با `UsePrivateDashboard()` روی `127.0.0.1:0` اجرا می‌شود و آدرس واقعی از `mobile.DashboardAddress()` و توکن از `mobile.LocalToken()` خوانده می‌شود.
- **احراز هویت و همگام‌سازی شروع (Startup Wait):**
  - هسته پس از بایند موفق سرور HTTP، توکن تصادفی ۶۴ کاراکتری hex را به‌صورت اتمی در `<dataDir>/local-api.token` می‌نویسد (`daemon.go`).
  - کلاینت دسکتاپ پس از استارت فرآیند هسته باید تا ساخته‌شدن/به‌روزشدن `<dataDir>/local-api.token` صبر کند (polling با timeout مناسب) و تمام درخواست‌ها را با هدر اجباری `X-Local-Token: <token>` بفرستد.
- **امنیت:** رمز عبور کاربر هرگز به‌صورت متن ساده ذخیره یا لاگ نمی‌شود؛ لاگین اصلی از طریق WebView فایرفاکس (`OAuth`) انجام می‌شود.

## ۲. نقاط پایانی HTTP/JSON (`core/internal/service/dashboard.go`)

تمام مسیرها زیر پیشوند `/api/...` هستند (نه `/api/v1/...`) و بدنه JSON با `Content-Type: application/json; charset=utf-8` دارند.

### وضعیت و کنترل اتصال
| متد و مسیر | بدنه درخواست | ساختار پاسخ واقعی Go |
| :--- | :--- | :--- |
| `GET /api/status` | — | `StatusView`: `{ state: { phase, code, message, updated_at }, proxy?: { listen, upstream, country_code, country_name, city_name, selection_source, transport, started_at, sleeping_since, wake_error, wake_error_code }, connection_mode: "auto"\|"fastly"\|"dnstt", active_backend: "fastly"\|"dnstt", dnstt_configured?, selection, selection_name, active_account?, exit?: { ipv4, ipv6, country_code, country_name, city, network, probe_host, latency_ms }, traffic?, accounts: { total, enabled, ... }, switch_threshold_percent, tun_supported, tun?, system_proxy, dns, data_dir, version, can_exit }` |
| `POST /api/mode` | `{ "mode": "auto" \| "fastly" \| "dnstt" }` | `{ "mode": "...", "saved": true }` (ذخیره در `network.connection_mode` و ریستارت خودکار هسته در صورت تغییر) |
| `POST /api/dnstt/scan` | `{ "domain": "t.example.com" }` (اختیاری) | `{ ok, best_resolver?, best_transport?, best_latency_ms?, results: [{ resolver, transport, label?, latency_ms, ok, error? }] }` (اسکن موازی Resolverهای UDP/DoH/DoT برای تونل DNS اضطراری) |
| `POST /api/dnstt/parse` | `{ "uri": "dnstt://<pubkey>@<domain>?transport=udp&resolver=8.8.8.8:53" }` | `{ domain, pubkey, transport, resolver, mtu }` (تجزیه و اعتبارسنجی کانفیگ یک‌خطی DNSTT) |
| `POST /api/dnstt/test` | `{}` یا آبجکت `DNSTTConfig` | `{ ok, ms, resolver, transport, error? }` (تست واقعی دسترسی DNS و بسته اول Noise_NK به دامنه تونل) |
| `POST /api/power` | `{ "on": true \| false, "auto": false }` | `{ "on": true \| false }` |
| `POST /api/proxy/restart` | `{}` | `{ "restarted": true }` |
| `POST /api/test` | `{}` | `proxy.ConnectionTestResult` |
| `POST /api/app/exit` | `{}` | خروج تمیز هسته و بازگردانی TUN/System Proxy |

### سرورها، کشورها و پینگ
| متد و مسیر | بدنه درخواست | ساختار پاسخ واقعی Go |
| :--- | :--- | :--- |
| `GET /api/locations` | — | `{ locations: [{ code, name, city, server, recommended, ping_ms, ping_error }], ... }` |
| `POST /api/locations/ping` | `{ "codes": [], "fresh": true, "stream": false }` | لیست نتایج پینگ کشورها (در حالت `stream: false` پاسخ JSON یکجا، در `stream: true` به صورت `application/x-ndjson`) |
| `POST /api/location` | `{ "country": "DE" \| "fastest" \| "" }` | `{ "saved": true }` |

### مدیریت اکانت‌های فایرفاکس (چنداکانت + Failover خودکار)
| متد و مسیر | بدنه درخواست | ساختار پاسخ واقعی Go |
| :--- | :--- | :--- |
| `GET /api/accounts` | — | `{ accounts: [{ id, name, email, position, enabled, active, status, reason, reason_code, usage, used_percent, has_password, device_registered, added_at }], switch_threshold_percent }` |
| `POST /api/signin/browser` | جریان لاگین مرورگر/WebView | ثبت اکانت با OAuth بدون ذخیره پسورد متن ساده |
| `POST /api/accounts/{id}/activate` | `{}` | فعال‌سازی دستی اکانت |
| `POST /api/accounts/{id}/enabled` | `{ "enabled": true \| false }` | فعال/غیرفعال‌سازی اکانت در چرخه Failover |
| `POST /api/accounts/order` | `{ "ids": ["id1", "id2"] }` | تنظیم ترتیب اولویت Failover (نام کلید دقیق `ids` است) |
| `DELETE /api/accounts/{id}` | — | حذف اکانت و پاک‌سازی توکن آن |

### تنظیمات، Split Tunneling، پروتکل و DoH
| متد و مسیر | بدنه درخواست | ساختار پاسخ واقعی Go |
| :--- | :--- | :--- |
| `GET /api/settings` | — | `{ config: config.Config, dashboard_login_required, data_dir, program_dir }` |
| `PUT /api/settings` | `{ "config": config.Config, "dashboard_password": null }` | `{ saved, proxy_restarted, dashboard_moved }` (بدنه باید درون کلید `config` باشد) |
| `GET /api/routing` | — | وضعیت قوانین Split Tunneling و فایل‌های `geosite`/`geoip` |
| `POST /api/routing/test` | `{ "target": "example.ir" }` | `{ host, port, route: "direct"\|"proxy"\|"block", rule, resolved, port_refused, note }` |
| `POST /api/dns/test` | `{ "servers": ["https://..."] }` (یا `{}` برای سرورهای فعلی) | `{ servers: [...], results: [...] }` |
| `GET /api/tun/programs` | — | لیست برنامه‌های استثناشده روی TUN دسکتاپ |
| `GET /api/logs` | — | لاگ‌های اخیر (بدون افشای توکن یا رمز عبور) |

### بررسی و نصب بروزرسانی از GitHub Releases
| متد و مسیر | بدنه درخواست | ساختار پاسخ واقعی Go |
| :--- | :--- | :--- |
| `GET /api/update/check` | — | `{ current_version, latest_version, update_available, tag_name, release_name, release_notes, html_url, published_at, asset_name, download_url, can_self_update }` (ابتدا از طریق پروکسی VPN و در صورت قطع بودن به‌صورت مستقیم از GitHub Releases API مخزن `amirebrahimi8394-netizen/Amirvpn` استعلام می‌گیرد) |
| `POST /api/update/download` | `{ "version": "0.2.0" }` | شروع دانلود بسته امضاشده از GitHub Release |
| `POST /api/update/install` | `{ "version": "0.2.0", "pid": 1234, "args": [] }` | جایگزینی امن فایل‌های نسخه جدید و راه‌اندازی مجدد اپ |

## ۳. پل اندروید (`gomobile`)

کتابخانه `core.aar` (ساخته‌شده از `core/mobile`) توابع زیر را در اختیار لایه Kotlin (`AmirvpnVpnService.kt`) قرار می‌دهد:
- `SetTimeZone(name string, offsetSeconds int32)`
- `Start(dataDir string, on bool) error`
- `Stop() error`
- `DashboardAddress() string`
- `LocalToken() string`
- `TunConfig() string` (تنظیمات YAML برای `hev-socks5-tunnel`)
