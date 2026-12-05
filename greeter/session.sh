#!/bin/sh
# What the greeter starts after login: Hyprland as in /usr/share/wayland-sessions/hyprland.desktop,
# with its startup output in a file instead of on the console. (A script, because greetd
# joins the command into one shell line, which broke an inline `sh -c '...'`.)
exec start-hyprland >"${XDG_RUNTIME_DIR:-/tmp}/start-hyprland.log" 2>&1
