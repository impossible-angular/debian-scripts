#!/bin/bash

# shellcheck disable=SC2034
MEDIA_MENU_ITEMS=(
  "0|Back to MAIN MENU|exit ${EXIT_SUBMENU}"
  "1|Gimp|${MEDIA_APPS_DIR}/gimp.sh"
  "2|Telegram|${MEDIA_APPS_DIR}/telegram.sh"
  "3|Jellyfin|${MEDIA_APPS_DIR}/jellyfin.sh"
  "4|Deluge|${MEDIA_APPS_DIR}/deluge.sh"
  "5|YT_DLP|${MEDIA_APPS_DIR}/yt-dlp.sh"
  "6|FFmpeg|${MEDIA_APPS_DIR}/ffmpeg.sh"
  "7|OpusTags|${MEDIA_APPS_DIR}/opustags.sh"
)

menu MEDIA_MENU_ITEMS "MEDIA APPS"
