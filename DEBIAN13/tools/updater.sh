#!/bin/bash

if [[ -d /etc/dodos ]]; then
    SELFUPDATE_SCRIPT_DIR="/etc/dodos"
    SELFUPDATE_BRANCH="dodos"
elif [[ -d /etc/modos ]]; then
    SELFUPDATE_SCRIPT_DIR="/etc/modos"
    SELFUPDATE_BRANCH="modos"
else
    echo "No valid version directory detected. Exiting."
    exit 1
fi

SELFUPDATE_TMP="$(mktemp -d)"
SELFUPDATE_ZIP="$SELFUPDATE_TMP/repo.zip"

curl -Ls "https://github.com/x-FK-x/1002xTOOLS/archive/refs/heads/$SELFUPDATE_BRANCH.zip" -o "$SELFUPDATE_ZIP" 2>/dev/null

SELFUPDATE_FOLDER=$(head -n1 "$SELFUPDATE_SCRIPT_DIR/tools/osversion.txt" 2>/dev/null | tr -d '[:space:]')

if [[ -s "$SELFUPDATE_ZIP" ]]; then
    unzip -q -o "$SELFUPDATE_ZIP" -d "$SELFUPDATE_TMP" 2>/dev/null
    SELFUPDATE_ROOT=$(find "$SELFUPDATE_TMP" -maxdepth 1 -type d -name "1002xTOOLS*" | head -n1)
    SELFUPDATE_NEW="$SELFUPDATE_ROOT/$SELFUPDATE_FOLDER/tools/updater.sh"
    SELFUPDATE_LOCAL="$SELFUPDATE_SCRIPT_DIR/tools/updater.sh"

    if [[ ! -f "/etc/1002xSHELL/v8.sh" ]]; then
        sudo bash "$SELFUPDATE_ROOT/$SELFUPDATE_FOLDER/tools/1002xSHELL-installer.sh"
        sudo sed -i 's/\r$//' /etc/1002xSHELL/v8.sh
    fi

    if [[ -f "$SELFUPDATE_NEW" ]]; then
        if [[ ! -f "$SELFUPDATE_LOCAL" ]] || ! cmp -s "$SELFUPDATE_NEW" "$SELFUPDATE_LOCAL"; then
            echo "updater.sh changed on GitHub. Updating and restarting before doing anything else..."
            mkdir -p "$SELFUPDATE_SCRIPT_DIR/tools"
            cp -f "$SELFUPDATE_NEW" "$SELFUPDATE_LOCAL"
            chmod +x "$SELFUPDATE_LOCAL"
            rm -rf "$SELFUPDATE_TMP"
            exec bash "$SELFUPDATE_LOCAL"
        fi
    fi
fi
rm -rf "$SELFUPDATE_TMP"

PRE_REPO_VERSION=$(curl -sf "https://raw.githubusercontent.com/x-FK-x/1002xTOOLS/$SELFUPDATE_BRANCH/$SELFUPDATE_FOLDER/dev.txt" 2>/dev/null | tr -d '\r' | head -n1 | tr -d '[:space:]' | grep -oE '[0-9]+(\.[0-9]+)?')
case "$PRE_REPO_VERSION" in
    10|10.*|100|100.*) SKIP_LEGACY=1 ;;
    *) SKIP_LEGACY=0 ;;
esac

clear

echo "Checking Debian updates..."
sudo apt update
if ! command -v whiptail &>/dev/null; then
    sudo apt install -y whiptail
fi

if apt-get -s upgrade | grep -q "^Inst"; then
    echo "Debian updates available."
    if whiptail --title "Debian Updates" --yesno "Debian updates are available.\n\nInstall them now?" 10 60; then
        echo "Installing Debian updates..."
        sleep 2
        sudo apt upgrade -y && sudo apt autoremove --purge -y && sudo apt autoclean
        clear
        echo "Debian updates finished"
    else
        echo "Debian updates skipped"
    fi
else
    echo "No updates found"
fi

sleep 7
clear

if [[ -d /etc/dodos ]]; then
    VERSION="dodos"
    SCRIPT_DIR="/etc/dodos"
elif [[ -d /etc/modos ]]; then
    VERSION="modos"
    SCRIPT_DIR="/etc/modos"
else
    echo "No valid version directory detected. Exiting."
    exit 1
fi

TARGET_TOOLS_DIR="$SCRIPT_DIR/tools"
mkdir -p "$TARGET_TOOLS_DIR"
mkdir -p "$SCRIPT_DIR/source"

LOG_FILE="$TARGET_TOOLS_DIR/1002xTOOLS_updater.log"
echo "=== 1002xTOOLS Updater Log ===" > "$LOG_FILE"
echo "Start time: $(date)" >> "$LOG_FILE"
log() {
    echo "$1" | tee -a "$LOG_FILE"
}

log "Detected version: $VERSION, SCRIPT_DIR: $SCRIPT_DIR"

log "Starting updater..."

if ! command -v whiptail &> /dev/null; then
    log "Whiptail not installed. Installing..."
    sudo apt update && sudo apt install -y whiptail | tee -a "$LOG_FILE"
    if ! command -v whiptail &> /dev/null; then
        log "Failed to install whiptail. Exiting."
        exit 1
    fi
fi

if ! command -v dos2unix &> /dev/null; then
    log "dos2unix not installed. Installing..."
    sudo apt update && sudo apt install -y dos2unix | tee -a "$LOG_FILE"
    if ! command -v dos2unix &> /dev/null; then
        log "Failed to install dos2unix. Exiting."
        exit 1
    fi
fi

if ! command -v bc &> /dev/null; then
    log "bc not installed. Installing..."
    sudo apt update && sudo apt install -y bc | tee -a "$LOG_FILE"
    if ! command -v bc &> /dev/null; then
        log "Failed to install bc. Exiting."
        exit 1
    fi
fi

grep -q 'APT::Periodic::Update-Package-Lists "1";' /etc/apt/apt.conf.d/20auto-upgrades 2>/dev/null && grep -q 'APT::Periodic::Unattended-Upgrade "1";' /etc/apt/apt.conf.d/20auto-upgrades 2>/dev/null && sudo apt-get update && sudo apt-get install -y unattended-upgrades

OP_DIR="/etc/1002xOPERATOR"
OP_TMP="/tmp/1002xOPERATOR_update"
OP_URL="https://github.com/x-FK-x/1002xOPERATOR/archive/refs/heads/main.zip"

log "Starting 1002xOPERATOR updater..."

if [[ "$SKIP_LEGACY" == "1" ]]; then
    log "1002xOPERATOR skipped: LTS/EOL, no updates for this tool"
elif [[ ! -d "$OP_DIR" ]]; then
    log "1002xOPERATOR not installed."
    whiptail --title "1002xOPERATOR" --msgbox "1002xOPERATOR is not installed. Skipping update." 10 50
else
    rm -rf "$OP_TMP"
    mkdir -p "$OP_TMP"

    log "Downloading latest 1002xOPERATOR..."
    curl -Ls "$OP_URL" -o "$OP_TMP/op.zip"
    unzip -q "$OP_TMP/op.zip" -d "$OP_TMP"

    OP_SRC=$(find "$OP_TMP" -maxdepth 1 -type d -name "1002xOPERATOR-*")
    if [[ ! -f "$OP_SRC/release.txt" ]]; then
        log "release.txt missing in repo."
        whiptail --title "1002xOPERATOR" --msgbox "release.txt missing in repo. Update aborted." 10 50
        rm -rf "$OP_TMP"
    else
        REPO_VER=$(head -n1 "$OP_SRC/release.txt")
        LOCAL_VER=$(head -n1 "$OP_DIR/release.txt" 2>/dev/null)

        log "Local version: $LOCAL_VER"
        log "Repo version: $REPO_VER"

        if [[ "$LOCAL_VER" == "$REPO_VER" ]]; then
            log "1002xOPERATOR already up to date."
            whiptail --title "1002xOPERATOR" --msgbox "Already up to date.\nVersion: $LOCAL_VER" 10 50
        else
            log "Updating 1002xOPERATOR..."
            sudo cp -rf "$OP_SRC"/. "$OP_DIR/"
            sudo chmod -R 755 "$OP_DIR"
            log "Updated to $REPO_VER"
            whiptail --title "1002xOPERATOR" --msgbox "Update successful.\nNew version: $REPO_VER" 10 50
        fi

        rm -rf "$OP_TMP"
    fi
fi

if [[ "$SKIP_LEGACY" == "1" ]]; then
    log "1002xEASYCOMMAND skipped: LTS/EOL, no updates for this tool"
elif [ -f "/etc/profile.d/1002xEASYCOMMAND.sh" ]; then
    whiptail --title "1002xEASYCOMMAND" --msgbox "1002xEASYCOMMAND is installed. Checking update." 10 50
    bash "$SCRIPT_DIR/tools/1002xEASYCOMMAND-updater.sh"
    whiptail --title "1002xEASYCOMMAND" --msgbox "1002xEASYCOMMAND is installed. Finishing update." 10 50
    sleep 10
else
    whiptail --title "1002xEASYCOMMAND" --msgbox "1002xEASYCOMMAND is not installed. Skipping update." 10 50
fi

LOCAL_CMD_FILE="$TARGET_TOOLS_DIR/1002xCMD-ver.txt"
REMOTE_URL="https://raw.githubusercontent.com/x-FK-x/1002xCMD/refs/heads/main/version.txt"

if [[ "$SKIP_LEGACY" == "1" ]]; then
    log "1002xCMD skipped: LTS/EOL, no updates for this tool"
elif [ -d "/etc/1002xCMD" ]; then
    echo "1002xCMD is installed"

    if [ ! -f "$LOCAL_CMD_FILE" ]; then
        echo "Local version file not found. Creating a blank one."
        touch "$LOCAL_CMD_FILE"
    fi

    REMOTE_VERSION=$(curl -sf "$REMOTE_URL")

    if [ $? -ne 0 ] || [ -z "$REMOTE_VERSION" ]; then
        echo "Error: Could not fetch remote version."
    else
        LOCAL_VERSION=$(cat "$LOCAL_CMD_FILE")

        if [ "$LOCAL_VERSION" = "$REMOTE_VERSION" ]; then
            echo "Versions match ($LOCAL_VERSION). No update needed."
        else
            echo "Update available! Local: '$LOCAL_VERSION' vs Remote: '$REMOTE_VERSION'"
            bash "$SCRIPT_DIR/tools/1002xCMD-installer.sh"
        fi
        sleep 5
    fi
else
    echo "1002xCMD is not installed. Skipping Update."
    sleep 2
fi

OS_VERSION=$(head -n1 "$TARGET_TOOLS_DIR/osversion.txt")
echo "$OS_VERSION"
log "OS version: $OS_VERSION"

if [ "$OS_VERSION" = "DEBIAN13" ]; then
    log "DEBIAN 13"
    whiptail --title "Updater" --msgbox "DEBIAN13 installed. Continue." 10 50
elif [ "$OS_VERSION" = "DEBIAN14" ]; then
    log "DEBIAN 14"
elif [ "$OS_VERSION" = "DEBIAN15" ]; then
    log "DEBIAN 15"
else
    log "Unknown Version: $OS_VERSION"
    exit 0
fi

ALIAS_LINE="alias 1002xUPDATES='sudo dos2unix $SCRIPT_DIR/tools/updater.sh && sudo bash $SCRIPT_DIR/tools/updater.sh'"
ALIAS_LINE2="alias 1002xTOOLS='sudo bash $SCRIPT_DIR/debui.sh'"
ALIAS_LINE3="alias 1002xDNS='sudo rm /etc/resolv.conf && sudo cp $SCRIPT_DIR/tools/resolv.conf /etc'"

for ALIAS in "$ALIAS_LINE" "$ALIAS_LINE2" "$ALIAS_LINE3"; do
    ALIAS_NAME=$(echo "$ALIAS" | sed -E 's/^alias ([^=]+)=.*/\1/')

    if ! grep -Fxq "$ALIAS" /etc/bash.bashrc; then
        sudo sed -i "/^alias ${ALIAS_NAME}=/d" /etc/bash.bashrc
        echo "$ALIAS" | sudo tee -a /etc/bash.bashrc >/dev/null
    fi
done

log "Aliases for 1002xTOOLS, 1002xUPDATES and 1002xDNS set in /etc/bash.bashrc"
source /etc/bash.bashrc

normalize_version() {
    echo "$1" | tr -d '[:space:]' | tr ',' '.' | grep -oE '[0-9]+(\.[0-9]+)?'
}

offer_migration() {
    MIGRATE_SCRIPT="$SCRIPT_DIR/tools/migrate.sh"
    if [[ ! -f "$MIGRATE_SCRIPT" ]]; then
        whiptail --title "Notice" --msgbox "$1" 12 60
        return 1
    fi
    if whiptail --title "Migration" --yesno "$1\n\nRun migrate.sh now?" 12 60; then
        log "Starting migration via migrate.sh"
        sudo bash "$MIGRATE_SCRIPT"
        return 0
    fi
    log "Migration declined"
    return 1
}

is_migration_release() {
    local v="$1" n=0
    [[ "$v" == *.* ]] && n="${v#*.}"
    [[ "$n" =~ ^[0-9]+$ ]] && (( 10#$n >= 10 ))
}

check_lifecycle() {
    case "$REPO_VERSION" in
        100|100.*)
            PHASE="EOL"
            log "Lifecycle: EOL, no security updates for this release"
            offer_migration "EOL: This Debian release (version $REPO_VERSION) no longer receives security updates.\nPlease migrate to a supported release."
            ;;
        10|10.*)
            PHASE="LTS"
            log "Lifecycle: LTS, only Debian updates are applied"
            if is_migration_release "$REPO_VERSION"; then
                offer_migration "LTS: A new Debian release is available.\nYou can upgrade to it."
            fi
            ;;
        9|9.*)
            PHASE="FIX"
            log "Lifecycle: FIX phase, bug fixes only"
            ;;
        *)
            PHASE="NORMAL"
            log "Lifecycle: normal development phase"
            ;;
    esac
}

REPO="x-FK-x/1002xTOOLS"
BRANCH="$VERSION"
TMP_DIR="$HOME/.1002xtools_temp"
FOLDER="$OS_VERSION"
LOCAL_DEV_FILE="$SCRIPT_DIR/dev.txt"

mkdir -p "$TMP_DIR"

log "Downloading branch $BRANCH from repo $REPO..."
ZIP_URL="https://github.com/$REPO/archive/refs/heads/$BRANCH.zip"
ZIP_FILE="$TMP_DIR/$BRANCH.zip"

wget -q -O "$ZIP_FILE" "$ZIP_URL"
if [[ $? -ne 0 ]]; then
    log "Failed to download $ZIP_URL"
    whiptail --title "Updater" --msgbox "Failed to download $ZIP_URL" 10 50
    rm -rf "$TMP_DIR"
    exit 1
fi
log "Downloaded zip to $ZIP_FILE"

log "Extracting archive..."
unzip -q -o "$ZIP_FILE" -d "$TMP_DIR"
if [[ $? -ne 0 ]]; then
    log "Failed to extract archive."
    whiptail --title "Updater" --msgbox "Failed to extract archive." 10 50
    rm -rf "$TMP_DIR"
    exit 1
fi

EXTRACTED_ROOT=$(find "$TMP_DIR" -maxdepth 1 -type d -name "1002xTOOLS*" | head -n1)
if [[ ! -d "$EXTRACTED_ROOT" ]]; then
    log "Extracted repo folder not found."
    whiptail --title "Updater" --msgbox "Extracted repo folder not found." 10 50
    rm -rf "$TMP_DIR"
    exit 1
fi
log "Extracted root: $EXTRACTED_ROOT"

EXTRACTED_DIR="$EXTRACTED_ROOT/$FOLDER"
if [[ ! -d "$EXTRACTED_DIR" ]]; then
    log "Folder $FOLDER not found in the repo."
    whiptail --title "Updater" --msgbox "Folder $FOLDER not found in the repo." 10 50
    rm -rf "$TMP_DIR"
    exit 1
fi
log "Using folder: $EXTRACTED_DIR"

if [[ ! -f "$EXTRACTED_DIR/dev.txt" ]]; then
    log "dev.txt not found in folder."
    whiptail --title "Updater" --msgbox "dev.txt not found in $FOLDER folder." 10 50
    rm -rf "$TMP_DIR"
    exit 1
fi

cp -f "$EXTRACTED_DIR/dev.txt" "$TMP_DIR/dev.txt"

dos2unix "$TMP_DIR/dev.txt" 2>/dev/null
dos2unix "$LOCAL_DEV_FILE" 2>/dev/null

REPO_VERSION=$(normalize_version "$(head -n1 "$TMP_DIR/dev.txt")")
LOCAL_VERSION=$(normalize_version "$( [[ -f "$LOCAL_DEV_FILE" ]] && head -n1 "$LOCAL_DEV_FILE" || echo "0" )")

log "Local version: $LOCAL_VERSION"
log "Repo version: $REPO_VERSION"

if [[ -f "$EXTRACTED_DIR/tools/migrate.sh" ]]; then
    cp -f "$EXTRACTED_DIR/tools/migrate.sh" "$SCRIPT_DIR/tools/migrate.sh"
    chmod +x "$SCRIPT_DIR/tools/migrate.sh"
    dos2unix "$SCRIPT_DIR/tools/migrate.sh" 2>/dev/null
    log "Copied migrate.sh to $SCRIPT_DIR/tools/migrate.sh"
fi

check_lifecycle
if [[ "$PHASE" == "LTS" ]]; then
    cp -f "$TMP_DIR/dev.txt" "$LOCAL_DEV_FILE"
    log "LTS phase: tool updates skipped, dev.txt updated to $REPO_VERSION"
    rm -rf "$TMP_DIR"
    exit 0
fi

if [[ $(echo "$LOCAL_VERSION == $REPO_VERSION" | bc) -eq 1 ]]; then
    log "Tools are already up to date."
    whiptail --title "Updater" --msgbox "Tools are already up to date (version $OS_VERSION Rev. $LOCAL_VERSION)." 10 50
    rm -rf "$TMP_DIR"
    exit 0
elif [[ $(echo "$REPO_VERSION > $LOCAL_VERSION" | bc) -eq 1 ]]; then
    log "Update available: $LOCAL_VERSION -> $REPO_VERSION"
else
    log "Warning: Local version ($LOCAL_VERSION) is newer than repo ($REPO_VERSION)."
    whiptail --title "Warning" --msgbox "Local version ($LOCAL_VERSION) is newer than repo ($REPO_VERSION).\nNo update performed." 10 60
    rm -rf "$TMP_DIR"
    exit 0
fi

cp -f "$TMP_DIR/dev.txt" "$LOCAL_DEV_FILE"
log "Copied dev.txt to $LOCAL_DEV_FILE"

if [[ -f "$EXTRACTED_DIR/debui.sh" ]]; then
    cp -f "$EXTRACTED_DIR/debui.sh" "$SCRIPT_DIR/debui.sh"
    chmod +x "$SCRIPT_DIR/debui.sh"
    log "Copied debui.sh to $SCRIPT_DIR/debui.sh"
else
    log "debui.sh not found in folder."
    whiptail --title "Updater" --msgbox "debui.sh not found in folder." 10 50
fi

if [[ -f "$EXTRACTED_DIR/tools/motd" ]]; then
    cp -f "$EXTRACTED_DIR/tools/motd" "$SCRIPT_DIR/tools/motd"
    log "Copied motd to $SCRIPT_DIR/tools/motd"
else
    log "motd not found in folder."
    whiptail --title "Updater" --msgbox "motd not found in folder." 10 50
fi

if [[ "$VERSION" == "dodos" ]]; then
    log "gamingpack.sh skipped on dodos"
elif [[ -f "$EXTRACTED_DIR/tools/gamingpack.sh" ]]; then
    cp -f "$EXTRACTED_DIR/tools/gamingpack.sh" "$SCRIPT_DIR/tools/gamingpack.sh"
    log "Copied gamingpack.sh to $SCRIPT_DIR/tools/gamingpack.sh"
else
    log "gamingpack.sh not found in folder."
    whiptail --title "Updater" --msgbox "gamingpack.sh not found in folder." 10 50
fi

if [[ -f "$EXTRACTED_DIR/tools/1002xSHELL-installer.sh" ]]; then
    cp -f "$EXTRACTED_DIR/tools/1002xSHELL-installer.sh" "$SCRIPT_DIR/tools/1002xSHELL-installer.sh"
    log "Copied 1002xSHELL-installer.sh to $SCRIPT_DIR/tools/1002xSHELL-installer.sh"
else
    log "1002xSHELL-installer.sh not found in folder."
    whiptail --title "Updater" --msgbox "1002xSHELL-installer.sh not found in folder." 10 50
fi

if [[ -f "$EXTRACTED_DIR/tools/list.txt" ]]; then
    cp -f "$EXTRACTED_DIR/tools/list.txt" "$SCRIPT_DIR/tools/list.txt"
    log "Copied list.txt to $SCRIPT_DIR/tools/list.txt"
else
    log "list.txt not found in folder."
    whiptail --title "Updater" --msgbox "list.txt not found in folder." 10 50
fi

if [[ -d "$EXTRACTED_DIR/tools" ]]; then
    for file in "$EXTRACTED_DIR/tools/"*.sh; do
        [ -f "$file" ] || continue
        [[ "$(basename "$file")" == "updater.sh" ]] && continue
        [[ "$(basename "$file")" == "gamingpack.sh" && "$VERSION" == "dodos" ]] && continue
        cp -f "$file" "$TARGET_TOOLS_DIR/"
        chmod +x "$TARGET_TOOLS_DIR/$(basename "$file")"
        log "Copied $file to $TARGET_TOOLS_DIR/"
    done
else
    log "No tools folder found in $FOLDER"
fi

if [[ -f "$EXTRACTED_DIR/tools/1002xCMD-ver.txt" ]]; then
    cp -f "$EXTRACTED_DIR/tools/1002xCMD-ver.txt" "$SCRIPT_DIR/tools/1002xCMD-ver.txt"
    log "Copied 1002xCMD-ver.txt to $SCRIPT_DIR/tools/1002xCMD-ver.txt"
else
    log "1002xCMD-ver.txt not found in folder."
    whiptail --title "Updater" --msgbox "1002xCMD-ver.txt not found in folder." 10 50
fi

if [[ -f "$EXTRACTED_DIR/tools/resolv.conf" ]]; then
    cp -f "$EXTRACTED_DIR/tools/resolv.conf" "$SCRIPT_DIR/tools/resolv.conf"
    log "Copied resolv.conf to $SCRIPT_DIR/tools/resolv.conf"
else
    log "resolv.conf not found in folder."
    whiptail --title "Updater" --msgbox "resolv.conf not found in folder." 10 50
fi

GM_DIR="$TARGET_TOOLS_DIR/gamingmode"

if [[ -e /usr/local/bin/modos-console ]]; then
    if [[ -d "$EXTRACTED_DIR/tools/gamingmode" ]]; then
        rm -rf "$GM_DIR"
        mkdir -p "$GM_DIR"
        for f in "$EXTRACTED_DIR/tools/gamingmode/"*; do
            [ -f "$f" ] || continue
            cp -f "$f" "$GM_DIR/"
            chmod +x "$GM_DIR/$(basename "$f")"
            log "Copied $(basename "$f") to $GM_DIR/"
        done
        if [[ -f "$GM_DIR/gamingmode.sh" ]]; then
            log "Gaming Mode detected, updating components..."
            bash "$GM_DIR/gamingmode.sh" --update 2>&1 | tee -a "$LOG_FILE"
        fi
    else
        log "gamingmode folder not found in repo, Gaming Mode not updated"
    fi
else
    if [[ -d "$GM_DIR" ]]; then
        rm -rf "$GM_DIR"
        log "Gaming Mode not installed, removed $GM_DIR"
    fi
fi

sudo find "$SCRIPT_DIR" -type f -name "*.sh" -exec chmod +x {} +
sudo find "$SCRIPT_DIR" -type f -name "*.sh" -exec dos2unix {} +

rm -rf "$TMP_DIR"
log "Temporary files cleaned."

whiptail --title "1002xTOOLS Updater" --msgbox "Update completed successfully to version $REPO_VERSION." 10 50
log "Update completed successfully to version $REPO_VERSION."

while true; do
    ACTION=$(whiptail --title "Updater finished" --menu "What do you want to do now?" 10 50 2 \
        "1" "Return to main menu" \
        "2" "Exit 1002xTOOLS" 3>&1 1>&2 2>&3)

    case "$ACTION" in
        "1")
            bash "$SCRIPT_DIR/debui.sh"
            ;;
        "2")
            exit 0
            ;;
        *)
            whiptail --msgbox "Invalid option. Please choose again." 8 40
            ;;
    esac
done

#DODOS - DownTown1002xCollection of DEBIAN OS
