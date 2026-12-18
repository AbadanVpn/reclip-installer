#!/usr/bin/env bash
# Update an existing ReClip production installation.
#
# The installer itself is idempotent: it backs up the current generated
# configuration, fast-forwards the upstream checkout, rebuilds the image
# (fresh yt-dlp/Deno/PO-token plugin), recreates the containers and
# verifies /health. Existing cookies and proxy settings are preserved.
#
# Usage:
#   sudo bash update.sh DOMAIN [EMAIL]
#   curl -fsSL https://raw.githubusercontent.com/AbadanVpn/reclip-installer/main/update.sh \
#       | sudo bash -s -- reclip.example.com
set -Eeuo pipefail

DOMAIN="${1:-}"
EMAIL="${2:-}"
APP_DIR="${RECLIP_APP_DIR:-/opt/reclip}"
INSTALLER_REF="${RECLIP_INSTALLER_REF:-main}"

die() { printf '[ERROR] %s\n' "$*" >&2; exit 1; }

[[ -n "${DOMAIN}" ]] || die "Usage: sudo bash update.sh DOMAIN [EMAIL]"
[[ "${DOMAIN}" =~ ^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+$ ]] \
    || die "Invalid domain: ${DOMAIN}"
if [[ "${EUID}" -ne 0 && "${RECLIP_TEST_MODE:-0}" != "1" ]]; then
    die "Run as root: sudo bash update.sh DOMAIN [EMAIL]"
fi
[[ -d "${APP_DIR}" ]] || die "ReClip is not installed in ${APP_DIR}; run install.sh first."

# Prefer a local install.sh next to this script (cloned repository);
# otherwise download the installer from the same repository/ref.
SCRIPT_DIR=""
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
    SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi

if [[ -n "${SCRIPT_DIR}" && -f "${SCRIPT_DIR}/install.sh" ]]; then
    echo "[ReClip] Updating with local installer: ${SCRIPT_DIR}/install.sh"
    exec bash "${SCRIPT_DIR}/install.sh" "${DOMAIN}" "${EMAIL}"
fi

TMP_INSTALLER="$(mktemp)"
trap 'rm -f "${TMP_INSTALLER}"' EXIT
echo "[ReClip] Downloading installer (${INSTALLER_REF})..."
curl -fsSL --max-time 60 \
    "https://raw.githubusercontent.com/AbadanVpn/reclip-installer/${INSTALLER_REF}/install.sh" \
    -o "${TMP_INSTALLER}"
bash -n "${TMP_INSTALLER}" || die "Downloaded installer failed the syntax check; aborting."
echo "[ReClip] Updating..."
bash "${TMP_INSTALLER}" "${DOMAIN}" "${EMAIL}"
