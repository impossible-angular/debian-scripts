#!/usr/bin/env bash
applyBashFlags
echoG "====================================== DBeaver ==========================================="
echoE " It will:"
echoE "  - Download DBeaver CE .deb package from https://dbeaver.io"
echoE "  - Verify the SHA256 checksum"
echoE "  - Install the .deb package (and dependencies)"
installYesNo

ARCH=$(uname -m) || ARCH="x86_64"
TMP_DIR=$(mktemp -d)
trap 'rm -rf -- "${TMP_DIR}"' EXIT

DBEAVER_FILES_URL="https://dbeaver.io/files"
LATEST_DBEAVER="dbeaver-ce-latest-linux-${ARCH}.deb"
DBEAVER_INSTALL_FILE="${TMP_DIR}/${LATEST_DBEAVER}"
DBEAVER_CHECKSUM_URL="${DBEAVER_FILES_URL}/checksum/${LATEST_DBEAVER}.sha256"
DBEAVER_CHECKSUM_FILE="${TMP_DIR}/${LATEST_DBEAVER}.sha256"

echoG "Downloading .deb and SHA256 checksum..."
wget -cO "${DBEAVER_INSTALL_FILE}" "${DBEAVER_FILES_URL}/${LATEST_DBEAVER}"
# using curl -fsSL instead of wget -cO so HTTP 404 responses fail immediately rather than being written into file
curl -fsSL "${DBEAVER_CHECKSUM_URL}" -o "${DBEAVER_CHECKSUM_FILE}"

verifyingSHA256checksum "${DBEAVER_CHECKSUM_FILE}" "${DBEAVER_INSTALL_FILE}"

echoG "Installing DBeaver CE..."
apt-get install -y "${DBEAVER_INSTALL_FILE}"

echoG "====================================== DBeaver Installed 🎉 ==============================="
