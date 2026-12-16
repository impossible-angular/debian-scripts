#!/bin/bash

# shellcheck disable=SC2034
MEDIA_MENU_ITEMS=(
  "0|Back to MAIN MENU|cd ../ && ./index.sh"
  "1|Gimp|./gimp.sh"
  "2|Telegram|./telegram.sh"
  "3|Jellyfin|./jellyfin.sh"
  "4|Deluge|./deluge.sh"
)

menu MEDIA_MENU_ITEMS "MEDIA APPS"
