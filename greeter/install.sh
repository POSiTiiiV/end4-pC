#!/bin/sh
# Make greetd + the end4-pC greeter the login screen instead of SDDM.
# Run: sudo sh ~/.config/quickshell/end4-pC/greeter/install.sh   (safe to re-run)
# Back to SDDM: sudo sh .../greeter/uninstall.sh
set -eu
[ "$(id -u)" = 0 ] || { echo "Run it with sudo." >&2; exit 1; }
dir=$(dirname "$(readlink -f "$0")")
repo=$(dirname "$dir")
user=$(stat -c %U "$repo")
home=$(getent passwd "$user" | cut -d: -f6)

pacman -S --needed --noconfirm greetd

# Same PAM stack as SDDM, so the login password still unlocks gnome-keyring.
[ -e /etc/pam.d/greetd.orig ] || cp /etc/pam.d/greetd /etc/pam.d/greetd.orig
install -m 644 "$dir/pam-greetd" /etc/pam.d/greetd

[ -e /etc/greetd/config.toml.orig ] || cp /etc/greetd/config.toml /etc/greetd/config.toml.orig
cat > /etc/greetd/config.toml <<TOML
[terminal]
vt = 1

[default_session]
command = "$dir/start.sh"
user = "greeter"
TOML

# The greeter's Hyprland needs a writable home for its logs.
ghome=$(getent passwd greeter | cut -d: -f6)
[ -d "$ghome" ] || install -d -o greeter -g greeter "$ghome"

# The greeter runs this repo with the user's config, colours, fonts and wallpapers,
# so lock-screen changes show up at login. greeter gets read-only access to just
# those (and pass-through on their parent folders, which it still can't list).
for d in "$home" "$home/.config" "$home/.config/quickshell" "$home/.local" "$home/.local/state" \
         "$home/.local/state/quickshell" "$home/.local/state/quickshell/user" "$home/.local/share" "$home/Pictures"; do
    [ -d "$d" ] && setfacl -m u:greeter:x "$d"
done
for d in "$repo" "$home/.config/illogical-impulse" "$home/.local/state/quickshell/user/generated" \
         "$home/.local/share/fonts" "$home/Pictures/Wallpapers"; do
    [ -d "$d" ] && setfacl -R -m u:greeter:rX,d:u:greeter:rX "$d"
done

# Silent boot: plymouth keeps its splash until the greeter takes the screen (instead of
# dropping to the text console first), and "quiet" keeps kernel/systemd messages off it.
install -d /etc/systemd/system/plymouth-quit.service.d
printf '[Service]\nExecStart=\nExecStart=-/usr/bin/plymouth quit --retain-splash\n' \
    > /etc/systemd/system/plymouth-quit.service.d/retain-splash.conf
if ! grep -q "^GRUB_CMDLINE_LINUX_DEFAULT=.*\bquiet\b" /etc/default/grub; then
    sed -i "s/^GRUB_CMDLINE_LINUX_DEFAULT=\(['\"]\)/&quiet /" /etc/default/grub
    grub-mkconfig -o /boot/grub/grub.cfg
fi

systemctl disable sddm
systemctl enable greetd
echo "Done: reboot to get the new login screen."
echo "If it ever fails you get a text login on the same screen; Ctrl+Alt+F2 is a console."
