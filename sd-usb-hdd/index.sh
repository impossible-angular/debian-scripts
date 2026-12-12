#!/bin/bash

show_menu() {
    clear
    echoE "============================================================"
    echoB "                       ${CYAN}SD, USB, HDD utils${NC}"
    echoE "============================================================"
    echoE "    0) MAIN MENU"
    echoE "------------------------------------------------------------"
    echoE "    1) Mount USB to fstab"
    echoE "    2) Build & Install mergerfs"
    echoE "    3) "
    echoE "    4) "
    echoE "------------------------------------------------------------"
    echoE "    9) Show Log..."
    echoE "------------------------------------------------------------"
}

finished() {
    echoB "========================= finished ============================="
    read -r -p "Press [Enter] to return to the menu..."
}

while true; do
    show_menu
    read -r -p "Enter choice [0-9]: " choice

    case $choice in
        0) break;;
        1) ./dev-fstab.sh; finished ;;
        2) ./mergerfs.sh; finished ;;
        9) less "${LOG_FILE}" ;;
        *) echo "Invalid option. Press Enter to try again."; read ;;
    esac
done
