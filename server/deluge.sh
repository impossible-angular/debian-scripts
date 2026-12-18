#!/usr/bin/env bash
applyBashFlags
echoG "====================================== Deluge torrent ===================================="
echoE " It will:"
echoE " - Create the 'deluge' user"
echoE " - Create Deluge directories"
echoE " - Create Docker script"
installYesNo

if ! checkDockerInstallation; then
  echoR "Without Docker, this setup will not work."
  if yesNo "Install it now (Y) or continue without it (n)?"; then
    (
      cd "${DEV_APPS_DIR}" || exit
      ./docker.sh
    )
  else
    echoR "Docker installation skipped."
  fi
fi

# create user if not exist
createSystemUser "deluge"
echoG "USER_UID: ${USER_UID}; USER_GID: ${USER_GID}"

#  enter base dir and get app full path
enterBaseDirGetAppPath "/srv" "deluge"
DELUGE_CONFIG_DIR="${APP_BASE_DIR}/config"
DELUGE_DOWNLOADS_DIR="${APP_BASE_DIR}/downloads"
DELUGE_COMPLETED_DIR="${APP_BASE_DIR}/completed"

# creates config and downloads and set owner
createDirsAndAccess "${USER_UID}:${USER_GID}" "${APP_BASE_DIR}, ${DELUGE_CONFIG_DIR}, ${DELUGE_DOWNLOADS_DIR}, ${DELUGE_COMPLETED_DIR}"

# create docker .yml file
DELUGE_YML="deluge.yml"
cat <<DLG > "${APP_BASE_DIR}/${DELUGE_YML}"
services:
  deluge:
    image: lscr.io/linuxserver/deluge:latest
    container_name: deluge
    restart: unless-stopped
    environment:
      - PUID=${USER_UID}
      - PGID=${USER_GID}
      - TZ=Etc/UTC
      - DELUGE_LOGLEVEL=error #optional
    volumes:
      - ${DELUGE_CONFIG_DIR}:/config
      - ${DELUGE_DOWNLOADS_DIR}:/downloads
      - ${DELUGE_COMPLETED_DIR}:/completed
    ports:
      - 8112:8112
      - 6881:6881
      - 6881:6881/udp
      - 58846:58846 #optional
    extra_hosts:
      - "host.docker.internal:host-gateway"
DLG
echoG "Created ${APP_BASE_DIR}/${DELUGE_YML}"

# create docker start .sh file
DELUGE_START_SCRIPT="deluge-start.sh"
cat <<DLGSH > "${APP_BASE_DIR}/${DELUGE_START_SCRIPT}"
#!/usr/bin/env bash
set -euox pipefail

# down
#docker compose -p deluge -f ${DELUGE_YML} down
# up
docker compose -p deluge -f ${DELUGE_YML} up -d
DLGSH
echoG "Created ${APP_BASE_DIR}/${DELUGE_START_SCRIPT}"

chmod +x "${APP_BASE_DIR}/${DELUGE_START_SCRIPT}"

echoE "Go to ${APP_BASE_DIR} and run ${DELUGE_START_SCRIPT}"
echoB "After docker start go to [http://server_name_or_ip:8112] default password is 'deluge'"

echoG "==================== Deluge Docker setup script and directories are ready. ==============="