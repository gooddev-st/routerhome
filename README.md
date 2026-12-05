# Перевод роутера на Forkop

Перевод домашнего роутера Cudy WR3000S (OpenWrt, podkop + naive) на [Forkop](https://github.com/ushan0v/forkop) с подпиской.
Используется скрипт переезда [shtiher/forkop](https://github.com/shtiher/forkop).

## Текущее состояние (5 декабря 2026)

- Роутер: Cudy WR3000S v1, OpenWrt 25.12.6 (`mediatek/filogic`, `aarch64_cortex-a53`), пакетный менеджер apk.
- naive перестал работать. podkop и naiveproxy остановлены и убраны из автозапуска, но не удалены. Весь трафик идёт напрямую через провайдера, поэтому заблокированные у провайдера сервисы (YouTube, Telegram и другие) не открываются до переезда.
- Вернуть podkop и naive: `/etc/init.d/podkop enable && /etc/init.d/podkop start`, то же самое для `naiveproxy`.
- Перед остановкой домены GitHub убраны из списка podkop `main.user_domains_text`. Прежний конфиг лежит на роутере в `/etc/config/podkop.bak-20261205-070202`.
- Прогон скрипта без параметров (шаг 3) уже сделан, результат описан в разделе [Проверка 5 декабря](#проверка-5-декабря).

## Версии

Скрипт переезда и Forkop меняются. Ставим проверенные ревизии:

| Что | Ревизия |
|---|---|
| скрипт переезда `shtiher/forkop` | [`3cc2160`](https://github.com/shtiher/forkop/tree/3cc2160551d2260ca28dd39454896574409cc4bf), `install.sh` sha256 `d4ee6707…cf1321` |
| установщик Forkop `ushan0v/forkop` | [`129d303`](https://github.com/ushan0v/forkop/tree/129d303e6cc879e9edc4e13c50b1f37637e69554), `install.sh` sha256 `43268a54…a69599` |
| Forkop / sing-box-forkop | 2.0.0 / 1.14.4-r1 (последние релизы на 5 декабря) |

Скрипт переезда скачивает установщик Forkop с ветки `main`, а установщик берёт последние релизы. Если с момента проверки там что-то вышло, установится уже новая версия.

## Что делает скрипт

Перед любыми изменениями скрипт сохраняет всё, что затронет, в `/root/forkop-migrate-<дата>.tar.gz`: файлы naive и podkop, `/etc/config/{dhcp,firewall,network}`, crontab и `authorized_keys`.

| Что | Действие |
|---|---|
| naive | останавливает службу `naiveproxy`, удаляет `/usr/bin/naive*`, `/etc/naiveproxy`, `/etc/init.d/naiveproxy`, страницу в LuCI и SSH-ключи Home Assistant для `naive-ha` |
| podkop | удаляет пакеты `podkop`, `luci-app-podkop`, `luci-i18n-podkop-*` и пакет `sing-box`, если он больше никому не нужен, а с ним `/etc/sing-box` и пользователя `sing-box` |
| dnsmasq | возвращает `noresolv`/`cachesize` и убирает сервер `127.0.0.42` |
| маршрутизация | удаляет nft-таблицу `PodkopTable`, `ip rule` для таблицы 105 и строку `podkop` в `rt_tables` |
| cron | удаляет задачи naive и `podkop list_update` |
| firewall/network | удаляет include от удалённых пакетов, зоны без живых сетей и интерфейсы без устройства (например, `tun0`); если `fw4 check` не проходит, возвращает их из бэкапа |
| Forkop | ставит официальным установщиком `ushan0v/forkop` (`--variant base --lang ru`) вместе с `sing-box-forkop` |

Скрипт не трогает:

- `/etc/naiveproxy.json` — конфиг naive с данными сервера. Его нет в списке путей скрипта, поэтому он не попадёт в бэкап и не будет удалён. Сохраните его и удалите вручную.
- `/usr/sbin/dns-watchdog` и его задачу в cron (раз в минуту). Пока podkop выключен, watchdog сразу выходит. Forkop он не проверяет: его нужно переделать или удалить.

## Что скачивает установщик Forkop

- Сведения о релизах с `api.github.com`: 60 запросов в час на адрес без аккаунта, одной установке хватает.
- Пакеты `forkop`, `luci-app-forkop`, `luci-i18n-forkop-ru`, `sing-box-forkop` и `SHA256SUMS` с `github.com` (переадресация на `release-assets.githubusercontent.com`). Каждый пакет сверяется с `SHA256SUMS`.
- Недостающие зависимости из `downloads.openwrt.org` через `apk`. Неиспользуемый `ip-full` может замениться на `ip-tiny`.

Если GitHub с роутера недоступен, установщик берёт файлы с зеркала: переменная `FORKOP_DOWNLOAD_URL` (пути как у релизов github.com) или `https_proxy`.

Коды выхода установщика: 1 — ничего не изменено, 3 — ошибка после начала изменений, 4 — установлен, но не запустился.

## Конфиг после установки

Скрипт записывает в `/etc/config/forkop` шаблон [`config/forkop.uci`](https://github.com/shtiher/forkop/blob/3cc2160551d2260ca28dd39454896574409cc4bf/config/forkop.uci):

| Секция | Маршрут | Что входит |
|---|---|---|
| `ru_direct` | напрямую | `.ru`, `.su`, `.рф`, список `ru_only` |
| `ru_ip` | через WAN | geoip-ru из SagerNet/sing-geoip |
| `main` | через подписку | списки `ru_blocked_all`, `ai`, `google_play`, `github`, Telegram, Slack, ClickUp, GitHub и другие домены |

- Подписка обновляется раз в час.
- Российские серверы исключаются по regex `(?i)russia|росси|🇷🇺`.
- Сервер выбирается автоматически через URLTest `Auto`.
- Заголовки подписки с X-HWID роутера скрипт добавляет сам. Без них некоторые провайдеры отдают серверы-заглушки.
- DNS — `77.88.8.8`.

Чем шаблон отличается от прежнего podkop и что проверить после установки:

- Секции `brevo_direct` (brevo.com, sendinblue.com напрямую) в шаблоне больше нет. Если нужна, добавьте вручную.
- Обрабатывается только `br-lan`. Гостевая сеть `br-guest`, которую обрабатывал podkop, пойдёт мимо Forkop.
- В `main` указан `fully_routed_ips` с подсетью LAN. Проверьте, какой трафик в итоге идёт через подписку.
- Свои домены из прежнего списка podkop (в нём были и рабочие) нужно перенести вручную.

Списки и исключения в шаблоне выбрал автор скрипта. После установки их можно поправить в LuCI → Службы → Forkop.

## Требования

- OpenWrt 24.10 или новее. На роутере 25.12.6.
- От 128 МБ ОЗУ. На роутере 234 МБ, свободно около 104 МБ.
- От 18 до 38 МБ свободной флеш-памяти. На роутере свободно 10,2 МБ, но скрипт сначала удаляет `sing-box` (44 МБ) и `naive` (12 МБ), и места хватит.

## Шаги

### 1. Проверить роутер

```sh
ssh root@<роутер>
grep RELEASE /etc/openwrt_release
df -h /overlay
free -m
```

### 2. Сохранить конфиги на компьютер

Конфиг podkop попадёт и в бэкап скрипта, но так он будет под рукой. `naiveproxy.json` в бэкап скрипта не попадает. В файлах есть данные серверов: не коммитьте их.

```sh
scp -O root@<роутер>:/etc/config/podkop ./backup/podkop
scp -O root@<роутер>:/etc/naiveproxy.json ./backup/naiveproxy.json
```

### 3. Посмотреть, что будет сделано

Без параметров скрипт ничего не меняет. Скачиваем проверенную ревизию:

```sh
wget -qO /tmp/i.sh https://raw.githubusercontent.com/shtiher/forkop/3cc2160551d2260ca28dd39454896574409cc4bf/install.sh
sha256sum /tmp/i.sh   # d4ee67073e3a57ae58fb0d38f3b16d8f70505fc07c01a630478fa15cbfcf1321
sh /tmp/i.sh
```

Если роутер не достаёт до GitHub (например, пока podkop заворачивает его в неработающий прокси), скачайте файл на компьютер и загрузите на роутер:

```sh
scp -O install.sh root@<роутер>:/tmp/i.sh
```

Проверьте, какие файлы, пакеты, задачи cron и зоны firewall он собирается удалить. Если там есть что-то нужное, остановитесь.

### 4. Установить

```sh
sh /tmp/i.sh --full
```

Скрипт спросит ссылку на подписку. Вставьте её в ответ на этот вопрос, а не передавайте через `--sub URL`: так ссылка не останется в истории shell. Сессия должна быть интерактивной (обычный `ssh`).

Пока идёт установка, VPN нет, но прямой интернет работает. Если Forkop не встанет, роутер останется без VPN, но с интернетом.

В конце скрипт покажет, сколько серверов пришло в подписке и какой сервер выбрал URLTest.

### 5. Проверить работу

- С устройства в сети откройте https://icanhazip.com: должен показаться IP сервера VPN.
- Откройте LuCI → Службы → Forkop.
- Логи: `logread -e forkop`.

### 6. Убрать остатки

```sh
rm /etc/naiveproxy.json
```

И решите, что делать с `dns-watchdog`: переделать под Forkop (его DNS тоже на `127.0.0.42`) или удалить вместе с задачей cron.

## Проверка 5 декабря

Прогон `sh /tmp/i.sh` без параметров на роутере (ещё до остановки podkop):

- naive: остановить службу, удалить `/usr/bin/naive`, `/etc/init.d/naiveproxy`, ссылки в `/etc/rc.d`, сбросить кэш LuCI.
- podkop: остановить, удалить пакеты `luci-app-podkop`, `luci-i18n-podkop-ru`, `podkop`, `sing-box`, конфиги и `/etc/sing-box`, пользователя `sing-box`; вернуть dnsmasq; убрать nft и `ip rule`.
- cron: удалить только `podkop list_update`.
- firewall/network: остатков нет.
- Forkop: LAN `192.168.88.0/24`, WAN `wan` определены правильно.

Ничего лишнего в списке нет. С роутера напрямую доступны `raw.githubusercontent.com`, `api.github.com`, релизы на `github.com` и `downloads.openwrt.org`.

## Возможные проблемы

- **Превышен лимит устройств.** Скрипт покажет HWID роутера. Освободите одно устройство у провайдера подписки, и серверы появятся при следующем обновлении, в пределах часа.
- **Протоколы подписки.** Forkop понимает VLESS, Trojan, Shadowsocks, Hysteria2 и другие. Про naive в подписке в документации Forkop ничего нет.

## Откат

```sh
forkop stop
tar xzf /root/forkop-migrate-<дата>.tar.gz -C /
```

Бэкап возвращает только файлы. Пакеты podkop и sing-box придётся поставить заново, а Forkop удалить.

## Ссылки

- [shtiher/forkop](https://github.com/shtiher/forkop): скрипт переезда.
- [ushan0v/forkop](https://github.com/ushan0v/forkop): Forkop.
- [Документация Forkop](https://ushan0v.github.io/forkop/).
