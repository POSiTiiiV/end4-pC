#!/usr/bin/env bash
# Prepares a wallpaper before it is shown (the next random pick): its colours (wallcache.sh, the same
# matugen arguments switchwall.sh will use) and widget placement data (least_busy_region.py --warm), so
# switching to it later skips both image passes. Changes nothing visible.
# Usage: warm_wallpaper.sh <image> <dark|light> <screen width> <screen height>
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=wallcache.sh
source "$SCRIPT_DIR/wallcache.sh"
img="$1" mode="$2" sw="$3" sh="$4"
[[ -f "$img" && ( "$mode" == dark || "$mode" == light ) ]] || exit 1
renice -n 10 -p $$ >/dev/null 2>&1   # background work: never competes with what's on screen

config="${XDG_CONFIG_HOME:-$HOME/.config}/illogical-impulse/config.json"
type=$(jq -r '.appearance.palette.type // "auto"' "$config" 2>/dev/null)
[[ "$type" == auto || -z "$type" ]] && type=$(wallcache_scheme_type "$img")
[[ -z "$type" ]] && type=scheme-tonal-spot   # switchwall.sh's fallback
WALLCACHE_DRY=1 wallcache_matugen --source-color-index 0 image "$img" --mode "$mode" --type "$type" >/dev/null

[[ -n "$sw" && -n "$sh" ]] && "$(eval echo "$ILLOGICAL_IMPULSE_VIRTUAL_ENV")/bin/python" \
    "$SCRIPT_DIR/../images/least_busy_region.py" --warm "$img" "$sw" "$sh"
wallcache_prune
