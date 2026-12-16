exportGlobalVars() {
  # Define Colors
  RED='\033[1;31m'
  GREEN='\033[1;32m'
  CYAN='\033[1;36m'
  NC='\033[0m' # No Color (Reset)
  export RED GREEN CYAN NC
  # Paths
  HELPER_FILES_DIR="$(pwd)/helper-files"
  LOG_FILE="$(pwd)/log.txt"
  export HELPER_FILES_DIR LOG_FILE
  # Flags
  BASH_FLAGS="-euo pipefail"
  export BASH_FLAGS
}
export -f exportGlobalVars

echoE() {
  echo -e "${1:-}"
}
export -f echoE

echoG() {
  echo -e "${GREEN}${1:-}${NC}"
}
export -f echoG

echoB() {
  echo -e "${CYAN}${1:-}${NC}"
}
export -f echoB

echoR() {
  echo -e "${RED}${1:-}${NC}"
}
export -f echoR

# use: enterBaseDirGetAppPathB "/srv" "jellyfin"
# return: APP_BASE_DIR={input dir}/jellyfin
enterBaseDirGetAppPathB() {
  local DEFAULT_DIR="${1:-/}"
  # remove lead and back slash
  local APP_DIR="${2:-}"
  APP_DIR="${APP_DIR#/}"   # remove leading slash
  APP_DIR="${APP_DIR%/}"   # remove trailing slash
  # check parameters
  if [ -z "$APP_DIR" ]; then
      echoR 'App dir should be specified'
      exit 1
  fi

  local INPUT_BASE_DIR=""
  local BASE_DIR=""

  # Print colored PROMPT to stderr/tty so stdout stays clean if captured with $(...)
  printf '%b%s%b' "${CYAN}" "Enter base dir where ${APP_DIR} dir will be created (default: ${DEFAULT_DIR}): " "${NC}" >&2
  read -r INPUT_BASE_DIR || true
  BASE_DIR="${INPUT_BASE_DIR:-${DEFAULT_DIR}}"
  APP_BASE_DIR="${BASE_DIR%/}/${APP_DIR}"
}
export -f enterBaseDirGetAppPathB

# it will continue install for 'y' or stop for empty or 'n'
# use: installYesNo
installYesNo() {
  printf '%b%s%b' "${CYAN}" "Install? [Y/n]: " "${NC}" >&2
  read -r YES_NO || true
  if [ ! "${YES_NO^^}" = 'Y' ]; then
    echoR "Installation canceled!"
    exit 1
  fi
}
export -f installYesNo

# get same version of docker as host
# is need to make some app from the source
# let compile inside docker without install dev tools on host
getDockerImageNameAsHost() {
  if [[ ! -r /etc/os-release ]]; then
    echo "Cannot read /etc/os-release; defaulting to debian:trixie" >&2
    HOST_DOCKER_IMAGE="debian:trixie"
    return 0
  fi

  # shellcheck disable=SC1091
  . /etc/os-release

  local distro_id="${ID:-debian}"
  local codename="${VERSION_CODENAME:-}"

  case "$distro_id" in
    debian)
      # Map testing/sid codenames if needed, otherwise use VERSION_CODENAME
      HOST_DOCKER_IMAGE="debian:${codename:-trixie}"
      ;;
    ubuntu)
      HOST_DOCKER_IMAGE="ubuntu:${codename:-noble}"
      ;;
    *)
      echo "Unsupported distro ID '$distro_id'; falling back to debian:trixie" >&2
      HOST_DOCKER_IMAGE="debian:trixie"
      ;;
  esac
  printf '%s\n' "${HOST_DOCKER_IMAGE}"
}
export -f getDockerImageNameAsHost


# create user if not exist
# use: createSystemUser "mysql"
# export USER_UID, USER_GID
createSystemUser() {
  local USER="$1"

  if ! id "${USER}" >/dev/null 2>&1; then
    useradd --system --no-create-home --shell /usr/sbin/nologin "${USER}"
    echoG "Created used ${USER}"
  else
    echoG "User [${USER}] already exist"
  fi

  USER_UID="$(id -u "${USER}")"
  USER_GID="$(id -g "${USER}")"
  export USER_UID USER_GID
}
export -f createSystemUser

# create dirs and apply access
createDirsAndAccess() {
  local PARAM_OWNER="${1:-}"
  local PARAM_DIRS="${2:-}"

  if [[ -z "${PARAM_OWNER}" ]]; then
    echoR "Owner (UID:GID) is required!"
    exit 1
  fi

  if [[ -z "${PARAM_DIRS}" ]]; then
    echoR "At least one directory is required!"
    exit 1
  fi

  # Split comma-separated list into an array and trim whitespace
  local IFS=','
  local -a DIRS_ARR
  read -ra DIRS_ARR <<< "${PARAM_DIRS}"

  local DIR TRIMMED_DIR
  for DIR in "${DIRS_ARR[@]}"; do
    # Trim leading and trailing whitespace
    TRIMMED_DIR="${DIR#"${DIR%%[![:space:]]*}"}"
    TRIMMED_DIR="${TRIMMED_DIR%"${TRIMMED_DIR##*[![:space:]]}"}"

    [[ -z "${TRIMMED_DIR}" ]] && continue

    echoG "Creating ${TRIMMED_DIR} and setting ownership to ${PARAM_OWNER}"
    mkdir -p "${TRIMMED_DIR}"
    chown -R "${PARAM_OWNER}" "$TRIMMED_DIR"
    chmod -R u+rwX,g+rX,o-rwx "$TRIMMED_DIR"
    echoE "Done"
  done
}
export -f createDirsAndAccess

# Check if the script is running under root
checkRootAccess() {
  if [ "$EUID" -ne 0 ]; then
    echoR "Please run this script with 'su -' or 'sudo'."
    exit 1
  fi
}
export -f checkRootAccess

# Ask for the target (desktop) user (that will use all installed apps)
getTargetDesktopUser() {
  if [[ -z "${TARGET_USER:-}" ]]; then
    echoG " =========================================================================================="
    echoG " Most apps will be installed and configured to run under your non-root (work) user account."
    read -r -p "  Enter the desktop username: " TARGET_USER
  fi
  if [[ -z "${TARGET_USER}" ]]; then
      echoR "Error: Target desktop username cannot be empty."
      return 1
  fi

  TARGET_HOME_DIR="$(getent passwd "${TARGET_USER}" | cut -d: -f6 || true)"
  if [[ -z "${TARGET_HOME_DIR}" || ! -d "${TARGET_HOME_DIR}" ]]; then
      echoR "Error: Home directory not found for user '${TARGET_USER}'."
      return 1
  fi

  TARGET_INSTALL_DIR="${TARGET_HOME_DIR}/.local/share"
  TARGET_CONFIG_DIR="${TARGET_HOME_DIR}/.config"
  export TARGET_USER TARGET_HOME_DIR TARGET_INSTALL_DIR TARGET_CONFIG_DIR
}
export -f getTargetDesktopUser

activateXTraceBashFlags() {
  BASH_FLAGS="-euxo pipefail" #-x turn on xtrace
  echoB "------------------------------------------------------------"
  echoG " xtrace activated for all scripts. Press Enter to continue. "
  echoB "------------------------------------------------------------"
}
export -f activateXTraceBashFlags

applyBashFlags() {
  # shellcheck disable=SC2086
  set ${BASH_FLAGS}
}
export -f applyBashFlags

yesNo() {
  local promptText="${1:-Continue}"
  local yesNoReply=""

  printf '%b%s%b' "${CYAN:-}" "$promptText} [Y/n]: " "${NC:-}" >&2
  read -r yesNoReply || true
  case "${yesNoReply,,}" in
      "y"|"yes")
        return 0 ;;
      *)
        return 1 ;;
  esac
}
export -f yesNo
