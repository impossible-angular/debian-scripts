#!/usr/bin/env bash
set -e -u -o pipefail

# shellcheck disable=SC2034
DEV_MENU_ITEMS=(
  "0|Back to MAIN MENU|exit ${EXIT_SUBMENU}"
  "1|WebStorm|${DEV_APPS_DIR}/webstorm.sh"
  "2|DBeaver|${DEV_APPS_DIR}/dbeaver-ce.sh"
  "3|Docker|${DEV_APPS_DIR}/docker.sh"
  "4|NodeJS|${DEV_APPS_DIR}/nodejs.sh"
)

menu DEV_MENU_ITEMS "DEVELOPING APPS"
