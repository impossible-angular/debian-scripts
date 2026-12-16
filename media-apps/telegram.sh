#!/bin/bash
applyBashFlags

echoG "====================================== telegram-desktop ===================================="

apt-get install -y -qq telegram-desktop 2>&1 | tee -a "$LOG_FILE"
