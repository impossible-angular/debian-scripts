#!/usr/bin/env bash
set -euo pipefail

echoG "====================================== Jellyfin ===================================="
echoE "It will create 'jellyfin' user and create jellyfin dir with docker script in it."

echoB "Install?"; read -r -p '[y/n]: ' YES_NO
if [ ! "${YES_NO^^}" = 'Y' ]; then
  echoR "Installation canceled!"
  exit 0
fi

# create user if not exist
if ! id jellyfin >/dev/null 2>&1; then
  useradd --system --no-create-home --shell /usr/sbin/nologin jellyfin
fi
JELLYFIN_UID="$(id -u jellyfin)"
JELLYFIN_GID="$(id -g jellyfin)"

#  create dirs if not exist
echoB "Enter path for [jellyfin] dir. For [/srv/jellyfin] enter: [/srv] : "
read -r -p 'Path: ' JELLYFIN_ROOT_DIR
JELLYFIN_DIR="${JELLYFIN_ROOT_DIR}/jellyfin"

echoG "Create ${JELLYFIN_DIR}/config, ${JELLYFIN_DIR}/cache, ${JELLYFIN_DIR}/media"
mkdir -p "${JELLYFIN_DIR}/config"
mkdir -p "${JELLYFIN_DIR}/cache"
mkdir -p "${JELLYFIN_DIR}/media"

chown -R "${JELLYFIN_UID}:${JELLYFIN_GID}" \
  "${JELLYFIN_DIR}/config" \
  "${JELLYFIN_DIR}/cache" \
  "${JELLYFIN_DIR}/media"
chmod -R u+rwX,g+rX,o-rwx \
  "${JELLYFIN_DIR}/config" \
  "${JELLYFIN_DIR}/cache" \
  "${JELLYFIN_DIR}/media"

# create docker .yml file
echoG "Create ${JELLYFIN_DIR}/jellyfin.yml"
cat <<JLF > "${JELLYFIN_DIR}/jellyfin.yml"
services:
  jellyfin:
    image: "jellyfin/jellyfin"
    container_name: "jellyfin"
    restart: "unless-stopped"
    user: "${JELLYFIN_UID}:${JELLYFIN_GID}"
    ports:
      - "8096:8096/tcp"
      - "7359:7359/udp"
    volumes:
      - "${JELLYFIN_DIR}/config:/config"
      - "${JELLYFIN_DIR}/cache:/cache"
      - "${JELLYFIN_DIR}/media:/media"
    extra_hosts:
      - "host.docker.internal:host-gateway"
JLF

# create docker start .sh file
echoG "Create ${JELLYFIN_DIR}/jellyfin-start.sh"
cat <<JLFSH > "${JELLYFIN_DIR}/jellyfin-start.sh"
#!/usr/bin/env bash
set -euox pipefail

# down
#docker compose -p jellyfin -f jellyfin.yml down
# up
docker compose -p jellyfin -f jellyfin.yml up -d
JLFSH

chmod +x "${JELLYFIN_DIR}/jellyfin-start.sh"

echoG "Go to ${JELLYFIN_DIR} and run ./jellyfin-start.sh"