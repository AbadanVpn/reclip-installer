<div align="center">

<img src="assets/logo.png" width="110" alt="ReClip Installer logo">

# ReClip Installer

**دانلود ویدئو و صدا از بیش از ۱۰۰۰ سایت، روی سرور خودت — با یک دستور**

یوتیوب، اینستاگرام، تیک‌تاک، X، ردیت، توییچ و هر سایتی که yt-dlp پشتیبانی می‌کند؛
بدون واترمارک، بدون ثبت‌نام، تا کیفیت 4K و خروجی MP3.

[![Docker](https://img.shields.io/badge/Docker-ready-2496ED?style=for-the-badge&logo=docker&logoColor=white)](https://www.docker.com/)
[![Ubuntu](https://img.shields.io/badge/Ubuntu%20%7C%20Debian-supported-E95420?style=for-the-badge&logo=ubuntu&logoColor=white)](#نصب-سریع)
[![yt-dlp](https://img.shields.io/badge/powered%20by-yt--dlp-FF0000?style=for-the-badge&logo=youtube&logoColor=white)](https://github.com/yt-dlp/yt-dlp)
[![WARP](https://img.shields.io/badge/YouTube%20fix-WARP%20%2B%20PO%20Token-F38020?style=for-the-badge&logo=cloudflare&logoColor=white)](#یوتیوب-و-خطای-sign-in-to-confirm-youre-not-a-bot)
[![Languages](https://img.shields.io/badge/UI-16%20languages-7C3AED?style=for-the-badge)](#امکانات)

**فارسی** | [English](README.en.md) · [کانال تلگرام](https://t.me/Abadanvpn) · [پروژه اصلی ReClip](https://github.com/averygan/reclip)

</div>

https://github.com/user-attachments/assets/0afe3892-e2b0-4560-a6f6-f7d923bb8225

نصب، به‌روزرسانی و حذف **ReClip** روی سرور Ubuntu/Debian با Docker و Nginx، با یک دستور.
این Installer پروژه اصلی [averygan/reclip](https://github.com/averygan/reclip) را دریافت می‌کند و نسخه Production آن را راه‌اندازی می‌کند؛ فایل‌های پروژه اصلی دست‌نخورده می‌مانند تا آپدیت همیشه ممکن باشد.

> [!TIP]
> **خطای «Sign in to confirm you're not a bot» یوتیوب روی سرور؟** این Installer با خروجی **Cloudflare WARP**، سرویس **PO Token** و **Deno** آن را بدون کوکی حل می‌کند. [جزئیات](#یوتیوب-و-خطای-sign-in-to-confirm-youre-not-a-bot)

| 🎬 دانلود از ۱۰۰۰+ سایت | 📺 تا کیفیت 4K |
| --- | --- |
| یوتیوب، اینستاگرام، تیک‌تاک، X، ردیت، توییچ، ویمیو، ساوندکلاد و… | انتخاب کیفیت دلخواه یا فقط صدا با خروجی MP3 |
| **📋 پلی‌لیست کامل** | **🌍 رابط ۱۶ زبانه** |
| کاور، اسم و مدت هر ویدئو؛ انتخاب چندتایی و دانلود گروهی | فارسی و عربی و اردو راست‌چین، بقیه چپ‌چین، با پرچم کشورها |
| **🛡️ آماده Production** | **🔄 آپدیت و حذف تمیز** |
| HTTPS، Rate Limit، محافظ SSRF، محدودیت منابع و پاک‌سازی خودکار | اسکریپت جدا برای آپدیت و حذف کامل، با Backup قبل از تغییر |

---

## 📑 فهرست

[✨ امکانات](#-امکانات) · [🖥️ مشخصات سرور](#️-مشخصات-پیشنهادی-سرور) · [🚀 نصب سریع](#-نصب-سریع) · [▶️ حل مشکل یوتیوب](#️-یوتیوب-و-خطای-sign-in-to-confirm-youre-not-a-bot) · [🔄 به‌روزرسانی](#-بهروزرسانی) · [🗑️ حذف](#️-حذف) · [❤️ سلامت](#️-بررسی-وضعیت-و-سلامت) · [🔌 API](#-api) · [🔒 امنیت](#-امنیت) · [🛠️ عیب‌یابی](#️-عیبیابی)

---

## ✨ امکانات

- ✅ نصب خودکار Docker و Docker Compose در صورت نیاز
- ✅ نصب و تنظیم Nginx به‌عنوان Reverse Proxy
- ✅ HTTPS با Let's Encrypt (با دادن ایمیل) یا گواهی موجود
- ✅ پشتیبانی از Cloudflare (Real IP و Rate Limit بر اساس IP واقعی کاربر)
- ✅ دانلود ویدئو (MP4) و صدا (MP3) با `yt-dlp` و تبدیل با FFmpeg
- ✅ **پلی‌لیست:** نمایش کاور، اسم و مدت هر ویدئو، انتخاب چندتایی و دانلود گروهی (ویدئو یا فقط صدا)
- ✅ رابط کاربری اختصاصی ۱۶ زبانه با پرچم کشورها و پشتیبانی کامل RTL/LTR
- ✅ **آماده برای یوتیوب روی سرور:** Deno و `yt-dlp[default]` (اسکریپت‌های حل چالش EJS) داخل ایمیج، به‌همراه سرویس داخلی PO Token Provider
- ✅ پشتیبانی اختیاری از **Cloudflare WARP**، **Cookies** و **Proxy** برای IPهایی که یوتیوب آن‌ها را ربات تشخیص می‌دهد
- ✅ محدودیت واقعی دانلود همزمان (پیش‌فرض ۲) و محدودیت CPU/RAM/PIDs کانتینر
- ✅ Endpoint سلامت واقعی `/health` با وضعیت دانلودها و نسخه yt-dlp
- ✅ Rate Limit برای `/api/info`، `/api/download` و `/api/playlist`
- ✅ مسدودکردن URLهایی که به آدرس‌های خصوصی/لوکال resolve می‌شوند (محافظت SSRF)
- ✅ پاک‌سازی خودکار فایل‌های قدیمی و محدودیت فضای دانلودها
- ✅ Backup قبل از نصب مجدد/آپدیت، آپدیت و حذف کامل با اسکریپت جدا
- ✅ Restart خودکار بعد از reboot

---

## 🖥️ مشخصات پیشنهادی سرور

| مورد | مقدار پیشنهادی |
| --- | ---: |
| 🧠 CPU | 2 vCore |
| 💾 RAM | 4 GB |
| 🗄️ Storage | 50+ GB |
| 🐧 سیستم‌عامل | Ubuntu/Debian پشتیبانی‌شده توسط Docker |
| 🐳 Docker | در صورت نبود، توسط Installer نصب می‌شود |
| 🌐 Nginx | توسط Installer نصب می‌شود |

محدودیت‌های پیش‌فرض کانتینر: CPU ‏1.8، RAM ‏3GB (Swap حداکثر 4GB)، ‏128 پروسه، ۲ دانلود همزمان. دانلودهای همزمان با `RECLIP_MAX_CONCURRENT_DOWNLOADS` قابل تغییر است.

---

## 🌐 پیش‌نیاز دامنه

قبل از نصب، دامنه را به IP سرور وصل کنید:

```text
reclip.example.com  →  VPS IP
```

با Cloudflare یک رکورد `A` بسازید؛ فعال‌بودن Proxy کلادفلر توصیه می‌شود.

---

## 🚀 نصب سریع

```bash
curl -fsSL https://raw.githubusercontent.com/AbadanVpn/reclip-installer/main/install.sh \
  | sudo bash -s -- reclip.example.com
```

با Let's Encrypt (پارامتر دوم ایمیل Certbot است):

```bash
curl -fsSL https://raw.githubusercontent.com/AbadanVpn/reclip-installer/main/install.sh \
  | sudo bash -s -- reclip.example.com admin@example.com
```

یا از Repository:

```bash
git clone https://github.com/AbadanVpn/reclip-installer.git
cd reclip-installer
sudo bash install.sh reclip.example.com admin@example.com
```

نصب مجدد روی همان سرور امن است: از تنظیمات فعلی Backup گرفته می‌شود، پروژه اصلی fast-forward می‌شود و Cookies/Proxy قبلی حفظ می‌شوند.

---

## ▶️ یوتیوب و خطای «Sign in to confirm you're not a bot»

این خطا یعنی یوتیوب IP سرور شما را ربات تشخیص داده است؛ بیشتر روی IP دیتاسنتر/VPS رخ می‌دهد و با آپدیت ساده yt-dlp حل نمی‌شود. Installer برای همین سه لایه دارد:

1. **Deno + `yt-dlp[default]`** — yt-dlp جدید برای چالش‌های جاوااسکریپتی یوتیوب به JavaScript runtime و اسکریپت‌های EJS نیاز دارد؛ هر دو داخل ایمیج هستند و yt-dlp هنگام استارت کانتینر به‌روز می‌شود.
2. **PO Token Provider** — سرویس داخلی `bgutil-ytdlp-pot-provider` (نسخه پین‌شده، هم‌نسخه با پلاگین داخل ایمیج) توکن Proof-of-Origin تولید می‌کند. این سرویس هیچ پورتی روی اینترنت یا هاست باز نمی‌کند و فقط از شبکه داخلی Docker در دسترس است.
3. **Cloudflare WARP (اختیاری، بدون کوکی)** — IP خروجی سرور عوض می‌شود و یوتیوب درخواست را از شبکه کلادفلر می‌بیند.
4. **Cookies یا Proxy (اختیاری)** — اگر IP سرور واقعاً فلگ شده باشد و WARP هم جواب ندهد، کوکی یا IP تمیز لازم می‌شود.

### 🧪 تست یوتیوب از IP سرور

هنگام نصب می‌توانید تست استخراج یوتیوب را فعال کنید:

```bash
sudo RECLIP_YOUTUBE_TEST_URL="https://www.youtube.com/watch?v=VIDEO_ID" \
  bash install.sh reclip.example.com
```

### 🌀 فعال‌کردن WARP (بدون کوکی)

```bash
sudo RECLIP_WARP=1 bash install.sh reclip.example.com
```

یک سرویس داخلی WARP کنار ReClip اجرا می‌شود و yt-dlp از راه پروکسی SOCKS5 داخلی آن (`socks5h://warp:1080`) به یوتیوب وصل می‌شود؛ پورت 1080 روی هاست یا اینترنت باز نمی‌شود. Installer بعد از بالا آمدن، فعال‌بودن WARP (`warp=on`) را بررسی می‌کند و تنظیم در آپدیت‌ها حفظ می‌شود؛ برای خاموش‌کردن: `RECLIP_WARP=0`. رابط کاربری سفارشی فارسی و چندزبانه (۱۶ زبان با پرچم کشورها) به‌صورت پیش‌فرض فعال است؛ با `RECLIP_CUSTOM_UI=0` رابط اصلی پروژه برمی‌گردد. اگر هم‌زمان `RECLIP_PROXY` بدهید، پروکسی شما بر WARP مقدم است. یک نگهبان خودکار (`reclip-warp-watchdog`) هر ۵ دقیقه خروجی WARP را تست می‌کند و اگر دیمن WARP هنگ کرده باشد کانتینر را ری‌استارت می‌کند (حداکثر هر ۱۰ دقیقه یک بار).

> [!WARNING]
> WARP رایگان محصول مصرف‌کننده کلادفلر است و استفاده سروری از آن تضمینی نیست؛ ممکن است کلادفلر محدودش کند یا یوتیوب بعداً IPهایش را فلگ کند. در آن صورت Cookies یا پروکسی مسکونی راه بعدی است.

### 🍪 افزودن Cookies

از یک **اکانت جداگانه و کم‌اهمیت** (نه اکانت اصلی؛ استفاده از اکانت با yt-dlp می‌تواند باعث محدودیت یا بن آن شود) کوکی‌ها را با فرمت Netscape (`cookies.txt`) خروجی بگیرید، روی سرور بگذارید و Installer را دوباره اجرا کنید:

```bash
sudo RECLIP_COOKIES_FILE=/root/cookies.txt bash install.sh reclip.example.com
```

کوکی در `/opt/reclip-secrets/cookies.txt` با دسترسی `600` نگهداری می‌شود؛ داخل ایمیج، Repository و Backupها کپی نمی‌شود. برای حذف کوکی: `RECLIP_REMOVE_COOKIES=1`. کوکی‌ها منقضی می‌شوند و هر چند وقت یک‌بار باید تازه شوند.

### 🔀 افزودن Proxy

```bash
sudo RECLIP_PROXY="socks5://user:pass@proxy.example.com:1080" \
  bash install.sh reclip.example.com
```

پروکسی `http`، `https`، `socks5` و `socks5h` پشتیبانی می‌شود. تنظیم پروکسی در `/opt/reclip-config/yt-dlp.conf` با دسترسی محدود ذخیره می‌شود و در آپدیت‌ها حفظ می‌شود؛ برای حذف آن `RECLIP_PROXY=` (خالی) بدهید.

> [!IMPORTANT]
> اگر هر سه لایه هم جواب نداد، مشکل از اعتبار IP سرور است؛ راه مطمئن، پروکسی با IP مسکونی/تمیز یا سرور دیگری است.

---

## 🔄 به‌روزرسانی

```bash
curl -fsSL https://raw.githubusercontent.com/AbadanVpn/reclip-installer/main/update.sh \
  | sudo bash -s -- reclip.example.com
```

یا از Repository: `sudo bash update.sh reclip.example.com`

Update در عمل Installer را دوباره اجرا می‌کند: Backup، به‌روزرسانی پروژه اصلی، Build ایمیج تازه (yt-dlp/Deno/پلاگین PO Token)، ساخت دوباره کانتینرها و بررسی `/health`. Cookies و Proxy حفظ می‌شوند.

---

## 🗑️ حذف

```bash
curl -fsSL https://raw.githubusercontent.com/AbadanVpn/reclip-installer/main/uninstall.sh \
  | sudo bash -s -- reclip.example.com
```

حذف شامل کانتینرها، ایمیج‌ها، Volumeهای دانلود و کش (**فایل‌های دانلودشده پاک می‌شوند**)، پوشه برنامه و کانفیگ، سایت Nginx، اسکریپت پاک‌سازی و Cron آن است. قبل از حذف، تایپ‌کردن دامنه برای تأیید لازم است (`--yes` برای ردکردن تأیید).

به‌صورت پیش‌فرض این‌ها **نگه داشته می‌شوند** و فقط با فلگ صریح پاک می‌شوند:

| مورد | مسیر | فلگ حذف |
| --- | --- | --- |
| Backupها | `/opt/reclip-backups` | `--purge-backups` |
| Cookies و اسرار | `/opt/reclip-secrets` | `--purge-secrets` |
| گواهی Let's Encrypt | مدیریت‌شده با Certbot | `--purge-cert` |

---

## ❤️ بررسی وضعیت و سلامت

```bash
docker ps
curl http://127.0.0.1:8899/health
curl https://reclip.example.com/health
```

پاسخ `/health` نمونه:

```json
{
  "status": "ok",
  "service": "reclip",
  "max_concurrent_downloads": 2,
  "active_downloads": 0,
  "waiting_downloads": 0,
  "yt_dlp_version": "2026.12.01",
  "deno_available": true,
  "po_token_provider_configured": true,
  "cookies_configured": false,
  "proxy_configured": false,
  "warp_configured": false
}
```

لاگ و مصرف منابع:

```bash
docker logs -f reclip
docker logs -f reclip-bgutil-provider
docker stats reclip
```

Restart و Rebuild دستی (فایل Compose تولیدشده را مشخص کنید):

```bash
cd /opt/reclip
docker compose -f docker-compose.production.yml restart
docker compose -f docker-compose.production.yml up -d --build --force-recreate
```

---

## 🗂️ ساختار روی سرور

<details>
<summary><b>نمایش مسیرها و Volumeها</b></summary>

```text
/opt/reclip/                              پروژه اصلی + فایل‌های Production تولیدشده
/opt/reclip/docker-compose.production.yml
/opt/reclip/Dockerfile.production
/opt/reclip/production_app.py             لایه Production (health، محدودیت دانلود، SSRF)
/opt/reclip-config/yt-dlp.conf            کانفیگ yt-dlp (خارج از ایمیج و Repository)
/opt/reclip-secrets/cookies.txt           کوکی‌ها (در صورت تنظیم)
/opt/reclip-backups/                      Backupهای قبل از نصب/آپدیت
/var/log/reclip-installer.log             لاگ Installer
/usr/local/bin/reclip-cleanup             پاک‌سازی دستی
/etc/nginx/sites-available/DOMAIN         سایت Nginx
```

Volumeها: `reclip-downloads` (فایل‌های دانلود، مسیر `/app/downloads` داخل کانتینر) و `reclip-cache` (کش yt-dlp/Deno).

فایل‌های دانلودشده بعد از ۳۰ دقیقه پاک می‌شوند؛ سقف فضای دانلود ۷۰GB و حداقل فضای آزاد سیستم ۱۰GB است و پاک‌سازی هر ۱۰ دقیقه با Cron اجرا می‌شود. اجرای دستی: `sudo /usr/local/bin/reclip-cleanup`

</details>

---

## 🔌 API

<details>
<summary><b>نمایش نمونه درخواست‌ها</b></summary>

```bash
# اطلاعات ویدئو
curl -X POST -H "Content-Type: application/json" \
  -d '{"url":"https://youtu.be/VIDEO_ID"}' \
  https://reclip.example.com/api/info

# شروع دانلود (format: video یا audio برای MP3)
curl -X POST -H "Content-Type: application/json" \
  -d '{"url":"https://youtu.be/VIDEO_ID","format":"video"}' \
  https://reclip.example.com/api/download

# وضعیت و دریافت فایل
curl https://reclip.example.com/api/status/JOB_ID
curl -OJ https://reclip.example.com/api/file/JOB_ID

# پلی‌لیست
curl -X POST -H "Content-Type: application/json" \
  -d '{"url":"PLAYLIST_URL"}' \
  https://reclip.example.com/api/playlist
```

Rate Limit پیش‌فرض: `/api/info` ‏۱۰ درخواست/دقیقه، `/api/download` ‏۳/دقیقه، `/api/playlist` ‏۵/دقیقه (با Burst محدود).

</details>

---

## 🔒 امنیت

- 🔐 سرویس ReClip فقط روی `127.0.0.1:8899` گوش می‌دهد و از بیرون فقط از راه Nginx/HTTPS در دسترس است.
- 🔐 سرویس PO Token Provider هیچ پورتی روی هاست باز نمی‌کند.
- 🔐 کانتینر با کاربر غیرروت `reclip`، ‏`no-new-privileges` و حذف همه Capabilityها اجرا می‌شود.
- 🔐 URLهایی که به IP خصوصی/لوکال resolve شوند رد می‌شوند؛ برای استفاده داخلی آگاهانه: `RECLIP_ALLOW_PRIVATE_URLS=1`.
> [!CAUTION]
> **احراز هویت داخلی وجود ندارد:** هرکسی که دامنه را بداند می‌تواند از سرویس استفاده کند. برای استفاده شخصی، دامنه را پشت Cloudflare Access یا محدودیت IP بگذارید و لینک را عمومی منتشر نکنید.
- 🔐 کوکی یوتیوب را هرگز داخل Repository یا ایمیج نگذارید؛ فقط با `RECLIP_COOKIES_FILE` به Installer بدهید و از اکانت کم‌اهمیت استفاده کنید.

---

## 🛠️ عیب‌یابی

**یوتیوب خطای Sign in می‌دهد:** بخش «یوتیوب» بالا را ببینید؛ اول با `RECLIP_YOUTUBE_TEST_URL` تست کنید، بعد `RECLIP_WARP=1` را فعال کنید و اگر جواب نداد Cookies یا Proxy اضافه کنید. لاگ کامل: `docker logs reclip` و برای دیدن جزئیات yt-dlp داخل کانتینر:

```bash
docker exec reclip yt-dlp -v --no-playlist -j "https://www.youtube.com/watch?v=VIDEO_ID" >/dev/null
```

در خروجی باید خط‌های مربوط به PO Token Provider (`bgutil`) و حل چالش با Deno دیده شود.

**بعد از ویرایش دستی کانفیگ، تغییر اعمال نمی‌شود:** فایل `/opt/reclip-config/yt-dlp.conf` به‌صورت bind mount داخل کانتینر است و ویرایش با `sed -i` فایل را جایگزین می‌کند؛ کانتینر نسخه قدیمی را می‌بیند. بعد از ویرایش دستی، کانتینر را دوباره بسازید: `cd /opt/reclip && docker compose -f docker-compose.production.yml up -d --force-recreate reclip`

**کانتینر بالا نمی‌آید:** `docker ps -a` و `docker logs reclip`؛ سلامت PO Provider: `docker logs reclip-bgutil-provider`

**Nginx خطا می‌دهد:** `nginx -t` و بعد `systemctl reload nginx`

**پورت:** `ss -lntp | grep 8899` باید `127.0.0.1:8899` باشد.

**دامنه:** `curl -I https://reclip.example.com` — با Cloudflare معمولاً `HTTP/2 200` و `server: cloudflare` می‌بینید.

---

## 🧪 تست‌های Repository

```bash
python3 -m unittest discover -s tests -v
```

تست‌ها Installer/Update/Uninstall را با دستورهای شبیه‌سازی‌شده (Docker، Nginx، apt و…) در پوشه موقت اجرا می‌کنند و فایل‌های تولیدشده، کانفیگ yt-dlp، حفظ Cookies/Proxy، محدودیت دانلود همزمان و محافظ SSRF را بررسی می‌کنند؛ به سرور واقعی دست نمی‌زنند.

---

## 📜 License و مسئولیت استفاده

این Installer مطابق License پروژه اصلی ReClip منتشر می‌شود؛ قبل از استفاده تجاری شرایط License پروژه اصلی و وابستگی‌هایش را بررسی کنید. کاربر مسئول قانونی‌بودن محتوای دانلودشده و رعایت قوانین سرویس‌های شخص ثالث و کپی‌رایت است.

<div align="center">

ساخته‌شده با ❤️ توسط **[AbadanVpn](https://t.me/Abadanvpn)** — نصب Production سرویس ReClip با یک دستور

</div>
