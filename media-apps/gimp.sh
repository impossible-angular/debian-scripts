#!/usr/bin/env bash
applyBashFlags

echoG "====================================== Gimp =============================================="
echoE " It will install gimp from apt repository."

# continue install or cancel
installYesNo

apt-get update
apt-get install -y -qq gimp 2>&1 | tee -a "$LOG_FILE"

echoG "====================================== Gimp Installed ===================================="
