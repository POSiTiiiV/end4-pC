#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source $(eval echo $ILLOGICAL_IMPULSE_VIRTUAL_ENV)/bin/activate
nice -n 10 "$SCRIPT_DIR/least_busy_region.py" "$@"  # low priority: keeps the desktop smooth
deactivate
