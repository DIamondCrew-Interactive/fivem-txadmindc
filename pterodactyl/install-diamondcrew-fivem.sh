#!/bin/bash
set -Eeuo pipefail

fail() {
    echo "[DiamondCrew installer] ERROR: $*" >&2
    exit 1
}

info() {
    echo "[DiamondCrew installer] $*" >&2
}

need_cmd() {
    command -v "$1" >/dev/null 2>&1 || fail "Missing required command: $1"
}

SERVER_DIR="/mnt/server"
ARTIFACT_INDEX="https://runtime.fivem.net/artifacts/fivem/build_proot_linux/master/"
TXADMIN_REPO="https://github.com/DIamondCrew-Interactive/fivem-txadmindc"
TXADMIN_VERSION="${TXADMIN_VERSION:-v1.0.15}"
TXADMIN_SHA256="${TXADMIN_SHA256:-6c133d7c66eb6397903a8a4a9446e268f8a566d9556c148854650515f6570b3c}"
TXADMIN_URL="${TXADMIN_REPO}/releases/download/${TXADMIN_VERSION}/monitor.zip"
CFX_DIR="${SERVER_DIR}/alpine/opt/cfx-server"
MONITOR_DIR="${CFX_DIR}/citizen/system_resources/monitor"
MONITOR_BACKUP_DIR="${CFX_DIR}/citizen/system_resources/monitor.stock"

mkdir -p "${SERVER_DIR}"
cd "${SERVER_DIR}"

info "Installing required tools"
apt-get update
apt-get install -y ca-certificates curl grep sed tar unzip xz-utils

need_cmd curl
need_cmd grep
need_cmd sed
need_cmd tar
need_cmd unzip
need_cmd sha256sum

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

resolve_artifact_url() {
    local configured="${FXSERVER_ARTIFACT_URL:-latest}"

    if [ -n "${configured}" ] && [ "${configured}" != "latest" ]; then
        printf '%s\n' "${configured}"
        return 0
    fi

    info "Resolving latest Linux FXServer artifact"
    local page url
    page="$(curl -fsSL --retry 3 --connect-timeout 20 "${ARTIFACT_INDEX}")" \
        || fail "Could not read FXServer artifact index"

    url="$(printf '%s' "${page}" \
        | grep -Eo 'https://runtime\.fivem\.net/artifacts/fivem/build_proot_linux/master/[0-9]+-[[:xdigit:]]+/fx\.tar\.xz' \
        | sed -n '1p' || true)"
    if [ -z "${url}" ]; then
        local rel
        rel="$(printf '%s' "${page}" \
            | grep -Eo 'href="(\./)?[0-9]+-[[:xdigit:]]+/fx\.tar\.xz"' \
            | sed -E 's/^href="(\.\/)?//; s/"$//' \
            | sed -n '1p' || true)"
        [ -n "${rel}" ] || fail "Could not find fx.tar.xz in FXServer artifact index"
        url="${ARTIFACT_INDEX}${rel}"
    fi
    printf '%s\n' "${url}"
}

info "Downloading DiamondCrew txAdmin ${TXADMIN_VERSION}: ${TXADMIN_URL}"
curl -fL --retry 3 --connect-timeout 30 "${TXADMIN_URL}" -o "${TMP_DIR}/monitor.zip" \
    || fail "DiamondCrew txAdmin monitor.zip download failed"

info "Verifying DiamondCrew txAdmin SHA256"
printf '%s  %s\n' "${TXADMIN_SHA256}" "${TMP_DIR}/monitor.zip" | sha256sum -c - \
    || fail "DiamondCrew txAdmin SHA256 mismatch"

unzip -tq "${TMP_DIR}/monitor.zip" \
    || fail "DiamondCrew txAdmin ZIP integrity check failed"

info "Extracting DiamondCrew txAdmin monitor"
mkdir -p "${TMP_DIR}/monitor-extract"
unzip -q "${TMP_DIR}/monitor.zip" -d "${TMP_DIR}/monitor-extract" \
    || fail "DiamondCrew txAdmin ZIP extraction failed"

[ -d "${TMP_DIR}/monitor-extract/monitor" ] \
    || fail "DiamondCrew txAdmin ZIP must contain top-level monitor directory"

for required in \
    entrypoint.js \
    fxmanifest.lua \
    core/index.js \
    panel/index.html \
    nui/index.html \
    panel/images/diamond-circle-logo.png \
    nui/images/diamond-circle-logo.png \
    diamondcrew-build.json
do
    [ -e "${TMP_DIR}/monitor-extract/monitor/${required}" ] || fail "Downloaded monitor is missing ${required}"
done

ARTIFACT_URL="$(resolve_artifact_url)"
info "Downloading Linux FXServer artifact: ${ARTIFACT_URL}"
curl -fL --retry 3 --connect-timeout 30 "${ARTIFACT_URL}" -o "${TMP_DIR}/fxserver.tar.xz" \
    || fail "FXServer artifact download failed"

CHAT_DIR="${CFX_DIR}/citizen/system_resources/chat"
if [ -d "${CHAT_DIR}" ]; then
    info "Keeping the existing (customised) chat resource"
    cp -a "${CHAT_DIR}" "${TMP_DIR}/chat-keep" || fail "Could not back up chat resource"
fi

info "Extracting FXServer into ${SERVER_DIR}"
tar -xJf "${TMP_DIR}/fxserver.tar.xz" -C "${SERVER_DIR}" \
    || fail "FXServer artifact extraction failed"

if [ -d "${TMP_DIR}/chat-keep" ]; then
    rm -rf "${CHAT_DIR}"
    cp -a "${TMP_DIR}/chat-keep" "${CHAT_DIR}" || fail "Could not restore chat resource"
fi

[ -f "${CFX_DIR}/FXServer" ] \
    || fail "FXServer artifact did not create alpine/opt/cfx-server/FXServer"

[ -d "${CFX_DIR}/citizen/system_resources" ] \
    || fail "FXServer artifact did not create alpine/opt/cfx-server/citizen/system_resources"

if [ -d "${MONITOR_DIR}" ]; then
    if [ ! -d "${MONITOR_BACKUP_DIR}" ]; then
        info "Backing up stock monitor to alpine/opt/cfx-server/citizen/system_resources/monitor.stock"
        cp -a "${MONITOR_DIR}" "${MONITOR_BACKUP_DIR}" \
            || fail "Could not back up stock monitor"
    else
        info "Stock monitor backup already exists; keeping it"
    fi

    case "${MONITOR_DIR}" in
        "${CFX_DIR}/citizen/system_resources/monitor")
            rm -rf "${MONITOR_DIR}"
            ;;
        *)
            fail "Refusing to remove unexpected monitor path: ${MONITOR_DIR}"
            ;;
    esac
else
    info "Stock monitor directory was not present; continuing"
fi

cp -a "${TMP_DIR}/monitor-extract/monitor" "${MONITOR_DIR}" \
    || fail "Could not install DiamondCrew monitor directory"

for required in \
    entrypoint.js \
    fxmanifest.lua \
    core/index.js \
    panel/index.html \
    nui/index.html \
    panel/images/diamond-circle-logo.png \
    nui/images/diamond-circle-logo.png \
    diamondcrew-build.json
do
    [ -e "${MONITOR_DIR}/${required}" ] || fail "Installed monitor is missing ${required}"
done

mkdir -p "${SERVER_DIR}/txData" "${SERVER_DIR}/server-data"

info "Install complete"
info "FXServer is installed in ${SERVER_DIR}"
info "DiamondCrew txAdmin monitor is installed in alpine/opt/cfx-server/citizen/system_resources/monitor"
info "txData and server-data directories exist and were not removed"
