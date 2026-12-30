#!/usr/bin/env bash
# Remove a ReClip production installation.
#
# Removes: containers, images, download/cache volumes, the application
# directory, generated config, Nginx site + Cloudflare real-IP config,
# cleanup command and its cron job.
#
# Kept by default (delete explicitly if you really want them gone):
#   * backups            /opt/reclip-backups   (--purge-backups)
#   * cookies/secrets    /opt/reclip-secrets   (--purge-secrets)
#   * Let's Encrypt cert (managed by certbot)  (--purge-cert)
#
# Usage:
#   sudo bash uninstall.sh DOMAIN [--yes] [--purge-backups] [--purge-secrets] [--purge-cert]
set -Eeuo pipefail

DOMAIN=""
ASSUME_YES="${RECLIP_UNINSTALL_YES:-0}"
PURGE_BACKUPS="0"
PURGE_SECRETS="0"
PURGE_CERT="0"

for arg in "$@"; do
    case "${arg}" in
        --yes|-y) ASSUME_YES="1" ;;
        --purge-backups) PURGE_BACKUPS="1" ;;
        --purge-secrets) PURGE_SECRETS="1" ;;
        --purge-cert) PURGE_CERT="1" ;;
        -*) echo "[ERROR] Unknown option: ${arg}" >&2; exit 1 ;;
        *) DOMAIN="${arg}" ;;
    esac
done

APP_DIR="${RECLIP_APP_DIR:-/opt/reclip}"
CONFIG_DIR="${RECLIP_CONFIG_DIR:-/opt/reclip-config}"
SECRETS_DIR="${RECLIP_SECRETS_DIR:-/opt/reclip-secrets}"
BACKUP_DIR="${RECLIP_BACKUP_DIR:-/opt/reclip-backups}"
NGINX_DIR="${RECLIP_NGINX_DIR:-/etc/nginx}"
CLEANUP_BIN="${RECLIP_CLEANUP_BIN:-/usr/local/bin/reclip-cleanup}"
CRON_FILE="${RECLIP_CRON_FILE:-/etc/cron.d/reclip-cleanup}"
WATCHDOG_BIN="${RECLIP_WATCHDOG_BIN:-/usr/local/bin/reclip-warp-watchdog}"
COMPOSE_FILE="docker-compose.production.yml"

die() { printf '[ERROR] %s\n' "$*" >&2; exit 1; }
log() { printf '[ReClip] %s\n' "$*"; }

[[ -n "${DOMAIN}" ]] || die "Usage: sudo bash uninstall.sh DOMAIN [--yes] [--purge-backups] [--purge-secrets] [--purge-cert]"
[[ "${DOMAIN}" =~ ^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+$ ]] \
    || die "Invalid domain: ${DOMAIN}"
if [[ "${EUID}" -ne 0 && "${RECLIP_TEST_MODE:-0}" != "1" ]]; then
    die "Run as root: sudo bash uninstall.sh DOMAIN"
fi

echo "This will remove ReClip for ${DOMAIN}:"
echo "  containers, images, download/cache volumes (downloaded files are lost),"
echo "  ${APP_DIR}, ${CONFIG_DIR}, Nginx site, cleanup command and cron job."
[[ "${PURGE_BACKUPS}" == "1" ]] && echo "  ALSO backups: ${BACKUP_DIR}"
[[ "${PURGE_SECRETS}" == "1" ]] && echo "  ALSO cookies/secrets: ${SECRETS_DIR}"
[[ "${PURGE_CERT}" == "1" ]] && echo "  ALSO Let's Encrypt certificate for ${DOMAIN}"
echo "Kept otherwise: backups, cookies/secrets, certificate."
echo

if [[ "${ASSUME_YES}" != "1" ]]; then
    read -r -p "Type the domain to confirm (${DOMAIN}): " answer
    [[ "${answer}" == "${DOMAIN}" ]] || die "Confirmation did not match; nothing was removed."
fi

# Containers, volumes, images.
if command -v docker >/dev/null 2>&1; then
    if [[ -f "${APP_DIR}/${COMPOSE_FILE}" ]]; then
        (cd "${APP_DIR}" && docker compose -f "${COMPOSE_FILE}" down -v --remove-orphans) || true
    fi
    docker rm -f reclip reclip-bgutil-provider reclip-warp reclip-warp-test 2>/dev/null || true
    docker volume rm reclip-downloads reclip-cache reclip-warp-data 2>/dev/null || true
    docker image rm reclip:production 2>/dev/null || true
    # Provider image tag is pinned in the compose file; remove any tag present.
    docker images --format '{{.Repository}}:{{.Tag}}' \
        | grep -E '^(brainicism/bgutil-ytdlp-pot-provider|caomingjun/warp):' \
        | while IFS= read -r img; do docker image rm "${img}" 2>/dev/null || true; done || true
else
    log "Docker not found; skipping container/volume/image removal."
fi

# Nginx site and shared ReClip config, with rollback if the test fails.
NGINX_BACKUP="$(mktemp -d)"
trap 'rm -rf "${NGINX_BACKUP}"' EXIT
for f in "sites-available/${DOMAIN}" "sites-enabled/${DOMAIN}" "conf.d/reclip-cloudflare.conf"; do
    if [[ -e "${NGINX_DIR}/${f}" || -L "${NGINX_DIR}/${f}" ]]; then
        mkdir -p "${NGINX_BACKUP}/$(dirname "${f}")"
        cp -a "${NGINX_DIR}/${f}" "${NGINX_BACKUP}/${f}" 2>/dev/null || true
    fi
done
rm -f "${NGINX_DIR}/sites-enabled/${DOMAIN}" \
      "${NGINX_DIR}/sites-available/${DOMAIN}" \
      "${NGINX_DIR}/conf.d/reclip-cloudflare.conf"
if [[ "${PURGE_CERT}" == "1" ]]; then
    rm -f "${NGINX_DIR}/ssl/${DOMAIN}.pem" "${NGINX_DIR}/ssl/${DOMAIN}.key"
fi
if command -v nginx >/dev/null 2>&1; then
    if nginx -t; then
        systemctl reload nginx || true
    else
        log "Nginx test failed after removal; restoring previous Nginx files."
        cp -a "${NGINX_BACKUP}/." "${NGINX_DIR}/" 2>/dev/null || true
        nginx -t || true
        die "Uninstall stopped at the Nginx step; containers/volumes are already removed."
    fi
fi

rm -f "${CLEANUP_BIN}" "${WATCHDOG_BIN}" "${CRON_FILE}"
rm -rf "${APP_DIR}" "${CONFIG_DIR}"

if [[ "${PURGE_SECRETS}" == "1" ]]; then
    rm -rf "${SECRETS_DIR}"
    log "Secrets removed: ${SECRETS_DIR}"
fi
if [[ "${PURGE_BACKUPS}" == "1" ]]; then
    rm -rf "${BACKUP_DIR}"
    log "Backups removed: ${BACKUP_DIR}"
fi
if [[ "${PURGE_CERT}" == "1" ]] && command -v certbot >/dev/null 2>&1; then
    certbot delete --non-interactive --cert-name "${DOMAIN}" || \
        log "Could not delete the certificate with certbot; remove it manually if needed."
fi

log "ReClip for ${DOMAIN} has been removed."
if [[ "${PURGE_BACKUPS}" != "1" ]]; then
    log "Backups kept in ${BACKUP_DIR} (remove with --purge-backups)."
fi
if [[ "${PURGE_SECRETS}" != "1" ]]; then
    log "Cookies/secrets kept in ${SECRETS_DIR} (remove with --purge-secrets)."
fi
exit 0
