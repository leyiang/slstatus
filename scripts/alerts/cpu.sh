#!/bin/sh

CPU_CORE_CACHE="/tmp/slstatus_cpu_cores.cache"

# check_cpu_core_alert <threshold>
check_cpu_core_alert() {
	CPU_CORE_HIGH=${1:-90}
	_now=$(awk '/^cpu[0-9]/ { print $1, $2+$3+$4+$6+$7, $2+$3+$4+$5+$6+$7 }' /proc/stat)

	if [ ! -f "$CPU_CORE_CACHE" ]; then
		printf '%s\n' "$_now" > "$CPU_CORE_CACHE"
		return 1
	fi

	_prev=$(cat "$CPU_CORE_CACHE")
	printf '%s\n' "$_now" > "$CPU_CORE_CACHE"

	_hot_cores=""
	_hot_count=0

	_IFS_SAVE="$IFS"
	IFS='
'
	for _line in $_now; do
		IFS=' '
		set -- $_line
		_cpu=$1 _busy=$2 _total=$3
		IFS='
'

		_old=$(printf '%s\n' "$_prev" | awk -v c="$_cpu" '$1 == c { print $2, $3 }')
		[ -n "$_old" ] || continue
		IFS=' '
		set -- $_old
		_ob=$1 _ot=$2

		_db=$((_busy - _ob))
		_dt=$((_total - _ot))
		[ "$_dt" -gt 0 ] || continue
		_pct=$((_db * 100 / _dt))
		if [ "$_pct" -ge "$CPU_CORE_HIGH" ]; then
			_hot_cores="${_hot_cores:+${_hot_cores}, }${_cpu} ${_pct}%"
			_hot_count=$((_hot_count + 1))
		fi
	done
	IFS="$_IFS_SAVE"

	[ "$_hot_count" -gt 0 ] && emit_alert "${_hot_count}核过载: ${_hot_cores}"
}

# check_cpu_proc_alert <threshold> <consecutive_seconds>
CPU_PROC_CACHE="/tmp/slstatus_cpu_proc.cache"

check_cpu_proc_alert() {
	_thresh=${1:-90}
	_required=${2:-3}
	_top_proc=$(ps -eo pcpu,comm --sort=-pcpu --no-headers | awk '$2 != "ps" { print; exit }')
	_pct=$(printf '%s' "$_top_proc" | awk '{ printf "%d", $1 }')
	_name=$(printf '%s' "$_top_proc" | awk '{ print $2 }')

	if [ "$_pct" -ge "$_thresh" ]; then
		_prev_count=0
		[ -f "$CPU_PROC_CACHE" ] && _prev_count=$(cat "$CPU_PROC_CACHE")
		_prev_count=$((_prev_count + 1))
		printf '%s' "$_prev_count" > "$CPU_PROC_CACHE"
		[ "$_prev_count" -ge "$_required" ] && emit_alert "进程高CPU: ${_name} ${_pct}%"
	else
		printf '0' > "$CPU_PROC_CACHE"
	fi
}
