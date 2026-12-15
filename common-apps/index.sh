#!/bin/bash

show_menu() {
    clear
    echoE "============================================================"
    echoB "                      COMMON APPS"
    echoE "============================================================"
    echoE "    0) MAIN MENU"
    echoE "------------------------------------------------------------"
    echoE "    1) All common apps 1x"
    echoE "    2) Fonts Jetbrains + terminal"
    echoE "    3) Double commander"
    echoE "    31) MC"
    echoE "    4) Google Chrome with dev profile and icon"
    echoE "    5) Tor browser"
    echoE "    6) Opera browser"
    echoE "------------------------------------------------------------"
    echoE "    9) Show Log..."
    echoE "------------------------------------------------------------"
}

installed() {
    echoB "========================= Installation finished ============================="
    read -p "Press [Enter] to return to the menu..."
}

while true; do
    show_menu
    read -p "Enter choice [0-9]: " choice

    case $choice in
        0) break;;
        1) ./all-tools.sh; installed ;;
        2) ./fonts-jetbrains.sh; installed ;;
        3) ./double-cmd.sh; installed ;;
        31) ./mc.sh; installed ;;
        4) ./google-chrome-dev.sh; installed ;;
        5) ./tor-browser.sh; installed ;;
        6) ./opera-browser.sh; installed ;;
        9) less $LOG_FILE ;;
        *) echo "Invalid option. Press Enter to try again."; read ;;
    esac
done

menu1=["1", "Install apps", "cd myapp ./index.sh"]

show_menu() {
    clear
    echoE "============================================================"
    echoE "------------------------------------------------------------"
    echoE "    2) Install app"
    echoE "------------------------------------------------------------"
}

while true; do
    show_menu
    read -p "Enter choice [0-9]: " choice

    case $choice in
        0) break;;
        1) cd myapp ./index.sh ;;
        *) echo "Invalid option. Press Enter to try again."; read ;;
    esac
done