#!/bin/bash
BASH_FLAGS="-euo pipefail"
export BASH_FLAGS
set ${BASH_FLAGS}
clear

source "./libs/common.sh"

# Check if the script is actually running as root
if [ "$EUID" -ne 0 ]; then
  echo -e "${RED}Error: Please run this script with 'su -' or 'sudo'.${NC}"
  exit 1
fi

# Ask for the target user (the person who will use all apps)
export TARGET_USER=$1
if [ -z "$TARGET_USER" ]; then
  echoG " =========================================================================================="
  echoG " Most apps will be installed and configured to run under your non-root (work) user account."
  read -r -p "  Enter the username for the installation target: " TARGET_USER
fi

TARGET_HOME=$(getent passwd "${TARGET_USER}" | cut -d: -f6)
export TARGET_HOME
export INSTALL_DIR="$TARGET_HOME/.local/share"
export CONFIG_DIR="$TARGET_HOME/.config"
HELPER_FILES="$(pwd)/helper-files"
export HELPER_FILES


chmod -R 777 "$(pwd)"

# Verify if user exists and has a home directory
if ! id "$TARGET_USER" &>/dev/null || [ ! -d "/home/$TARGET_USER" ]; then
    echoE "${RED}Error: User ${CYAN}${TARGET_USER}${RED} does not exist or has no home directory.${NC}"
    exit 1
fi

# Main menu
show_menu() {
    clear
    echoE "============================================================"
    echoE "                 DEBIAN SETUP SCRIPTS"
    echoE "           ${GREEN}Verified: User ${RED}${TARGET_USER}${GREEN} found at ${RED}$TARGET_HOME${NC}"
    echoE "============================================================"
    echoE "  1) Common Apps"
    echoE "  2) Dev Apps"
    echoE "  3) Media Apps"
    echoE "  4) SD, USB, HDD Tolls"
    echoE "  9) Set '-o xtrace' to debug scripts"
    echoE "------------------------------------------------------------"
    echoE "  0) or Ctrl+C Exit"
    echoE "------------------------------------------------------------"
}

finish() {
  echoB
  echoB "------------------------------------------------------------"
  echoB "  Script execution finished. Goodbye, $TARGET_USER!"
  echoB "------------------------------------------------------------"
}

while true; do
    show_menu
    read -r -p "  Enter choice [0-3]: " choice

    case $choice in
        1)
            cd common-apps && ./index.sh
            cd ..
            ;;
        2)
            cd dev-apps && ./index.sh
            cd ..
            ;;
        3)
            cd media-apps && ./index.sh
            cd ..
            ;;
        4)
            cd sd-usb-hdd && ./index.sh
            cd ..
            ;;
        9)
            BASH_FLAGS="-euxo pipefail" #-x turn on xtrace
            echoB "------------------------------------------------------------"
            echoG " xtrace activated for all scripts. Press Enter to continue. "
            echoB "------------------------------------------------------------"
            read -r
            ;;
        0)
           finish
           break
           ;;
        *) echoR "  Invalid option. Press [Enter] to try again."; read -r ;;
    esac
done
