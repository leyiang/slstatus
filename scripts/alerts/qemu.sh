#!/bin/sh

check_qemu_alert() {
	ps -eo comm= 2>/dev/null |
		grep -Eq '^[[:space:]]*(qemu-system-[^[:space:]]*|qemu-kvm|qemu|kvm)[[:space:]]*$' || return 1

	emit_alert "有 QEMU 虚拟机运行中"
}
