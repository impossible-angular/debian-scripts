#!/bin/bash

# shellcheck disable=SC2034
MEDIA_MENU_ITEMS=(
  "0|Back to MAIN MENU|exit ${EXIT_SUBMENU}"
  "1|Gimp|./gimp.sh"
  "2|Telegram|./telegram.sh"
  "3|Jellyfin|./jellyfin.sh"
  "4|Deluge|./deluge.sh"
  "5|YT_DLP|./yt-dlp.sh"
  "6|FFmpeg|./ffmpeg.sh"
  "7|OpusTags|./opustags.sh"
)

menu MEDIA_MENU_ITEMS "MEDIA APPS"
