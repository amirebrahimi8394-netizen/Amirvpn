# Amirvpn

اپلیکیشن VPN رایگان، متن‌باز، بدون تبلیغات و چندپلتفرمی برای **Windows**، **Android** و **Linux** با طراحی مینیمال سبز زمردی (Emerald Green)، پشتیبانی کامل از فارسی (RTL) و انگلیسی (LTR) و هسته شبکه Go.

## معماری پروژه

- `core/` — هسته شبکه Go: احراز هویت Mozilla FxA / Guardian ProxyPass، مدیریت چنداکانت با Failover خودکار، پروتکل‌های `HTTP/1.1`، `HTTP/2` و `HTTP/3 CONNECT` با `uTLS` (شبیه‌سازی اثرانگشت Firefox)، پروکسی محلی `SOCKS5/HTTP`، DNS رمزنگاری‌شده (`DoH`)، Split Tunneling، سرویس TUN دسکتاپ (`amirvpn-tun` با WFP/FakeDNS) و پل `gomobile` برای اندروید.
- `app/` — اپلیکیشن یکپارچه Flutter برای Windows، Android و Linux با تم سبز زمردی (تیره/روشن)، لاگین وب (WebView) و ادغام با `VpnService` و `hev-socks5-tunnel` در اندروید.
- `.github/workflows/` — پایپلاین خودکار تست و بیلد روی GitHub Actions برای تولید خروجی‌های `Windows (.exe)`، `Android (.apk)` و `Linux`.
- `docs/` — قرارداد API محلی (`API_CONTRACT.md`) و گزارش ممیزی امنیتی (`SECURITY_AUDIT.md`).

## بیلد و انتشار

تمام مراحل تست و ساخت خروجی نهایی از طریق **GitHub Actions** انجام می‌شود:
- اجرای خودکار تست‌های Go و Flutter در هر `push` و `pull_request`.
- ساخت دستی بیلدها با `workflow_dispatch` و انتشار خودکار ریلیز با تگ `vX.Y.Z`.
- کلید امضای اندروید (Keystore) صرفاً از طریق GitHub Secrets تزریق می‌شود و هرگز در مخزن ذخیره نمی‌شود.
