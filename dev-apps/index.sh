#!/usr/bin/env bash
set -e -u -o pipefail

# shellcheck disable=SC2034
DEV_MENU_ITEMS=(
  "0|Back to MAIN MENU|exit 2"
  "1|WebStorm|./jellyfin.sh"
  "2|DBeaver|./dbeaver-ce.sh"
  "3|Docker|./docker.sh"
  "4|NodeJS|./nodejs.sh"
)

menu DEV_MENU_ITEMS "DEVELOPING APPS"
