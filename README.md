# huawei-kbdlight

Таймаут подсветки клавиатуры на ноутбуках Huawei/Honor из Linux — то, что в Windows настраивает Huawei PC Manager (Settings → Accessibility → Keyboard).

Подсветкой управляет встроенный контроллер (EC), а не ядро: в `/sys/class/leds` её нет, и штатного интерфейса в Linux тоже нет. Зато EC понимает те же WMI-команды, что и фирменная утилита:

| Команда | Метод ACPI | Назначение |
|---|---|---|
| `0x1106` | `\SKBT` | записать таймаут, секунды в битах 16..31 |
| `0x1206` | `\GKBT` | прочитать таймаут |

Штатный модуль ядра `huawei_wmi` (in-tree, ничего собирать не нужно) отдаёт эти команды через debugfs: `/sys/kernel/debug/huawei-wmi/{arg,call}`. Этот репозиторий заворачивает их в нормальную настройку: один конфиг, systemd-сервис на загрузку, восстановление после гибернации.

Проверено на **HUAWEI HVY-WXX9** (MateBook D 16 2020, Ryzen 5 4600H), ядро `7.2.15-1-omarchy`. На близких моделях с поддержкой `\SKBT` должно работать так же; на остальных EC вернёт ненулевой статус, и скрипт об этом скажет.

## Требования и совместимость

- Linux с модулем ядра `huawei_wmi` и смонтированным `debugfs` (`/sys/kernel/debug`).
- Выключенный Secure Boot / `kernel lockdown`: в `/sys/kernel/security/lockdown` должно быть `[none]`, иначе ядро блокирует запись в `debugfs` (`Operation not permitted` даже от `root`).
- `systemd` — для автоприменения при загрузке и восстановления после гибернации (сам скрипт `huawei-kbdlight` работает вручную и без `systemd`).
- На других моделях Huawei/Honor перед установкой стоит сначала безопасно проверить поддержку `\GKBT` чтением (см. [«Вручную, без установки»](#вручную-без-установки)).
- На некоторых моделях EC может сбрасывать таймаут и после обычного сна (`suspend`), а не только после гибернации — в этом случае добавьте `suspend` в `case` скрипта `huawei-kbdlight-sleep` (`/usr/lib/systemd/system-sleep/huawei-kbdlight-timeout`).

## Установка

```bash
git clone https://github.com/4upaCabra/huawei-kbdlight.git
cd huawei-kbdlight
sudo ./install.sh
```

`install.sh` ставит:

| Файл | Куда |
|---|---|
| `huawei-kbdlight` | `/usr/local/bin/huawei-kbdlight` |
| `huawei-kbdlight-timeout.conf` | `/etc/huawei-kbdlight-timeout.conf` (существующий не перезаписывается) |
| `huawei-kbdlight-timeout.service` | `/etc/systemd/system/` |
| `huawei-kbdlight-sleep` | `/usr/lib/systemd/system-sleep/huawei-kbdlight-timeout` |

и сразу применяет значение из конфига (по умолчанию `TIMEOUT=0` — подсветка не гаснет).

## Использование

```bash
sudo huawei-kbdlight set 30     # записать конфиг и применить: подсветка гаснет через 30 с
sudo huawei-kbdlight set 0      # не гаснет вообще
sudo huawei-kbdlight status     # что в конфиге и что реально лежит в EC
sudo huawei-kbdlight get        # только чтение из EC
sudo huawei-kbdlight apply      # применить конфиг без его изменения
```

Допустимо `0..65535` секунд. Типовые значения: `0`, `15`, `30`, `60`, `300`.

Менять только конфиг тоже можно — `/etc/huawei-kbdlight-timeout.conf`:

```sh
# Таймаут подсветки клавиатуры в секундах. 0 — не гаснет.
TIMEOUT=60
```

такая правка применяется командой `sudo huawei-kbdlight apply` или сама при следующей загрузке.

## Как это работает

Аргумент WMI — 64-битное число: команда в младших 16 битах, секунды в битах 16..31.

| Время | Значение для `arg` |
|---|---|
| не гаснет | `0x00001106` |
| 15 с | `0x000f1106` |
| 30 с | `0x001e1106` |
| 60 с | `0x003c1106` |
| 300 с | `0x012c1106` |

Ответ ядра — пакет из двух буферов: 4 байта префикса и 256 байт данных, где `[0]` — статус (0 = успех), `[1]` — младший байт значения, `[2]` — старший. Драйвер сам повторяет вызов, если первый вернул ненулевой статус (некоторые EC так отвечают).

После записи скрипт перечитывает значение и сверяет — «тихо не применилось» не бывает: либо успех, либо ошибка с кодом статуса.

Сервис `huawei-kbdlight-timeout.service` применяет конфиг при загрузке (`ExecStartPre` подгружает модуль, если тот ещё не загружен). Hook в `system-sleep` возвращает значение после гибернации — при ней машина обесточивается и EC забывает настройку. После обычного `suspend` ничего не трогаем: EC состояние помнит.

## Вручную, без установки

Проверить, поддерживает ли EC команду (только чтение, безопасно):

```bash
echo 0x00001206 | sudo tee /sys/kernel/debug/huawei-wmi/arg
sudo cat /sys/kernel/debug/huawei-wmi/call
```

Ответ вида `[{0x00,0x00,0x00,0x00},{0x00,0x0f,0x00,...}]` — статус 0, значение `0x0f` = 15 с.

Записать:

```bash
echo 0x001e1106 | sudo tee /sys/kernel/debug/huawei-wmi/arg   # 30 с
sudo cat /sys/kernel/debug/huawei-wmi/call
```

## Диагностика

| Симптом | Причина / что делать |
|---|---|
| `нет /sys/kernel/debug/huawei-wmi/arg` | не загружен модуль (`sudo modprobe huawei_wmi`) или не смонтирован debugfs (`mount \| grep debugfs`) |
| `EC отклонил запись, статус N` | EC модели не поддерживает `\SKBT`; значение не изменено |
| `EC не сохранил значение` | прошивка игнорирует запись; проверь `get` вручную |
| сервис в `failed` | `systemctl status huawei-kbdlight-timeout`, `journalctl -u huawei-kbdlight-timeout` |
| `Operation not permitted` при записи в `/sys/kernel/debug/huawei-wmi/arg` | включён Secure Boot / `kernel lockdown`; проверить: `cat /sys/kernel/security/lockdown` (нужно `[none]`) |

## Удаление

```bash
sudo ./uninstall.sh
```

Убирает сервис, hook, скрипт и конфиг. EC остаётся с последним записанным значением.

## Безопасность

Используется только пара `\SKBT`/`\GKBT` — та же, что вызывает PC Manager в Windows. Запись идёт через WMI-метод прошивки, а не напрямую в регистры EC: команда валидируется на стороне EC и при отказе возвращает статус, ничего не меняя.

Чего делать не нужно: писать в `/sys/kernel/debug/ec/*` (модуль `ec_sys`) — там действительно можно уронить EC, после чего клавиатура оживает только после полного обесточивания.

## Лицензия

[MIT](LICENSE)
