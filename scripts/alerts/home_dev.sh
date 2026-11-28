#!/bin/sh

DEV_BACKEND_COMPOSE="/home/yiang/Work/yili-mobile-backend/local_files/docker/compose.local-dev.yml"
DEV_LANGFUSE_COMPOSE="/home/yiang/Work/yili-observability/langfuse/docker-compose.yml"
DEV_GRAFANA_COMPOSE="/home/yiang/Work/yili-observability/grafana/docker-compose.yml"

check_home_dev_alert() {
	is_connected_to_home_wifi || return 1

	_services=""
	if command -v tmux >/dev/null 2>&1 &&
		tmux list-panes -t yili-mobile-dev:frontend -F '#{pane_dead}' 2>/dev/null |
		grep -qx '0'; then
		_services="$_services 前端"
	fi

	if command -v docker >/dev/null 2>&1; then
		_compose_files=$(docker ps --format '{{.Label "com.docker.compose.project.config_files"}}' 2>/dev/null) || _compose_files=""
		case "$_compose_files" in
			*"$DEV_BACKEND_COMPOSE"*) _services="$_services 后端" ;;
		esac
		case "$_compose_files" in
			*"$DEV_LANGFUSE_COMPOSE"*) _services="$_services Langfuse" ;;
		esac
		case "$_compose_files" in
			*"$DEV_GRAFANA_COMPOSE"*) _services="$_services Grafana" ;;
		esac
	fi

	[ -n "$_services" ] || return 1
	emit_alert "在家开发服务仍运行:${_services}"
}
