#!/bin/bash

export DEBIAN_FRONTEND=noninteractive

TITLE="MODOS Gaming Mode"
W=70
GM_VENV=/opt/modos/venv
GM_LAUNCHER=/usr/local/bin/modos-console
GM_CLASSIC_BAK=/etc/modos/console/modos-console.classic
GM_STATE=/etc/modos/console/design.state
TOOLS_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_CLASSIC="$TOOLS_DIR/modos-console-classic"
GM_OPTIONS="$TOOLS_DIR/gaming.txt"
DESIGN_SUMS=/etc/modos/console/design.sums
LAUNCHER_CHANGED=0

[[ $EUID -eq 0 ]] || { echo "[gaming] Must run as root"; exit 1; }
[[ -x "$GM_VENV/bin/pip" ]] || { echo "[gaming] Gaming Mode venv not found"; exit 1; }

REV=$(awk -F'|' '$1=="rev"{print $2; exit}' "$GM_OPTIONS" 2>/dev/null | tr -d '[:space:]')
[[ -n "$REV" ]] || REV=0

UPDATER_SUDO=/etc/sudoers.d/modos-updater

ensure_updater_sudo() {
    local user="${SUDO_USER:-}"
    [[ -n "$user" && "$user" != root ]] || { echo "[gaming] WARNING: no sudo user, updater sudo rule not written"; return 0; }
    local rules="$user ALL=(root) NOPASSWD: /usr/bin/bash /etc/modos/tools/updater.sh
$user ALL=(root) NOPASSWD: /usr/bin/bash /etc/modos/tools/gamingmode/gamingmode.sh"
    if [[ -f "$UPDATER_SUDO" ]] && [[ "$(cat "$UPDATER_SUDO")" == "$rules" ]]; then
        return 0
    fi
    printf '%s\n' "$rules" > "$UPDATER_SUDO"
    chmod 440 "$UPDATER_SUDO"
    if visudo -cf "$UPDATER_SUDO" >/dev/null 2>&1; then
        echo "[gaming] Updater runs without password for $user"
    else
        rm -f "$UPDATER_SUDO"
        echo "[gaming] WARNING: updater sudo rule invalid, removed"
    fi
}

update_pygame() {
    echo "[gaming] Updating pygame..."
    "$GM_VENV/bin/pip" install --quiet --disable-pip-version-check --upgrade pygame || { echo "[gaming] FAILED: pygame update"; return 1; }
    echo "[gaming] pygame up to date"
}

backup_launcher() {
    [[ -f "$GM_CLASSIC_BAK" ]] && return 0
    [[ -f "$GM_LAUNCHER" ]] || return 0
    install -m 755 "$GM_LAUNCHER" "$GM_CLASSIC_BAK" && echo "[gaming] Preinstalled launcher backed up to $GM_CLASSIC_BAK"
}

restart_session() {
    echo "[gaming] Session restart scheduled, waits for open terminal windows"
    setsid bash -c "sleep 20; while pgrep -x xterm >/dev/null; do sleep 5; done; pkill -f '/usr/local/bin/modos-console\$'" >/dev/null 2>&1 < /dev/null &
}

restore_launcher() {
    [[ -f "$GM_CLASSIC_BAK" ]] || return 0
    if cmp -s "$GM_CLASSIC_BAK" "$GM_LAUNCHER"; then
        return 0
    fi
    install -m 755 "$GM_CLASSIC_BAK" "$GM_LAUNCHER" && echo "[gaming] Preinstalled launcher restored" && LAUNCHER_CHANGED=1
}

install_repo_classic() {
    if [[ ! -f "$REPO_CLASSIC" ]]; then
        echo "[gaming] FAILED: $REPO_CLASSIC missing"
        return 1
    fi
    if cmp -s "$REPO_CLASSIC" "$GM_LAUNCHER"; then
        echo "[gaming] Classic launcher with design selector already up to date"
        return 0
    fi
    install -m 755 "$REPO_CLASSIC" "$GM_LAUNCHER" && echo "[gaming] Classic launcher with design selector installed" && LAUNCHER_CHANGED=1
}

read_state() {
    local raw
    raw=$(tr -d '[:space:]' < "$GM_STATE" 2>/dev/null)
    STATE_CHOICE=${raw%%:*}
    STATE_REV=""
    [[ "$raw" == *:* ]] && STATE_REV=${raw#*:}
}

save_state() {
    mkdir -p "$(dirname "$GM_STATE")"
    echo "$1:$REV" > "$GM_STATE"
}

ask_user() {
    local choice note="" alt_text=""
    local -a alt_names
    mapfile -t alt_names < <(awk -F'|' '$1=="launcher" && $2!="classic"{print $3}' "$GM_OPTIONS" 2>/dev/null)
    printf -v alt_text '%s, ' "${alt_names[@]}"
    alt_text=${alt_text%, }
    if ! (exec </dev/tty) 2>/dev/null; then
        echo "[gaming] No terminal available. Skipped. Will ask again at the next update."
        return
    fi
    if [[ -n "$STATE_CHOICE" ]]; then
        note="A new major release (rev $REV) is available.\n\n"
    fi
    choice=$(whiptail --title "$TITLE" --menu "${note}Install alternative launcher designs?\n\nYes: back up the preinstalled launcher and install the updated Classic with design selector. ${alt_text} become available.\n\nNo: keep the preinstalled launcher. No alternative designs until the next major release.\n\nSkip: decide later, ask again at the next update." 20 "$W" 3 \
        "yes"  "Yes, install designs" \
        "no"   "No, keep preinstalled launcher" \
        "skip" "Skip, ask again next time" \
        3>&1 1>/dev/tty 2>&3 </dev/tty) || choice="skip"

    case "$choice" in
        yes)
            save_state yes
            backup_launcher
            install_repo_classic
            ;;
        no)
            save_state no
            restore_launcher
            echo "[gaming] Keeping preinstalled launcher"
            ;;
        *)
            echo "[gaming] Skipped. Will ask again at the next update."
            ;;
    esac
}

ensure_updater_sudo
update_pygame || exit 1

read_state
if [[ "$STATE_REV" == "$REV" && ( "$STATE_CHOICE" == yes || "$STATE_CHOICE" == no ) ]]; then
    case "$STATE_CHOICE" in
        yes)
            backup_launcher
            install_repo_classic
            ;;
        no)
            restore_launcher
            echo "[gaming] Keeping preinstalled launcher"
            ;;
    esac
else
    ask_user
fi

SUMS_NOW=$(cd "$TOOLS_DIR" && sha256sum modos-console-* 2>/dev/null)
SUMS_OLD=$(cat "$DESIGN_SUMS" 2>/dev/null)
mkdir -p "$(dirname "$DESIGN_SUMS")"
printf '%s\n' "$SUMS_NOW" > "$DESIGN_SUMS"
if [[ "$LAUNCHER_CHANGED" == 1 || "$SUMS_NOW" != "$SUMS_OLD" ]]; then
    restart_session
fi

echo "[gaming] Update finished"
exit 0
