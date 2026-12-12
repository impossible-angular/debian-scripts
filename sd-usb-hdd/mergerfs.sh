#!/usr/bin/env bash

set -euo pipefail
clear

resolve_docker_image() {
  if [[ ! -r /etc/os-release ]]; then
    echo "Cannot read /etc/os-release; defaulting to debian:trixie" >&2
    DOCKER_IMAGE="debian:trixie"
    return 0
  fi

  # shellcheck disable=SC1091
  . /etc/os-release

  local distro_id="${ID:-debian}"
  local codename="${VERSION_CODENAME:-}"

  case "$distro_id" in
    debian)
      # Map testing/sid codenames if needed, otherwise use VERSION_CODENAME
      DOCKER_IMAGE="debian:${codename:-trixie}"
      ;;
    ubuntu)
      DOCKER_IMAGE="ubuntu:${codename:-noble}"
      ;;
    *)
      echo "Unsupported distro ID '$distro_id'; falling back to debian:trixie" >&2
      DOCKER_IMAGE="debian:trixie"
      ;;
  esac
}

MERGERFS_TMP="/tmp/mergerfs"
rm -rf "${MERGERFS_TMP:?}"

echoG "Fetching latest MergerFS from git..."
git clone https://github.com/trapexit/mergerfs.git "${MERGERFS_TMP}"
cd "${MERGERFS_TMP}"
git fetch --tags
git checkout "$(git describe --tags "$(git rev-list --tags --max-count=1)")"

echoB "To build MergerFS you need install [build-essential git make g++ pkg-config debhelper libattr1-dev pandoc]"
echoB "Do you want to install these packages and build mergerfs locally or use a docker"
read -r -p "[local/docker]? : " L_D
if [ "${L_D^^}" = 'LOCAL' ]; then
  apt update
  apt install -y build-essential git make g++ pkg-config debhelper libattr1-dev pandoc
  echoG "Make MergerFS from source [${MERGERFS_TMP}]"
  make deb
else
  resolve_docker_image
  echoG "Selected Docker image: ${DOCKER_IMAGE}"
  docker run --rm \
    -v "${MERGERFS_TMP}":"${MERGERFS_TMP}" \
    -w "${MERGERFS_TMP}" \
    "${DOCKER_IMAGE}" \
    bash -lc '
      set -euo pipefail
      apt-get update
      DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        build-essential git make g++ pkg-config debhelper dpkg-dev libattr1-dev pandoc ca-certificates lsb-release
      make deb
    '
fi

set -euo pipefail
echoG "Build finished. Output file is:"
ls ${MERGERFS_TMP}/build/pkgs/mergerfs_*.deb
echoG "Install?"
read -r -p "[y/n]: " YES_NO
if [ ! "${YES_NO^^}" = 'Y' ]; then
  echoR "Installation canceled!"
  exit 0
fi

dpkg -i ./build/pkgs/mergerfs_*.deb
apt -f install -y
mergerfs --version