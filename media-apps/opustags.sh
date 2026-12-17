#!/usr/bin/env bash
applyBashFlags
echoG "=============================== opustags  ================================================"
echoE " View and edit Ogg Opus comments."
installYesNo

# git ls-remote --tags --refs https://github.com/fmang/opustags.git 'refs/tags/*'
TAG="1.10.1"
GIT_URL="https://github.com/fmang/opustags.git"
# git ls-remote --tags https://github.com/fmang/opustags.git "refs/tags/1.10.1"
EXPECTED_SHA="d9b051210ba756d28086c9b75e983e84ae11e730"

SRC_DIR="/tmp/opustags_build"
BUILD_OPUSTAGS="opustags"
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
      cmake \
      pkg-config \
      libogg-dev
    echo "========================= cmake =========================== "
    cmake -B build -DCMAKE_BUILD_TYPE=Release
    cmake --build build -j"$(nproc)"
  '
echoG "Building finished in folder ${SRC_DIR}"
echoG "Installing ${BUILD_OPUSTAGS}"
install -m 0755 "${SRC_DIR}/build/${BUILD_OPUSTAGS}" ${LOCAL_BIN}/${BUILD_OPUSTAGS}
echoG "${BUILD_OPUSTAGS} version is: "
${BUILD_OPUSTAGS} -h

if yesNo "Remove build source directory [${SRC_DIR}]?"; then
  rm -rf -- "${SRC_DIR}"
fi

echoG "=============================== opustags installed ======================================="