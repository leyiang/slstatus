#!/bin/sh

TEMP_NVME_HOT=70
TEMP_COUNT_CACHE="/tmp/slstatus_temp_count.cache"
TEMP_NVME_COUNT_CACHE="/tmp/slstatus_temp_nvme_count.cache"

avg_core_temp() {
	_ct=$(hwmon_by_name coretemp) || return 1
	_sum=0
	_cnt=0
	for _f in "${_ct}"temp*_input; do
		[ -f "$_f" ] || continue
		_lbl=$(cat "${_f%_input}_label" 2>/dev/null) || continue
		case "$_lbl" in Core*) ;; *) continue ;; esac
		_v=$(cat "$_f" 2>/dev/null) || continue
		_sum=$((_sum + _v))
		_cnt=$((_cnt + 1))
	done
	[ "$_cnt" -gt 0 ] || return 1
	printf '%s' "$(( _sum / _cnt / 1000 ))"
}

max_nvme_temp() {
	_max=0
	for _d in /sys/class/hwmon/hwmon*/; do
		[ "$(cat "${_d}name" 2>/dev/null)" = "nvme" ] || continue
		_t=$(read_temp_c "${_d}temp1_input") || continue
		[ "$_t" -gt "$_max" ] && _max=$_t
	done
	printf '%s' "$_max"
}

# _sustained_alert <cache_file> <required_count> <message>
_sustained_alert() {
	_cache=$1 _req=$2 _msg=$3
	_count=0
	[ -f "$_cache" ] && _count=$(cat "$_cache")
	_count=$((_count + 1))
	printf '%s' "$_count" > "$_cache"
	[ "$_count" -ge "$_req" ] && emit_alert "$_msg"
}

# check_temp_alert <warm> <hot> <critical> <sustained_seconds>
check_temp_alert() {
	_warm=${1:-50}
	_hot=${2:-60}
	_crit=${3:-75}
	_required=${4:-3}

	cpu_temp=$(avg_core_temp) || return 1

	if [ "$cpu_temp" -ge "$_crit" ]; then
		_sustained_alert "$TEMP_COUNT_CACHE" "$_required" "CPU 过热: ${cpu_temp}°C"
	elif [ "$cpu_temp" -ge "$_hot" ]; then
		_sustained_alert "$TEMP_COUNT_CACHE" "$_required" "CPU 偏热: ${cpu_temp}°C"
	elif [ "$cpu_temp" -ge "$_warm" ]; then
		_sustained_alert "$TEMP_COUNT_CACHE" "$_required" "CPU: ${cpu_temp}°C"
	else
		printf '0' > "$TEMP_COUNT_CACHE"
	fi

	nvme_temp=$(max_nvme_temp)
	if [ "$nvme_temp" -ge "$TEMP_NVME_HOT" ]; then
		_sustained_alert "$TEMP_NVME_COUNT_CACHE" "$_required" "NVMe 过热: ${nvme_temp}°C"
	else
		printf '0' > "$TEMP_NVME_COUNT_CACHE"
	fi
}
