#!/usr/bin/env bash
applyBashFlags
echoG "====================================== Gimp =============================================="
echoE " Install gimp from apt repository."
installYesNo

apt-get update
apt-get install -y -qq gimp 2>&1 | tee -a "$LOG_FILE"

echoG "====================================== Gimp Installed ===================================="
