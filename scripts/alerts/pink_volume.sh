#!/bin/sh

PINK_VOLUME_MESSAGE="Pink noise is running while volume is muted"

current_volume_status() {
	vol --status 2>/dev/null
}

is_volume_muted_or_zero() {
	status=$(current_volume_status)
	[ -n "$status" ] || return 1

	case "$status" in
		*"静音中"*|*" 0%"*|*" 0% "*|*" 0%)"*|"0%"|*"0% (静音中)"*)
			return 0
			;;
	esac

	return 1
}

is_pink_running() {
	pgrep -af 'anoisesrc=color=pink' >/dev/null 2>&1
}

check_pink_volume_alert() {
	is_volume_muted_or_zero || return 1
	is_pink_running || return 1
	emit_alert "$PINK_VOLUME_MESSAGE"
}
