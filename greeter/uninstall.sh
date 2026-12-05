#!/bin/sh
# Go back to SDDM. Run: sudo sh ~/.config/quickshell/end4-pC/greeter/uninstall.sh, then reboot.
set -eu
[ "$(id -u)" = 0 ] || { echo "Run it with sudo." >&2; exit 1; }
dir=$(dirname "$(readlink -f "$0")")
repo=$(dirname "$dir")
home=$(getent passwd "$(stat -c %U "$repo")" | cut -d: -f6)
systemctl disable greetd
systemctl enable sddm
for d in "$home" "$home/.config" "$home/.config/quickshell" "$home/.local" "$home/.local/state" \
         "$home/.local/state/quickshell" "$home/.local/state/quickshell/user" "$home/.local/share" "$home/Pictures"; do
    [ -d "$d" ] && setfacl -x u:greeter "$d"
done
for d in "$repo" "$home/.config/illogical-impulse" "$home/.local/state/quickshell/user/generated" \
         "$home/.local/share/fonts" "$home/Pictures/Wallpapers"; do
    [ -d "$d" ] && setfacl -R -x u:greeter,d:u:greeter "$d"
done
echo "Done: reboot to get SDDM back. greetd stays installed (sudo pacman -Rns greetd to remove)."
