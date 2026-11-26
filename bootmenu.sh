#!/usr/bin/env bash

RED='\033[0;31m'
CYAN='\033[0;36m'
NC='\033[0m'

MAPPER="/usr/local/bin/gamepad_to_keys.py"
XMB_UI="/usr/local/bin/sgbu-xmb-ui.sh"
export SGBU_GYRO_SENSOR="/usr/local/bin/sgbu-gyro-sensor.py"
MAPPER_PID=""

# --- SGBU fancy UI helpers ---------------------------------------------------
# The raw Linux console has no truecolor. When cage + foot are installed, the
# XMB is drawn inside a tiny fullscreen Wayland kiosk instead, which gives the
# full-colour gradient and unicode icons. Falls back to the console UI.
have_fancy_ui() {
    [ "${TERM:-}" = "linux" ] || return 1
    [ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] || return 1
    [ -z "${SGBU_FORCE_TTY_UI:-}" ] || return 1
    command -v cage >/dev/null 2>&1 && command -v foot >/dev/null 2>&1
}

# Sets $CHOICE. Returns non-zero if nothing was chosen (Esc / q).
pick_choice() {
    CHOICE=""
    if have_fancy_ui; then
        local out rc_file ui_rc
        out="$(mktemp)"; rc_file="$out.rc"
        rm -f "$rc_file"
        cage -s -- foot --fullscreen --font="${SGBU_FONT:-DejaVu Sans Mono:size=14}" \
            bash -c 'o=$1; shift; sleep 0.7; "$@" > "$o"; echo $? > "$o.rc"' \
            _ "$out" "$XMB_UI" --menu "${ITEMS[@]}" >/dev/null 2>&1 || true
        if [ -e "$rc_file" ]; then
            CHOICE="$(cat "$out" 2>/dev/null)"
            ui_rc="$(cat "$rc_file" 2>/dev/null)"
            rm -f "$out" "$rc_file"
            [ "${ui_rc:-1}" = "0" ] && [ -n "$CHOICE" ]
            return
        fi
        rm -f "$out" "$rc_file"
        SGBU_FORCE_TTY_UI=1   # cage/foot did not start: use the console UI from now on
    fi
    CHOICE=$("$XMB_UI" --menu "${ITEMS[@]}")
}

# RetroArch needs a display server (it can't open a window on the bare console).
launch_retroarch() {
    local ra rc
    local -a cfg=()
    ra="$(command -v retroarch)" || return 1
    [ -f "$HOME/.config/retroarch/retroarch.cfg" ] && cfg=(--config "$HOME/.config/retroarch/retroarch.cfg")
    {
        echo "=== $(date '+%F %T') launching RetroArch ==="
        if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then
            "$ra" -f "${cfg[@]}"
        elif command -v xinit >/dev/null 2>&1; then
            xinit "$ra" -f "${cfg[@]}" -- :0 vt"${XDG_VTNR:-1}"
        elif command -v cage >/dev/null 2>&1; then
            cage -s -- "$ra" -f "${cfg[@]}"
        else
            "$ra" -f "${cfg[@]}"
        fi
    } 2>&1 | tee -a "$HOME/retroarch.log"
    rc=${PIPESTATUS[0]}
    if [ "$rc" -ne 0 ]; then
        clear
        echo -e "${RED}RetroArch exited with an error (code $rc). Last log lines:${NC}"
        tail -n 15 "$HOME/retroarch.log"
        read -rp "Press Enter to return to the menu..."
    fi
}

show_splash() {
    local enabled=no
    if [ -r /etc/sgbu/splash.conf ]; then
        IFS= read -r enabled < /etc/sgbu/splash.conf || true
    fi
    [ "$enabled" = yes ] || return 0

    clear
    if [ -r /etc/sgbu/splash.txt ]; then
        cat /etc/sgbu/splash.txt
    elif command -v figlet >/dev/null 2>&1; then
        figlet -f slant "SGBU" 2>/dev/null || echo "SGBU"
    else
        printf '================================\n'
        printf '   SIMPLE GAME BOOT UTILITY\n'
        printf '================================\n'
    fi
    printf '\033[0;36mSGBU | SYSTEM OS\033[0m\n'
    sleep 1
}

cleanup() {
    if [ -n "$MAPPER_PID" ]; then
        kill "$MAPPER_PID" 2>/dev/null || true
    fi
}
trap cleanup EXIT

show_splash

# Nicer console font on the raw TTY (best effort, needs terminus-font)
if [ "${TERM:-}" = "linux" ] && command -v setfont >/dev/null 2>&1; then
    setfont ter-v20b 2>/dev/null || setfont ter-v16b 2>/dev/null || true
fi

detect_sessions() {
    for f in /usr/share/xsessions/*.desktop /usr/share/wayland-sessions/*.desktop; do
        [ -f "$f" ] || continue
        name=$(grep '^Name=' "$f" | head -n1 | cut -d= -f2)
        exec=$(grep '^Exec=' "$f" | head -n1 | cut -d= -f2)
        [[ -n "$name" && -n "$exec" ]] && echo "$name|$exec"
    done
}

detect_steam() {
    for steam_path in "$HOME/.steam/steam/steam.sh" "/usr/bin/steam" "/usr/games/steam"; do
        [ -x "$steam_path" ] && echo "$steam_path" && return 0
    done
    return 1
}

launch_steam_xinitrc() {
    local steam_flag="$1"

    pkill -f gamepad_to_keys.py || true

    mkdir -p "$HOME/.config/openbox"
    cat > "$HOME/.config/openbox/rc.xml" <<'OBCONF'
<?xml version="1.0" encoding="UTF-8"?>
<openbox_config xmlns="http://openbox.org/3.4/rc"
                xmlns:xi="http://www.w3.org/2001/XInclude">

  <resistance>
    <strength>10</strength>
    <screen_edge_strength>20</screen_edge_strength>
  </resistance>

  <focus>
    <focusNew>yes</focusNew>
    <followMouse>no</followMouse>
    <focusLast>yes</focusLast>
    <underMouse>no</underMouse>
    <focusDelay>200</focusDelay>
    <raiseOnFocus>no</raiseOnFocus>
  </focus>

  <desktops>
    <number>1</number>
    <firstdesk>1</firstdesk>
    <names><name>Steam</name></names>
    <popupTime>0</popupTime>
  </desktops>

  <theme>
    <keepBorder>no</keepBorder>
  </theme>

  <applications>
    <!-- Force Steam GamepadUI fullscreen, no borders, no titlebar -->
    <application class="steam" name="steam">
      <decor>no</decor>
      <fullscreen>yes</fullscreen>
      <maximized>yes</maximized>
      <layer>normal</layer>
      <focus>yes</focus>
    </application>
    <!-- Catch any other Steam windows (e.g. updates, popups) -->
    <application class="*">
      <decor>no</decor>
      <maximized>yes</maximized>
    </application>
  </applications>

  <!-- Disable right-click desktop menu -->
  <menu>
    <hideDelay>200</hideDelay>
    <middle>no</middle>
    <submenuShowDelay>100</submenuShowDelay>
    <applicationIcons>no</applicationIcons>
    <manageDesktops>no</manageDesktops>
  </menu>

</openbox_config>
OBCONF

    cat > "$HOME/.xinitrc" <<XINITRC
#!/bin/sh

# Disable screen blanking and power saving
xset s off
xset -dpms
xset s noblank

# Hide the cursor after 1 second of inactivity
command -v unclutter >/dev/null && unclutter -idle 1 -root &

# Environment
export SDL_VIDEO_MINIMIZE_ON_FOCUS_LOSS=0
export STEAM_FORCE_DESKTOPUI_SCALING=1
export STEAM_GAMEPADUI=1

# Force correct resolution
if command -v xrandr >/dev/null; then
    PRIMARY=\$(xrandr --query | awk '/ connected primary/ {print \$1; exit}')
    [ -z "\$PRIMARY" ] && PRIMARY=\$(xrandr --query | awk '/ connected/ {print \$1; exit}')
    if [ -n "\$PRIMARY" ]; then
        MODE=\$(xrandr | awk '/\*/ {print \$1; exit}')
        [ -n "\$MODE" ] && xrandr --output "\$PRIMARY" --mode "\$MODE"
    fi
fi

# Start Openbox first, wait for it to be ready
openbox &
OB_PID=\$!
sleep 1

# Launch Steam under Openbox
exec steam ${steam_flag}
XINITRC

    chmod +x "$HOME/.xinitrc"
    startx -- :0 vt"${XDG_VTNR:-1}" 2>&1 | tee -a "$HOME/steam.log"

    # Restart mapper after Steam exits
    [ -x "$MAPPER" ] && { $MAPPER >/dev/null 2>&1 & MAPPER_PID=$!; }
}

# Start mapper
if [ -x "$MAPPER" ]; then
    $MAPPER >/dev/null 2>&1 &
    MAPPER_PID=$!
fi

while true; do
    ITEMS=()
    ACTIONS=()
    i=1

    if command -v retroarch >/dev/null; then
        ITEMS+=("$i" "GAME|RetroArch")
        ACTIONS+=("retroarch")
        ((i++))
    fi

    STEAM=$(detect_steam || true)
    if [ -n "$STEAM" ]; then
        ITEMS+=("$i" "GAME|Steam (GamepadUI)")
        ACTIONS+=("steam_gamepadui:$STEAM")
        ((i++))

        ITEMS+=("$i" "GAME|Steam (Desktop Mode)")
        ACTIONS+=("steam_normal:$STEAM")
        ((i++))
    fi

    while IFS='|' read -r name exec_cmd; do
        ITEMS+=("$i" "SETTINGS|Desktop: $name")
        ACTIONS+=("session:$exec_cmd")
        ((i++))
    done < <(detect_sessions)

    ITEMS+=("$i" "NETWORK|Bluetooth Manager")
    ACTIONS+=("bluetooth")
    ((i++))

    ITEMS+=("$i" "SETTINGS|Terminal")
    ACTIONS+=("shell")
    ((i++))

    ITEMS+=("$i" "SETTINGS|Run Diagnostics")
    ACTIONS+=("diagnostic")
    ((i++))

    ITEMS+=("setting-color" "SETTINGS|Background Color")
    ACTIONS+=("setting-color")
    ((i++))

    ITEMS+=("setting-icons" "SETTINGS|Icon Set")
    ACTIONS+=("setting-icons")
    ((i++))

    ITEMS+=("$i" "USERS|Restart System")
    ACTIONS+=("reboot")
    ((i++))

    ITEMS+=("$i" "USERS|Turn Off System")
    ACTIONS+=("shutdown")

    pick_choice || { sleep 1; continue; }

    case "$CHOICE" in
        setting-*) continue ;;   # handled inside the XMB UI itself
        ''|*[!0-9]*) continue ;;
    esac
    ACTION="${ACTIONS[$((CHOICE-1))]}"

    case "$ACTION" in
        steam_gamepadui:*)
            [ -n "$MAPPER_PID" ] && kill $MAPPER_PID 2>/dev/null
            STEAM_BIN="${ACTION#steam_gamepadui:}"
            launch_steam_xinitrc "-gamepadui" "-fullscreen" "$STEAM_BIN"
            [ -x "$MAPPER" ] && { $MAPPER >/dev/null 2>&1 & MAPPER_PID=$!; }
            ;;

        steam_normal:*)
            [ -n "$MAPPER_PID" ] && kill $MAPPER_PID 2>/dev/null
            STEAM_BIN="${ACTION#steam_normal:}"
            launch_steam_xinitrc "" "-fullscreen" "$STEAM_BIN"
            [ -x "$MAPPER" ] && { $MAPPER >/dev/null 2>&1 & MAPPER_PID=$!; }
            ;;

        retroarch)
            [ -n "$MAPPER_PID" ] && kill $MAPPER_PID 2>/dev/null
            launch_retroarch
            [ -x "$MAPPER" ] && { $MAPPER >/dev/null 2>&1 & MAPPER_PID=$!; }
            ;;

bluetooth)
    [ -n "$MAPPER_PID" ] && kill $MAPPER_PID 2>/dev/null

    if command -v blueman-manager >/dev/null; then
        # Launch Openbox + blueman if no display is running
        if [ -z "${DISPLAY:-}" ]; then
            cat > "$HOME/.xinitrc.bt" <<'BTRC'
#!/bin/sh
xset s off
xset -dpms
openbox &
sleep 0.5
blueman-manager
# Return to menu when window is closed
BTRC
            chmod +x "$HOME/.xinitrc.bt"
            xinit "$HOME/.xinitrc.bt" -- :0 vt"${XDG_VTNR:-1}" 2>&1 | tee -a "$HOME/blueman.log"
        else
            # Display already running (e.g. called from within X session)
            blueman-manager &
            wait $!
        fi
    else
        echo -e "${RED}blueman not found. Install it via your package manager.${NC}"
        read -rp "Press Enter..."
    fi

    [ -x "$MAPPER" ] && { $MAPPER >/dev/null 2>&1 & MAPPER_PID=$!; }
    ;;

        session:*)
            [ -n "$MAPPER_PID" ] && kill $MAPPER_PID 2>/dev/null
            SESSION_EXEC="${ACTION#session:}"
            # Pick up a bundled AntiMicroX profile if one was deployed by the installer
            ANTIMICROX_PROFILE=$(find "$HOME/.config/antimicrox" -maxdepth 1 -type f \( -iname "*.amgp" -o -iname "*.gamecontroller.amgp" \) 2>/dev/null | head -n1)
            cat > "$HOME/.xinitrc" << XINITRC
#!/bin/bash
export DISPLAY=:0
export XAUTHORITY=\$HOME/.Xauthority
if command -v antimicrox >/dev/null; then
    if [ -n "$ANTIMICROX_PROFILE" ]; then
        antimicrox --profile "$ANTIMICROX_PROFILE" --hidden &
    else
        antimicrox --hidden &
    fi
fi
command -v onboard >/dev/null && onboard &
exec $SESSION_EXEC
XINITRC
            chmod +x "$HOME/.xinitrc"
            startx 2>&1 | tee -a "$HOME/xsession.log"
            [ -x "$MAPPER" ] && { $MAPPER >/dev/null 2>&1 & MAPPER_PID=$!; }
            ;;

        shell)
            clear
            echo -e "${CYAN}Entering shell. Type 'exit' to return.${NC}"
            bash
            ;;

        diagnostic)
            clear
            [ -x /usr/local/bin/diagnostic.sh ] && /usr/local/bin/diagnostic.sh || echo "Diagnostic not found"
            read -rp "Press Enter to continue..."
            ;;

        reboot)  sudo reboot ;;
        shutdown) sudo shutdown now ;;
    esac
done
