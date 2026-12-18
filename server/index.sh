#!/usr/bin/env bash

# shellcheck disable=SC2034
MEDIA_MENU_ITEMS=(
  "0|Back to MAIN MENU|cd ../ && ./index.sh"
  "1|Jellyfin|./jellyfin.sh"
  "2|Deluge|./deluge.sh"
)

menu MEDIA_MENU_ITEMS "MEDIA APPS"
