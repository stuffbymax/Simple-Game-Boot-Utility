#!/usr/bin/env bash
set -uo pipefail

if ! command -v yad >/dev/null 2>&1; then
    printf 'The graphical XMB shell requires YAD. Install the yad package first.\n' >&2
    exit 127
fi
if [ -z "${DISPLAY:-}" ]; then
    printf 'The graphical XMB shell must run inside an X11 session.\n' >&2
    exit 1
fi

WORK_DIR=$(mktemp -d "${TMPDIR:-/tmp}/sgbu-xmb.XXXXXX") || {
    printf 'Unable to create the XMB application index directory.\n' >&2
    exit 1
}
APP_SOURCE_DIRS=()
CATEGORY_IDS=(applications games system settings files network media)
declare -a CHILD_PIDS=()
WATCH_PID=""

data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
APP_SOURCE_DIRS+=(
    "$data_home/applications"
    "$data_home/flatpak/exports/share/applications"
    /var/lib/flatpak/exports/share/applications
)
IFS=: read -r -a xdg_data_dirs <<< "${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
for data_dir in "${xdg_data_dirs[@]}"; do
    [ -n "$data_dir" ] && APP_SOURCE_DIRS+=("$data_dir/applications")
done

for category in "${CATEGORY_IDS[@]}"; do
    mkdir -p "$WORK_DIR/$category"
done

desktop_value() {
    local key="$1" desktop_file="$2"
    awk -F= -v key="$key" '
        $0 == "[Desktop Entry]" { in_entry = 1; next }
        /^\[/ { in_entry = 0 }
        in_entry && index($0, key "=") == 1 {
            sub("^[^=]*=", "")
            print
            exit
        }
    ' "$desktop_file"
}

has_category() {
    case ";$1;" in
        *";$2;"*) return 0 ;;
        *) return 1 ;;
    esac
}

index_app() {
    local desktop_file="$1" desktop_id="$2" categories="$3"
    ln -s -- "$desktop_file" "$WORK_DIR/applications/$desktop_id" 2>/dev/null || true

    if has_category "$categories" Game; then
        ln -s -- "$desktop_file" "$WORK_DIR/games/$desktop_id" 2>/dev/null || true
    fi
    if has_category "$categories" System || has_category "$categories" Utility; then
        ln -s -- "$desktop_file" "$WORK_DIR/system/$desktop_id" 2>/dev/null || true
    fi
    if has_category "$categories" Settings; then
        ln -s -- "$desktop_file" "$WORK_DIR/settings/$desktop_id" 2>/dev/null || true
    fi
    if has_category "$categories" FileManager; then
        ln -s -- "$desktop_file" "$WORK_DIR/files/$desktop_id" 2>/dev/null || true
    fi
    if has_category "$categories" Network; then
        ln -s -- "$desktop_file" "$WORK_DIR/network/$desktop_id" 2>/dev/null || true
    fi
    if has_category "$categories" AudioVideo ||
        has_category "$categories" Audio ||
        has_category "$categories" Video ||
        has_category "$categories" Graphics; then
        ln -s -- "$desktop_file" "$WORK_DIR/media/$desktop_id" 2>/dev/null || true
    fi
}

refresh_app_index() {
    local source_dir desktop_file desktop_id type hidden no_display try_exec categories
    local -A seen=()

    for category in "${CATEGORY_IDS[@]}"; do
        find "$WORK_DIR/$category" -mindepth 1 -maxdepth 1 -type l -delete 2>/dev/null || true
    done
    rm -f -- "$WORK_DIR/system/sgbu-fastfetch.desktop"

    for source_dir in "${APP_SOURCE_DIRS[@]}"; do
        [ -d "$source_dir" ] || continue
        for desktop_file in "$source_dir"/*.desktop; do
            [ -f "$desktop_file" ] || continue
            desktop_id="${desktop_file##*/}"
            [ -n "${seen[$desktop_id]+already-seen}" ] && continue
            seen[$desktop_id]=1

            type=$(desktop_value Type "$desktop_file")
            [ "$type" = Application ] || continue
            hidden=$(desktop_value Hidden "$desktop_file")
            no_display=$(desktop_value NoDisplay "$desktop_file")
            [[ "${hidden,,}" != true && "${no_display,,}" != true ]] || continue
            try_exec=$(desktop_value TryExec "$desktop_file")
            if [ -n "$try_exec" ] && ! command -v "$try_exec" >/dev/null 2>&1 &&
                [ ! -x "$try_exec" ]; then
                continue
            fi
            categories=$(desktop_value Categories "$desktop_file")
            index_app "$desktop_file" "$desktop_id" "$categories"
        done
    done

    if command -v fastfetch >/dev/null 2>&1 && command -v xfce4-terminal >/dev/null 2>&1; then
        cat > "$WORK_DIR/system/sgbu-fastfetch.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Fastfetch
Comment=Show system information
Icon=utilities-terminal
Terminal=false
Exec=xfce4-terminal --disable-server --hold --command=fastfetch
Categories=System;Utility;
DESKTOP
        ln -s -- "$WORK_DIR/system/sgbu-fastfetch.desktop" \
            "$WORK_DIR/applications/sgbu-fastfetch.desktop" 2>/dev/null || true
    fi
}

application_signature() {
    local source_dir
    for source_dir in "${APP_SOURCE_DIRS[@]}"; do
        [ -d "$source_dir" ] || continue
        find "$source_dir" -maxdepth 1 \( -type f -o -type l \) -name '*.desktop' \
            -printf '%f:%T@:%s\n' 2>/dev/null
    done | sort | cksum
}

watch_applications() {
    local previous_signature current_signature
    previous_signature=$(application_signature)
    while sleep 3; do
        current_signature=$(application_signature)
        if [ "$current_signature" != "$previous_signature" ]; then
            refresh_app_index
            previous_signature="$current_signature"
        fi
    done
}

cleanup() {
    local pid category
    for pid in "${CHILD_PIDS[@]}"; do
        kill "$pid" 2>/dev/null || true
    done
    if [ -n "$WATCH_PID" ]; then
        kill "$WATCH_PID" 2>/dev/null || true
    fi
    for pid in "${CHILD_PIDS[@]}"; do
        wait "$pid" 2>/dev/null || true
    done
    [ -z "$WATCH_PID" ] || wait "$WATCH_PID" 2>/dev/null || true
    for category in "${CATEGORY_IDS[@]}"; do
        find "$WORK_DIR/$category" -mindepth 1 -maxdepth 1 -type l -delete 2>/dev/null || true
        rmdir "$WORK_DIR/$category" 2>/dev/null || true
    done
    rm -f -- "$WORK_DIR/system/sgbu-fastfetch.desktop" "$WORK_DIR/xmb.css"
    rmdir "$WORK_DIR/system" "$WORK_DIR" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

cat > "$WORK_DIR/xmb.css" <<'CSS'
window {
  background-image: linear-gradient(145deg, #07142f, #102b59 48%, #07172f);
  color: #edf6ff;
}
notebook {
  background: transparent;
  border: 0;
}
notebook header {
  background-image: linear-gradient(to bottom, #10264b, #081831);
  border-bottom: 1px solid #61b7ff;
  padding: 8px;
}
notebook tab {
  background: transparent;
  color: #b7d8f6;
  padding: 14px 22px;
  font-size: 13pt;
}
notebook tab:checked {
  background-image: linear-gradient(to bottom, #265b91, #14345e);
  color: #ffffff;
  border-bottom: 3px solid #7dd3ff;
}
iconview {
  background: transparent;
  color: #edf6ff;
  padding: 20px;
}
CSS

refresh_app_index
watch_applications &
WATCH_PID=$!

notebook_key=$$
tab_labels=(
    "Applications!applications-other!All applications"
    "Games!applications-games!Games"
    "System!computer!System tools"
    "Settings!preferences-system!Desktop settings"
    "Files!folder!File managers"
    "Network!network-workgroup!Network tools"
    "Media!multimedia-player!Media applications"
)

for i in "${!CATEGORY_IDS[@]}"; do
    yad --plug="$notebook_key" --tabnum="$((i + 1))" \
        --icons --read-dir="$WORK_DIR/${CATEGORY_IDS[$i]}" --monitor \
        --sort-by-name --icon-size=96 --item-width=150 --single-click \
        --no-buttons >/dev/null 2>&1 &
    CHILD_PIDS+=("$!")
done

yad --notebook --key="$notebook_key" --tab-pos=top --expand --fullscreen \
    --title="XMB Linux" --window-icon=applications-games \
    --css="$WORK_DIR/xmb.css" --button="Close XMB:0" \
    "${tab_labels[@]}" >/dev/null
