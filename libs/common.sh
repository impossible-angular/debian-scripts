exportGlobalVars() {
  # Define Colors
  RED='\033[1;31m'
  GREEN='\033[1;32m'
  CYAN='\033[1;36m'
  NC='\033[0m' # No Color (Reset)
  export RED GREEN CYAN NC
  # Codes
  EXIT_SUBMENU=2
  export EXIT_SUBMENU
  # Paths
  WORK_DIR=$(pwd)
  HELPER_FILES_DIR="${WORK_DIR}/helper-files"
  DEV_APPS_DIR="${WORK_DIR}/dev-apps"
  MEDIA_APPS_DIR="${WORK_DIR}/media-apps"
  LOG_FILE="${WORK_DIR}/log.txt"
  YT_DLP_IA_SCRIPT="yt-dlp-ia"
  export HELPER_FILES_DIR DEV_APPS_DIR MEDIA_APPS_DIR
  export LOG_FILE YT_DLP_IA_SCRIPT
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

# use: enterBaseDirGetAppPath "/srv" "jellyfin"
# return: APP_BASE_DIR={input dir}/jellyfin
enterBaseDirGetAppPath() {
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
  export APP_BASE_DIR
}
export -f enterBaseDirGetAppPath

yesNo() {
  local promptText="${1:-Continue}"
  local yesNoReply=""

  printf '%b%s%b' "$CYAN" "${promptText} [Y/n]: " "$NC" >&2
  read -r yesNoReply || true
  case "${yesNoReply,,}" in
      "y"|"yes")
        return 0 ;;
      *)
        return 1 ;;
  esac
}
export -f yesNo

# it will continue install for 'y' or stop for empty or 'n'
# use: installYesNo
installYesNo() {
  if ! yesNo "Do you want to install this app?"; then
    echoR "Installation canceled!"
    exit 1
  fi
}
export -f installYesNo

# To get same version of docker image as host
# To build binary inside docker without install dev tools on host
# docker automatically resolve cpu-arch when pulling
# export HOST_DOCKER_IMAGE
getDockerImageNameAsHost() {
  if [[ ! -r /etc/os-release ]]; then
    echoR "Cannot read /etc/os-release; defaulting to debian:trixie" >&2
    HOST_DOCKER_IMAGE="debian:trixie"
    return 0
  fi

  # shellcheck disable=SC1091
  . /etc/os-release

  local distroId="${ID:-debian}"
  local codename="${VERSION_CODENAME:-}"

  case "$distroId" in
    debian)
      # Map testing/sid codenames if needed, otherwise use VERSION_CODENAME
      HOST_DOCKER_IMAGE="debian:${codename:-trixie}"
      ;;
    ubuntu)
      HOST_DOCKER_IMAGE="ubuntu:${codename:-noble}"
      ;;
    *)
      echoR "Unsupported distro ID '$distroId'; falling back to debian:trixie" >&2
      HOST_DOCKER_IMAGE="debian:trixie"
      ;;
  esac
  export HOST_DOCKER_IMAGE
}
export -f getDockerImageNameAsHost

getARCHforNode() {
  case "$(uname -m)" in
    x86_64)
      ARCH="linux-x64"
      ;;
    aarch64 | arm64)
      ARCH="linux-arm64"
      ;;
    armv7l)
      ARCH="linux-armv7l"
      ;;
    ppc64le)
      ARCH="linux-ppc64le"
      ;;
    s390x)
      ARCH="linux-s390x"
      ;;
    *)
      echo "Unsupported architecture: $(uname -m)" >&2
      exit 1
      ;;
  esac
  export ARCH
}
export -f getARCHforNode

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

checkDockerInstallation() {
  local missing=0

  if command -v docker >/dev/null 2>&1; then
    echoG " Docker found: $(command -v docker) $(docker -v 2>/dev/null || echo 'unknown version')"
  else
    echoR " Docker not found!"
    missing=1
  fi
}
export -f checkDockerInstallation

checkYtDlpDependencies() {
  local missing=0

  if command -v node >/dev/null 2>&1; then
    echoG " JS runtime: [node] found: $(command -v node) $(node -v 2>/dev/null || echo 'unknown version')"
  else
    echoR " JS runtime: [node] not found!"
    missing=1
  fi

  if command -v deno >/dev/null 2>&1; then
    echoG " JS runtime: [deno] found: $(command -v deno) $(deno -V 2>/dev/null || echo 'unknown version')"
  else
    echoR " JS runtime: [deno] not found!"
    missing=1
  fi

  if command -v ffmpeg >/dev/null 2>&1; then
    ffmpegVer=$(ffmpeg -version 2>/dev/null | awk 'NR==1 {print $3}')
    echoG " Media tool: [ffmpeg] found: $(command -v ffmpeg) ${ffmpegVer:-'unknown version'})"
  else
    echoR " Media tool: [ffmpeg] not found!"
    missing=1
  fi

  if command -v opustags >/dev/null 2>&1; then
    opustagsVer=$(opustags -h 2>/dev/null | awk 'NR==1 {print $3}')
    echoG " Opus tags editor: [opustags] found: $(command -v opustags) ${opustagsVer:-'unknown version'})"
  else
    echoR " Opus tags editor: [opustags] not found!"
    missing=1
  fi

  return "$missing"
}
export -f checkYtDlpDependencies

installYtDlpDependencies() {
  local missing=0

  if ! command -v node >/dev/null 2>&1; then
    (
      cd "${DEV_APPS_DIR}" || exit
      ./nodejs.sh
    )
  fi

  if ! command -v deno >/dev/null 2>&1; then
    npm install -g --allow-scripts=deno deno
  fi

  if command -v ffmpeg >/dev/null 2>&1; then
    cd "${MEDIA_APPS_DIR}" || exit
    ./ffmmpeg.sh
  fi

  if command -v opustags >/dev/null 2>&1; then
    cd "${MEDIA_APPS_DIR}" || exit
    ./opustags.sh
  fi

  return "$missing"
}
export -f installYtDlpDependencies

# Ask for the target (desktop) user (that will use all installed apps)
setTargetDesktopUser() {
  if [[ -z "${TARGET_USER:-}" ]]; then
    echoG " =========================================================================================="
    echoG " Most apps will be installed and configured to run under your non-root (work) user account."
    read -r -p "  Enter the desktop (work) username: " TARGET_USER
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
export -f setTargetDesktopUser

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

verifyingSHA256checksum() {
  local checksumFile="${1:-}"
  local installFile="${2:-}"

  if [[ -z "${checksumFile}" || ! -f "${checksumFile}" ]]; then
    echoR "Checksum file not found: '${checksumFile}'. Aborting installation."
    exit 1
  fi

  if [[ -z "${installFile}" || ! -f "${installFile}" ]]; then
    echoR "Install file not found: '${installFile}'. Aborting installation."
    exit 1
  fi

  echoG "Verifying checksum"
  local expectedHash
  local actualHash

  expectedHash=$(cut -d' ' -f1 < "${checksumFile}")
  actualHash=$(sha256sum "${installFile}" | cut -d' ' -f1)

  if [[ "${expectedHash}" != "${actualHash}" ]]; then
    echoR "Checksum mismatch! Aborting installation."
    exit 1
  fi

  echoG "Checksum OK ✔"
}
export -f verifyingSHA256checksum

removeDir() {
  local dir="${1:-}"
  if [[ -z "$dir" ]]; then
    echoR "Usage: removeDir <directory>"
    exit 1
  fi
  rm -rf -- "$dir" || {
    echoR "Failed to remove $dir"
    exit 1
  }
}
export -f removeDir

# Check each PID matched by pgrep and skip it if it is in this script's
# ancestor chain (from $$ up to PID 1). For example, calling 'webstorm' from
# webstorm.sh would otherwise match and kill the script itself (and any
# menu/caller shells above it).
# $$: PID of the current shell process.
# $PPID: PID of that shell's parent process (menu loop or terminal)
processByPattern() {
  local action="${1:-}" process_name="${2:-}" pattern pids pid cur next_ppid skip
  if [[ -z "$action" || -z "$process_name" ]]; then
    echoR "Usage: processByPattern <exist|kill> <name>"
    return 1
  fi

  case "$action" in
    exist|kill) ;;
    *)
      echoR "Usage: processByPattern <exist|kill> <name>"
      return 1
      ;;
  esac

  # Prevent pgrep -f from matching its own command line for literal names.
  pattern="[${process_name:0:1}]${process_name:1}"

  # Grab all PIDs matching the pattern; if none exist, only 'exist' fails.
  pids="$(pgrep -f "$pattern" || true)"
  if [[ -z "$pids" ]]; then
    [[ "$action" == "exist" ]] && return 1
    return 0
  fi

  # Loop pgrep's PIDs and skip anything in this script's ancestor chain.
  for pid in $pids; do
    skip=0
    cur="$$"

    while [[ "$cur" -gt 1 ]]; do
      if [[ "$cur" -eq "$pid" ]]; then
        skip=1
        break
      fi
      next_ppid="$(awk '/^PPid:/ {print $2; exit}' "/proc/$cur/status" 2>/dev/null || true)"
      cur="${next_ppid:-0}"
    done

    # Skip own script process and its ancestors.
    [[ "$skip" -eq 1 ]] && continue

    # Ignore PIDs that vanished between pgrep and inspection.
    [[ -r "/proc/$pid/stat" ]] || continue

    # Return true (0) and exit the function for 'exist'.
    if [[ "$action" == "exist" ]]; then
      return 0
    fi

    # Kill for 'kill' parameter.
    kill "$pid" 2>/dev/null || true
  done

  # Return false (1) for 'exist' if all matches were skipped as ancestors.
  [[ "$action" == "exist" ]] && return 1
  return 0
}
export -f processByPattern
