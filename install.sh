#!/usr/bin/env bash
# ReClip production installer for Ubuntu/Debian.
#
# Installs upstream ReClip (averygan/reclip) behind Nginx with Docker,
# plus the pieces current yt-dlp needs for YouTube on a server:
#   * Deno JavaScript runtime + yt-dlp[default] (yt-dlp-ejs solver scripts)
#   * a pinned, internal-only bgutil PO-token provider service
#   * optional cookies.txt / proxy support for IPs YouTube flags as bots
#   * optional internal Cloudflare WARP egress (RECLIP_WARP=1), which
#     changes the exit IP YouTube sees without needing cookies
#
# Usage:
#   sudo bash install.sh DOMAIN [EMAIL]
#   sudo RECLIP_COOKIES_FILE=/root/cookies.txt bash install.sh DOMAIN
#   sudo RECLIP_PROXY=socks5://user:pass@host:1080 bash install.sh DOMAIN
#   sudo RECLIP_WARP=1 bash install.sh DOMAIN
set -Eeuo pipefail

APP_NAME="reclip"
APP_DIR="${RECLIP_APP_DIR:-/opt/reclip}"
CONFIG_DIR="${RECLIP_CONFIG_DIR:-/opt/reclip-config}"
SECRETS_DIR="${RECLIP_SECRETS_DIR:-/opt/reclip-secrets}"
BACKUP_DIR="${RECLIP_BACKUP_DIR:-/opt/reclip-backups}"
LOG_FILE="${RECLIP_LOG_FILE:-/var/log/reclip-installer.log}"
NGINX_DIR="${RECLIP_NGINX_DIR:-/etc/nginx}"
LETSENCRYPT_DIR="${RECLIP_LETSENCRYPT_DIR:-/etc/letsencrypt}"
WWW_DIR="${RECLIP_WWW_DIR:-/var/www/html}"
CLEANUP_BIN="${RECLIP_CLEANUP_BIN:-/usr/local/bin/reclip-cleanup}"
CRON_FILE="${RECLIP_CRON_FILE:-/etc/cron.d/reclip-cleanup}"
WATCHDOG_BIN="${RECLIP_WATCHDOG_BIN:-/usr/local/bin/reclip-warp-watchdog}"
REPO_URL="${RECLIP_REPO:-https://github.com/averygan/reclip.git}"
TEST_MODE="${RECLIP_TEST_MODE:-0}"

CONTAINER_NAME="reclip"
POT_CONTAINER_NAME="reclip-bgutil-provider"
WARP_CONTAINER_NAME="reclip-warp"
WARP_IMAGE="caomingjun/warp:${RECLIP_WARP_IMAGE_TAG:-2026.7.1377.0-2.12.0}"
WARP_PROXY="socks5h://warp:1080"
IMAGE_NAME="reclip:production"
PORT="8899"
COMPOSE_FILE="docker-compose.production.yml"

# Pinned together: the bgutil plugin inside the ReClip image and the
# provider service image must be the same version.
POT_VERSION="${RECLIP_POT_VERSION:-2.0.2}"
DENO_VERSION="${RECLIP_DENO_VERSION:-2.9.9}"

CPU_LIMIT="${RECLIP_CPU_LIMIT:-1.8}"
MEMORY_LIMIT="${RECLIP_MEMORY_LIMIT:-3g}"
MEMORY_SWAP="${RECLIP_MEMORY_SWAP:-4g}"
PIDS_LIMIT="${RECLIP_PIDS_LIMIT:-128}"
MAX_CONCURRENT_DOWNLOADS="${RECLIP_MAX_CONCURRENT_DOWNLOADS:-2}"
ALLOW_PRIVATE_URLS="${RECLIP_ALLOW_PRIVATE_URLS:-0}"

DOWNLOAD_LIMIT_GB="70"
MIN_FREE_GB="10"
FILE_TTL_MINUTES="30"

DOMAIN="${1:-}"
EMAIL="${2:-}"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log()  { printf '%b\n' "${GREEN}[ReClip]${NC} $*"; }
warn() { printf '%b\n' "${YELLOW}[WARN]${NC} $*"; }
die()  { printf '%b\n' "${RED}[ERROR]${NC} $*" >&2; exit 1; }

trap 'die "Installation failed at line ${LINENO}. Check ${LOG_FILE}"' ERR

# ---------------------------------------------------------------- validation
[[ "${POT_VERSION}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "Invalid RECLIP_POT_VERSION: ${POT_VERSION}"
[[ "${DENO_VERSION}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "Invalid RECLIP_DENO_VERSION: ${DENO_VERSION}"
[[ "${MAX_CONCURRENT_DOWNLOADS}" =~ ^[0-9]+$ ]] && (( MAX_CONCURRENT_DOWNLOADS >= 1 && MAX_CONCURRENT_DOWNLOADS <= 16 )) \
    || die "RECLIP_MAX_CONCURRENT_DOWNLOADS must be between 1 and 16."
[[ "${CPU_LIMIT}" =~ ^[0-9]+(\.[0-9]+)?$ ]] || die "Invalid RECLIP_CPU_LIMIT: ${CPU_LIMIT}"
[[ "${MEMORY_LIMIT}" =~ ^[0-9]+[kmg]$ ]] || die "Invalid RECLIP_MEMORY_LIMIT: ${MEMORY_LIMIT} (example: 3g)"
[[ "${MEMORY_SWAP}" =~ ^[0-9]+[kmg]$ ]] || die "Invalid RECLIP_MEMORY_SWAP: ${MEMORY_SWAP} (example: 4g)"
[[ "${PIDS_LIMIT}" =~ ^[0-9]+$ ]] || die "Invalid RECLIP_PIDS_LIMIT: ${PIDS_LIMIT}"
[[ "${ALLOW_PRIVATE_URLS}" == "0" || "${ALLOW_PRIVATE_URLS}" == "1" ]] \
    || die "RECLIP_ALLOW_PRIVATE_URLS must be 0 or 1."

if [[ -z "${DOMAIN}" ]]; then
    echo
    echo "ReClip Production Installer"
    echo
    echo "Usage:"
    echo "  sudo bash install.sh reclip.example.com"
    echo "  sudo bash install.sh reclip.example.com admin@example.com"
    echo
    echo "Optional environment:"
    echo "  RECLIP_COOKIES_FILE=/root/cookies.txt   YouTube cookies (Netscape format)"
    echo "  RECLIP_PROXY=socks5://host:1080         Proxy for yt-dlp"
    echo "  RECLIP_WARP=1                           Cloudflare WARP egress (no cookies needed)"
    echo "  RECLIP_MAX_CONCURRENT_DOWNLOADS=2"
    echo "  RECLIP_CUSTOM_UI=0                      Keep the upstream UI instead of the custom one"
    echo
    exit 1
fi

# A real hostname: labels of letters/digits/hyphens, at least one dot,
# no leading/trailing dot or hyphen. This also keeps the value safe to
# use as an Nginx site filename.
if [[ ! "${DOMAIN}" =~ ^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+$ ]] \
   || (( ${#DOMAIN} > 253 )); then
    die "Invalid domain: ${DOMAIN}"
fi

if [[ -n "${EMAIL}" && ! "${EMAIL}" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]]; then
    die "Invalid email: ${EMAIL}"
fi

mkdir -p "$(dirname "${LOG_FILE}")"
touch "${LOG_FILE}"
exec > >(tee -a "${LOG_FILE}") 2>&1

if [[ "${EUID}" -ne 0 && "${TEST_MODE}" != "1" ]]; then
    die "Run as root: sudo bash install.sh DOMAIN [EMAIL]"
fi

log "Domain: ${DOMAIN}"
log "Application directory: ${APP_DIR}"

if [[ ! -f /etc/os-release ]]; then
    die "Cannot detect operating system."
fi
# shellcheck disable=SC1091
source /etc/os-release
if [[ "${ID:-}" != "ubuntu" && "${ID_LIKE:-}" != *debian* ]]; then
    warn "This installer is designed primarily for Ubuntu/Debian."
fi

export DEBIAN_FRONTEND=noninteractive

# ------------------------------------------------------------ cookies / proxy
# Preserve an existing proxy/cookies setup across reinstalls and updates.
# RECLIP_PROXY set-but-empty removes the proxy; unset keeps the old one.
PROXY=""
if [[ -n "${RECLIP_PROXY+x}" ]]; then
    PROXY="${RECLIP_PROXY}"
elif [[ -f "${CONFIG_DIR}/yt-dlp.conf" ]]; then
    PROXY="$(awk '$1 == "--proxy" { print $2; exit }' "${CONFIG_DIR}/yt-dlp.conf" || true)"
    [[ -n "${PROXY}" ]] && log "Keeping the proxy from the existing configuration."
fi
if [[ -n "${PROXY}" ]]; then
    [[ "${PROXY}" =~ ^(https?|socks5h?)://[^[:space:]\'\"]+$ ]] \
        || die "Invalid RECLIP_PROXY (expected http://, https://, socks5:// or socks5h:// URL without spaces)."
fi

# Cloudflare WARP egress: an internal-only SOCKS5 service that changes the
# exit IP YouTube sees. Preserved across updates like the proxy setting;
# an explicit different proxy wins over WARP.
WARP="${RECLIP_WARP:-}"
if [[ -z "${WARP}" ]]; then
    if [[ "${PROXY}" == "${WARP_PROXY}" ]]; then WARP="1"; else WARP="0"; fi
fi
[[ "${WARP}" == "0" || "${WARP}" == "1" ]] || die "RECLIP_WARP must be 0 or 1."
[[ "${WARP_IMAGE}" =~ ^caomingjun/warp:[A-Za-z0-9._-]+$ ]] || die "Invalid RECLIP_WARP_IMAGE_TAG."
if [[ "${WARP}" == "1" ]]; then
    if [[ -z "${PROXY}" || "${PROXY}" == "${WARP_PROXY}" ]]; then
        PROXY="${WARP_PROXY}"
    else
        warn "RECLIP_PROXY is set, so it overrides RECLIP_WARP; WARP service disabled."
        WARP="0"
    fi
elif [[ "${PROXY}" == "${WARP_PROXY}" ]]; then
    PROXY=""
    log "WARP disabled; removing its proxy from the configuration."
fi

CUSTOM_UI="${RECLIP_CUSTOM_UI:-1}"
[[ "${CUSTOM_UI}" == "0" || "${CUSTOM_UI}" == "1" ]] || die "RECLIP_CUSTOM_UI must be 0 or 1."

mkdir -p "${CONFIG_DIR}" "${SECRETS_DIR}"
chmod 0750 "${CONFIG_DIR}" || true
chmod 0700 "${SECRETS_DIR}" || true
if [[ "${TEST_MODE}" != "1" ]]; then
    chown 0:1000 "${CONFIG_DIR}" || true
    chown 1000:1000 "${SECRETS_DIR}" || true
fi

COOKIES_PRESENT="false"
if [[ -n "${RECLIP_COOKIES_FILE:-}" ]]; then
    [[ -f "${RECLIP_COOKIES_FILE}" ]] || die "Cookies file not found: ${RECLIP_COOKIES_FILE}"
    if ! grep -qi 'youtube\.com' "${RECLIP_COOKIES_FILE}"; then
        warn "The cookies file has no youtube.com entries; YouTube sign-in errors may continue."
    fi
    install -m 0600 "${RECLIP_COOKIES_FILE}" "${SECRETS_DIR}/cookies.txt"
    log "Cookies installed to ${SECRETS_DIR}/cookies.txt (kept outside the image and repository)."
fi
if [[ "${RECLIP_REMOVE_COOKIES:-0}" == "1" ]]; then
    rm -f "${SECRETS_DIR}/cookies.txt"
    log "Existing cookies removed."
fi
if [[ -s "${SECRETS_DIR}/cookies.txt" ]]; then
    COOKIES_PRESENT="true"
    chmod 0600 "${SECRETS_DIR}/cookies.txt" || true
    if [[ "${TEST_MODE}" != "1" ]]; then
        chown 1000:1000 "${SECRETS_DIR}/cookies.txt" || true
    fi
fi

# ------------------------------------------------------------------- packages
log "Updating package index..."
apt-get update -y
log "Installing required packages..."
apt-get install -y ca-certificates curl wget git gnupg lsb-release nginx cron jq openssl unzip iproute2

systemctl enable --now nginx
systemctl enable --now cron

# Force IPv4 for yt-dlp when the host actually has IPv4 egress; YouTube
# distrusts many IPv6 ranges. RECLIP_FORCE_IPV4=0/1 overrides detection.
FORCE_IPV4="${RECLIP_FORCE_IPV4:-}"
if [[ -z "${FORCE_IPV4}" ]]; then
    if ip -4 route show default 2>/dev/null | grep -q .; then
        FORCE_IPV4="1"
    else
        FORCE_IPV4="0"
    fi
fi
[[ "${FORCE_IPV4}" == "0" || "${FORCE_IPV4}" == "1" ]] || die "RECLIP_FORCE_IPV4 must be 0 or 1."


install_docker() {
    log "Installing Docker..."
    install -m 0755 -d /etc/apt/keyrings
    local docker_os="ubuntu"
    [[ "${ID:-}" == "debian" ]] && docker_os="debian"
    local docker_key="/etc/apt/keyrings/docker.gpg"
    if [[ ! -s "${docker_key}" ]]; then
        curl -fsSL "https://download.docker.com/linux/${docker_os}/gpg" |
            gpg --dearmor --yes -o "${docker_key}"
        chmod a+r "${docker_key}"
    fi
    local arch codename
    arch="$(dpkg --print-architecture)"
    codename="${VERSION_CODENAME:-}"
    [[ -z "${codename}" ]] && codename="$(lsb_release -cs)"
    printf '%s\n' \
        "deb [arch=${arch} signed-by=${docker_key}] https://download.docker.com/linux/${docker_os} ${codename} stable" \
        > /etc/apt/sources.list.d/docker.list
    apt-get update -y
    apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
}

if ! command -v docker >/dev/null 2>&1; then
    install_docker
else
    log "Docker already installed."
    if ! docker compose version >/dev/null 2>&1; then
        log "Installing Docker Compose plugin..."
        apt-get update -y
        apt-get install -y docker-compose-plugin
    fi
fi
systemctl enable --now docker
docker --version
docker compose version

# --------------------------------------------------------------------- backup
mkdir -p "${BACKUP_DIR}"
chmod 0700 "${BACKUP_DIR}" || true
if [[ -d "${APP_DIR}" ]]; then
    BACKUP_PATH="${BACKUP_DIR}/reclip-$(date +%Y%m%d-%H%M%S)-$$"
    log "Existing installation detected. Creating backup: ${BACKUP_PATH}"
    mkdir -p "${BACKUP_PATH}"
    chmod 0700 "${BACKUP_PATH}" || true
    for file in "${COMPOSE_FILE}" Dockerfile.production Dockerfile.production.dockerignore \
                docker-entrypoint.production.sh production_app.py \
                docker-compose.yml Dockerfile .dockerignore requirements.txt app.py; do
        [[ -e "${APP_DIR}/${file}" ]] && cp -a "${APP_DIR}/${file}" "${BACKUP_PATH}/" 2>/dev/null || true
    done
    # yt-dlp.conf may contain a proxy credential: back it up, keep it private.
    [[ -e "${CONFIG_DIR}/yt-dlp.conf" ]] && cp -a "${CONFIG_DIR}/yt-dlp.conf" "${BACKUP_PATH}/yt-dlp.conf" 2>/dev/null || true
    [[ -e "${NGINX_DIR}/sites-available/${DOMAIN}" ]] \
        && cp -a "${NGINX_DIR}/sites-available/${DOMAIN}" "${BACKUP_PATH}/nginx-${DOMAIN}" 2>/dev/null || true
    log "Cookies are not copied into backups; they stay in ${SECRETS_DIR}."
fi

# --------------------------------------------------------------- upstream app
if [[ ! -d "${APP_DIR}" ]]; then
    log "Cloning ReClip repository..."
    git clone "${REPO_URL}" "${APP_DIR}"
elif [[ ! -d "${APP_DIR}/.git" ]]; then
    warn "${APP_DIR} exists without Git metadata. Existing files will be preserved."
else
    cd "${APP_DIR}"
    # Older installer versions overwrote these tracked upstream files, which
    # then blocked every update. Restore only those generated files.
    dirty="$(git status --porcelain --untracked-files=no | awk '{print $2}' || true)"
    if [[ -n "${dirty}" ]]; then
        only_generated="true"
        while IFS= read -r f; do
            case "${f}" in
                Dockerfile|docker-compose.yml|.dockerignore) ;;
                *) only_generated="false" ;;
            esac
        done <<< "${dirty}"
        if [[ "${only_generated}" == "true" ]]; then
            log "Restoring upstream files overwritten by an older installer..."
            git checkout -- Dockerfile docker-compose.yml .dockerignore || true
            dirty=""
        fi
    fi
    if [[ -z "${dirty}" ]]; then
        log "Updating clean ReClip repository..."
        git pull --ff-only || warn "Could not fast-forward repository. Continuing with current files."
    else
        warn "Local repository changes detected. They will be preserved; upstream update skipped."
    fi
fi

[[ -d "${APP_DIR}" ]] || die "Application directory was not created: ${APP_DIR}"
cd "${APP_DIR}"
for required in app.py requirements.txt templates; do
    [[ -e "${APP_DIR}/${required}" ]] || die "${required} was not found in ${APP_DIR}"
done

# Generated production files live next to the upstream checkout but are
# excluded locally, so the checkout stays clean and updatable.
if [[ -d "${APP_DIR}/.git" ]]; then
    mkdir -p "${APP_DIR}/.git/info"
    for generated in "${COMPOSE_FILE}" Dockerfile.production Dockerfile.production.dockerignore \
                     docker-entrypoint.production.sh production_app.py; do
        grep -qxF "${generated}" "${APP_DIR}/.git/info/exclude" 2>/dev/null \
            || echo "${generated}" >> "${APP_DIR}/.git/info/exclude"
    done
fi

# ------------------------------------------------------- yt-dlp configuration
# Lives outside the Docker build context so a proxy credential or cookie
# path can never be baked into the image. Mounted read-only into the
# container; yt-dlp picks it up for every call the app makes.
log "Writing yt-dlp configuration..."
{
    echo "# Generated by reclip-installer. Do not commit this file."
    echo "--js-runtimes deno:/usr/local/bin/deno"
    echo "--extractor-args youtube:player_client=default,tv_downgraded,web_embedded,mweb,android_vr"
    echo "--extractor-args youtubepot-bgutilhttp:base_url=http://bgutil-provider:4416"
    echo "--retries 3"
    echo "--fragment-retries 3"
    echo "--socket-timeout 30"
    [[ "${FORCE_IPV4}" == "1" ]] && echo "--force-ipv4"
    [[ "${COOKIES_PRESENT}" == "true" ]] && echo "--cookies /run/secrets/reclip/cookies.txt"
    [[ -n "${PROXY}" ]] && echo "--proxy ${PROXY}"
    true
} > "${CONFIG_DIR}/yt-dlp.conf"
chmod 0640 "${CONFIG_DIR}/yt-dlp.conf" || true
if [[ "${TEST_MODE}" != "1" ]]; then
    chown 0:1000 "${CONFIG_DIR}/yt-dlp.conf" || true
fi
log "YouTube setup: Deno + PO-token provider$([[ "${COOKIES_PRESENT}" == "true" ]] && echo ' + cookies')$([[ -n "${PROXY}" ]] && echo ' + proxy')$([[ "${FORCE_IPV4}" == "1" ]] && echo ' + IPv4')."

# ------------------------------------------------------------ production app
# Wrapper around upstream app.py: a real /health endpoint, an enforced
# concurrent-download limit, finished-job pruning, and blocking of URLs
# that resolve to private/loopback addresses (SSRF guard for a public
# downloader). Upstream files are not modified.
log "Writing production app wrapper..."
cat > "${APP_DIR}/production_app.py" <<'PYEOF'
"""Production wrapper around upstream ReClip (generated by reclip-installer)."""
import ipaddress
import json
import os
import subprocess
import shutil
import socket
import threading
import time
from urllib.parse import urlparse

from flask import jsonify, request

import app as _reclip

app = _reclip.app

MAX_CONCURRENT = max(1, min(16, int(os.environ.get("RECLIP_MAX_CONCURRENT_DOWNLOADS", "2"))))
ALLOW_PRIVATE_URLS = os.environ.get("RECLIP_ALLOW_PRIVATE_URLS", "0") == "1"
PROXY_CONFIGURED = os.environ.get("RECLIP_PROXY_CONFIGURED", "0") == "1"

_semaphore = threading.BoundedSemaphore(MAX_CONCURRENT)
_state_lock = threading.Lock()
_state = {"active": 0, "waiting": 0}
_original_run_download = _reclip.run_download


def _run_download(job_id, url, format_choice, format_id):
    with _state_lock:
        _state["waiting"] += 1
    acquired = False
    try:
        _semaphore.acquire()
        acquired = True
        with _state_lock:
            _state["waiting"] -= 1
            _state["active"] += 1
        try:
            _original_run_download(job_id, url, format_choice, format_id)
        finally:
            with _state_lock:
                _state["active"] -= 1
    finally:
        if acquired:
            _semaphore.release()
        else:
            with _state_lock:
                _state["waiting"] -= 1


_reclip.run_download = _run_download


def _prune_jobs():
    now = time.time()
    jobs = _reclip.jobs
    for job in list(jobs.values()):
        job.setdefault("_seen_at", now)
    finished = [jid for jid, job in list(jobs.items())
                if job.get("status") in ("done", "error") and now - job["_seen_at"] > 3600]
    for jid in finished:
        jobs.pop(jid, None)
    if len(jobs) > 500:
        done = sorted((j["_seen_at"], jid) for jid, j in list(jobs.items())
                      if j.get("status") in ("done", "error"))
        for _, jid in done[: len(jobs) - 500]:
            jobs.pop(jid, None)


def _url_is_blocked(url):
    """Block non-http(s) URLs and hosts resolving to non-public addresses."""
    try:
        parsed = urlparse(url)
    except ValueError:
        return True
    if parsed.scheme not in ("http", "https") or not parsed.hostname:
        return True
    host = parsed.hostname.lower()
    if host in ("localhost",) or host.endswith((".local", ".internal")):
        return True
    try:
        literal = ipaddress.ip_address(host)
    except ValueError:
        literal = None
    if literal is not None:
        return not literal.is_global
    if PROXY_CONFIGURED:
        # yt-dlp resolves through the proxy; a local lookup would be wrong.
        return False
    try:
        infos = socket.getaddrinfo(host, None, proto=socket.IPPROTO_TCP)
    except OSError:
        return True
    for info in infos:
        try:
            if not ipaddress.ip_address(info[4][0]).is_global:
                return True
        except ValueError:
            return True
    return False


@app.before_request
def _production_guard():
    _prune_jobs()
    if request.method == "GET" and request.path.startswith("/api/status/"):
        job_id = request.path.rsplit("/", 1)[-1]
        job = _reclip.jobs.get(job_id)
        if job:
            downloaded = 0
            try:
                for name in os.listdir(_reclip.DOWNLOAD_DIR):
                    if name.startswith(job_id + "."):
                        try:
                            downloaded += os.path.getsize(
                                os.path.join(_reclip.DOWNLOAD_DIR, name))
                        except OSError:
                            pass
            except OSError:
                pass
            return jsonify({
                "status": job.get("status"),
                "error": job.get("error"),
                "filename": job.get("filename"),
                "downloaded_bytes": downloaded,
            })
    if request.method == "POST" and request.path in ("/api/info", "/api/download", "/api/playlist"):
        data = request.get_json(silent=True) or {}
        url = str(data.get("url", "")).strip()
        if not ALLOW_PRIVATE_URLS and url and _url_is_blocked(url):
            return jsonify({"error": "URL is not allowed"}), 400
        if request.path == "/api/playlist" and url:
            return _playlist_entries(url)
    return None


def _playlist_entries(url):
    """Flat playlist listing with title, duration and thumbnail per video."""
    try:
        proc = subprocess.run(
            ["yt-dlp", "--flat-playlist", "--no-warnings", "-J",
             "--playlist-end", "200", url],
            capture_output=True, text=True, timeout=55,
        )
    except subprocess.TimeoutExpired:
        return jsonify({"error": "Timed out fetching playlist"}), 400
    except OSError as exc:
        return jsonify({"error": str(exc)}), 400
    if proc.returncode != 0:
        tail = (proc.stderr or "Could not fetch playlist").strip().splitlines()
        return jsonify({"error": tail[-1][:300] if tail else "Could not fetch playlist"}), 400
    try:
        info = json.loads(proc.stdout)
    except ValueError:
        return jsonify({"error": "Could not fetch playlist"}), 400
    entries = []
    for entry in info.get("entries") or []:
        if not entry:
            continue
        video_url = entry.get("url") or entry.get("webpage_url") or ""
        if video_url and not video_url.startswith("http"):
            video_url = "https://www.youtube.com/watch?v=" + video_url
        thumbs = entry.get("thumbnails") or []
        thumbnail = entry.get("thumbnail") or (thumbs[-1].get("url") if thumbs else "")
        if not thumbnail and entry.get("id") and "youtube" in url:
            thumbnail = "https://i.ytimg.com/vi/%s/hqdefault.jpg" % entry["id"]
        entries.append({
            "url": video_url,
            "title": entry.get("title") or video_url,
            "duration": entry.get("duration"),
            "thumbnail": thumbnail or "",
            "uploader": entry.get("uploader") or entry.get("channel") or "",
        })
    return jsonify({"entries": entries, "urls": [e["url"] for e in entries]})


if "/health" not in {rule.rule for rule in app.url_map.iter_rules()}:
    @app.route("/health")
    def _health():
        try:
            import yt_dlp.version
            ytdlp_version = yt_dlp.version.__version__
        except Exception:
            ytdlp_version = None
        with _state_lock:
            active, waiting = _state["active"], _state["waiting"]
        return jsonify({
            "status": "ok",
            "service": "reclip",
            "max_concurrent_downloads": MAX_CONCURRENT,
            "active_downloads": active,
            "waiting_downloads": waiting,
            "yt_dlp_version": ytdlp_version,
            "deno_available": shutil.which("deno") is not None,
            "po_token_provider_configured": bool(os.environ.get("RECLIP_POT_BASE_URL")),
            "cookies_configured": os.path.exists("/run/secrets/reclip/cookies.txt"),
            "proxy_configured": PROXY_CONFIGURED,
            "warp_configured": os.environ.get("RECLIP_WARP_CONFIGURED", "0") == "1",
        })
PYEOF

log "Writing production entrypoint..."
cat > "${APP_DIR}/docker-entrypoint.production.sh" <<'EOF'
#!/bin/sh
# Keep yt-dlp (with its EJS solver scripts) and the PO-token plugin fresh
# on container start. The plugin version stays pinned to the provider
# service image. Skip with RECLIP_NO_UPDATE=1.
if [ -z "$RECLIP_NO_UPDATE" ]; then
    echo "Updating yt-dlp..."
    pip install --user --no-cache-dir -q -U "yt-dlp[default]" \
        "bgutil-ytdlp-pot-provider==${RECLIP_POT_VERSION:-2.0.2}" || \
        echo "  (couldn't update yt-dlp — continuing with the installed version)"
fi
exec "$@"
EOF
chmod +x "${APP_DIR}/docker-entrypoint.production.sh"

log "Writing production Dockerfile..."
cat > "${APP_DIR}/Dockerfile.production" <<EOF
FROM python:3.12-slim

ENV PYTHONUNBUFFERED=1 \\
    PYTHONDONTWRITEBYTECODE=1 \\
    PIP_DISABLE_PIP_VERSION_CHECK=1 \\
    HOME=/home/reclip \\
    XDG_CACHE_HOME=/home/reclip/.cache \\
    DENO_DIR=/home/reclip/.cache/deno \\
    RECLIP_POT_VERSION=${POT_VERSION}

# Deno: JavaScript runtime current yt-dlp needs for YouTube challenges.
COPY --from=denoland/deno:bin-${DENO_VERSION} /deno /usr/local/bin/deno

RUN apt-get update && \\
    apt-get install -y --no-install-recommends ffmpeg ca-certificates curl && \\
    rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY requirements.txt .

# yt-dlp[default] pulls in yt-dlp-ejs; the bgutil plugin talks to the
# internal PO-token provider service.
RUN pip install --no-cache-dir -r requirements.txt gunicorn \\
        "yt-dlp[default]" "bgutil-ytdlp-pot-provider==${POT_VERSION}"

COPY . .

RUN useradd -m -u 1000 reclip && \\
    mkdir -p /app/downloads /home/reclip/.cache /home/reclip/.config/yt-dlp && \\
    chown -R reclip:reclip /app /home/reclip && \\
    chmod +x /app/docker-entrypoint.production.sh && \\
    deno --version && yt-dlp --version

USER reclip
ENV PATH=/home/reclip/.local/bin:\$PATH

EXPOSE 8899
ENTRYPOINT ["sh", "/app/docker-entrypoint.production.sh"]
CMD ["gunicorn", "-b", "0.0.0.0:8899", "-w", "1", "--threads", "4", "--timeout", "600", "--access-logfile", "-", "production_app:app"]
EOF

cat > "${APP_DIR}/Dockerfile.production.dockerignore" <<'EOF'
.git
.gitignore
__pycache__
*.pyc
*.pyo
.env
.env.*
downloads
*.log
docker-compose.yml
docker-compose.production.yml
Dockerfile
Dockerfile.production
cookies.txt
yt-dlp.conf
EOF

PROXY_CONFIGURED="0"
[[ -n "${PROXY}" ]] && PROXY_CONFIGURED="1"
# Custom UI: a single self-contained template (16 languages, embedded
# font and flags) mounted over the upstream index.html. Upstream files
# stay untouched; RECLIP_CUSTOM_UI=0 keeps the original UI.
UI_VOLUME=""
if [[ "${CUSTOM_UI}" == "1" ]]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || echo .)"
    if [[ -f "${SCRIPT_DIR}/ui/index.html" ]]; then
        cp "${SCRIPT_DIR}/ui/index.html" "${CONFIG_DIR}/ui-index.html"
    else
        curl -fsSL "https://raw.githubusercontent.com/AbadanVpn/reclip-installer/main/ui/index.html" \
            -o "${CONFIG_DIR}/ui-index.html" \
            || die "Could not download the custom UI template."
    fi
    grep -q "AbadanVpn" "${CONFIG_DIR}/ui-index.html" || die "Custom UI template looks invalid."
    chmod 0644 "${CONFIG_DIR}/ui-index.html" || true
    UI_VOLUME="
      - ${CONFIG_DIR}/ui-index.html:/app/templates/index.html:ro"
    log "Custom UI enabled (RECLIP_CUSTOM_UI=0 keeps the upstream UI)."
fi

DEPENDS_ON="      - bgutil-provider"
WARP_SERVICE=""
WARP_VOLUME=""
if [[ "${WARP}" == "1" ]]; then
    DEPENDS_ON="      - bgutil-provider
      - warp"
    WARP_SERVICE="
  # Cloudflare WARP egress: internal only, never published to the host.
  # Publishing 1080 would turn this into an open proxy.
  warp:
    image: ${WARP_IMAGE}
    container_name: ${WARP_CONTAINER_NAME}
    expose:
      - \"1080\"
    environment:
      WARP_SLEEP: \"2\"
    cap_add:
      - NET_ADMIN
      - MKNOD
      - AUDIT_WRITE
    device_cgroup_rules:
      - 'c 10:200 rwm'
    sysctls:
      - net.ipv6.conf.all.disable_ipv6=0
    volumes:
      - reclip-warp-data:/var/lib/cloudflare-warp
    restart: unless-stopped
    cpus: \"0.5\"
    mem_limit: 512m
    memswap_limit: 768m
    pids_limit: 128
"
    WARP_VOLUME="
  reclip-warp-data:
    name: reclip-warp-data"
fi

log "Writing production docker compose file..."
cat > "${APP_DIR}/${COMPOSE_FILE}" <<EOF
name: reclip

services:
  reclip:
    build:
      context: .
      dockerfile: Dockerfile.production
    image: ${IMAGE_NAME}
    container_name: ${CONTAINER_NAME}
    ports:
      - "127.0.0.1:${PORT}:8899"
    volumes:
      - reclip-downloads:/app/downloads
      - reclip-cache:/home/reclip/.cache
      - ${CONFIG_DIR}/yt-dlp.conf:/home/reclip/.config/yt-dlp/config:ro
      - ${SECRETS_DIR}:/run/secrets/reclip${UI_VOLUME}
    environment:
      RECLIP_MAX_CONCURRENT_DOWNLOADS: "${MAX_CONCURRENT_DOWNLOADS}"
      RECLIP_ALLOW_PRIVATE_URLS: "${ALLOW_PRIVATE_URLS}"
      RECLIP_PROXY_CONFIGURED: "${PROXY_CONFIGURED}"
      RECLIP_WARP_CONFIGURED: "${WARP}"
      RECLIP_POT_BASE_URL: "http://bgutil-provider:4416"
      RECLIP_POT_VERSION: "${POT_VERSION}"
    depends_on:
${DEPENDS_ON}
    restart: unless-stopped
    cpus: "${CPU_LIMIT}"
    mem_limit: ${MEMORY_LIMIT}
    memswap_limit: ${MEMORY_SWAP}
    pids_limit: ${PIDS_LIMIT}
    cap_drop:
      - ALL
    security_opt:
      - no-new-privileges:true
    init: true
    healthcheck:
      test: ["CMD", "curl", "-fsS", "http://127.0.0.1:8899/health"]
      interval: 30s
      timeout: 5s
      retries: 3
      start_period: 120s

  # PO-token provider: internal only, never published to the host.
  bgutil-provider:
    image: brainicism/bgutil-ytdlp-pot-provider:${POT_VERSION}
    container_name: ${POT_CONTAINER_NAME}
    expose:
      - "4416"
    restart: unless-stopped
    cpus: "0.5"
    mem_limit: 512m
    memswap_limit: 768m
    pids_limit: 64
    security_opt:
      - no-new-privileges:true
    init: true
${WARP_SERVICE}
volumes:
  reclip-downloads:
    name: reclip-downloads
  reclip-cache:
    name: reclip-cache${WARP_VOLUME}
EOF

# ------------------------------------------------------------------- containers
cd "${APP_DIR}"
log "Building production Docker image (includes Deno and PO-token plugin)..."
docker compose -f "${COMPOSE_FILE}" build --pull reclip
log "Pulling PO-token provider image..."
docker compose -f "${COMPOSE_FILE}" pull bgutil-provider
if [[ "${WARP}" == "1" ]]; then
    log "Pulling Cloudflare WARP image..."
    docker compose -f "${COMPOSE_FILE}" pull warp
fi

if [[ -f "${COMPOSE_FILE}" ]]; then
    docker compose -f "${COMPOSE_FILE}" down --remove-orphans 2>/dev/null || true
fi
for old in "${CONTAINER_NAME}" "${POT_CONTAINER_NAME}" "${WARP_CONTAINER_NAME}" "reclip-warp-test"; do
    if docker ps -a --format '{{.Names}}' | grep -qx "${old}"; then
        log "Removing existing container: ${old}"
        docker rm -f "${old}" || true
    fi
done

log "Starting ReClip..."
docker compose -f "${COMPOSE_FILE}" up -d --force-recreate --remove-orphans

log "Waiting for ReClip health endpoint..."
READY=0
for _ in $(seq 1 90); do
    if curl -fsS --max-time 3 "http://127.0.0.1:${PORT}/health" 2>/dev/null | jq -e '.status == "ok"' >/dev/null 2>&1; then
        READY=1
        break
    fi
    sleep 2
done
if [[ "${READY}" != "1" ]]; then
    warn "ReClip did not become healthy."
    docker ps -a --filter "name=${CONTAINER_NAME}" || true
    docker logs --tail 150 "${CONTAINER_NAME}" || true
    docker logs --tail 50 "${POT_CONTAINER_NAME}" || true
    die "Health check failed."
fi
log "ReClip container is healthy:"
curl -fsS --max-time 5 "http://127.0.0.1:${PORT}/health" || true
echo
docker exec "${CONTAINER_NAME}" sh -c 'deno --version | head -1; yt-dlp --version' || \
    warn "Could not verify deno/yt-dlp versions inside the container."
if [[ "$(docker inspect -f '{{.State.Running}}' "${POT_CONTAINER_NAME}" 2>/dev/null || echo false)" != "true" ]]; then
    docker logs --tail 50 "${POT_CONTAINER_NAME}" || true
    die "PO-token provider container is not running; YouTube downloads would fail."
fi
log "PO-token provider is running (internal only)."
if [[ "${WARP}" == "1" ]]; then
    WARP_OK=0
    for _ in $(seq 1 30); do
        if docker exec "${CONTAINER_NAME}" curl -fsS --max-time 5 \
                --socks5-hostname warp:1080 https://cloudflare.com/cdn-cgi/trace 2>/dev/null \
                | grep -qE '^warp=(on|plus)$'; then
            WARP_OK=1
            break
        fi
        sleep 2
    done
    if [[ "${WARP_OK}" == "1" ]]; then
        log "Cloudflare WARP egress is on (internal only)."
    else
        warn "Cloudflare WARP did not report warp=on; YouTube may still block this server."
        docker logs --tail 50 "${WARP_CONTAINER_NAME}" || true
    fi
fi

if [[ -n "${RECLIP_YOUTUBE_TEST_URL:-}" ]]; then
    log "Testing YouTube extraction from this server's IP..."
    if docker exec "${CONTAINER_NAME}" yt-dlp --no-playlist -j "${RECLIP_YOUTUBE_TEST_URL}" >/dev/null 2>/tmp/reclip-youtube-test.err; then
        log "YouTube extraction test passed."
    else
        warn "YouTube extraction test failed:"
        tail -3 /tmp/reclip-youtube-test.err || true
        warn "If this says 'Sign in to confirm you're not a bot', this server IP is flagged:"
        warn "re-run with RECLIP_COOKIES_FILE=/path/to/cookies.txt or RECLIP_PROXY=..."
    fi
fi

# ------------------------------------------------------------------------ nginx
mkdir -p "${NGINX_DIR}/conf.d" "${NGINX_DIR}/sites-available" "${NGINX_DIR}/sites-enabled" \
         "${NGINX_DIR}/ssl" "${WWW_DIR}"
CF_CONF="${NGINX_DIR}/conf.d/reclip-cloudflare.conf"
TMP_CF="$(mktemp)"
log "Updating Cloudflare IP ranges..."
{
    echo "# ReClip Cloudflare Real IP configuration"
    echo "# Generated: $(date -u '+%Y-%m-%d %H:%M:%S UTC')"
    echo
    cf_ok="true"
    for family in ips-v4 ips-v6; do
        ranges="$(curl -fsSL --max-time 15 "https://www.cloudflare.com/${family}" || true)"
        if [[ -z "${ranges}" ]]; then
            cf_ok="false"
            continue
        fi
        while IFS= read -r ip; do
            if [[ "${ip}" =~ ^[0-9A-Fa-f.:]+/[0-9]+$ ]]; then
                echo "set_real_ip_from ${ip};"
            fi
        done <<< "${ranges}"
    done
    if [[ "${cf_ok}" == "true" ]]; then
        echo
        echo "real_ip_header CF-Connecting-IP;"
        echo "real_ip_recursive on;"
    fi
    echo
    echo 'limit_req_zone $binary_remote_addr zone=reclip_info:10m rate=10r/m;'
    echo 'limit_req_zone $binary_remote_addr zone=reclip_download:10m rate=3r/m;'
    echo 'limit_req_zone $binary_remote_addr zone=reclip_playlist:10m rate=5r/m;'
    echo 'limit_req_zone $binary_remote_addr zone=reclip_general:10m rate=120r/m;'
} > "${TMP_CF}"
if ! grep -q 'set_real_ip_from' "${TMP_CF}"; then
    warn "Could not fetch Cloudflare IP ranges; real-IP handling disabled for this install."
fi
NGINX_BACKUP="$(mktemp -d)"
[[ -f "${CF_CONF}" ]] && cp -a "${CF_CONF}" "${NGINX_BACKUP}/cf.conf" || true
[[ -f "${NGINX_DIR}/sites-available/${DOMAIN}" ]] \
    && cp -a "${NGINX_DIR}/sites-available/${DOMAIN}" "${NGINX_BACKUP}/site" || true
mv "${TMP_CF}" "${CF_CONF}"

SSL_CERT="${NGINX_DIR}/ssl/${DOMAIN}.pem"
SSL_KEY="${NGINX_DIR}/ssl/${DOMAIN}.key"
if [[ ! -s "${SSL_CERT}" && -s "${LETSENCRYPT_DIR}/live/${DOMAIN}/fullchain.pem" \
      && -s "${LETSENCRYPT_DIR}/live/${DOMAIN}/privkey.pem" ]]; then
    SSL_CERT="${LETSENCRYPT_DIR}/live/${DOMAIN}/fullchain.pem"
    SSL_KEY="${LETSENCRYPT_DIR}/live/${DOMAIN}/privkey.pem"
fi
HAS_SSL="false"
if [[ -s "${SSL_CERT}" && -s "${SSL_KEY}" ]]; then
    HAS_SSL="true"
    log "Existing SSL certificate detected."
    openssl x509 -in "${SSL_CERT}" -noout -checkend 604800 >/dev/null 2>&1 \
        || warn "The existing SSL certificate expires within 7 days or could not be read."
fi

write_proxy_locations() {
    cat <<EOF
    add_header X-Content-Type-Options nosniff always;
    add_header Referrer-Policy no-referrer always;
    add_header X-Frame-Options SAMEORIGIN always;

    location = /health {
        access_log off;
        proxy_pass http://127.0.0.1:${PORT}/health;
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_connect_timeout 5s;
        proxy_read_timeout 10s;
    }

    location = /api/info {
        limit_req zone=reclip_info burst=5 nodelay;
        proxy_pass http://127.0.0.1:${PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_connect_timeout 10s;
        proxy_send_timeout 120s;
        proxy_read_timeout 120s;
    }

    location = /api/download {
        limit_req zone=reclip_download burst=2 nodelay;
        proxy_pass http://127.0.0.1:${PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_connect_timeout 10s;
        proxy_send_timeout 120s;
        proxy_read_timeout 120s;
    }

    location = /api/playlist {
        limit_req zone=reclip_playlist burst=2 nodelay;
        proxy_pass http://127.0.0.1:${PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_connect_timeout 10s;
        proxy_send_timeout 120s;
        proxy_read_timeout 120s;
    }

    location / {
        limit_req zone=reclip_general burst=30 nodelay;
        proxy_pass http://127.0.0.1:${PORT};
        proxy_http_version 1.1;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_connect_timeout 60s;
        proxy_send_timeout 300s;
        proxy_read_timeout 300s;
    }
EOF
}

log "Writing Nginx configuration..."
if [[ "${HAS_SSL}" == "true" ]]; then
    cat > "${NGINX_DIR}/sites-available/${DOMAIN}" <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN};

    location /.well-known/acme-challenge/ {
        root ${WWW_DIR};
    }

    return 301 https://\$host\$request_uri;
}

server {
    listen 443 ssl;
    listen [::]:443 ssl;
    server_name ${DOMAIN};

    ssl_certificate ${SSL_CERT};
    ssl_certificate_key ${SSL_KEY};

    client_max_body_size 20M;

$(write_proxy_locations)
}
EOF
else
    cat > "${NGINX_DIR}/sites-available/${DOMAIN}" <<EOF
server {
    listen 80;
    listen [::]:80;
    server_name ${DOMAIN};

    client_max_body_size 20M;

$(write_proxy_locations)
}
EOF
fi
ln -sfn "${NGINX_DIR}/sites-available/${DOMAIN}" "${NGINX_DIR}/sites-enabled/${DOMAIN}"
rm -f "${NGINX_DIR}/sites-enabled/default"

restore_nginx() {
    warn "Restoring previous Nginx configuration..."
    if [[ -f "${NGINX_BACKUP}/cf.conf" ]]; then
        cp -a "${NGINX_BACKUP}/cf.conf" "${CF_CONF}"
    else
        rm -f "${CF_CONF}"
    fi
    if [[ -f "${NGINX_BACKUP}/site" ]]; then
        cp -a "${NGINX_BACKUP}/site" "${NGINX_DIR}/sites-available/${DOMAIN}"
    else
        rm -f "${NGINX_DIR}/sites-available/${DOMAIN}" "${NGINX_DIR}/sites-enabled/${DOMAIN}"
    fi
}

if [[ -n "${EMAIL}" && "${HAS_SSL}" == "false" ]]; then
    log "Installing Certbot..."
    apt-get install -y certbot python3-certbot-nginx
    if ! nginx -t; then
        restore_nginx
        die "Nginx configuration test failed; previous configuration restored."
    fi
    systemctl reload nginx
    if certbot --nginx --non-interactive --agree-tos --redirect \
            --email "${EMAIL}" -d "${DOMAIN}"; then
        log "Let's Encrypt certificate installed."
        HAS_SSL="true"
    else
        warn "Let's Encrypt certificate installation failed."
        warn "Check DNS and Cloudflare SSL configuration."
    fi
fi

log "Testing Nginx configuration..."
if ! nginx -t; then
    restore_nginx
    nginx -t || true
    die "Nginx configuration test failed; previous configuration restored."
fi
systemctl reload nginx
rm -rf "${NGINX_BACKUP}"

# ---------------------------------------------------------------------- cleanup
log "Installing ReClip cleanup command..."
mkdir -p "$(dirname "${CLEANUP_BIN}")" "$(dirname "${CRON_FILE}")"
cat > "${CLEANUP_BIN}" <<EOF
#!/usr/bin/env bash
set -Eeuo pipefail

CONTAINER="${CONTAINER_NAME}"
MAX_BYTES=$(( ${DOWNLOAD_LIMIT_GB} * 1024 * 1024 * 1024 ))
MIN_FREE_BYTES=$(( ${MIN_FREE_GB} * 1024 * 1024 * 1024 ))
TTL_SECONDS=$(( ${FILE_TTL_MINUTES} * 60 ))

if ! docker inspect "\${CONTAINER}" >/dev/null 2>&1; then
    exit 0
fi

docker exec "\${CONTAINER}" env \\
    MAX_BYTES="\${MAX_BYTES}" \\
    MIN_FREE_BYTES="\${MIN_FREE_BYTES}" \\
    TTL_SECONDS="\${TTL_SECONDS}" \\
    python3 -c '
import os
import time
import shutil

download_dir = "/app/downloads"
max_bytes = int(os.environ["MAX_BYTES"])
min_free_bytes = int(os.environ["MIN_FREE_BYTES"])
ttl_seconds = int(os.environ["TTL_SECONDS"])
now = time.time()
partial_suffixes = (".part", ".ytdl", ".temp")


def collect():
    found = []
    for root, _, names in os.walk(download_dir):
        for name in names:
            path = os.path.join(root, name)
            try:
                if os.path.isfile(path):
                    found.append((path, os.path.getsize(path), os.path.getmtime(path)))
            except OSError:
                pass
    return found


# Expire finished files by age; never touch partial downloads here.
for path, _, mtime in collect():
    if now - mtime > ttl_seconds and not path.endswith(partial_suffixes):
        try:
            os.remove(path)
        except OSError:
            pass

files = collect()
total = sum(item[1] for item in files)
try:
    free = shutil.disk_usage(download_dir).free
except OSError:
    free = min_free_bytes

if total > max_bytes or free < min_free_bytes:
    files.sort(key=lambda item: item[2])
    for path, size, _ in files:
        try:
            os.remove(path)
            total -= size
            free = shutil.disk_usage(download_dir).free
            if total <= max_bytes and free >= min_free_bytes:
                break
        except OSError:
            pass
'
EOF
chmod 0755 "${CLEANUP_BIN}"

# WARP watchdog: the WARP daemon can hang after days of uptime while the
# container stays "running" (unhealthy, internal DNS dead), which breaks
# every download with Host unreachable. Check egress functionally every
# 5 minutes and restart the WARP container if it is broken, at most once
# per 10 minutes so a persistent outage does not cause a restart loop.
WATCHDOG_CRON=""
if [[ "${WARP}" == "1" ]]; then
    mkdir -p "$(dirname "${WATCHDOG_BIN}")"
    cat > "${WATCHDOG_BIN}" <<'WATCHDOG_EOF'
#!/usr/bin/env bash
set -uo pipefail

STATE_FILE="/run/reclip-warp-watchdog.last-restart"
COOLDOWN_SECONDS=600

now="$(date +%s)"
last="$(cat "${STATE_FILE}" 2>/dev/null || echo 0)"
[[ "${last}" =~ ^[0-9]+$ ]] || last=0
if (( now - last < COOLDOWN_SECONDS )); then
    exit 0
fi

if docker exec reclip curl -fsS --max-time 10 \
        --socks5-hostname warp:1080 https://cloudflare.com/cdn-cgi/trace 2>/dev/null \
        | grep -q '^warp=\(on\|plus\)'; then
    exit 0
fi

echo "${now}" > "${STATE_FILE}" 2>/dev/null || true
logger -t reclip-warp-watchdog "WARP egress check failed; restarting reclip-warp" 2>/dev/null || true
docker restart reclip-warp >/dev/null 2>&1 || true
WATCHDOG_EOF
    chmod 0755 "${WATCHDOG_BIN}"
    WATCHDOG_CRON="*/5 * * * * root ${WATCHDOG_BIN} >/dev/null 2>&1"
else
    rm -f "${WATCHDOG_BIN}"
fi

cat > "${CRON_FILE}" <<EOF
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

*/10 * * * * root ${CLEANUP_BIN} >/dev/null 2>&1
${WATCHDOG_CRON}
EOF
chmod 0644 "${CRON_FILE}"
systemctl enable --now cron

# ---------------------------------------------------------------------- summary
log "Docker configuration:"
docker inspect "${CONTAINER_NAME}" \
    --format 'Image={{.Config.Image}} Memory={{.HostConfig.Memory}} NanoCPUs={{.HostConfig.NanoCpus}} Pids={{.HostConfig.PidsLimit}}' || true
echo
log "Container status:"
docker ps --filter "name=${CONTAINER_NAME}" --filter "name=${POT_CONTAINER_NAME}" || true
echo
log "Disk status:"
df -h / || true
echo

echo "============================================================"
echo " ReClip Production Installation Complete"
echo "============================================================"
echo
echo "Domain:"
if [[ "${HAS_SSL}" == "true" ]]; then
    echo "  https://${DOMAIN}"
else
    echo "  http://${DOMAIN}"
fi
echo
echo "Application:  ${APP_DIR}"
echo "Containers:   ${CONTAINER_NAME}, ${POT_CONTAINER_NAME} (internal)"
echo "Image:        ${IMAGE_NAME}"
echo
echo "Resources:"
echo "  CPU:       ${CPU_LIMIT}"
echo "  RAM:       ${MEMORY_LIMIT}"
echo "  Swap max:  ${MEMORY_SWAP}"
echo "  PIDs:      ${PIDS_LIMIT}"
echo
echo "Downloads:"
echo "  Concurrent (enforced): ${MAX_CONCURRENT_DOWNLOADS}"
echo "  Max disk:              ${DOWNLOAD_LIMIT_GB} GB"
echo "  Min free:              ${MIN_FREE_GB} GB"
echo "  TTL:                   ${FILE_TTL_MINUTES} minutes"
echo
echo "YouTube:"
echo "  Deno ${DENO_VERSION} + yt-dlp[default] (EJS solver)"
echo "  PO-token provider: bgutil ${POT_VERSION} (internal service)"
echo "  Cookies: $([[ "${COOKIES_PRESENT}" == "true" ]] && echo configured || echo 'not configured')"
echo "  Proxy:   $([[ -n "${PROXY}" ]] && echo configured || echo 'not configured')"
echo "  WARP:    $([[ "${WARP}" == "1" ]] && echo 'enabled (internal egress)' || echo 'not enabled')"
echo "  Force IPv4: ${FORCE_IPV4}"
echo
echo "Rate limits:"
echo "  /api/info:     10 requests/minute"
echo "  /api/download: 3 requests/minute"
echo "  /api/playlist: 5 requests/minute"
echo
echo "Health:  curl http://127.0.0.1:${PORT}/health"
echo "Logs:    docker logs -f ${CONTAINER_NAME}"
echo "Stats:   docker stats ${CONTAINER_NAME}"
echo "Cleanup: ${CLEANUP_BIN}"
echo "Installer log: ${LOG_FILE}"
echo
if [[ "${COOKIES_PRESENT}" != "true" && -z "${PROXY}" ]]; then
    echo "Note: if YouTube still answers 'Sign in to confirm you're not a bot',"
    echo "this server IP is flagged. Re-run with RECLIP_WARP=1, cookies from a"
    echo "throwaway account (RECLIP_COOKIES_FILE=/path/to/cookies.txt), or a"
    echo "proxy (RECLIP_PROXY=socks5://host:1080). See README."
    echo
fi
echo "============================================================"
log "Installation finished successfully."
