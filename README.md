# Перевод роутера на Forkop

Перевод домашнего роутера Cudy WR3000S (OpenWrt, podkop + naive) на [Forkop](https://github.com/ushan0v/forkop) с подпиской.
Используется скрипт переезда [shtiher/forkop](https://github.com/shtiher/forkop).

## Текущее состояние (5 декабря 2026)

- Роутер: Cudy WR3000S v1, OpenWrt 25.12.6 (`mediatek/filogic`, `aarch64_cortex-a53`), пакетный менеджер apk.
- naive перестал работать. podkop и naiveproxy остановлены и убраны из автозапуска, но не удалены. Весь трафик идёт напрямую через провайдера, поэтому заблокированные у провайдера сервисы (YouTube, Telegram и другие) не открываются до переезда.
- Вернуть podkop и naive: `/etc/init.d/podkop enable && /etc/init.d/podkop start`, то же самое для `naiveproxy`.
- Перед остановкой домены GitHub убраны из списка podkop `main.user_domains_text`. Прежний конфиг лежит на роутере в `/etc/config/podkop.bak-20261205-070202`.
- Сеть `br-guest` (Wi-Fi `systemG`, `192.168.2.0/24`) — не гостевая, а сеть без обхода: Forkop её не трогает. Из неё открыт доступ в LAN (правило firewall `guest-to-lan`), чтобы были видны Home Assistant и устройства умного дома. Обратно LAN сам соединения не открывает. Автопоиск (mDNS/SSDP) между подсетями не работает, подключаться по IP. Для пробросов портов `ha_web`, `ha_ssh` и `cam73_rtsp` включено отражение (`reflection_zone` `lan` и `guest`), чтобы внешний адрес открывался и из `br-guest`. Приложение HA выбирает внутренний адрес по имени Wi-Fi: `systemG` должен быть в списке домашних сетей приложения. Бэкапы firewall: `/etc/config/firewall.bak-20261205-091227` (до `guest-to-lan`), `/etc/config/firewall.bak-20261205-092106` (до отражения).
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

Скрипт не трогает (это делает наш [`post-install.sh`](post-install.sh)):

- `/etc/naiveproxy.json` — конфиг naive с данными сервера. Его нет в списке путей скрипта, поэтому он не попадёт в бэкап и не будет удалён.
- `/usr/sbin/dns-watchdog`, его задачу в cron (раз в минуту) и строку в `/etc/sysupgrade.conf`. Watchdog следил за DNS sing-box и при сбое переключал сеть на DNS провайдера. В Forkop 2.0 это встроено: когда sing-box падает, Forkop сам снимает перехват трафика и DNS, а после перезапуска sing-box возвращает его. Зависший, но живой sing-box Forkop не замечает.

## Что скачивает установщик Forkop

- Сведения о релизах с `api.github.com`: 60 запросов в час на адрес без аккаунта, одной установке хватает.
- Пакеты `forkop`, `luci-app-forkop`, `luci-i18n-forkop-ru`, `sing-box-forkop` и `SHA256SUMS` с `github.com` (переадресация на `release-assets.githubusercontent.com`). Каждый пакет сверяется с `SHA256SUMS`.
- Недостающие зависимости из `downloads.openwrt.org` через `apk`. Неиспользуемый `ip-full` может замениться на `ip-tiny`.

Если GitHub с роутера недоступен, установщик берёт файлы с зеркала: переменная `FORKOP_DOWNLOAD_URL` (пути как у релизов github.com) или `https_proxy`.

Коды выхода установщика: 1 — ничего не изменено, 3 — ошибка после начала изменений, 4 — установлен, но не запустился.

## Конфиг Forkop

Скрипт переезда берёт шаблон `config/forkop.uci` из папки рядом с собой, а если его нет, скачивает шаблон автора. Мы кладём рядом свой [`config/forkop.uci`](config/forkop.uci): это шаблон автора (ревизия `3cc2160`) с нашими правками. Скрипт сам подставляет в него ссылку на подписку, подсеть LAN, устройство WAN и заголовки с HWID роутера.

| Секция | Маршрут | Что входит |
|---|---|---|
| `ru_direct` | напрямую | `.ru`, `.su`, `.рф`, список `ru_only` |
| `ru_ip` | через WAN | geoip-ru из SagerNet/sing-geoip |
| `main` | через подписку | весь остальной трафик LAN (`fully_routed_ips`), списки `ru_blocked_all` (в нём YouTube, Telegram, Discord, Instagram и другие), `ai`, `google_play`, `github` и свои домены и подсети: рабочие сервисы, Telegram, Meta, GitHub, Slack, ClickUp, Docker, Zoom и другие |

Чем наш шаблон отличается от шаблона автора:

- `disable_quic '1'`, как было в podkop.
- Убраны два домена автора, которых не было в нашем podkop.

Forkop обрабатывает только `br-lan`. Сеть `br-guest` намеренно в `source_network_interfaces` не входит: Forkop её не трогает, DNS идёт через dnsmasq, трафик идёт напрямую через провайдера.

То, что не должно попасть в публичный репозиторий, кладётся в `config/private.conf`. Он в `.gitignore`, формат описан в [`config/private.conf.example`](config/private.conf.example). `post-install.sh` добавляет эти значения в `/etc/config/forkop` после установки. Сейчас такого нет, и файла нет: `post-install.sh` этот шаг пропускает. Адрес сервера naive из исключений podkop (`routing_excluded_ips`) не переносится: naive удаляется, исключать нечего.

Как работает `main`: в sing-box правила секций идут по порядку. Сначала `ru_direct` и `ru_ip`, затем `main`, а `fully_routed_ips` с подсетью LAN в конце `main` забирает весь трафик LAN, не попавший в правила раньше. Получается, что напрямую идут российские домены и IP, а всё остальное идёт через подписку. В podkop было наоборот: через прокси шли только списки.

Ещё:

- Подписка обновляется раз в час, российские серверы исключаются по regex `(?i)russia|росси|🇷🇺`, сервер выбирает URLTest `Auto`.
- DNS — `77.88.8.8`.
- Секции `brevo_direct` (brevo.com, sendinblue.com напрямую) в шаблоне нет. Если нужна, добавьте вручную.
- Списка `russia_outside` из podkop в Forkop 2.0 нет, его заменяет `ru_blocked_all`.

Поправить списки после установки можно в LuCI → Службы → Forkop.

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

Конфиг podkop попадёт и в бэкап скрипта, но так он будет под рукой. `naiveproxy.json` в бэкап скрипта не попадает. В файлах есть данные серверов, папка `backup/` в `.gitignore`.

```sh
scp -O root@<роутер>:/etc/config/podkop ./backup/podkop
scp -O root@<роутер>:/etc/naiveproxy.json ./backup/naiveproxy.json
```

### 3. Загрузить файлы на роутер и посмотреть, что будет сделано

На компьютере, из папки репозитория: скачать проверенную ревизию скрипта, проверить сумму и загрузить всё в `/tmp/forkop` на роутере.

```sh
wget -qO install.sh https://raw.githubusercontent.com/shtiher/forkop/3cc2160551d2260ca28dd39454896574409cc4bf/install.sh
sha256sum install.sh   # d4ee67073e3a57ae58fb0d38f3b16d8f70505fc07c01a630478fa15cbfcf1321
ssh root@<роутер> 'mkdir -p /tmp/forkop/config'
scp -O install.sh post-install.sh root@<роутер>:/tmp/forkop/
scp -O config/forkop.uci root@<роутер>:/tmp/forkop/config/
# если есть config/private.conf:
scp -O config/private.conf root@<роутер>:/tmp/forkop/config/
```

На роутере. Без параметров оба скрипта ничего не меняют:

```sh
cd /tmp/forkop
sh install.sh
```

Проверьте, какие файлы, пакеты, задачи cron и зоны firewall он собирается удалить. Если там есть что-то нужное, остановитесь. `/tmp` — оперативная память: после перезагрузки роутера файлы придётся загрузить заново.

### 4. Установить

```sh
cd /tmp/forkop
sh install.sh --full
```

Скрипт спросит ссылку на подписку. Вставьте её в ответ на этот вопрос, а не передавайте через `--sub URL`: так ссылка не останется в истории shell. Сессия должна быть интерактивной (обычный `ssh`).

Пока идёт установка, VPN нет, но прямой интернет работает. Если Forkop не встанет, роутер останется без VPN, но с интернетом.

В конце скрипт покажет, сколько серверов пришло в подписке и какой сервер выбрал URLTest.

### 5. Доводка

```sh
sh post-install.sh           # посмотреть
sh post-install.sh --apply   # сделать
```

Добавляет значения из `config/private.conf`, если он есть, проверяет конфиг валидатором Forkop и перечитывает Forkop (если проверка не прошла, возвращает прежний `/etc/config/forkop`). Удаляет `/etc/naiveproxy.json` и `dns-watchdog`. Перед изменениями сохраняет затронутые файлы в `/root/post-install-<дата>.tar.gz`.

### 6. Проверить работу

- С устройства в сети откройте https://icanhazip.com: должен показаться IP сервера VPN.
- Откройте LuCI → Службы → Forkop.
- Логи: `logread -e forkop`.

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

Изменения `post-install.sh` откатываются его бэкапом: `tar xzf /root/post-install-<дата>.tar.gz -C /`, затем `/etc/init.d/forkop reload` и `/etc/init.d/cron restart`.

## Ссылки

- [shtiher/forkop](https://github.com/shtiher/forkop): скрипт переезда.
- [ushan0v/forkop](https://github.com/ushan0v/forkop): Forkop.
- [Документация Forkop](https://ushan0v.github.io/forkop/).
