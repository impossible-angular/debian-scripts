#!/usr/bin/env bash
applyBashFlags
echoG "=============================== FFmpeg  =================================================="
echoE " FFmpeg is the leading multimedia framework"
installYesNo

# git ls-remote --tags --refs https://git.ffmpeg.org/ffmpeg.git 'refs/tags/n*'     | awk -F'refs/tags/' '{print $2}'     | grep -v -- '-dev$'     | sort -V     | tail -n 1
TAG="n9.1"
GIT_URL="https://git.ffmpeg.org/ffmpeg.git"
# git ls-remote --tags https://git.ffmpeg.org/ffmpeg.git "refs/tags/n9.1^{}"
EXPECTED_SHA="74e4393595cf2b5857f0da925c4e0dd74ea306e5"

SRC_DIR="/tmp/ffmpeg_build"
BUILD_FFMPEG="ffmpeg"
BUILD_FFPROBE="ffprobe"
LOCAL_BIN="/usr/local/bin"

if [ ! -d "${SRC_DIR}" ]; then
  git clone --depth=1 --branch "${TAG}" "${GIT_URL}" "${SRC_DIR}"
else
  git -C "${SRC_DIR}" remote set-url origin "${GIT_URL}"
  git -C "${SRC_DIR}" fetch --depth=1 origin "refs/tags/${TAG}:refs/tags/${TAG}"
  git -C "${SRC_DIR}" checkout -q "tags/${TAG}"
fi

ACTUAL_SHA="$(git -C "${SRC_DIR}" rev-parse HEAD)"
if [[ "$ACTUAL_SHA" != "$EXPECTED_SHA" ]]; then
  echoR "ERROR: Commit mismatch for $TAG (expected $EXPECTED_SHA, got $ACTUAL_SHA)"
  exit 1
else
  echoG "Expected SHA ${EXPECTED_SHA} for TAG ${TAG} confirmed!"
fi

getDockerImageNameAsHost
echoG "Selected Docker image: ${HOST_DOCKER_IMAGE}"
docker run --rm \
  --name ffmpeg_builder \
  -v "${SRC_DIR}":"${SRC_DIR}" \
  -w "${SRC_DIR}" \
  "${HOST_DOCKER_IMAGE}" \
  bash -lc '
    set -euo pipefail
    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        build-essential \
        pkg-config \
        yasm \
        nasm \
        git \
        ca-certificates \
        zlib1g-dev \
        libass-dev \
        libfreetype6-dev \
        libmp3lame-dev \
        libopus-dev \
        libvorbis-dev \
        libvpx-dev \
        libx264-dev \
        libx265-dev \
        libgnutls28-dev \
        libunistring-dev \
        libnuma-dev
    echo "========================= check pkg-config===================== "
    pkg-config --exists --print-errors --static --libs gnutls
    echo "========================= configure =========================== "
    ./configure \
      --pkg-config-flags="--static" \
      --enable-gpl \
      --enable-libass \
      --enable-libfreetype \
      --enable-libmp3lame \
      --enable-libopus \
      --enable-libvorbis \
      --enable-libvpx \
      --enable-libx264 \
      --enable-libx265 \
      --enable-gnutls
    echo "========================= make =========================== "
    make -j"$(nproc)"
  '
echoG "Building finished in folder ${SRC_DIR}"
echoG "Installing ${BUILD_FFMPEG} ${BUILD_FFPROBE}"
install -m 0755 "${SRC_DIR}/${BUILD_FFMPEG}" ${LOCAL_BIN}/${BUILD_FFMPEG}
install -m 0755 "${SRC_DIR}/${BUILD_FFPROBE}" ${LOCAL_BIN}/${BUILD_FFPROBE}
echoG "${BUILD_FFMPEG} version is: "
${BUILD_FFMPEG} -version
echoG "${BUILD_FFPROBE} version is: "
${BUILD_FFPROBE} -version

if yesNo "Remove build source directory [${SRC_DIR}]?"; then
  rm -rf -- "${SRC_DIR}"
fi

echoG "=============================== FFmpeg installed ========================================="