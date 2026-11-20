#!/usr/bin/env bash
# Установка: скрипт, конфиг, systemd-юнит и sleep-hook. Требует root.
set -euo pipefail
cd "$(dirname "$0")"

install -Dm755 huawei-kbdlight /usr/local/bin/huawei-kbdlight
install -Dm644 huawei-kbdlight-timeout.service \
	/etc/systemd/system/huawei-kbdlight-timeout.service
install -Dm755 huawei-kbdlight-sleep \
	/usr/lib/systemd/system-sleep/huawei-kbdlight-timeout

if [[ -e /etc/huawei-kbdlight-timeout.conf ]]; then
	echo "конфиг уже существует, оставляю: /etc/huawei-kbdlight-timeout.conf"
else
	install -Dm644 huawei-kbdlight-timeout.conf /etc/huawei-kbdlight-timeout.conf
fi

systemctl daemon-reload
systemctl enable --now huawei-kbdlight-timeout.service
systemctl --no-pager --full status huawei-kbdlight-timeout.service || true
