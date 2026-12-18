#!/usr/bin/env bash
applyBashFlags
echoG "====================================== Docker ============================================"
echoE " It will:"
echoE " - Add Docker's official GPG key"
echoE " - Add the repository to Apt sources:"
echoE " - Install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin"
installYesNo

# Add Docker's official GPG key:
apt update
apt install ca-certificates curl
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc

# Add the repository to Apt sources:
tee /etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: $(. /etc/os-release && echo "$VERSION_CODENAME")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF

apt update

# Install Docker core and cli
apt install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# check status
systemctl status docker --no-pager
echoB "If Docker is not running, start it manually."
if yesNo "Execute [systemctl start docker]?"; then
  systemctl start docker
fi

echoB "Testing docker under ROOT"
docker run -rm hello-world

if yesNo "Do you want to add your work user to the docker group?"; then
  if setTargetDesktopUser; then
    usermod -aG docker "${TARGET_USER}"
    newgrp docker
    echoG "Testing docker under work user: ${TARGET_USER}"
    su - "${TARGET_USER}" -c "docker run -rm hello-world"
  fi
fi


if yesNo "Do you want to install Docker Desktop?"; then
  URL_DOCKER_DESKTOP=https://desktop.docker.com/linux/main/amd64/docker-desktop-amd64.deb
  TMP_DIR=$(mktemp -d)
  trap 'rm -rf -- "${TMP_DIR}"' EXIT
  DOCKER_DESKTOP_INSTALL_FILE="${TMP_DIR}/docker-desktop-amd64.deb"

  wget -cO "${DOCKER_DESKTOP_INSTALL_FILE}" "${URL_DOCKER_DESKTOP}"
  apt-get install "${DOCKER_DESKTOP_INSTALL_FILE}"
  echoG "Ignore this message."
  echoE "couldn't be accessed by user '_apt'. - pkgAcquire::Run (13: Permission denied)"
  echoG "Generate gpg key for Docker Desktop"
  echoE "gpg --generate-key"
  echoG "And run pass init"
  echoE "pass init key-3ABCD1234EF56G78-example"
fi

echoG "====================================== Docker Installed =================================="