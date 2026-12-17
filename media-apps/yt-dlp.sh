#!/usr/bin/env bash
applyBashFlags
echoG "=============================== YouTube downloader  ======================================"
echoE " It will:"
echoE " - Clone source from Git"
echoE " - Verify commit SHA"
echoE " - Build yt-dlp binary"
echoE " - Install yt-dlp"
echoE " - Install yt-dlp-ia helper script for better partial extraction"
installYesNo

# install dependency
if ! checkYtDlpDependencies; then
  echoR "Some dependencies for yt-dlp are missing."
  if yesNo "Install them now (Y) or continue without them (n)?"; then
    installYtDlpDependencies
  else
    echoE "Skipped installing dependencies."
  fi
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf -- "${TMP_DIR}"' EXIT

TAG="2026.12.12"
GIT_URL="https://github.com/yt-dlp/yt-dlp.git"
# get EXPECTED_SHA
# git ls-remote --tags https://github.com/yt-dlp/yt-dlp.git "refs/tags/2026.12.12"
EXPECTED_SHA="86991dfea6bcfd83eb25c29579026f60460aed13"

YT_DLP_SRC_DIR="${TMP_DIR}/yt-dlp"
YT_DLP_INSTALL_PATH="/usr/local/bin/yt-dlp"

git clone --depth=1 --branch "${TAG}" "${GIT_URL}" "${YT_DLP_SRC_DIR}"

ACTUAL_SHA="$(git -C "${YT_DLP_SRC_DIR}" rev-parse HEAD)"
if [[ "$ACTUAL_SHA" != "$EXPECTED_SHA" ]]; then
  echoR "ERROR: Commit mismatch for $TAG (expected $EXPECTED_SHA, got $ACTUAL_SHA)"
  exit 1
else
  echoG "Expected SHA ${EXPECTED_SHA} for TAG ${TAG} confirmed!"
fi

getDockerImageNameAsHost
echoG "Selected Docker image: ${HOST_DOCKER_IMAGE}"
docker run --rm \
  -v "${YT_DLP_SRC_DIR}":"${YT_DLP_SRC_DIR}" \
  -w "${YT_DLP_SRC_DIR}" \
  "${HOST_DOCKER_IMAGE}" \
  bash -lc '
    set -euo pipefail
    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        lsb-release \
        make \
        python3 \
        zip \
        git \
        ca-certificates
    make yt-dlp
  '
echoG "Building finished in folder ${YT_DLP_SRC_DIR}"
echoG "Installing ${YT_DLP_SRC_DIR}/yt-dlp"
install -m 0755 "${YT_DLP_SRC_DIR}/yt-dlp" ${YT_DLP_INSTALL_PATH}
install -m 0755 "${HELPER_FILES_DIR}/${YT_DLP_IA_SCRIPT}.sh" "/usr/local/bin/${YT_DLP_IA_SCRIPT}"
install -m 0755 ./yt-dlp-ia.sh "/usr/local/bin/yt-dlp-ia"
echoG "yt-dlp version is: "
yt-dlp --version
echoG "yt-dlp-ia version is: "
yt-dlp-ia -v
echoG "=============================== YouTube downloader installed ============================="