#!/bin/sh

ALERTS_DIR="$(dirname "$0")/alerts"

. "$ALERTS_DIR/utils.sh"
. "$ALERTS_DIR/temp.sh"
. "$ALERTS_DIR/cpu.sh"
. "$ALERTS_DIR/pink_volume.sh"
. "$ALERTS_DIR/tailscale.sh"
. "$ALERTS_DIR/home_dev.sh"
. "$ALERTS_DIR/qemu.sh"

main() {
	check_temp_alert 55 60 75 3    # <warm°C> <hot°C> <crit°C> <sustained_sec>
	check_cpu_core_alert 90        # <per_core_threshold_%>
	check_cpu_proc_alert 90 3      # <process_threshold_%> <sustained_sec>
	# check_home_tailscale_alert
	check_pink_volume_alert
	check_home_dev_alert
	check_qemu_alert
	return 0
}

main "$@"
