#!/bin/sh
# Clipboard history picker: cliphist + fuzzel's dmenu mode (Super+V).
# History is recorded by cliphist.service (`wl-paste --watch cliphist store`)
# into a RAM-only database (see ~/.config/cliphist/config), so it's gone after
# a reboot.
#
#   Enter               copy the entry to the clipboard
#   Delete              delete the entry from history (picker reopens)
#   Ctrl+Shift+Delete   wipe the whole history (asks first)
#
# The delete keys are fuzzel custom-1/custom-2 (exit codes 10/11), bound in
# ~/.config/fuzzel/clipboard.ini so they don't exist in the app launcher.
#
# `cliphist list` prints "<id><TAB><preview>". Only the preview is shown and
# matched (--with-nth/--match-nth), but the whole line is printed back, since
# `cliphist decode`/`delete` need the id.
#
# Bail out on Escape/empty selection: piping nothing into `wl-copy` would
# clear the current clipboard.

# If the deleted entry is what's on the clipboard right now, clear that too;
# otherwise the secret would still be pasteable.
clear_if_current() {
    if [ "$(printf '%s\n' "$1" | cliphist decode | sha256sum)" = \
         "$(wl-paste --no-newline 2>/dev/null | sha256sum)" ]; then
        wl-copy --clear
    fi
}

while :; do
    sel=$(cliphist list |
        fuzzel --dmenu --config="$HOME/.config/fuzzel/clipboard.ini" \
            --prompt="Clipboard  " --with-nth=2 --match-nth=2 --no-run-if-empty)
    case $? in
        0)
            [ -n "$sel" ] || exit 0
            printf '%s\n' "$sel" | cliphist decode | wl-copy
            exit 0 ;;
        10)
            [ -n "$sel" ] || exit 0
            clear_if_current "$sel"
            printf '%s\n' "$sel" | cliphist delete ;;  # then reopen the picker
        11)
            choice=$(printf 'No\nYes, wipe it\n' |
                fuzzel --dmenu --prompt="Wipe all clipboard history?  " --lines=2) || exit 0
            if [ "$choice" = "Yes, wipe it" ]; then
                cliphist wipe
                wl-copy --clear
            fi
            exit 0 ;;
        *)
            exit 0 ;;
    esac
done
