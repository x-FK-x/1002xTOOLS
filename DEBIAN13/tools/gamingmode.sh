#!/bin/bash

export DEBIAN_FRONTEND=noninteractive

TITLE="MODOS Gaming Mode"
W=70
H=16
MENU_PROMPT="Choose an action:"
MENU_OPTIONAL_TAG="optional"
MENU_OPTIONAL_LABEL="Optional software"
MENU_UPDATE_TAG="update"
MENU_UPDATE_LABEL="Update now"
MENU_BACK_TAG="back"
MENU_BACK_LABEL="Back"
OPT_PROMPT="Select optional software (installed = checked):"
PAUSE_PROMPT="Press Enter to return..."
GM_MARK=/usr/local/bin/modos-console
GM_CONF=/etc/modos/console/apps.conf
GM_VENV=/opt/modos/venv
TOOLS_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
LIST_FILE="$TOOLS_DIR/gaming.txt"
MODE="${1:-menu}"

[[ $EUID -eq 0 ]] || { echo "[gaming] Must run as root"; exit 1; }
[[ -e "$GM_MARK" ]] || { echo "[gaming] Gaming Mode is not installed"; exit 0; }
[[ -f "$LIST_FILE" ]] || { echo "[gaming] Missing $LIST_FILE"; exit 1; }

GM_USER="${SUDO_USER:-}"
if [[ -z "$GM_USER" || "$GM_USER" == root ]]; then
    GM_USER=""
    for d in /home/*/; do
        [[ -d "${d}.var/app" ]] && { GM_USER=$(basename "$d"); break; }
    done
fi
[[ -n "$GM_USER" ]] || { echo "[gaming] No user with Flatpak data found"; exit 1; }

OPT_IDS=()
OPT_NAMES=()
OPT_TYPES=()
while IFS= read -r line; do
    line="${line%$'\r'}"
    [[ -z "$line" || "$line" == \#* ]] && continue
    IFS='|' read -r id name type <<< "$line"
    id="${id//[[:space:]]/}"
    [[ -n "$id" ]] || continue
    OPT_IDS+=("$id")
    OPT_NAMES+=("$name")
    OPT_TYPES+=("${type//[[:space:]]/}")
done < "$LIST_FILE"

fp() {
    runuser -u "$GM_USER" -- env HOME="/home/$GM_USER" flatpak "$@"
}

fp_has() {
    fp info --user "$1" >/dev/null 2>&1
}

update_all() {
    echo "[gaming] Updating Flatpak apps for $GM_USER..."
    fp update --user -y --noninteractive || echo "[gaming] WARNING: Flatpak update failed"
    echo "[gaming] Updating pygame..."
    "$GM_VENV/bin/pip" install --quiet --disable-pip-version-check --upgrade pygame || echo "[gaming] WARNING: pygame update failed"
    echo "[gaming] Update finished"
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
            echo "${OPT_TYPES[i]}|${OPT_NAMES[i]}|flatpak run ${OPT_IDS[i]}|0" >> "$GM_CONF"
        fi
    done
    echo "[gaming] Optional software applied"
}

menu() {
    local args i st sel choice
    while true; do
        choice=$(whiptail --title "$TITLE" --menu "$MENU_PROMPT" "$H" "$W" 3 \
            "$MENU_OPTIONAL_TAG" "$MENU_OPTIONAL_LABEL" \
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

case "$MODE" in
    --update) update_all ;;
    *) menu ;;
esac

exit 0
