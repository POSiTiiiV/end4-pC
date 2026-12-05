#!/bin/sh
# greetd's greeter command (/etc/greetd/config.toml, runs as the "greeter" user):
# a bare Hyprland showing ../greeter.qml. "start.sh shell" is what that Hyprland runs.
dir=$(dirname "$(readlink -f "$0")")
repo=$(dirname "$dir")
export END4_GREETER_DIR="$dir"
failed="$XDG_RUNTIME_DIR/end4-greeter-failed"

retry="$XDG_RUNTIME_DIR/end4-greeter-retry"

if [ "$1" != shell ]; then
    rm -f "$failed"
    # plymouth may still hold the panel's GPU; Hyprland then gets only the other one (black screen)
    i=0; while pgrep -x plymouthd >/dev/null && [ $i -lt 50 ]; do sleep 0.1; i=$((i+1)); done
    for try in 1 2 3 4 5; do
        rm -f "$retry"
        # its output would show on the console under the greeter (log in /run/user/<greeter uid>/)
        END4_GREETER_TRY=$try start-hyprland -- -c "$dir/hyprland.lua" >"$XDG_RUNTIME_DIR/end4-greeter.log" 2>&1
        [ -e "$retry" ] || break
        sleep 1
    done
    # The shell didn't load (e.g. a broken edit): fall back to greetd's text login.
    [ -e "$failed" ] && exec agreety --cmd start-hyprland
    exit 0
fi

# A GPU was still busy when this Hyprland started (see above): start it again.
if [ "${END4_GREETER_TRY:-5}" -lt 5 ] && grep -q "Couldn't open device" "$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/hyprland.log" 2>/dev/null; then
    touch "$retry"
    hyprctl dispatch 'hl.dsp.exit()'
    exit 0
fi

# The repo owner's config, colours, fonts and wallpaper; install.sh gives greeter read-only access.
user=$(stat -c %U "$repo")
home=$(getent passwd "$user" | cut -d: -f6)
export END4_GREETER_USER="$user"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$home/.config}"
export XDG_STATE_HOME="${XDG_STATE_HOME:-$home/.local/state}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$home/.local/share}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$XDG_RUNTIME_DIR/cache}"
qs -p "$repo/greeter.qml" || touch "$failed"
# The shell creates /tmp/quickshell; left owned by greeter, the user's own shell couldn't use it.
[ "$(id -un)" != "$user" ] && [ "$(stat -c %U /tmp/quickshell 2>/dev/null)" = "$(id -un)" ] && rm -rf /tmp/quickshell
hyprctl dispatch 'hl.dsp.exit()'
