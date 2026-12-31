<div align="center">

<img src="assets/logo.png" width="110" alt="ReClip Installer logo">

# ReClip Installer

**Download video & audio from 1000+ sites, on your own server — with one command**

YouTube, Instagram, TikTok, X, Reddit, Twitch and every site yt-dlp supports;
no watermark, no sign-up, up to 4K quality and MP3 output.

[![Docker](https://img.shields.io/badge/Docker-ready-2496ED?style=for-the-badge&logo=docker&logoColor=white)](https://www.docker.com/)
[![Ubuntu](https://img.shields.io/badge/Ubuntu%20%7C%20Debian-supported-E95420?style=for-the-badge&logo=ubuntu&logoColor=white)](#quick-install)
[![yt-dlp](https://img.shields.io/badge/powered%20by-yt--dlp-FF0000?style=for-the-badge&logo=youtube&logoColor=white)](https://github.com/yt-dlp/yt-dlp)
[![WARP](https://img.shields.io/badge/YouTube%20fix-WARP%20%2B%20PO%20Token-F38020?style=for-the-badge&logo=cloudflare&logoColor=white)](#youtube-and-the-sign-in-to-confirm-youre-not-a-bot-error)
[![Languages](https://img.shields.io/badge/UI-16%20languages-7C3AED?style=for-the-badge)](#features)

[فارسی](README.md) | **English** · [Telegram channel](https://t.me/Abadanvpn) · [Upstream ReClip](https://github.com/averygan/reclip)

</div>

https://github.com/user-attachments/assets/fa2cee17-a87a-4bed-985b-0eb83abf932b

Install, update and remove **ReClip** on an Ubuntu/Debian server with Docker and Nginx, with a single command.
This installer fetches upstream [averygan/reclip](https://github.com/averygan/reclip) and runs its production version; upstream files stay untouched so updates always work.

> [!TIP]
> **YouTube "Sign in to confirm you're not a bot" on your server?** This installer fixes it without cookies, using **Cloudflare WARP** egress, a **PO Token** provider and **Deno**. [Details](#youtube-and-the-sign-in-to-confirm-youre-not-a-bot-error)

| 🎬 1000+ sites | 📺 Up to 4K |
| --- | --- |
| YouTube, Instagram, TikTok, X, Reddit, Twitch, Vimeo, SoundCloud and more | Pick any quality, or audio-only MP3 |
| **📋 Full playlists** | **🌍 16-language UI** |
| Cover, title and duration per video; multi-select and batch download | RTL for Persian/Arabic/Urdu, LTR for the rest, with country flags |
| **🛡️ Production-ready** | **🔄 Clean update & uninstall** |
| HTTPS, rate limits, SSRF guard, resource limits, auto cleanup | Separate update/uninstall scripts, with backup before changes |

---

## 📑 Contents

[✨ Features](#-features) · [🖥️ Server specs](#️-recommended-server-specs) · [🚀 Quick install](#-quick-install) · [▶️ YouTube fix](#️-youtube-and-the-sign-in-to-confirm-youre-not-a-bot-error) · [🔄 Updating](#-updating) · [🗑️ Uninstalling](#️-uninstalling) · [❤️ Health](#️-status-and-health-checks) · [🔌 API](#-api) · [🔒 Security](#-security) · [🛠️ Troubleshooting](#️-troubleshooting)

---

## ✨ Features

- ✅ Automatic installation of Docker and Docker Compose if needed
- ✅ Nginx installed and configured as a reverse proxy
- ✅ HTTPS with Let's Encrypt (by passing an email) or an existing certificate
- ✅ Cloudflare support (real IP detection and rate limiting by the visitor's real IP)
- ✅ Video (MP4) and audio (MP3) downloads with `yt-dlp`, converted with FFmpeg
- ✅ **Playlists:** cover, title and duration per video, multi-select and batch download (video or audio-only)
- ✅ Custom 16-language UI with country flags and full RTL/LTR support
- ✅ **YouTube-ready on a server:** Deno and `yt-dlp[default]` (EJS challenge-solver scripts) inside the image, plus an internal PO token provider service
- ✅ Optional **Cloudflare WARP**, **cookies** and **proxy** support for IPs that YouTube treats as bots
- ✅ A real concurrent-download limit (default 2) and container CPU/RAM/PIDs limits
- ✅ A real `/health` endpoint with download status and the yt-dlp version
- ✅ Rate limiting for `/api/info`, `/api/download` and `/api/playlist`
- ✅ URLs that resolve to private/local addresses are blocked (SSRF protection)
- ✅ Automatic cleanup of old files and a download storage cap
- ✅ Backup before reinstall/update, plus separate update and uninstall scripts
- ✅ Automatic restart after reboot

---

## 🖥️ Recommended server specs

| Item | Recommended |
| --- | ---: |
| 🧠 CPU | 2 vCores |
| 💾 RAM | 4 GB |
| 🗄️ Storage | 50+ GB |
| 🐧 OS | A Docker-supported Ubuntu/Debian |
| 🐳 Docker | Installed by the installer if missing |
| 🌐 Nginx | Installed by the installer |

Default container limits: 1.8 CPU, 3 GB RAM (max 4 GB swap), 128 processes, 2 concurrent downloads. Concurrent downloads can be changed with `RECLIP_MAX_CONCURRENT_DOWNLOADS`.

---

## 🌐 Domain prerequisite

Before installing, point your domain at the server IP:

```text
reclip.example.com  →  VPS IP
```

With Cloudflare, create an `A` record; keeping the Cloudflare proxy enabled is recommended.

---

## 🚀 Quick install

```bash
curl -fsSL https://raw.githubusercontent.com/AbadanVpn/reclip-installer/main/install.sh \
  | sudo bash -s -- reclip.example.com
```

With Let's Encrypt (the second argument is the Certbot email):

```bash
curl -fsSL https://raw.githubusercontent.com/AbadanVpn/reclip-installer/main/install.sh \
  | sudo bash -s -- reclip.example.com admin@example.com
```

Or from the repository:

```bash
git clone https://github.com/AbadanVpn/reclip-installer.git
cd reclip-installer
sudo bash install.sh reclip.example.com admin@example.com
```

Reinstalling on the same server is safe: current settings are backed up, the upstream project is fast-forwarded, and existing cookies/proxy settings are preserved.

---

## ▶️ YouTube and the "Sign in to confirm you're not a bot" error

This error means YouTube has flagged your server's IP as a bot; it mostly happens on datacenter/VPS IPs and a plain yt-dlp update does not fix it. The installer therefore has several layers:

1. **Deno + `yt-dlp[default]`** — current yt-dlp needs a JavaScript runtime and the EJS scripts for YouTube's JavaScript challenges; both are inside the image and yt-dlp is updated when the container starts.
2. **PO token provider** — an internal `bgutil-ytdlp-pot-provider` service (pinned version, matching the plugin inside the image) generates Proof-of-Origin tokens. It publishes no port on the internet or the host and is only reachable on the internal Docker network.
3. **Cloudflare WARP (optional, no cookies)** — the server's egress IP changes, so YouTube sees the request coming from Cloudflare's network.
4. **Cookies or a proxy (optional)** — if the server IP is truly flagged and WARP does not help either, cookies or a clean IP are needed.

### 🧪 Test YouTube from the server IP

You can enable a YouTube extraction test during installation:

```bash
sudo RECLIP_YOUTUBE_TEST_URL="https://www.youtube.com/watch?v=VIDEO_ID" \
  bash install.sh reclip.example.com
```

### 🌀 Enable WARP (no cookies)

```bash
sudo RECLIP_WARP=1 bash install.sh reclip.example.com
```

An internal WARP service runs next to ReClip and yt-dlp reaches YouTube through its internal SOCKS5 proxy (`socks5h://warp:1080`); port 1080 is not published on the host or the internet. After startup the installer verifies WARP is on (`warp=on`), and the setting is preserved across updates; to turn it off use `RECLIP_WARP=0`. A custom multilingual UI (16 languages with country flags) is enabled by default; set `RECLIP_CUSTOM_UI=0` to keep the upstream UI. If you also pass `RECLIP_PROXY`, your proxy takes precedence over WARP. A watchdog (`reclip-warp-watchdog`) checks WARP egress every 5 minutes and restarts the WARP container if its daemon has hung (at most once per 10 minutes).

> [!WARNING]
> Free WARP is a Cloudflare consumer product and server-side use is not guaranteed; Cloudflare may limit it or YouTube may flag its IPs later. In that case cookies or a residential proxy are the next step.

### 🍪 Add cookies

Export cookies in Netscape format (`cookies.txt`) from a **separate, throwaway account** (not your main account; using an account with yt-dlp can get it limited or banned), put the file on the server and re-run the installer:

```bash
sudo RECLIP_COOKIES_FILE=/root/cookies.txt bash install.sh reclip.example.com
```

Cookies are stored at `/opt/reclip-secrets/cookies.txt` with `600` permissions; they are not copied into the image, the repository or backups. To remove them: `RECLIP_REMOVE_COOKIES=1`. Cookies expire and need to be refreshed every so often.

### 🔀 Add a proxy

```bash
sudo RECLIP_PROXY="socks5://user:pass@proxy.example.com:1080" \
  bash install.sh reclip.example.com
```

`http`, `https`, `socks5` and `socks5h` proxies are supported. The proxy setting is stored in `/opt/reclip-config/yt-dlp.conf` with restricted permissions and preserved across updates; to remove it, pass an empty `RECLIP_PROXY=`.

> Note: if none of these layers help, the problem is the reputation of the server IP; the reliable fix is a residential/clean-IP proxy or a different server.

---

## 🔄 Updating

```bash
curl -fsSL https://raw.githubusercontent.com/AbadanVpn/reclip-installer/main/update.sh \
  | sudo bash -s -- reclip.example.com
```

Or from the repository: `sudo bash update.sh reclip.example.com`

Updating effectively re-runs the installer: backup, upstream update, a fresh image build (yt-dlp/Deno/PO token plugin), container recreation and a `/health` check. Cookies and proxy settings are preserved.

---

## 🗑️ Uninstalling

```bash
curl -fsSL https://raw.githubusercontent.com/AbadanVpn/reclip-installer/main/uninstall.sh \
  | sudo bash -s -- reclip.example.com
```

Uninstalling removes the containers, images, download and cache volumes (**downloaded files are deleted**), the app and config directories, the Nginx site, the cleanup script and its cron job. Typing the domain is required to confirm (`--yes` skips the confirmation).

By default the following are **kept** and only removed with an explicit flag:

| Item | Path | Removal flag |
| --- | --- | --- |
| Backups | `/opt/reclip-backups` | `--purge-backups` |
| Cookies and secrets | `/opt/reclip-secrets` | `--purge-secrets` |
| Let's Encrypt certificate | Managed by Certbot | `--purge-cert` |

---

## ❤️ Status and health checks

```bash
docker ps
curl http://127.0.0.1:8899/health
curl https://reclip.example.com/health
```

Example `/health` response:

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

Logs and resource usage:

```bash
docker logs -f reclip
docker logs -f reclip-bgutil-provider
docker stats reclip
```

Manual restart and rebuild (specify the generated Compose file):

```bash
cd /opt/reclip
docker compose -f docker-compose.production.yml restart
docker compose -f docker-compose.production.yml up -d --build --force-recreate
```

---

## 🗂️ Server layout

<details>
<summary><b>Show paths and volumes</b></summary>

```text
/opt/reclip/                              Upstream project + generated production files
/opt/reclip/docker-compose.production.yml
/opt/reclip/Dockerfile.production
/opt/reclip/production_app.py             Production layer (health, download limit, SSRF)
/opt/reclip-config/yt-dlp.conf            yt-dlp config (outside the image and repository)
/opt/reclip-secrets/cookies.txt           Cookies (if configured)
/opt/reclip-backups/                      Pre-install/update backups
/var/log/reclip-installer.log             Installer log
/usr/local/bin/reclip-cleanup             Manual cleanup
/etc/nginx/sites-available/DOMAIN         Nginx site
```

Volumes: `reclip-downloads` (downloaded files, `/app/downloads` inside the container) and `reclip-cache` (yt-dlp/Deno cache).

Downloaded files are deleted after 30 minutes; download storage is capped at 70 GB with at least 10 GB of free system space, and cleanup runs every 10 minutes via cron. Manual run: `sudo /usr/local/bin/reclip-cleanup`

</details>

---

## 🔌 API

<details>
<summary><b>Show example requests</b></summary>

```bash
# Video info
curl -X POST -H "Content-Type: application/json" \
  -d '{"url":"https://youtu.be/VIDEO_ID"}' \
  https://reclip.example.com/api/info

# Start a download (format: video, or audio for MP3)
curl -X POST -H "Content-Type: application/json" \
  -d '{"url":"https://youtu.be/VIDEO_ID","format":"video"}' \
  https://reclip.example.com/api/download

# Status and file download
curl https://reclip.example.com/api/status/JOB_ID
curl -OJ https://reclip.example.com/api/file/JOB_ID

# Playlist
curl -X POST -H "Content-Type: application/json" \
  -d '{"url":"PLAYLIST_URL"}' \
  https://reclip.example.com/api/playlist
```

Default rate limits: `/api/info` 10 requests/minute, `/api/download` 3/minute, `/api/playlist` 5/minute (with a limited burst).

</details>

---

## 🔒 Security

- 🔐 The ReClip service only listens on `127.0.0.1:8899` and is reachable from outside only through Nginx/HTTPS.
- 🔐 The PO token provider service publishes no port on the host.
- 🔐 The container runs as the non-root `reclip` user with `no-new-privileges` and all capabilities dropped.
- 🔐 URLs that resolve to a private/local IP are rejected; for deliberate internal use: `RECLIP_ALLOW_PRIVATE_URLS=1`.
- 🔐 **There is no built-in authentication:** anyone who knows the domain can use the service. For personal use, put the domain behind Cloudflare Access or an IP restriction and do not publish the link publicly.
- 🔐 Never put YouTube cookies inside the repository or the image; only pass them to the installer with `RECLIP_COOKIES_FILE`, and use a throwaway account.

---

## 🛠️ Troubleshooting

**YouTube returns a Sign in error:** see the YouTube section above; first test with `RECLIP_YOUTUBE_TEST_URL`, then enable `RECLIP_WARP=1`, and if that does not help add cookies or a proxy. Full logs: `docker logs reclip`, and for yt-dlp details inside the container:

```bash
docker exec reclip yt-dlp -v --no-playlist -j "https://www.youtube.com/watch?v=VIDEO_ID" >/dev/null
```

The output should show PO token provider (`bgutil`) lines and challenge solving with Deno.

**Manual config edits have no effect:** `/opt/reclip-config/yt-dlp.conf` is bind-mounted into the container as a single file, and editing with `sed -i` replaces the file; the container keeps seeing the old version. After a manual edit, recreate the container: `cd /opt/reclip && docker compose -f docker-compose.production.yml up -d --force-recreate reclip`

**The container does not come up:** `docker ps -a` and `docker logs reclip`; PO provider health: `docker logs reclip-bgutil-provider`

**Nginx errors:** `nginx -t`, then `systemctl reload nginx`

**Port:** `ss -lntp | grep 8899` should show `127.0.0.1:8899`.

**Domain:** `curl -I https://reclip.example.com` — with Cloudflare you usually see `HTTP/2 200` and `server: cloudflare`.

---

## 🧪 Repository tests

```bash
python3 -m unittest discover -s tests -v
```

The tests run the installer/update/uninstall scripts against stubbed commands (Docker, Nginx, apt, …) in a temporary directory and verify the generated files, the yt-dlp config, cookies/proxy preservation, the concurrent-download limit and the SSRF guard; they do not touch a real server.

---

## 📜 License and responsible use

This installer is published under the same license as the upstream ReClip project; check the upstream license and its dependencies before commercial use. You are responsible for the legality of the content you download and for complying with third-party services' terms and copyright law.

<div align="center">

Made with ❤️ by **[AbadanVpn](https://t.me/Abadanvpn)** — production ReClip with one command

</div>
