#!/usr/bin/env bash
set -euo pipefail

echoG "====================================== Deluge ============================================"
echoE "It will create 'deluge' user and 'deluge' dir with docker script in it."

# continue install or cancel
installYesNo

# create user if not exist
read -r DELUGE_UID DELUGE_GID < <(createSystemUser "deluge")

#  enter base dir and get app full path
if ! DELUGE_DIR="$(enterBaseDirGetAppPathB "/srv" "deluge")"; then
  printf 'Failed to resolve Deluge directory\n' >&2
  exit 1
fi
DELUGE_CONFIG_DIR="${DELUGE_DIR}/config"
DELUGE_DOWNLOADS_DIR="${DELUGE_DIR}/downloads"

# creates config and downloads and set owner
createDirsAndAccess "${DELUGE_UID}:${DELUGE_GID}" "${DELUGE_CONFIG_DIR}, ${DELUGE_DOWNLOADS_DIR}"

# create docker .yml file
echoG "Creating docker .yml file..."
DELUGE_YML="deluge.yml"
echoG "Create ${DELUGE_DIR}/${DELUGE_YML}"
cat <<DLG > "${DELUGE_DIR}/${DELUGE_YML}"
services:
  deluge:
    image: lscr.io/linuxserver/deluge:latest
    container_name: deluge
    restart: unless-stopped
    environment:
      - PUID=${DELUGE_UID}
      - PGID=${DELUGE_GID}
      - TZ=Etc/UTC
      - DELUGE_LOGLEVEL=error #optional
    volumes:
      - ${DELUGE_CONFIG_DIR}:/config
      - ${DELUGE_DOWNLOADS_DIR}:/downloads
    ports:
      - 8112:8112
      - 6881:6881
      - 6881:6881/udp
      - 58846:58846 #optional
    extra_hosts:
      - "host.docker.internal:host-gateway"
DLG

# create docker start .sh file
DELUGE_START_SCRIPT="${DELUGE_DIR}/deluge-start.sh"
echoG "Creating ${DELUGE_START_SCRIPT} ..."
cat <<DLGSH > "${DELUGE_START_SCRIPT}"
#!/usr/bin/env bash
set -euox pipefail

# down
#docker compose -p deluge -f ${DELUGE_YML} down
# up
docker compose -p deluge -f ${DELUGE_YML} up -d
DLGSH

chmod +x "${DELUGE_START_SCRIPT}"

echoE "Go to ${DELUGE_DIR} and run ${DELUGE_START_SCRIPT}"

echoG "=========================== Deluge docker script and dirs ready ========================="