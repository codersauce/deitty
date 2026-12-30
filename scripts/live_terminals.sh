#!/bin/bash
# Live check in real Linux terminals, on displays that nobody sees. Each runs deitty
# directly and in tmux.
#
#     docker build -t deitty-terminals scripts/live_terminals
#     docker run --rm --init --cpus 4 --shm-size 256m -v "$TARGET/debug/deitty":/deitty:ro \
#         -v "$PWD/scripts":/scripts:ro deitty-terminals bash /scripts/live_terminals.sh
#
# With `-v FOLDER:/out` the reports stay in FOLDER.
# With `-e SHOW=1` it prints everything that deitty says.
set -u
[ -f /.dockerenv ] || { echo "only for a container"; exit 1; }
export LANG=C.UTF-8 LIBGL_ALWAYS_SOFTWARE=1 HOME=/tmp/home XDG_RUNTIME_DIR=/tmp/run
mkdir -p "$HOME" "$XDG_RUNTIME_DIR" /out && chmod 700 "$XDG_RUNTIME_DIR"

cat > /inside.sh <<'INSIDE'
#!/bin/sh
<<<<<<< HEAD
/detty --json > "/out/$1.json"
/detty --json --share-file > "/out/$1-shared.json"
/detty > "/out/$1.txt"
tmux -L "$1" -f /dev/null new-session "/detty --json > /out/$1-tmux.json"
||||||| 074621b
/detty --json > "/out/$1.json"
/detty > "/out/$1.txt"
tmux -L "$1" -f /dev/null new-session "/detty --json > /out/$1-tmux.json"
=======
/deitty --json > "/out/$1.json"
/deitty > "/out/$1.txt"
tmux -L "$1" -f /dev/null new-session "/deitty --json > /out/$1-tmux.json"
>>>>>>> origin/main
touch "/out/$1.done"
INSIDE
# foot needs Wayland, so it gets a compositor in the display.
cat > /with_wayland.sh <<'WAYLAND'
#!/bin/sh
weston --backend=x11 --renderer=pixman --socket=deitty-test --idle-time=0 &
sleep 3
WAYLAND_DISPLAY=deitty-test exec "$@"
WAYLAND
chmod +x /inside.sh /with_wayland.sh

# Starts a terminal on its own display and waits until deitty has run in it.
in_display() {
    name=$1 display=$2; shift 2
    Xvfb ":$display" -screen 0 1280x800x24 > /dev/null 2>&1 &
    sleep 1.5
    DISPLAY=":$display" dbus-run-session -- "$@" > "/out/$name.log" 2>&1 &
    for _ in $(seq 25); do [ -e "/out/$name.done" ] && return; sleep 1; done
}

in_display alacritty 11 alacritty -e /inside.sh alacritty & waiting=($!)
in_display foot 12 /with_wayland.sh foot /inside.sh foot & waiting+=($!)
in_display kitty 13 kitty --config NONE /inside.sh kitty & waiting+=($!)
in_display xterm 14 xterm -e /inside.sh xterm & waiting+=($!)
in_display gnome 15 gnome-terminal --wait -- /inside.sh gnome & waiting+=($!)
in_display konsole 16 konsole --nofork -e /inside.sh konsole & waiting+=($!)
in_display urxvt 17 urxvt -e /inside.sh urxvt & waiting+=($!)
in_display xfce 18 xfce4-terminal --disable-server -x /inside.sh xfce & waiting+=($!)
wait "${waiting[@]}"

[ -z "${SHOW:-}" ] || tail -n +1 /out/*.txt
for package in alacritty foot kitty xterm gnome-terminal konsole rxvt-unicode xfce4-terminal; do
    case $package in
        gnome-terminal) name=gnome ;;
        rxvt-unicode) name=urxvt ;;
        xfce4-terminal) name=xfce ;;
        *) name=$package ;;
    esac
    dpkg-query -W -f '${Version}' "$package" > "/out/$name.version"
done
python3 /scripts/check_reports.py linux /out
