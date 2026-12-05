#!/bin/sh
# Доводка роутера после переезда на Forkop (sh install.sh --full).
#
#   sh post-install.sh          — показать, что будет сделано (ничего не меняет)
#   sh post-install.sh --apply  — сделать
#
# Что делает:
#   - добавляет в /etc/config/forkop частные домены и IP из config/private.conf рядом со скриптом;
#   - удаляет /etc/naiveproxy.json (конфиг naive, скрипт переезда его не трогает);
#   - удаляет dns-watchdog: Forkop 2.0 сам снимает перехват трафика и DNS, когда sing-box падает.
# Перед изменениями всё затрагиваемое сохраняется в /root/post-install-<дата>.tar.gz.

set -u

FORKOP_LIB=/usr/lib/forkop
WATCHDOG=/usr/sbin/dns-watchdog
NAIVE_CONFIG=/etc/naiveproxy.json
APPLY=0 CHANGED=0 BACKUP=''

die() { echo "Ошибка: $*" >&2; exit 1; }
step() { printf '\n== %s\n' "$*"; }
note() { echo "   $*"; }
# act ОПИСАНИЕ КОМАНДА...: в режиме просмотра только печатает, иначе выполняет
act() {
	echo "   - $1"
	shift
	CHANGED=1
	[ "$APPLY" = 1 ] || return 0
	"$@" || die "не получилось: $*"
}

case "${1:-}" in
'') ;;
--apply) APPLY=1 ;;
-h | --help) sed -n '2,11s/^# \{0,1\}//p' "$0"; exit 0 ;;
*) echo "Неизвестный параметр: $1" >&2; exit 2 ;;
esac

[ -f /etc/openwrt_release ] || die "это не OpenWrt"
[ "$(id -u)" = 0 ] || die "нужны права root"
[ -x /etc/init.d/forkop ] || die "Forkop не установлен: сначала sh install.sh --full"
[ "$(uci -q get forkop.main)" = section ] || die "в /etc/config/forkop нет секции main"

DIR=$(cd "$(dirname "$0")" && pwd)
PRIVATE=$DIR/config/private.conf

# значения из private.conf: private_values destination|excluded_ip
private_values() {
	[ -f "$PRIVATE" ] || return 0
	sed -e 's/#.*//' -e 's/\r$//' "$PRIVATE" | awk -v key="$1" '$1 == key && NF >= 2 {print $2}'
}

# список одной строкой на значение (в destinations значения идут через перевод строки, запятую или пробел)
one_per_line() { tr ', \t' '\n\n\n' | grep -v '^$'; }

# значения из $2, которых нет в $1
missing() {
	local have="$1" v
	for v in $2; do
		printf '%s\n' "$have" | one_per_line | grep -qxF "$v" || echo "$v"
	done
}

backup() {
	local paths='' p
	for p in /etc/config/forkop $NAIVE_CONFIG $WATCHDOG /etc/crontabs/root /etc/sysupgrade.conf; do
		[ -e "$p" ] && paths="$paths $p"
	done
	BACKUP=/root/post-install-$(date +%Y%m%d-%H%M%S).tar.gz
	# shellcheck disable=SC2086
	tar czf "$BACKUP" $paths 2>/dev/null || die "не удалось создать бэкап $BACKUP"
	chmod 600 "$BACKUP"
	note "бэкап: $BACKUP"
}

# --- частные настройки Forkop ----------------------------------------------------------------

add_destinations() {
	local current
	current=$(uci -q get forkop.main.destinations)
	uci set forkop.main.destinations="$(printf '%s\n%s' "$current" "$1" | grep -v '^$')"
}

add_excluded() {
	local ip
	for ip in $1; do uci add_list forkop.settings.routing_excluded_ips="$ip"; done
}

forkop_validate() {
	(cd /tmp && ucode -L "$FORKOP_LIB/*.uc" -e '
		try { require("config.validator").validate(); print("OK\n"); }
		catch (e) { print(e, "\n"); exit(1); }')
}

apply_config() {
	uci commit forkop
	printf '   проверка конфига: '
	if ! forkop_validate; then
		tar xzf "$BACKUP" -C / etc/config/forkop
		die "конфиг не прошёл проверку Forkop, /etc/config/forkop возвращён из бэкапа"
	fi
	/etc/init.d/forkop reload >/dev/null 2>&1 || die "Forkop не перечитал конфиг, см. logread -e forkop"
}

private_config() {
	step "частные настройки Forkop"
	if [ ! -f "$PRIVATE" ]; then
		note "нет $PRIVATE — пропускаю"
		return
	fi
	local dest excl
	dest=$(missing "$(uci -q get forkop.main.destinations)" "$(private_values destination)")
	excl=$(missing "$(uci -q get forkop.settings.routing_excluded_ips)" "$(private_values excluded_ip)")
	[ -n "$dest" ] && act "добавить в секцию main: $(echo $dest)" add_destinations "$dest"
	[ -n "$excl" ] && act "не трогать устройства (routing_excluded_ips): $(echo $excl)" add_excluded "$excl"
	if [ -n "$dest$excl" ]; then
		act "проверить конфиг и перечитать Forkop" apply_config
	else
		note "всё уже добавлено"
	fi
}

# --- остатки naive и podkop ------------------------------------------------------------------

watchdog_remove() {
	sed -i '\#/usr/sbin/dns-watchdog#d' /etc/crontabs/root
	/etc/init.d/cron restart >/dev/null 2>&1
	sed -i '\#^/usr/sbin/dns-watchdog$#d' /etc/sysupgrade.conf
	rm -f "$WATCHDOG" /tmp/dns-watchdog.fallback
}

leftovers() {
	step "остатки naive и podkop"
	local found=0
	if [ -f "$NAIVE_CONFIG" ]; then
		found=1
		act "удалить конфиг naive $NAIVE_CONFIG" rm -f "$NAIVE_CONFIG"
	fi
	if [ -e "$WATCHDOG" ] || grep -q dns-watchdog /etc/crontabs/root /etc/sysupgrade.conf 2>/dev/null; then
		found=1
		act "удалить dns-watchdog: $WATCHDOG, задачу cron, строку в /etc/sysupgrade.conf" watchdog_remove
	fi
	[ "$found" = 1 ] || note "остатков нет"
}

# --- запуск ----------------------------------------------------------------------------------

if [ "$APPLY" = 0 ]; then
	echo "Просмотр: ничего не меняется. Сделать: sh post-install.sh --apply"
else
	step "бэкап"
	backup
fi

private_config
leftovers

step "итог"
if [ "$APPLY" = 0 ]; then
	[ "$CHANGED" = 1 ] && note "выше — что будет сделано" || note "делать нечего"
else
	note "готово, бэкап: $BACKUP (вернуть файлы: tar xzf $BACKUP -C /)"
	forkop get_status 2>/dev/null | grep -q '"running": *1' && note "Forkop запущен" || note "Forkop не запущен, см. logread -e forkop"
fi
exit 0
