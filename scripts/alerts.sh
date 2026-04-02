#!/bin/sh

HOME_INTERFACE="wlan0"
HOME_ESSID="Future5G"
HOME_TAILSCALE_MESSAGE="Close Tailscale at home"
PINK_VOLUME_MESSAGE="Pink noise is running while volume is muted"

emit_alert() {
	printf '^b#cc241d^^c#ffffff^ %s ^d^\n' "$1"
	exit 0
}

current_essid() {
	iwgetid -r "$HOME_INTERFACE" 2>/dev/null
}

tailscale_backend_state() {
	tailscale status --json 2>/dev/null |
		sed -n '/"BackendState"/ { s/.*"BackendState":[[:space:]]*"\([^"]*\)".*/\1/p; q; }'
}

is_connected_to_home_wifi() {
	[ "$(current_essid)" = "$HOME_ESSID" ]
}

is_tailscale_running() {
	state=$(tailscale_backend_state)
	[ -n "$state" ] || return 1
	[ "$state" = "Stopped" ] && return 1
	[ "$state" = "NoState" ] && return 1
	return 0
}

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

check_home_tailscale_alert() {
	is_connected_to_home_wifi || return 1
	is_tailscale_running || return 1
	emit_alert "$HOME_TAILSCALE_MESSAGE"
}

check_pink_volume_alert() {
	is_volume_muted_or_zero || return 1
	is_pink_running || return 1
	emit_alert "$PINK_VOLUME_MESSAGE"
}

main() {
	check_home_tailscale_alert
	check_pink_volume_alert
}

main "$@"
