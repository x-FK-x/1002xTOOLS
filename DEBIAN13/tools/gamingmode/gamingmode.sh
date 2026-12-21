#!/bin/bash

export DEBIAN_FRONTEND=noninteractive

TITLE="MODOS Gaming Mode"
W=70
H=16
MENU_PROMPT="Choose an action:"
MENU_OPTIONAL_TAG="optional"
MENU_OPTIONAL_LABEL="Optional software"
MENU_LAUNCHER_TAG="launcher"
MENU_LAUNCHER_LABEL="Launcher style"
MENU_UPDATE_TAG="update"
MENU_UPDATE_LABEL="Update pygame"
MENU_BACK_TAG="back"
MENU_BACK_LABEL="Back"
OPT_PROMPT="Select optional software (installed = checked):"
LCH_PROMPT="Select launcher style:"
PAUSE_PROMPT="Press Enter to return..."
GM_MARK=/usr/local/bin/modos-console
GM_LAUNCHER=/usr/local/bin/modos-console
GM_CONF=/etc/modos/console/apps.conf
GM_LCH_CONF=/etc/modos/console/launcher.conf
GM_CLASSIC_BAK=/etc/modos/console/modos-console.classic
GM_VENV=/opt/modos/venv
DEFAULT_LAUNCHER=classic
TOOLS_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
LIST_FILE="$TOOLS_DIR/gaming.txt"
MODE="${1:-menu}"

[[ $EUID -eq 0 ]] || { echo "[gaming] Must run as root"; exit 1; }
[[ -e "$GM_MARK" ]] || { echo "[gaming] Gaming Mode is not installed"; exit 0; }
[[ -f "$LIST_FILE" ]] || { echo "[gaming] Missing $LIST_FILE"; exit 1; }

GM_USER="${SUDO_USER:-}"
if [[ -z "$GM_USER" || "$GM_USER" == root ]]; then
    GM_USER=$(getent passwd | awk -F: '$3 >= 1000 && $3 < 65534 && $7 !~ /nologin|false/ {print $1; exit}')
fi
[[ -n "$GM_USER" ]] || { echo "[gaming] No user with Flatpak data found"; exit 1; }

OPT_IDS=()
OPT_NAMES=()
OPT_GROUPS=()
LCH_IDS=()
LCH_NAMES=()
LCH_FILES=()
while IFS= read -r line; do
    line="${line%$'\r'}"
    [[ -z "$line" || "$line" == \#* ]] && continue
    IFS='|' read -r kind id name extra <<< "$line"
    kind="${kind//[[:space:]]/}"
    id="${id//[[:space:]]/}"
    extra="${extra//[[:space:]]/}"
    case "$kind" in
        optional)
            OPT_IDS+=("$id")
            OPT_NAMES+=("$name")
            OPT_GROUPS+=("$extra")
            ;;
        launcher)
            LCH_IDS+=("$id")
            LCH_NAMES+=("$name")
            LCH_FILES+=("$extra")
            ;;
    esac
done < "$LIST_FILE"

fp() {
    runuser -u "$GM_USER" -- env HOME="/home/$GM_USER" flatpak "$@"
}

fp_has() {
    fp info --user "$1" >/dev/null 2>&1
}

current_launcher() {
    local id=""
    [[ -f "$GM_LCH_CONF" ]] && id=$(head -n1 "$GM_LCH_CONF" | tr -d '[:space:]')
    echo "${id:-$DEFAULT_LAUNCHER}"
}

ensure_classic_backup() {
    [[ -f "$GM_CLASSIC_BAK" ]] && return 0
    [[ -f "$GM_LAUNCHER" ]] || return 0
    if [[ "$(current_launcher)" == "$DEFAULT_LAUNCHER" ]]; then
        install -m 755 "$GM_LAUNCHER" "$GM_CLASSIC_BAK" && echo "[gaming] Saved original launcher to $GM_CLASSIC_BAK"
    else
        echo "[gaming] WARNING: no backup of the original launcher found"
    fi
}

update_all() {
    echo "[gaming] Updating pygame..."
    "$GM_VENV/bin/pip" install --quiet --disable-pip-version-check --upgrade pygame || echo "[gaming] WARNING: pygame update failed"
    echo "[gaming] Update finished"
}

ensure_settings_entry() {
    local line="app|Gaming Mode|xterm -fa Mono -fs 12 -e sudo bash $TOOLS_DIR/gamingmode.sh|0"
    grep -qxF "$line" "$GM_CONF" 2>/dev/null || echo "$line" >> "$GM_CONF"
}

apply_optional() {
    local sel=" $1 " i want have
    for i in "${!OPT_IDS[@]}"; do
        want=0
        have=0
        [[ "$sel" == *" ${OPT_IDS[i]} "* ]] && want=1
        fp_has "${OPT_IDS[i]}" && have=1
        if (( want == 1 && have == 0 )); then
            echo "[gaming] Installing ${OPT_NAMES[i]}..."
            fp install --user -y --noninteractive flathub "${OPT_IDS[i]}" || echo "[gaming] FAILED: ${OPT_NAMES[i]}"
        elif (( want == 0 && have == 1 )); then
            echo "[gaming] Removing ${OPT_NAMES[i]}..."
            fp uninstall --user -y "${OPT_IDS[i]}" || echo "[gaming] FAILED: ${OPT_NAMES[i]}"
        fi
    done

    : > "$GM_CONF"
    for i in "${!OPT_IDS[@]}"; do
        if fp_has "${OPT_IDS[i]}"; then
            echo "${OPT_GROUPS[i]}|${OPT_NAMES[i]}|flatpak run ${OPT_IDS[i]}|0" >> "$GM_CONF"
        fi
    done
    ensure_settings_entry
    echo "[gaming] Optional software applied"
}

apply_launcher() {
    local id="$1" i src
    for i in "${!LCH_IDS[@]}"; do
        [[ "${LCH_IDS[i]}" == "$id" ]] || continue
        if [[ "$id" == "$DEFAULT_LAUNCHER" ]]; then
            src="$GM_CLASSIC_BAK"
        else
            src="$TOOLS_DIR/${LCH_FILES[i]}"
        fi
        if [[ ! -f "$src" ]]; then
            echo "[gaming] WARNING: $src not found, launcher unchanged"
            return 1
        fi
        install -m 755 "$src" "$GM_LAUNCHER" || return 1
        echo "$id" > "$GM_LCH_CONF"
        echo "[gaming] Launcher set to $id"
        return 0
    done
    echo "[gaming] WARNING: unknown launcher $id"
    return 1
}

launcher_menu() {
    local args=() i st cur sel
    cur=$(current_launcher)
    for i in "${!LCH_IDS[@]}"; do
        st=OFF
        [[ "${LCH_IDS[i]}" == "$cur" ]] && st=ON
        args+=("${LCH_IDS[i]}" "${LCH_NAMES[i]}" "$st")
    done
    sel=$(whiptail --title "$TITLE" --radiolist "$LCH_PROMPT" "$H" "$W" "${#LCH_IDS[@]}" \
        "${args[@]}" 3>&1 1>&2 2>&3) || return 0
    sel=$(printf '%s' "$sel" | tr -d '"')
    clear
    ensure_classic_backup
    apply_launcher "$sel"
    echo ""
    read -rp "  $PAUSE_PROMPT" _
}

menu() {
    local args i st sel choice
    while true; do
        choice=$(whiptail --title "$TITLE" --menu "$MENU_PROMPT" "$H" "$W" 4 \
            "$MENU_OPTIONAL_TAG" "$MENU_OPTIONAL_LABEL" \
            "$MENU_LAUNCHER_TAG" "$MENU_LAUNCHER_LABEL" \
            "$MENU_UPDATE_TAG" "$MENU_UPDATE_LABEL" \
            "$MENU_BACK_TAG" "$MENU_BACK_LABEL" 3>&1 1>&2 2>&3) || return 0
        case "$choice" in
            "$MENU_OPTIONAL_TAG")
                args=()
                for i in "${!OPT_IDS[@]}"; do
                    st=OFF
                    fp_has "${OPT_IDS[i]}" && st=ON
                    args+=("${OPT_IDS[i]}" "${OPT_NAMES[i]}" "$st")
                done
                sel=$(whiptail --title "$TITLE" --checklist "$OPT_PROMPT" "$H" "$W" "${#OPT_IDS[@]}" \
                    "${args[@]}" 3>&1 1>&2 2>&3) || continue
                sel=$(printf '%s' "$sel" | tr -d '"')
                clear
                apply_optional "$sel"
                echo ""
                read -rp "  $PAUSE_PROMPT" _
                ;;
            "$MENU_LAUNCHER_TAG")
                launcher_menu
                ;;
            "$MENU_UPDATE_TAG")
                clear
                update_all
                echo ""
                read -rp "  $PAUSE_PROMPT" _
                ;;
            "$MENU_BACK_TAG")
                return 0
                ;;
        esac
    done
}

ensure_classic_backup
ensure_settings_entry

case "$MODE" in
    --update)
        update_all
        apply_launcher "$(current_launcher)"
        ;;
    *)
        menu
        ;;
esac

exit 0
