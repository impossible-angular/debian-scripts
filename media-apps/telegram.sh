#!/bin/bash
applyBashFlags
echoG "====================================== Telegram Desktop =================================="
echoE " It will install gimp from apt repository."
installYesNo

apt-get update
apt-get install -y -qq telegram-desktop 2>&1 | tee -a "$LOG_FILE"

echoG "====================================== Telegram Desktop Installed ========================"