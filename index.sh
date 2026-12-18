#!/bin/bash
set -e -u -o pipefail
clear

source "./libs/common.sh"
source "./libs/menu.sh"

exportGlobalVars
checkRootAccess
# Set +x permission for scripts
find . -type f -name '*.sh' -exec chmod 744 {} +

# Format: "key|label|command"
# shellcheck disable=SC2034
MAIN_MENU_ITEMS=(
  "1|Common Apps|cd common-apps && ./index.sh"
  "2|Developing Apps|cd dev-apps && ./index.sh"
  "3|Media Apps|cd media-apps && ./index.sh"
  "4|SD, USB, HDD Tools|cd sd-usb-hdd && ./index.sh"
  "9|Set '-o xtrace' to debug scripts|activateXTraceBashFlags"
  "0|Exit|exitScript"
)

menu MAIN_MENU_ITEMS "DEBIAN SETUP SCRIPTS"


