#!/usr/bin/env bash
# Полное удаление: юнит, hook, скрипт, конфиг. EC остаётся с последним значением.
set -euo pipefail

systemctl disable --now huawei-kbdlight-timeout.service 2>/dev/null || true
rm -f /etc/systemd/system/huawei-kbdlight-timeout.service \
	/usr/lib/systemd/system-sleep/huawei-kbdlight-timeout \
	/usr/local/bin/huawei-kbdlight \
	/etc/huawei-kbdlight-timeout.conf
systemctl daemon-reload
echo "удалено"
