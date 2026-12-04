# Перевод роутера на Forkop

Перевод домашнего роутера Cudy WR3000S (OpenWrt, podkop + naive) на [Forkop](https://github.com/ushan0v/forkop) с подпиской.
Используется скрипт переезда [shtiher/forkop](https://github.com/shtiher/forkop).

## Что делает скрипт

Перед любыми изменениями скрипт сохраняет всё, что затронет, в `/root/forkop-migrate-<дата>.tar.gz`: файлы naive и podkop, `/etc/config/{dhcp,firewall,network}`, crontab и `authorized_keys`.

| Что | Действие |
|---|---|
| naive | останавливает службу `naiveproxy`, удаляет `/usr/bin/naive*`, `/etc/naiveproxy`, страницу в LuCI, задачи cron и SSH-ключи Home Assistant для `naive-ha` |
| podkop | удаляет пакеты `podkop`, `luci-app-podkop`, `luci-i18n-podkop-*` и пакет `sing-box`, если он больше никому не нужен |
| dnsmasq | возвращает `noresolv`/`cachesize` и убирает сервер `127.0.0.42` |
| маршрутизация | удаляет nft-таблицу `PodkopTable`, `ip rule` для таблицы 105 и строку `podkop` в `rt_tables` |
| firewall/network | удаляет include от удалённых пакетов, зоны без живых сетей и интерфейсы без устройства (например, `tun0`); если `fw4 check` не проходит, возвращает их из бэкапа |
| Forkop | ставит официальным установщиком `ushan0v/forkop` (`--variant base --lang ru`) вместе с `sing-box-forkop` |

После установки naive не остаётся: трафик идёт через серверы из подписки.

## Конфиг после установки

Скрипт записывает в `/etc/config/forkop` шаблон [`config/forkop.uci`](https://github.com/shtiher/forkop/blob/master/config/forkop.uci):

| Секция | Маршрут | Что входит |
|---|---|---|
| `brevo_direct` | напрямую | brevo.com, sendinblue.com |
| `ru_direct` | напрямую | `.ru`, `.su`, `.рф`, список `ru_only` |
| `ru_ip` | через WAN | geoip-ru из SagerNet/sing-geoip |
| `main` | через подписку | списки `ru_blocked_all`, `ai`, `google_play`, `github`, Telegram, Slack, ClickUp, GitHub и другие домены |

- Подписка обновляется раз в час.
- Российские серверы исключаются по regex `(?i)russia|росси|🇷🇺`.
- Сервер выбирается автоматически через URLTest `Auto`.
- Заголовки подписки с X-HWID роутера скрипт добавляет сам. Без них некоторые провайдеры отдают серверы-заглушки.

Списки и исключения в шаблоне выбрал автор скрипта. После установки их можно поправить в LuCI → Службы → Forkop.

## Требования

- OpenWrt 24.10 или новее.
- От 128 МБ ОЗУ.
- От 18 до 38 МБ свободной флеш-памяти.

## Шаги

### 1. Проверить роутер

```sh
ssh root@<роутер>
grep RELEASE /etc/openwrt_release
df -h /overlay
free -m
```

### 2. Сохранить конфиг podkop на компьютер

Он попадёт и в бэкап скрипта, но так он будет под рукой:

```sh
scp -O root@<роутер>:/etc/config/podkop ./podkop.backup
```

### 3. Посмотреть, что будет сделано

Без параметров скрипт ничего не меняет:

```sh
wget -qO /tmp/i.sh https://raw.githubusercontent.com/shtiher/forkop/master/install.sh
sh /tmp/i.sh
```

Проверьте, какие файлы, пакеты, задачи cron и зоны firewall он собирается удалить. Если там есть что-то нужное, остановитесь.

### 4. Установить

```sh
sh /tmp/i.sh --full
```

Скрипт спросит ссылку на подписку. Вставьте её в ответ на этот вопрос, а не передавайте через `--sub URL`: так ссылка не останется в истории shell. Сессия должна быть интерактивной (обычный `ssh`).

В конце скрипт покажет, сколько серверов пришло в подписке и какой сервер выбрал URLTest.

### 5. Проверить работу

- С устройства в сети откройте https://icanhazip.com: должен показаться IP сервера VPN.
- Откройте LuCI → Службы → Forkop.
- Логи: `logread -e forkop`.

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
