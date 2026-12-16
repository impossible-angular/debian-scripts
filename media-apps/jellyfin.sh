#!/usr/bin/env bash
applyBashFlags

echoG "====================================== Jellyfin =========================================="
echoE "It will create the 'jellyfin' user and the Jellyfin directories, including the Docker script."

# continue install or cancel
installYesNo

# create user if not exist
createSystemUser "jellyfin"
echoG "USER_UID: ${USER_UID}; USER_GID: ${USER_GID}"

#  enter base dir and get app full path
enterBaseDirGetAppPathB "/srv" "jellyfin"
JELLYFIN_CONFIG_DIR="${APP_BASE_DIR}/config"
JELLYFIN_CACHE_DIR="${APP_BASE_DIR}/cache"
JELLYFIN_MEDIA_DIR="${APP_BASE_DIR}/media"

# creates config and downloads and set owner
createDirsAndAccess "${USER_UID}:${USER_GID}" "${APP_BASE_DIR}, ${JELLYFIN_CONFIG_DIR}, ${JELLYFIN_CACHE_DIR}, ${JELLYFIN_MEDIA_DIR}"

# create docker .yml file
JELLYFIN_YML="jellyfin.yml"
cat <<JLF > "${APP_BASE_DIR}/${JELLYFIN_YML}"
services:
  jellyfin:
    image: "jellyfin/jellyfin"
    container_name: "jellyfin"
    restart: "unless-stopped"
    user: "${USER_UID}:${USER_GID}"
    ports:
      - "8096:8096/tcp"
      - "7359:7359/udp"
    volumes:
      - "${JELLYFIN_CONFIG_DIR}:/config"
      - "${JELLYFIN_CACHE_DIR}:/cache"
      - "${JELLYFIN_MEDIA_DIR}:/media"
    extra_hosts:
      - "host.docker.internal:host-gateway"
JLF
echoG "Created ${APP_BASE_DIR}/${JELLYFIN_YML}"


# create docker start .sh file
JELLYFIN_START_SCRIPT="jellyfin-start.sh"
cat <<JLFSH > "${APP_BASE_DIR}/${JELLYFIN_START_SCRIPT}"
#!/usr/bin/env bash
set -euox pipefail

# down
#docker compose -p jellyfin -f ${JELLYFIN_YML} down
# up
docker compose -p jellyfin -f ${JELLYFIN_YML} up -d
JLFSH
echoG "Created ${APP_BASE_DIR}/${JELLYFIN_START_SCRIPT}"

chmod +x "${APP_BASE_DIR}/${JELLYFIN_START_SCRIPT}"

echoE "Go to ${APP_BASE_DIR} and run ${JELLYFIN_START_SCRIPT}"
echoB "After docker start go to [http://server_name_or_ip:8096] follow instruction"

echoG "================== Jellyfin Docker setup script and directories are ready. ==============="