#
# ~/.bash_profile
#

[[ -f ~/.bashrc ]] && . ~/.bashrc

# >>> hyprphone >>>
# XDG data dirs: without this the session never sees flatpak exports
# (/var/lib/flatpak/exports/share), so apps like Chrome miss the app drawer.
# Listed unconditionally: a path that does not exist yet is skipped silently,
# so flatpaks installed later (--user too) show up without a new login.
# The XDG default is /usr/local/share:/usr/share.
XDG_DATA_DIRS="$HOME/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
export XDG_DATA_DIRS

if [ -z "${WAYLAND_DISPLAY:-}" ] && [ "$(tty 2>/dev/null || true)" = "/dev/tty1" ] && [ -z "${DISPLAY:-}" ] && ! pgrep -x Hyprland >/dev/null 2>&1; then
    if command -v Hyprland >/dev/null 2>&1; then
        exec Hyprland
    elif command -v start-hyprland >/dev/null 2>&1; then
        exec start-hyprland
    fi
fi
# <<< hyprphone <<<
