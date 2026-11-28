#!/bin/sh

ALERTS_LOG_DIR="${ALERTS_DIR}/logs"

_log_alert() {
	_logfile="$ALERTS_LOG_DIR/$(date +%Y-%m-%d).log"
	{
		printf '[%s] %s: %s\n' "$(date '+%H:%M:%S')" "$1" "$2"
		for _h in /sys/class/hwmon/hwmon*/; do
			_name=$(cat "${_h}name" 2>/dev/null) || continue
			for _ti in "${_h}"temp*_input; do
				[ -f "$_ti" ] || continue
				_label=$(cat "${_ti%_input}_label" 2>/dev/null || echo "${_ti##*/}")
				_val=$(cat "$_ti" 2>/dev/null) || continue
				printf '  %s/%s: %s°C\n' "$_name" "$_label" "$(( _val / 1000 ))"
			done
		done
		printf '\n'
	} >> "$_logfile"
}

emit_alert() {
	_log_alert ALERT "$1"
	printf '^b#cc241d^^c#ffffff^ %s ^d^\n' "$1"
	exit 0
}

emit_warn() {
	_log_alert WARN "$1"
	printf '^b#d79921^^c#1d2021^ %s ^d^\n' "$1"
	exit 0
}

hwmon_by_name() {
	for _d in /sys/class/hwmon/hwmon*/; do
		[ "$(cat "${_d}name" 2>/dev/null)" = "$1" ] && printf '%s' "$_d" && return 0
	done
	return 1
}

read_temp_c() {
	_raw=$(cat "$1" 2>/dev/null) || return 1
	printf '%s' "$(( _raw / 1000 ))"
}
