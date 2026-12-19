#!/usr/bin/env bash
applyBashFlags
echoG "=============================== LTS Node JS  ============================================="
echoE " It will:"
echoE "  - Download NodeJS tarball from https://nodejs.org"
echoE "  - Verify the SHA256 checksum"
echoE "  - Remove previous version if exists"
echoE "  - Extracting tar file to bin, lib, share"
installYesNo

NODE_DIST_URL="https://nodejs.org/dist"
INSTALL_DIR="/usr/local"
SHA_FILE="SHASUMS256.txt"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf -- "${TMP_DIR}"' EXIT

echoG "Detecting latest Node.js LTS..."
getARCHforNode
echoG "ARCH: ${ARCH}"
NODE_VERSION=$(curl -fsSL $NODE_DIST_URL/index.json | jq -r '[.[] | select(.lts != false)][0].version')
echoG "Latest Node LTS: [${NODE_VERSION}]"
NODE_TAR_FILE="node-${NODE_VERSION}-${ARCH}.tar.xz"
echoG "Downloading: [${NODE_TAR_FILE}]"

DOWNLOAD_NODE_URL="${NODE_DIST_URL}/${NODE_VERSION}/${NODE_TAR_FILE}"
NODE_SHA_URL="${NODE_DIST_URL}/${NODE_VERSION}/${SHA_FILE}"
NODE_INSTALL_FILE="${TMP_DIR}/${NODE_TAR_FILE}"
NODE_SHA_FILE="${TMP_DIR}/${SHA_FILE}"

wget -cO "${NODE_INSTALL_FILE}" "${DOWNLOAD_NODE_URL}"
# using curl -fsSL instead of wget -cO so HTTP 404 responses fail immediately rather than being written into "${NODE_SHA_FILE}".
curl -fsSL "${NODE_SHA_URL}" -o "${NODE_SHA_FILE}"

verifyingSHA256checksum "${NODE_SHA_FILE}" "${NODE_INSTALL_FILE}"

echoG "Removing previous Node.js install (if exists)..."
rm -rf \
  "${INSTALL_DIR}/bin/node" \
  "${INSTALL_DIR}/bin/npm" \
  "${INSTALL_DIR}/bin/npx" \
  "${INSTALL_DIR}/include/node" \
  "${INSTALL_DIR}/lib/node_modules" \
  "${INSTALL_DIR}/share/doc/node" \
  "${INSTALL_DIR}/share/systemtap/tapset/node.stp" 2>/dev/null || true

echoG "Extracting ${NODE_INSTALL_FILE}..."
tar -xJf "${NODE_INSTALL_FILE}"

echoG "Installing to ${INSTALL_DIR}..."
tar -xJf "${NODE_INSTALL_FILE}" -C ${INSTALL_DIR} --strip-components=1

echo "Node version is: "
node -v
echo "npm version is: "
npm -v
echoG "=============================== LTS Node JS Installed 🎉 =================================="