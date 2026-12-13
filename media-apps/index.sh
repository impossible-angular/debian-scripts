#!/bin/bash

show_menu() {
    clear
    echoE "============================================================"
    echoB "                       ${CYAN}MEDIA APPS${NC}"
    echoE "============================================================"
    echoE "    0) MAIN MENU"
    echoE "------------------------------------------------------------"
    echoE "    1) All media apps 1x"
    echoE "    2) Gimp"
    echoE "    3) Telegram"
    echoE "    4) Jellyfin"
    echoE "    5) Deluge"
    echoE "------------------------------------------------------------"
    echoE "    9) Show Log..."
    echoE "------------------------------------------------------------"
}

installed() {
    echoB "========================= Installation finished ============================="
    read -r -p "Press [Enter] to return to the menu..."
}

while true; do
    show_menu
    read -r -p "Enter choice [0-9]: " choice

    case $choice in
        0) break;;
        1) ./all-tools.sh; installed ;;
        2) ./gimp.sh; installed ;;
        3) ./telegram.sh; installed ;;
        4) ./jellyfin.sh; installed ;;
        5) ./deluge.sh; installed ;;
        9) less "${LOG_FILE}" ;;
        *) echo "Invalid option. Press Enter to try again."; read -r;;
    esac
done
