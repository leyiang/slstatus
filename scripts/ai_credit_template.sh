#!/bin/sh

# Template-only progress bar for AI credits.
# Arguments:
#   $1: percent (default: 72)
#   $2: label   (default: AI)
#   $3: width   (default: 8)

PERCENT="${1:-72}"
LABEL="${2:-AI}"
WIDTH="${3:-8}"

case "$PERCENT" in
	''|*[!0-9]*)
		exit 0
		;;
esac

case "$WIDTH" in
	''|*[!0-9]*)
		WIDTH=8
		;;
esac

if [ "$PERCENT" -gt 100 ]; then
	PERCENT=100
fi

if [ "$WIDTH" -le 0 ]; then
	WIDTH=8
fi

FILLED=$(( (PERCENT * WIDTH + 50) / 100 ))
BAR="["
I=0

while [ "$I" -lt "$WIDTH" ]; do
	if [ "$I" -lt "$FILLED" ]; then
		BAR="${BAR}#"
	else
		BAR="${BAR}-"
	fi
	I=$((I + 1))
done

BAR="${BAR}]"

printf '%s %s %s%%\n' "$LABEL" "$BAR" "$PERCENT"
