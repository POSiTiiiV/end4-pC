#!/bin/sh
# greetd's greeter command (/etc/greetd/config.toml, runs as the "greeter" user):
# a bare Hyprland showing ../greeter.qml. "start.sh shell" is what that Hyprland runs.
dir=$(dirname "$(readlink -f "$0")")
repo=$(dirname "$dir")
export END4_GREETER_DIR="$dir"
failed="$XDG_RUNTIME_DIR/end4-greeter-failed"

if [ "$1" != shell ]; then
    rm -f "$failed"
    # its output would show on the console under the greeter (log in /run/user/<greeter uid>/)
    start-hyprland -- -c "$dir/hyprland.lua" >"$XDG_RUNTIME_DIR/end4-greeter.log" 2>&1
    # The shell didn't load (e.g. a broken edit): fall back to greetd's text login.
    [ -e "$failed" ] && exec agreety --cmd start-hyprland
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
