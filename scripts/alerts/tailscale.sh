#!/bin/sh

HOME_INTERFACE="wlan0"
HOME_ESSID="Future5G"
HOME_TAILSCALE_MESSAGE="Close Tailscale at home"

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

check_home_tailscale_alert() {
	is_connected_to_home_wifi || return 1
	is_tailscale_running || return 1
	emit_alert "$HOME_TAILSCALE_MESSAGE"
}
