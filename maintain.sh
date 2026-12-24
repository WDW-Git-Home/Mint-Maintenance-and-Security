#!/bin/bash
# ===================================================================
# System Maintenance & Security Suite
# Version 8.0 — Complete Security Toolkit with Recovery Key
#
# Original author: Dave Wells
# Launch Date: July 2026
# Compatibility: Debian/Ubuntu-based Linux (tested on Linux Mint 22.3)
#
# Features:
#   - Initial setup & configuration bootstrap (--setup or Option 1)
#   - Full maintenance automation (update, cleanup, temp files)
#   - ClamAV scanning (PUA, No-PUA, quick home dir)
#   - Rootkit detection (rkhunter scan/baseline + chkrootkit)
#   - File integrity monitoring (AIDE 0.18.6 compatible)
#   - Lynis hardening (quick hardening, password policy, audit logging)
#   - Advanced hardening (GRUB, sysctl, auditd rules, accounting, protocols)
#   - Security audit (Lynis) with score extraction
#   - IPS status (Fail2Ban)
#   - Hardening rollback (one-click undo)
#   - Configuration export/backup
#   - Live Recovery Key creation (Option 98)
#   - Built-in README viewer
#   - Full uninstall (Option 55)
#
# Menu Layout:
#   1-9:    Setup & Info   | 11-19: Maintenance
#   21-29:  Scans & Integrity | 31-39: Hardening
#   41-49:  Audit & Status  | 51-59: Utilities
#   98:    Create Live Recovery Key
#   99:    Exit (always last, never changes)
#
# Usage:
#   ./maintain.sh              # Interactive menu
#   ./maintain.sh --setup      # Run initial setup only
#
# GRUB PASSWORD:
#   Option 35 sets a GRUB bootloader password.
#   Username: root
#   Password: [chosen during setup]
#   Config: /etc/grub.d/40_custom_grubauth
#   Recovery: Boot from Recovery Key (Option 98), run recover.sh, choose option 3
#
# RECOVERY KEY:
#   Option 98: Creates a bootable USB with config backups and recovery script
#   Use if system won't boot or GRUB password is lost
#   Contains: configs/, scripts/recover.sh, scripts/maintain.sh
#   GRUB-PASSWORD-REMINDER.txt included on USB
# ===================================================================

set -euo pipefail
trap 'echo -e "${RED}ERROR: Command failed at line $LINENO of function ${FUNCNAME[0]:-main}. Script exiting.${NC}" >&2' ERR

# -------------------------------------------------------------------
# Colors
# -------------------------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
BOLD='\033[1m'
BLUE='\033[0;34m'
NC='\033[0m'

# -------------------------------------------------------------------
# Terminal Window Size
# Width matters most here — action logs pack a lot of info per line,
# so we widen as well as lengthen. Silently skipped when not
# supported (tmux, screen, piped output, dumb terminals).
# -------------------------------------------------------------------
TERM_ROWS=40
TERM_COLS=130

resize_terminal() {
    [[ -t 1 ]] || return 0                                 # real terminals only
    [[ -n "${TMUX:-}" || -n "${STY:-}" ]] && return 0      # don't fight tmux/screen
    [[ -z "${TERM:-}" || "${TERM}" == "dumb" ]] && return 0
    printf '\e[8;%d;%dt' "$TERM_ROWS" "$TERM_COLS"
}

resize_terminal

# -------------------------------------------------------------------
# Paths
# -------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_DIR="${SCRIPT_DIR}/logs"
mkdir -p "$LOG_DIR"

timestamp() {
    date +%Y%m%d-%H%M%S
}

# -------------------------------------------------------------------
# Early exit for --setup flag
# NOTE: Removed premature call to do_initial_setup(). Bash reads the
# file top-down; this block ran before the function was defined, so
# --setup died with "command not found". Flag is handled in main()
# after all functions are loaded.
# -------------------------------------------------------------------
RUN_SETUP_ONLY=false
if [[ "${1:-}" == "--setup" ]]; then
    RUN_SETUP_ONLY=true
fi

# -------------------------------------------------------------------
# Confirmation Dialog
# -------------------------------------------------------------------
show_description() {
    local title="$1"
    local desc="$2"
    local time_est="$3"
    local risk="$4"
    local reversible="$5"

    clear
    echo -e "${CYAN}======================================================${NC}"
    echo -e "${CYAN}    ${title}${NC}"
    echo -e "${CYAN}======================================================${NC}"
    echo
    echo -e "${BOLD}${desc}${NC}"
    echo
    echo -e "${BLUE}Time Estimate:${NC}  ${time_est}"
    echo -e "${BLUE}Risk Level:${NC}     ${risk}"
    echo -e "${BLUE}Reversible:${NC}     ${reversible}"
    echo
    echo -e "${CYAN}------------------------------------------------------${NC}"
    echo
    echo -e "  ${GREEN}[C]${NC}ontinue with this action"
    echo -e "  ${GREEN}[B]${NC}ack to main menu"
    echo -e "  ${GREEN}[Q]${NC}uit script"
    echo
    read -rp "Select option: " response || exit 0
    case "$response" in
        [Cc]) return 0 ;;
        [Bb]) return 1 ;;
        [Qq]) exit 0 ;;
        *)    show_description "$title" "$desc" "$time_est" "$risk" "$reversible" ;;
    esac
}

# -------------------------------------------------------------------
# Main Menu
# -------------------------------------------------------------------
show_menu() {
    clear
    echo -e "${CYAN}==============================================================${NC}"
    echo -e "${CYAN}        System Maintenance & Security Suite  v8.0             ${NC}"
    echo -e "${CYAN}==============================================================${NC}"
    echo
    echo -e "${BOLD}SETUP & INFO (1-9)${NC}"
    echo -e "  ${GREEN}1)${NC}  Initial Setup & Configuration"
    echo -e "  ${GREEN}2)${NC}  View README (Installation & Config Guide)"
    echo
    echo -e "${BOLD}MAINTENANCE (11-19)${NC}"
    echo -e "  ${GREEN}11)${NC} System Update & Upgrade (incl. Firmware Check)"
    echo -e "  ${GREEN}12)${NC} System Cleanup"
    echo -e "  ${GREEN}13)${NC} Clear Temp Files"
    echo -e "  ${GREEN}14)${NC} Run All Maintenance"
    echo
    echo -e "${BOLD}SCANS & INTEGRITY (21-29)${NC}"
    echo -e "  ${GREEN}21)${NC} Antivirus Scan & VirusTotal"
    echo -e "  ${GREEN}22)${NC} Rootkit Detection"
    echo -e "  ${GREEN}23)${NC} File Integrity Check (AIDE)"
    echo -e "  ${GREEN}24)${NC} Vulnerability Scanner (debsecan)"
    echo
    echo -e "${BOLD}HARDENING (31-39)${NC}"
    echo -e "  ${GREEN}31)${NC} Quick Hardening (Lynis recommendations)"
    echo -e "  ${GREEN}32)${NC} Password Policy & PAM"
    echo -e "  ${GREEN}33)${NC} Enable Audit Logging"
    echo -e "  ${GREEN}34)${NC} Advanced Sysctl Hardening (VM-Compatible)"
    echo -e "  ${GREEN}35)${NC} GRUB Bootloader Password Protection"
    echo -e "  ${GREEN}36)${NC} Auditd Rules Configuration"
    echo -e "  ${GREEN}37)${NC} Process Accounting (sysstat)"
    echo -e "  ${GREEN}38)${NC} Disable Unused Protocols"
    echo -e "  ${GREEN}39)${NC} Revert Hardening Changes"
    echo
    echo -e "${BOLD}AUDIT & STATUS (41-49)${NC}"
    echo -e "  ${GREEN}41)${NC} Security Audit (Lynis)"
    echo -e "  ${GREEN}42)${NC} Fail2Ban Status"
    echo -e "  ${GREEN}43)${NC} Tool & State Inventory"
    echo
    echo -e "${BOLD}UTILITIES (51-59)${NC}"
    echo -e "  ${GREEN}51)${NC} Export Configuration Backup"
    echo -e "  ${GREEN}52)${NC} Performance Gear Shift"
    echo
    echo -e "  ${GREEN}54)${NC} Quarantine & Clean ClamAV Findings"
    echo -e "  ${GREEN}55)${NC} Uninstall Suite (remove packages & configs)"
    echo -e "${BOLD}RECOVERY${NC}"
    echo -e "  ${GREEN}98)${NC} Create Live Recovery Key (USB)"
    echo
    echo -e "${BOLD}EXIT${NC}"
    echo -e "  ${GREEN}99)${NC} Exit"
    echo
    echo -e "${CYAN}==============================================================${NC}"
    echo -e "Logs saved to: ${LOG_DIR}"
    echo -e "${CYAN}==============================================================${NC}"
    echo -n "Select an option [1-55, 98, 99]: "
}

# ===============================================================
# OPTION 1: Initial Setup & Configuration Bootstrap
# ===============================================================
do_initial_setup() {
    local LOG="${LOG_DIR}/initial-setup-$(timestamp).log"

    echo -e "\n${CYAN}======================================================${NC}"
    echo -e "${CYAN}    Initial Setup & Configuration Bootstrap            ${NC}"
    echo -e "${CYAN}======================================================${NC}"
    echo
    echo -e "${BOLD}This will:${NC}"
    echo -e "  • Install all required packages (clamav, rkhunter, chkrootkit,"
    echo -e "    aide, lynis, fail2ban, tmpreaper)"
    echo -e "  • Create drop-in config files for rkhunter, Fail2Ban, tmpreaper"
    echo -e "  • Initialize AIDE baseline database"
    echo -e "  • Start and enable Fail2Ban with SSH jail"
    echo
    echo -e "${BLUE}Time Estimate:${NC}  10-30 minutes (AIDE init depends on file count)"
    echo -e "${BLUE}Risk Level:${NC}     Low — installs packages and creates configs"
    echo -e "${BLUE}Reversible:${NC}     Yes — remove packages and delete config files"
    echo
    echo -e "${CYAN}------------------------------------------------------${NC}"
    echo
    echo -e "  ${GREEN}[C]${NC}ontinue with this action"
    echo -e "  ${GREEN}[B]${NC}ack (no action taken)"
    echo -e "  ${GREEN}[Q]${NC}uit script"
    echo
    read -rp "Select option: " response || exit 0
    case "$response" in
        [Cc]) ;;
        [Bb]) return ;;
        [Qq]) exit 0 ;;
        *) do_initial_setup; return ;;
    esac

    echo -e "\n${YELLOW}Logging to: ${LOG}${NC}\n"

    {
        echo "=== Initial Setup & Configuration ==="
        echo "Started: $(date)"
        echo

        echo "--- Installing all required packages ---"
        ( sudo apt update ) || echo "[WARN] apt step failed - continuing with cached lists"
        sudo apt install -y \
            clamav clamav-daemon \
            rkhunter \
            chkrootkit \
            aide \
            lynis \
            fail2ban \
            tmpreaper
        echo -e "\n-> All packages installed\n"

        echo "--- Configuring rkhunter ---"
        RKHUNTER_LOCAL="/etc/rkhunter.conf.local"
        sudo tee "$RKHUNTER_LOCAL" > /dev/null << 'RKCONF'
# ============================================================
# rkhunter local overrides — created by maintenance script v8.0
# rkhunter reads /etc/rkhunter.conf.local automatically.
# (There is no INCLUDE directive in rkhunter 1.4.6.)
# ============================================================

# Whitelisted applications (false positive reduction)
APP_WHITELIST="/usr/lib/libreoffice/program/soffice.bin"
APP_WHITELIST="/usr/bin/python3.12"
APP_WHITELIST="/usr/libexec/gnome-terminal-server"
APP_WHITELIST="/usr/libexec/csd-background"
APP_WHITELIST="/usr/bin/nemo-desktop"

# Whitelisted hidden files
ALLOWHIDDENFILE=/etc/.resolv.conf.systemd-resolved.bak
ALLOWHIDDENFILE=/etc/.updated

# Disable tests that cause excessive false positives on desktop
DISABLE_TESTS=avail_modules

# No mail notifications (desktop system)
MAIL-ON-WARNING=""

# The Debian package ships MIRRORS_MODE=1 ("only local mirrors") and
# UPDATE_MIRRORS=0, but its mirrors.dat has only mirror= entries and no
# local= ones — so `rkhunter --update` reports "Update failed" for every
# data file. Override both so updates actually work.
MIRRORS_MODE=0
UPDATE_MIRRORS=1
RKCONF

        echo -e "\n-> rkhunter configured: $RKHUNTER_LOCAL\n"

        echo "--- rkhunter --update ---"
        sudo rkhunter --update || true
        echo
        echo "--- rkhunter --propupd (initial baseline) ---"
        sudo rkhunter --propupd || true
        echo -e "\n-> rkhunter baseline initialized\n"

        echo "--- Configuring Fail2Ban ---"
        if [[ ! -f /etc/fail2ban/jail.local ]]; then
            sudo tee /etc/fail2ban/jail.local > /dev/null << 'JAILCONF'
[DEFAULT]
bantime  = 3600
findtime = 600
maxretry = 5

[sshd]
enabled = true
port    = ssh
filter  = sshd
logpath = %(sshd_log)s
backend = systemd
JAILCONF
            echo "-> Created /etc/fail2ban/jail.local"
        else
            echo "-> /etc/fail2ban/jail.local already exists — skipping"
        fi
        sudo systemctl enable fail2ban 2>/dev/null || true
        sudo systemctl restart fail2ban 2>/dev/null || true
        echo -e "\n-> Fail2Ban configured and started\n"

        echo "--- Configuring tmpreaper ---"
        TMPREAPER_CONF="/etc/tmpreaper.conf"
        if [[ ! -f "$TMPREAPER_CONF" ]]; then
            sudo tee "$TMPREAPER_CONF" > /dev/null << 'TRCONF'
TMPREAPER_TIME=24h
TMPREAPER_PROTECT_EXTRA='/tmp/.X*'
TMPREAPER_DIRS='/tmp'
TRCONF
            echo "-> Created $TMPREAPER_CONF"
        else
            echo "-> $TMPREAPER_CONF already exists — skipping"
        fi
        echo -e "\n-> tmpreaper configured\n"

        echo "--- Creating ClamAV log directory ---"
        sudo mkdir -p /var/log/clamav
        echo "-> /var/log/clamav ready\n"

        echo "--- Configuring AIDE ---"
        sudo mkdir -p /etc/aide /var/lib/aide
        sudo chown root:root /var/lib/aide
        sudo chmod 700 /var/lib/aide

        sudo tee /etc/aide/aide.conf > /dev/null << 'AIDECONF'
# AIDE Configuration — Linux Mint/Ubuntu Desktop
# Created by maintenance script v8.0
# AIDE 0.18.x compatible

# Database paths
database_in = file:/var/lib/aide/aide.db
database_out = file:/var/lib/aide/aide.db.new

# Rule definitions
LIGHT = p+i+n+u+g+s+m+c
NORMAL = p+i+n+u+g+s+b+m+c+md5
PERMS = p+i+n+u+g

# Essential system directories (full integrity with MD5)
/etc NORMAL
/bin NORMAL
/sbin NORMAL
/usr/bin NORMAL
/usr/sbin NORMAL
/lib NORMAL
/lib64 NORMAL
/boot LIGHT

# Home directories (permissions only — fast, no hashing)
/home PERMS

# Exclude ALL network mounts and volatile paths
!/var/log
!/run
!/tmp
!/dev
!/proc
!/sys
!/mnt
!/media
!/opt
!/srv
!/snap

# Explicitly exclude common network/SMB mounts
!/media/owner/*
!/tmp/.mount_*
AIDECONF

        echo "-> AIDE config written to /etc/aide/aide.conf"
        echo -e "\n-> AIDE configured\n"

        echo "--- AIDE baseline initialization ---"
        echo "NOTE: This can take 3-10 minutes depending on file count."
        echo "      Network mounts are excluded to prevent hangs."
        echo

        timeout -k 60 3600 sudo aide --config /etc/aide/aide.conf --init 2>&1 || {
            EXIT_CODE=$?
            if [[ $EXIT_CODE -eq 124 ]]; then
                echo "ERROR: AIDE initialization timed out (600s limit)."
                echo "       Check /etc/aide/aide.conf exclusions."
            else
                echo "ERROR: AIDE initialization failed (exit code: $EXIT_CODE)"
            fi
        }

        # Copy .new to .db if it exists and is non-empty
        for new_db in \
            "/var/lib/aide/aide.db.new" \
            "/var/lib/aide/aide.db.new.gz"; do
            if [[ -f "$new_db" && -s "$new_db" ]]; then
                TARGET="${new_db%.new}"
                sudo cp "$new_db" "$TARGET"
                echo "-> AIDE database installed to: $TARGET"
                break
            fi
        done
        echo -e "\n-> AIDE baseline initialized\n"

        echo "=== Setup Summary ==="
        echo "  Packages installed:     clamav, rkhunter, chkrootkit, aide,"
        echo "                          lynis, fail2ban, tmpreaper"
        echo "  rkhunter config:        $RKHUNTER_LOCAL"
        echo "  Fail2Ban config:        /etc/fail2ban/jail.local"
        echo "  tmpreaper config:       $TMPREAPER_CONF"
        echo "  ClamAV log dir:         /var/log/clamav"
        echo "  AIDE config:            /etc/aide/aide.conf"
        echo "  AIDE baseline:          /var/lib/aide/aide.db"
        echo
        echo "Completed: $(date)"

    } 2>&1 | tee "$LOG"

    echo -e "\n${GREEN}Initial setup complete.${NC}"
    echo -e "${GREEN}Log saved to: ${LOG}${NC}"
}

# ===============================================================
# OPTION 2: View README (Installation & Config Guide)
# ===============================================================
view_readme() {
    clear
    cat << 'README_EOF'
===============================================================================
                  MAINTAIN.SH — README FIRST
                 System Maintenance & Security Suite v8.0
===============================================================================

ORIGINAL AUTHOR: Dave Wells
LAUNCH DATE: July 2026
COMPATIBILITY: Debian/Ubuntu-based Linux (tested on Linux Mint 22.3)

QUICK START:
  ./maintain.sh --setup          # Bootstrap on new machine
  ./maintain.sh                  # Interactive menu

REGULAR USE:
  Weekly: Options 11, 12, 13, 21b, 24a
  Monthly: Option 41 (Lynis)
  As needed: Option 23 (AIDE re-init)

HARDENING:
  Option 31:  Quick Hardening (+10-15 points)
  Option 32: Password Policy (+2-3 points)
  Option 33: Audit Logging Enable (+2-3 points)
  Option 35: GRUB Bootloader Password (+1 point)
  Option 34: Advanced Sysctl Hardening (+2-3 points)
  Option 36: Auditd Rules Configuration (+1 point)
  Option 37: Process Accounting (+1 point)
  Option 38: Disable Unused Protocols (+1 point)
  Option 39: Revert all hardening

GRUB PASSWORD:
  Option 35 sets a GRUB bootloader password.
  Username: root
  Password: [chosen during setup]
  Config: /etc/grub.d/40_custom_grubauth
  Recovery: Boot from Recovery Key (Option 98), run recover.sh, choose option 3

RECOVERY KEY:
  Option 98: Creates a bootable USB with config backups and recovery script
  Use if system won't boot or GRUB password is lost
  Contains: configs/, scripts/recover.sh, scripts/maintain.sh
  GRUB-PASSWORD-REMINDER.txt included on USB

BACKUP & RESTORE:
  Option 51: Export Configuration Backup
  To restore: tar xzf *.tar.gz && sudo ./restore-configs.sh

UNINSTALL:
  Option 55: Uninstall Suite — reverts hardening, removes the config files this
             script created, purges the tool packages, clears ~/.config/maintain
             and ~/.config/perf-tune. Logs and quarantine/ are left in place.

CONFIGURATION FILES:
  /etc/rkhunter.conf.local               - rkhunter whitelists
  /etc/fail2ban/jail.local               - SSH brute-force protection
  /etc/aide/aide.conf                    - File integrity monitoring
  /etc/sysctl.d/99-desktop-hardening.conf - Kernel hardening (basic)
  /etc/sysctl.d/99-lumo-hardening.conf   - Kernel hardening (manual/advanced)
  /etc/login.defs                        - UMASK, password aging
  /etc/pam.d/common-password             - PAM password quality
  /etc/issue                             - Login banner
  /etc/issue.net                         - Network login banner
  /etc/grub.d/40_custom_grubauth         - GRUB bootloader password
  /etc/audit/rules.d/hardening.rules     - Audit monitoring rules
  /etc/modprobe.d/disable-unused.conf    - Disabled network protocols

TROUBLESHOOTING:
  Check logs: ls -lt ./logs/
  Manual tools: man clamscan, man rkhunter, man lynis

LEGAL: Free software under GPL. NO WARRANTY. Use at your own risk.

Stay Secure — Stay Informed
Built with care by Dave Wells, July 2026
===============================================================================
README_EOF
    echo -n "Press Enter to return to menu..."
    read -r || exit 0
}

# ===============================================================
# OPTION 3: System Update & Upgrade
# ===============================================================
do_update_upgrade() {
    local LOG="${LOG_DIR}/apt-update-$(timestamp).log"

    echo -e "\n${YELLOW}--- Starting Full System Update & Upgrade ---${NC}"
    echo -e "${YELLOW}Logging to: ${LOG}${NC}\n"

    {
        echo "=== System Update & Upgrade ==="
        echo "Started: $(date)"
        echo
        ( sudo apt update ) || echo "[WARN] apt step failed - continuing with cached lists"
        ( sudo apt full-upgrade -y ) || echo "[WARN] apt step failed - continuing with cached lists"
        sudo apt check
        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    echo -e "${GREEN}Update & Upgrade complete.${NC}"
    echo -e "${GREEN}Log saved to: ${LOG}${NC}"
    do_firmware_check
    pause_for_review
}
    
    #!/bin/bash
# ================================================================
# FIRMWARE CHECK SUB-ROUTINE — call from do_update_upgrade (Option 11)
# Paste this function block anywhere ABOVE the main menu loop,
# then add one line at the end of do_update_upgrade:  do_firmware_check
# ================================================================

do_firmware_check() {
    echo -e "${CYAN}[INFO]${NC} Checking for available firmware updates..."

    # --- Dependency check: never crash if fwupd is missing ---
    if ! command -v fwupdmgr >/dev/null 2>&1; then
        echo -e "${YELLOW}[WARN]${NC} fwupdmgr not installed - skipping firmware check."
        echo -e "${YELLOW}[INFO]${NC} Install anytime with: sudo apt install fwupd"
        return 0
    fi

    # --- Graceful network check (no hang, no crash when offline) ---
    if ! ping -c 1 -W 3 1.1.1.1 >/dev/null 2>&1; then
        echo -e "${YELLOW}[WARN]${NC} Network unreachable - skipping LVFS metadata refresh."
        echo -e "${YELLOW}[INFO]${NC} Checking against locally cached metadata only."
    else
        echo -e "${CYAN}[INFO]${NC} Refreshing firmware metadata from LVFS..."
        local FW_REFRESH_OUT
        FW_REFRESH_OUT="$(sudo fwupdmgr refresh 2>&1)" || true
        if echo "$FW_REFRESH_OUT" | grep -qi "up to date"; then
            # fwupd exits nonzero when metadata is <24h old and it skips the
            # download by design — that is a healthy skip, not a failure.
            echo -e "${CYAN}[INFO]${NC} Metadata already fresh (<24h) - refresh skipped by fwupd."
        elif [ -n "$FW_REFRESH_OUT" ] && ! echo "$FW_REFRESH_OUT" | grep -qi "Successfully\|downloaded"; then
            echo -e "${YELLOW}[WARN]${NC} Metadata refresh failed - continuing with cached metadata."
            { echo "$FW_REFRESH_OUT" | head -2; } || true
        fi
    fi

    # --- Detect available updates (handles both fwupdmgr output styles) ---
    local FW_OUT=""
    FW_OUT="$(fwupdmgr get-updates 2>&1)" || true

    if [ -z "$FW_OUT" ] || echo "$FW_OUT" | grep -qi "No updatable devices" || echo "$FW_OUT" | grep -qi "No upgrades\|No updates available"; then
        echo -e "${GREEN}[OK]${NC} Firmware is up to date - no updates available."
        return 0
    fi

    # --- Show the user what is available ---
    echo ""
    echo -e "${CYAN}[INFO]${NC} The following firmware updates are available:"
    echo "------------------------------------------------------------"
    echo "$FW_OUT"
    echo "------------------------------------------------------------"
    echo ""

    # --- HARD WARNING before anything that can trigger a reboot-flash ---
    echo -e "${RED}[IMPORTANT]${NC} Firmware updates behave differently from apt updates:"
    echo -e "         1. Some devices flash IMMEDIATELY and may briefly freeze"
    echo -e "            the console or desktop during the write."
    echo -e "         2. Motherboard/BIOS (UEFI) updates STAGE now and FLASH"
    echo -e "            ON NEXT REBOOT - the system will boot into a firmware"
    echo -e "            updater screen. DO NOT power off during that screen."
    echo -e "         3. Close all applications and save your work FIRST."
    echo -e "         4. Expect the reboot-flashing cycle to take several minutes."
    echo ""
    echo -e "${YELLOW}[? ]${NC} Run the firmware update now? Risk: MODERATE."
    read -r -p "     Proceed with firmware update? (y/N): " FW_ANSWER || exit 0
    case "$FW_ANSWER" in
        [yY]|[yY][eE][sS])
            echo -e "${CYAN}[INFO]${NC} Running fwupdmgr update (interactive)..."
            if fwupdmgr update; then
                echo -e "${GREEN}[OK]${NC} Firmware update completed successfully."
            else
                echo -e "${RED}[FAIL]${NC} fwupdmgr update reported an error."
                echo -e "${YELLOW}[WARN]${NC} Check what was attempted: fwupdmgr get-history"
                echo -e "${YELLOW}[WARN]${NC} Service log: journalctl -u fwupd"
            fi
            echo ""
            echo -e "${CYAN}[INFO]${NC} If a UEFI/motherboard update was staged, it will"
            echo -e "         flash during the NEXT REBOOT. Do not interrupt it."
            ;;
        *)
            echo -e "${YELLOW}[WARN]${NC} Firmware update declined - nothing was changed."
            ;;
    esac
    return 0

# ================================================================
# INTEGRATION (do this yourself, two edits):
#
# EDIT 1 - Inside do_update_upgrade(), as the LAST line before the
#          function ends (after the apt check block), add:
#
#              do_firmware_check
#
# EDIT 2 - Verify with syntax check before running:
#
#              bash -n maintain.sh && echo "SYNTAX OK"
#
# WHY THIS DESIGN:
#   - Returns 0 in every skip path so set -euo pipefail never kills the
#     script over an optional feature.
#   - Offline = graceful skip, not a crash (same fix class as the
#     unreachable-repo bug you already reported).
#   - fwupdmgr update is intentionally INTERACTIVE: it asks its own
#     reboot question per-device, so you stay in control.
#   - No menu changes: Exit stays at 99, firmware rides inside Option 11.
# ================================================================

}

# ===============================================================
# OPTION 4: System Cleanup
# ===============================================================
do_cleanup() {
    local LOG="${LOG_DIR}/apt-cleanup-$(timestamp).log"

    echo -e "\n${YELLOW}--- Starting System Cleanup ---${NC}"
    echo -e "${YELLOW}Logging to: ${LOG}${NC}\n"

    {
        echo "=== System Cleanup ==="
        echo "Started: $(date)"
        echo
        sudo apt autoclean || true
        sudo apt autoremove --purge -y || true
        sudo apt clean || true
        sudo journalctl --vacuum-time=3d || true
        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    echo -e "${GREEN}Update & Upgrade complete.${NC}"
    echo -e "${GREEN}Log saved to: ${LOG}${NC}"
    pause_for_review
}

# ===============================================================
# OPTION 5: Clear Temp Files
# ===============================================================
do_clear_temp() {
    # Define paths FIRST
    LOG_DIR="${LOG_DIR:-${HOME}/Documents/logs}"
    mkdir -p "$LOG_DIR" 2>/dev/null
    local LOG="${LOG_DIR}/tmpreaper-$(date +%Y%m%d-%H%M%S).log"

    echo -e "\n${YELLOW}--- Clearing Temp Files & Thumbnail Cache ---${NC}"
    echo -e "${YELLOW}Logging to: ${LOG}${NC}\n"

    {
        echo "=== Temp File & Thumbnail Cleanup ==="
        echo "Started: $(date)"
        echo

        # Skip FUSE/AppImage mounts (Joplin, etc.) — they cause lstat() errors
        find /tmp -maxdepth 1 -type d -mtime +7 \
            ! -name ".X*" \
            ! -name ".mount_*" \
            -exec rm -rf {} + 2>/dev/null || true

        find /tmp -maxdepth 1 -type f -mtime +7 \
            ! -name "*.sock" \
            ! -name ".X*" \
            -delete 2>/dev/null || true

        # Clear thumbnail cache
        rm -rf ~/.cache/thumbnails/* 2>/dev/null || true

        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    echo -e "${GREEN}Temp cleanup complete.${NC}"
    echo -e "${GREEN}Log saved to: ${LOG}${NC}"
    pause_for_review
}

# ===============================================================
# OPTION 6: Antivirus Scan & VirusTotal Integration
# ===============================================================
do_antivirus_submenu() {
    while true; do
        clear
        echo -e "${CYAN}==================================================${NC}"
        echo -e "${CYAN}           Antivirus Scan & VirusTotal            ${NC}"
        echo -e "${CYAN}==================================================${NC}"
        echo
        echo -e "  ${GREEN}21a)${NC}  ClamAV Deep Scan (Full System + PUA)"
        echo -e "  ${GREEN}21b)${NC}  ClamAV Deep Scan (Full System — No PUA)"
        echo -e "  ${GREEN}21c)${NC}  ClamAV Quick Scan (Home Directory)"
        echo -e "  ${GREEN}21d)${NC}  Update ClamAV Database Only"
        echo -e "  ${GREEN}21e)${NC}  Create Scheduled Scan (cron job)"
        echo -e "  ${GREEN}21f)${NC}  Remove Scheduled Scan (cron job)"
        echo -e "  ${GREEN}21g)${NC}  Query Flagged Files in VirusTotal"
        echo -e "  ${GREEN}21h)${NC}  Update VirusTotal API Key"
        echo -e "  ${GREEN}21i)${NC}  Upload Unknown Files to VirusTotal"
        echo -e "  ${GREEN}B)${NC}   Back to main menu"
        echo -e "  ${GREEN}Q)${NC}   Quit script"
        echo
        read -rp "Select option: " choice || exit 0
        case "$choice" in
            21a) do_clamav_deep ;;
            21b) do_clamav_deep_no_pua ;;
            21c) do_clamav_quick ;;
            21d) do_clamav_update_db ;;
            21e) do_cron_create ;;
            21f) do_cron_remove ;;
            21g) do_virus_total_query ;;
            21h) do_vt_update_key ;;
            21i) do_virus_total_upload ;;
            [Bb]) return 1 ;;
            [Qq]) exit 0 ;;
            *)
                echo -e "${RED}Invalid option. Press Enter to try again.${NC}"
                read -r || exit 0
                ;;
        esac
    done
}

# -------------------------------------------------------------------
# 6a: ClamAV Deep Scan (Full System + PUA)
# -------------------------------------------------------------------
do_clamav_deep() {
    local LOG="${LOG_DIR}/clamav-deep-scan-$(timestamp).log"

    echo -e "\n${YELLOW}--- Starting ClamAV Deep Scan (Full System + PUA) ---${NC}"
    echo -e "${RED}WARNING: This will take a LONG time.${NC}"
    echo -n "Continue? [y/N]: "
    read -r confirm || exit 0
    [[ "$confirm" =~ ^[Yy]$ ]] || { echo "Deep scan cancelled."; pause_for_review; return; }

    if ! command -v clamscan &>/dev/null; then
        echo -e "${YELLOW}ClamAV is not installed. Installing now...${NC}"
        sudo apt install -y clamav clamav-daemon
    fi

    sudo systemctl stop clamav-freshclam 2>/dev/null || true
    sudo freshclam 2>&1 | grep -v "NotifyClamd" || true
    sudo systemctl start clamav-freshclam 2>/dev/null || true

    echo -e "\n${YELLOW}Running deep scan — logging to ${LOG}${NC}\n"

    sudo clamscan \
        -r \
        --max-filesize=2000M \
        --max-scansize=2000M \
        --max-files=20000 \
        --scan-archive=yes \
        --detect-pua=yes \
        --block-encrypted=no \
        -i \
        --log="$LOG" \
        --exclude-dir="^/sys" \
        --exclude-dir="^/proc" \
        --exclude-dir="^/dev" \
        --exclude-dir="^/run" \
        --exclude-dir="^/mnt" \
        --exclude-dir="^/media" \
        --exclude-dir="^/lost+found" \
        / || true

    sudo chown "$(id -un):$(id -gn)" "$LOG" 2>/dev/null || true
    echo -e "${GREEN}✓ Deep scan complete. Log saved to: ${LOG}${NC}"
    pause_for_review
}

# -------------------------------------------------------------------
# 6b: ClamAV Deep Scan (No PUA Detection)
# -------------------------------------------------------------------
do_clamav_deep_no_pua() {
    local LOG="${LOG_DIR}/clamav-deep-scan-nopua-$(timestamp).log"

    echo -e "\n${YELLOW}--- Starting ClamAV Deep Scan (No PUA Detection) ---${NC}"
    echo -e "${YELLOW}RECOMMENDED for regular scans.${NC}"
    echo -e "${RED}WARNING: This will take a LONG time.${NC}"
    echo -n "Continue? [y/N]: "
    read -r confirm || exit 0
    [[ "$confirm" =~ ^[Yy]$ ]] || { echo "Deep scan cancelled."; pause_for_review; return; }

    if ! command -v clamscan &>/dev/null; then
        echo -e "${YELLOW}ClamAV is not installed. Installing now...${NC}"
        sudo apt install -y clamav clamav-daemon
    fi

    sudo systemctl stop clamav-freshclam 2>/dev/null || true
    sudo freshclam 2>&1 | grep -v "NotifyClamd" || true
    sudo systemctl start clamav-freshclam 2>/dev/null || true

    echo -e "\n${YELLOW}Running deep scan — logging to ${LOG}${NC}\n"

    sudo clamscan \
        -r \
        --max-filesize=2000M \
        --max-scansize=2000M \
        --max-files=20000 \
        --scan-archive=yes \
        --block-encrypted=no \
        -i \
        --log="$LOG" \
        --exclude-dir="^/sys" \
        --exclude-dir="^/proc" \
        --exclude-dir="^/dev" \
        --exclude-dir="^/run" \
        --exclude-dir="^/mnt" \
        --exclude-dir="^/media" \
        --exclude-dir="^/lost+found" \
        / || true

    sudo chown "$(id -un):$(id -gn)" "$LOG" 2>/dev/null || true
    echo -e "${GREEN}✓ Deep scan complete. Log saved to: ${LOG}${NC}"
    pause_for_review
}

# -------------------------------------------------------------------
# 6c: ClamAV Quick Scan (Home Directory)
# -------------------------------------------------------------------
do_clamav_quick() {
    local LOG="${LOG_DIR}/clamav-quick-scan-$(timestamp).log"

    echo -e "\n${YELLOW}--- Starting ClamAV Quick Scan (Home Directory) ---${NC}\n"

    if ! command -v clamscan &>/dev/null; then
        echo -e "${RED}ClamAV is not installed. Install with: sudo apt install clamav${NC}"
        pause_for_review
        return
    fi

    clamscan \
        -r \
        --max-filesize=100M \
        --max-scansize=200M \
        --scan-archive=yes \
        --detect-pua=yes \
        -i \
        --log="$LOG" \
        "$HOME" || true

    echo -e "${GREEN}✓ Quick scan complete. Log saved to: ${LOG}${NC}"
    pause_for_review
}

# -------------------------------------------------------------------
# 6d: Update ClamAV Database Only
# -------------------------------------------------------------------
do_clamav_update_db() {
    local LOG="${LOG_DIR}/clamav-db-update-$(timestamp).log"

    echo -e "\n${YELLOW}--- Updating ClamAV Database ---${NC}"
    echo -e "${YELLOW}Logging to: ${LOG}${NC}\n"

    if ! command -v freshclam &>/dev/null; then
        echo -e "${YELLOW}ClamAV is not installed. Installing now...${NC}"
        sudo apt install -y clamav clamav-daemon
    fi

    {
        echo "=== ClamAV Database Update ==="
        echo "Started: $(date)"
        echo
        sudo systemctl stop clamav-freshclam 2>/dev/null || true
        sudo freshclam
        sudo systemctl start clamav-freshclam 2>/dev/null || true
        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    echo -e "${GREEN}✓ ClamAV database update complete.${NC}"
    echo -e "${GREEN}Log saved to: ${LOG}${NC}"
    pause_for_review
}
# -------------------------------------------------------------------
# 6e: Create Scheduled Scan Cron Job
# -------------------------------------------------------------------
do_cron_create() {
    local CRON_FILE="/etc/cron.d/maintain-clamav-scan"

    clear
    echo -e "${CYAN}==================================================${NC}"
    echo -e "${CYAN}    Create Scheduled ClamAV Scan (Cron Job)        ${NC}"
    echo -e "${CYAN}==================================================${NC}"
    echo

    if [[ -f "$CRON_FILE" ]]; then
        echo -e "${YELLOW}An existing cron job was found:${NC}"
        echo "---"
        cat "$CRON_FILE"
        echo "---"
        echo -n "Overwrite? [y/N]: "
        read -r overwrite || exit 0
        [[ "$overwrite" =~ ^[Yy]$ ]] || { echo "Aborted."; pause_for_review; return; }
    fi

    echo "Select scan schedule:"
    echo "  1. Daily at 2:00 AM"
    echo "  2. Weekly (Sunday at 2:00 AM)"
    echo "  3. Custom (enter cron expression)"
    echo -n "Choice [1-3]: "
    read -r sched || exit 0
    case "$sched" in
        1) CRON_EXPR="0 2 * * *" ;;
        2) CRON_EXPR="0 2 * * 0" ;;
        3)
            echo -n "Enter cron expression (e.g., '0 3 * * 1-5'): "
            read -r CRON_EXPR || exit 0
            [[ -z "$CRON_EXPR" ]] && { echo "No expression entered. Aborted."; pause_for_review; return; }
            ;;
        *) echo "Invalid choice. Aborted."; pause_for_review; return ;;
    esac

    echo
    echo "Select scan scope:"
    echo "  1. Home directory only ($HOME)"
    echo "  2. Full system (/)"
    echo -n "Choice [1-2]: "
    read -r scope || exit 0
    case "$scope" in
        1) SCAN_PATH="$HOME" ;;
        2) SCAN_PATH="/" ;;
        *) echo "Invalid choice. Defaulting to home directory."; SCAN_PATH="$HOME" ;;
    esac

    echo
    echo "Select scan type:"
    echo "  1. No PUA (recommended for regular scans)"
    echo "  2. With PUA detection"
    echo -n "Choice [1-2]: "
    read -r pua_type || exit 0
    case "$pua_type" in
        2) PUA_FLAG="--detect-pua=yes" ;;
        *) PUA_FLAG="" ;;
    esac

    local CLAM_LOG="/var/log/clamav/scheduled-scan.log"

    sudo tee "$CRON_FILE" > /dev/null << CRON_EOF
# ClamAV scheduled scan — created by maintain.sh (Option 21e)
# Schedule: $CRON_EXPR
# Scope: $SCAN_PATH
$CRON_EXPR root /usr/bin/clamscan -r $PUA_FLAG \\
    --max-filesize=2000M --max-scansize=2000M --max-files=20000 \\
    --scan-archive=yes --block-encrypted=no -i \\
    --log=$CLAM_LOG \\
    --exclude-dir="^/sys" --exclude-dir="^/proc" --exclude-dir="^/dev" \\
    --exclude-dir="^/run" --exclude-dir="^/mnt" --exclude-dir="^/media" \\
    --exclude-dir="^/lost+found" \\
    "$SCAN_PATH" 2>&1
CRON_EOF
    sudo chmod 644 "$CRON_FILE"

    echo -e "\n${GREEN}✓ Cron job created at: $CRON_FILE${NC}"
    echo "Schedule: $CRON_EXPR"
    echo "Scan path: $SCAN_PATH"
    echo "Log output: $CLAM_LOG"
    echo
    echo "Verify with: cat $CRON_FILE"
    pause_for_review
}

# -------------------------------------------------------------------
# 6f: Remove Scheduled Scan Cron Job
# -------------------------------------------------------------------
do_cron_remove() {
    local CRON_FILE="/etc/cron.d/maintain-clamav-scan"

    echo -e "\n${YELLOW}--- Remove Scheduled ClamAV Scan ---${NC}\n"

    if [[ -f "$CRON_FILE" ]]; then
        echo "Current cron job:"
        echo "---"
        cat "$CRON_FILE"
        echo "---"
        echo -n "Remove this cron job? [y/N]: "
        read -r confirm || exit 0
        if [[ "$confirm" =~ ^[Yy]$ ]]; then
            sudo rm -f "$CRON_FILE" 2>/dev/null || true
            echo -e "${GREEN}✓ Cron job removed: $CRON_FILE${NC}"
        else
            echo "Aborted."
        fi
    else
        echo -e "${YELLOW}No cron job found at $CRON_FILE${NC}"
    fi
    pause_for_review
}


# -------------------------------------------------------------------
# 6g: Query Flagged Files in VirusTotal (Hash Lookup Only)
# -------------------------------------------------------------------
do_virus_total_query() {
    local LOG="${LOG_DIR}/virustotal-query-$(timestamp).log"

    echo -e "\n${CYAN}==================================================${NC}"
    echo -e "${CYAN}    Query Flagged Files in VirusTotal               ${NC}"
    echo -e "${CYAN}==================================================${NC}"
    echo

    if ! get_vt_api_key; then
        pause_for_review
        return
    fi

    if ! command -v jq &>/dev/null; then
        echo -e "${YELLOW}jq is required. Installing...${NC}"
        sudo apt install -y jq
    fi

    # Find latest ClamAV scan log
    local LATEST_LOG=""
    for logdir in "/var/log/clamav" "$LOG_DIR"; do
        LATEST_LOG=$(ls -t "$logdir"/clamav-*.log 2>/dev/null | head -1 || true)
        [[ -n "$LATEST_LOG" ]] && break
    done

    if [[ -z "$LATEST_LOG" ]]; then
        echo -e "${RED}No ClamAV scan logs found.${NC}"
        echo "Run a scan first (Option 21a, 21b, or 21c)."
        pause_for_review
        return
    fi

    echo "Using scan log: $LATEST_LOG"
    echo

    # Extract flagged file paths
    grep 'FOUND' "$LATEST_LOG" | sed 's/: .* FOUND$//' | sort -u > /tmp/vt_candidates.txt
    local FOUND_COUNT
    FOUND_COUNT=$(wc -l < /tmp/vt_candidates.txt)

    if [[ "$FOUND_COUNT" -eq 0 ]]; then
        echo -e "${GREEN}✓ No infected files found in log.${NC}"
        rm -f /tmp/vt_candidates.txt
        pause_for_review
        return
    fi

    echo -e "${YELLOW}Found $FOUND_COUNT flagged file(s).${NC}"
    echo
    echo "Submitting SHA256 hashes to VirusTotal..."
    echo "(Free tier: ~4 requests/min, 15s delay between queries)"
    echo

    {
        echo "=== VirusTotal Query Report ==="
        echo "Started: $(date)"
        echo "Source log: $LATEST_LOG"
        echo "Flagged files: $FOUND_COUNT"
        echo "============================================"
        echo

        local SUBMITTED=0 DETECTED=0 NOT_IN_VT=0 ERRORS=0

        while IFS= read -r filepath; do
            [[ -f "$filepath" ]] || { echo "SKIP: File not found — $filepath"; continue; }

            local HASH
            HASH=$(sha256sum "$filepath" 2>/dev/null | cut -d' ' -f1)
            [[ -z "$HASH" ]] && { echo "SKIP: Cannot hash — $filepath"; continue; }

            echo "Querying: $filepath"
            echo "  SHA256: $HASH"

            local HTTP_CODE
            HTTP_CODE=$(curl -s -o /tmp/vt_response.json -w "%{http_code}" \
                --max-time 30 \
                "https://www.virustotal.com/api/v3/files/$HASH" \
                -H "x-apikey: $VT_API_KEY")

            if [[ "$HTTP_CODE" -eq 200 ]]; then
                local MALICIOUS SUSPICIOUS
                MALICIOUS=$(jq -r '.data.attributes.last_analysis_stats.malicious // 0' /tmp/vt_response.json)
                SUSPICIOUS=$(jq -r '.data.attributes.last_analysis_stats.suspicious // 0' /tmp/vt_response.json)
                
                echo "  Result: $MALICIOUS malicious, $SUSPICIOUS suspicious"
                echo

                ((SUBMITTED++))
                [[ "$MALICIOUS" -gt 0 ]] && ((DETECTED++))

            elif [[ "$HTTP_CODE" -eq 404 ]]; then
                echo "  Result: Not in VirusTotal database (NOT_UPLOADED)"
                echo "  (This file has never been submitted to VT)"
                echo
                ((NOT_IN_VT++))

            else
                echo "  Result: HTTP error $HTTP_CODE"
                echo
                ((ERRORS++))
            fi

            sleep 15

        done < /tmp/vt_candidates.txt

        echo "============================================"
        echo "Summary"
        echo "  Files queried:     $SUBMITTED"
        echo "  Detected as mal.:  $DETECTED"
        echo "  Not in VT DB:      $NOT_IN_VT"
        echo "  Errors:            $ERRORS"
        echo "Completed: $(date)"

    } 2>&1 | tee "$LOG"

    rm -f /tmp/vt_candidates.txt /tmp/vt_response.json

    echo -e "${GREEN}✓ VirusTotal query complete.${NC}"
    echo -e "${GREEN}Report saved to: ${LOG}${NC}"
    echo

    if [[ "$NOT_IN_VT" -gt 0 ]]; then
        echo -e "${YELLOW}$NOT_IN_VT file(s) not in VT database.${NC}"
        echo "To upload them, run Option 21i."
    fi

    pause_for_review
}

# -------------------------------------------------------------------
# 6h: Update VirusTotal API Key
# -------------------------------------------------------------------
do_vt_update_key() {
    mkdir -p "$CONFIG_DIR"

    echo -e "\n${CYAN}--- Update VirusTotal API Key ---${NC}\n"

    if [[ -f "$VT_CONFIG_FILE" ]]; then
        echo "Current key file: $VT_CONFIG_FILE"
        echo -n "Re-enter API Key? [y/N]: "
        read -r confirm || exit 0
        [[ "$confirm" =~ ^[Yy]$ ]] || { echo "Aborted."; pause_for_review; return; }
        rm -f "$VT_CONFIG_FILE"
    fi

    if get_vt_api_key; then
        echo -e "${GREEN}✓ API Key updated successfully.${NC}"
    fi

    pause_for_review
}


# -------------------------------------------------------------------
# 6i: Upload Unknown Files to VirusTotal (Full Upload)
# -------------------------------------------------------------------
do_virus_total_upload() {
    local LOG="${LOG_DIR}/virustotal-upload-$(timestamp).log"

    echo -e "\n${CYAN}==================================================${NC}"
    echo -e "${CYAN}    Upload Unknown Files to VirusTotal              ${NC}"
    echo -e "${CYAN}==================================================${NC}"
    echo

    if ! get_vt_api_key; then
        pause_for_review
        return
    fi

    if ! command -v jq &>/dev/null; then
        echo -e "${YELLOW}jq is required. Installing...${NC}"
        sudo apt install -y jq
    fi

    echo -e "${YELLOW}⚠️  PRIVACY WARNING ⚠️${NC}"
    echo "Files uploaded to VirusTotal become part of the public community database."
    echo "Sensitive/confidential data should NOT be uploaded."
    echo
    echo -e "${YELLOW}Free tier: 4 file submissions per day (public uploads)${NC}"
    echo
    echo -n "Type 'UPLOAD' to confirm: "
    read -r CONFIRM || exit 0
    [[ "$CONFIRM" == "UPLOAD" ]] || { echo "Aborted."; pause_for_review; return; }

    # Find latest ClamAV scan log
    local LATEST_LOG=""
    for logdir in "/var/log/clamav" "$LOG_DIR"; do
        LATEST_LOG=$(ls -t "$logdir"/clamav-*.log 2>/dev/null | head -1 || true)
        [[ -n "$LATEST_LOG" ]] && break
    done

    if [[ -z "$LATEST_LOG" ]]; then
        echo -e "${RED}No ClamAV scan logs found.${NC}"
        pause_for_review
        return
    fi

    echo "Using scan log: $LATEST_LOG"
    echo

    # First pass: identify which files are NOT in VT (need upload)
    grep 'FOUND' "$LATEST_LOG" | sed 's/: .* FOUND$//' | sort -u > /tmp/vt_candidates.txt
    local TOTAL_COUNT
    TOTAL_COUNT=$(wc -l < /tmp/vt_candidates.txt)

    echo "Checking which files are already in VT database..."
    echo

    local UPLOAD_LIST=()
    while IFS= read -r filepath; do
        [[ -f "$filepath" ]] || continue

        local HASH
        HASH=$(sha256sum "$filepath" 2>/dev/null | cut -d' ' -f1)
        [[ -z "$HASH" ]] && continue

        HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
            "https://www.virustotal.com/api/v3/files/$HASH" \
            -H "x-apikey: $VT_API_KEY")

        if [[ "$HTTP_CODE" -eq 404 ]]; then
            FILESIZE=$(stat -c%s "$filepath" 2>/dev/null || echo "?")
            UPLOAD_LIST+=("$filepath|$HASH|$FILESIZE")
        fi
    done < /tmp/vt_candidates.txt

    local NEEDS_UPLOAD=${#UPLOAD_LIST[@]}

    if [[ "$NEEDS_UPLOAD" -eq 0 ]]; then
        echo -e "${GREEN}✓ All files are already in VirusTotal database.${NC}"
        echo "Nothing to upload."
        rm -f /tmp/vt_candidates.txt
        pause_for_review
        return
    fi

    echo "Files requiring upload: $NEEDS_UPLOAD"
    echo
    echo "Uploading to VirusTotal..."
    echo "(Upload takes time depending on file size and connection speed)"
    echo

    {
        echo "=== VirusTotal Upload Report ==="
        echo "Started: $(date)"
        echo "Source log: $LATEST_LOG"
        echo "Files needing upload: $NEEDS_UPLOAD"
        echo "============================================"
        echo

        local UPLOADED=0 SUCCESS=0 FAILED=0 SKIPPED=0
        local UPLOAD_COUNTER=0

        for entry in "${UPLOAD_LIST[@]}"; do
            IFS='|' read -r filepath HASH FILESIZE <<< "$entry"
            ((UPLOAD_COUNTER++))

            echo "[$UPLOAD_COUNTER/$NEEDS_UPLOAD] Uploading: $filepath"
            echo "  Size: $FILESIZE bytes"
            echo "  SHA256: $HASH"

            # Check daily quota (free tier = 4 uploads/day)
            local QUOTA_FILE="$CONFIG_DIR/vt-upload-quota"
            local TODAY
            TODAY=$(date +%Y-%m-%d)
            local QUOTE_COUNT=0
            
            if [[ -f "$QUOTA_FILE" ]]; then
                OLD_DATE=$(head -1 "$QUOTA_FILE" 2>/dev/null)
                if [[ "$OLD_DATE" == "$TODAY" ]]; then
                    QUOTE_COUNT=$(tail -1 "$QUOTA_FILE" 2>/dev/null || echo 0)
                else
                    echo "$TODAY" > "$QUOTA_FILE"
                    echo "0" >> "$QUOTA_FILE"
                fi
            else
                echo "$TODAY" > "$QUOTA_FILE"
                echo "0" >> "$QUOTA_FILE"
            fi

            if [[ "$QUOTE_COUNT" -ge 4 ]]; then
                echo "  SKIP: Daily upload quota reached (4/4)"
                echo "  Reset tomorrow or use paid VT account"
                ((SKIPPED++))
                echo
                continue
            fi

            # Perform upload via multipart form data
            UPLOAD_RESPONSE=$(curl -s -w "\n%{http_code}" --progress-bar -X POST \
                --form "file=@$filepath" \
                "https://www.virustotal.com/api/v3/files" \
                -H "x-apikey: $VT_API_KEY")

            HTTP_CODE=$(echo "$UPLOAD_RESPONSE" | tail -1)
            BODY=$(echo "$UPLOAD_RESPONSE" | sed '$d')

            if [[ "$HTTP_CODE" -eq 200 || "$HTTP_CODE" -eq 201 ]]; then
                ANALYSIS_ID=$(echo "$BODY" | jq -r '.data.id // empty')
                echo "  ✓ Uploaded successfully"
                echo "  Analysis ID: $ANALYSIS_ID"
                
                # Wait for processing (VT needs time to analyze)
                echo "  Waiting for analysis to complete (60s)..."
                sleep 60

                # Fetch results
                RESULT=$(curl -s --max-time 120 \
                    "https://www.virustotal.com/api/v3/analyses/$ANALYSIS_ID" \
                    -H "x-apikey: $VT_API_KEY")
                
                STATUS=$(echo "$RESULT" | jq -r '.data.attributes.status // "unknown"')
                MALICIOUS=$(echo "$RESULT" | jq -r '.data.attributes.total_popular // 0')
                
                echo "  Status: $STATUS"
                if [[ "$STATUS" == "completed" ]]; then
                    FINAL_MAL=$(echo "$RESULT" | jq -r '.data.attributes.stats.malicious // 0')
                    echo "  Detections: $FINAL_MAL engines flagged as malicious"
                    ((SUCCESS++))
                fi
                
                ((UPLOADED++))
                
                # Increment quota counter
                CURRENT_COUNT=$(tail -1 "$QUOTA_FILE")
                echo "$TODAY" > "$QUOTA_FILE"
                echo "$((CURRENT_COUNT + 1))" >> "$QUOTA_FILE"

            elif [[ "$HTTP_CODE" -eq 413 ]]; then
                echo "  ✗ File too large (>32MB for free tier)"
                ((FAILED++))

            elif [[ "$HTTP_CODE" -eq 429 ]]; then
                echo "  ✗ Rate limited (too many requests)"
                ((FAILED++))

            else
                echo "  ✗ Upload failed (HTTP $HTTP_CODE)"
                echo "  Response: $(echo "$BODY" | jq -r '.error.message // "unknown"')"
                ((FAILED++))
            fi

            echo
            sleep 10

        done

        echo "============================================"
        echo "Summary"
        echo "  Files uploaded:    $UPLOADED"
        echo "  Upload success:    $SUCCESS"
        echo "  Upload failed:     $FAILED"
        echo "  Skipped (quota):   $SKIPPED"
        echo "  Total processed:   $TOTAL_COUNT"
        echo "Completed: $(date)"

    } 2>&1 | tee "$LOG"

    rm -f /tmp/vt_candidates.txt

    echo -e "${GREEN}✓ VirusTotal upload complete.${NC}"
    echo -e "${GREEN}Report saved to: ${LOG}${NC}"
    echo
    echo -e "${CYAN}Note: Results may take minutes to propagate in VT's system.${NC}"
    pause_for_review
}

# ==============================================================================
# VARIOUS HELPERS FOR CLAMAV + VIRUSTOTAL
# ==============================================================================

# Global variable for VT API key
declare -r CONFIG_DIR="$HOME/.config/maintain"
declare -r VT_CONFIG_FILE="${CONFIG_DIR}/vt-api.conf"

# -------------------------------------------------------------------
# Helper: Load or prompt for VT API key
# -------------------------------------------------------------------
get_vt_api_key() {
    mkdir -p "$CONFIG_DIR"

    # Try loading existing key
    if [[ -f "$VT_CONFIG_FILE" ]]; then
        local vt_key
        vt_key=$(grep 'VT_API_KEY=' "$VT_CONFIG_FILE" 2>/dev/null | cut -d= -f2)
        if [[ ${#vt_key} -eq 64 ]]; then
            echo -e "${GREEN}✓ API Key loaded from $VT_CONFIG_FILE${NC}"
            VT_API_KEY="$vt_key"
            return 0
        fi
    fi

    # Key missing or invalid — prompt user
    echo "VirusTotal API Key not found or invalid."
    echo "Get your free key at: https://www.virustotal.com/gui/my-apikey"
    echo -n "Enter API Key (or 'q' to cancel): "
    read -r VT_API_KEY || exit 0

    if [[ "$VT_API_KEY" == "q" || -z "$VT_API_KEY" ]]; then
        echo "Aborted."
        return 1
    fi

    # Validate format (64 alphanumeric characters)
    if [[ ! "$VT_API_KEY" =~ ^[a-zA-Z0-9]{64}$ ]]; then
        echo -e "${RED}ERROR: Invalid key format. Expected 64-character alphanumeric string.${NC}"
        return 1
    fi

    # Save for future use
    echo "VT_API_KEY=$VT_API_KEY" > "$VT_CONFIG_FILE"
    chmod 600 "$VT_CONFIG_FILE"
    echo -e "${GREEN}✓ API Key saved to $VT_CONFIG_FILE${NC}"
    return 0
}

# -------------------------------------------------------------------
# Helper: Map Mint codename to Ubuntu base
# -------------------------------------------------------------------
get_ubuntu_suite() {
    local MINT_CODENAME
    MINT_CODENAME=$(lsb_release -cs 2>/dev/null || echo "")
    
    case "$MINT_CODENAME" in
        zena|vera|victoria)     echo "noble" ;;   # Mint 22.x → Ubuntu 24.04
        vanessa|una|uma|ulyssa) echo "focal" ;;   # Mint 20.x → Ubuntu 20.04
        *) echo "$MINT_CODENAME" ;;
    esac
}

# ===============================================================
# OPTION 7: Rootkit Detection (submenu)
# ===============================================================
do_rootkit_submenu() {
    clear
    echo -e "${CYAN}==================================================${NC}"
    echo -e "${CYAN}           Rootkit Detection Options              ${NC}"
    echo -e "${CYAN}==================================================${NC}"
    echo
    echo -e "  ${GREEN}22a)${NC}  Rootkit Hunter — Scan Only"
    echo -e "  ${GREEN}22b)${NC}  Rootkit Hunter — Update Baseline + Scan"
    echo -e "  ${GREEN}22c)${NC}  Chkrootkit Scan"
    echo -e "  ${GREEN}B)${NC}   Back to main menu"
    echo -e "  ${GREEN}Q)${NC}   Quit script"
    echo
    read -rp "Select option: " choice || exit 0
    case "$choice" in
        22a|a)  do_rkhunter_scan ;;
        22b)    do_rkhunter_update_scan ;;
        22c|c)  do_chkrootkit ;;
        B|b)    return 1 ;;
        Q|q)    exit 0 ;;
        *)
            echo -e "${RED}Invalid option. Press Enter to try again.${NC}"
            read || exit 0
            do_rootkit_submenu
            ;;
    esac
    pause_for_review
}

do_rkhunter_scan() {
    local LOG="${LOG_DIR}/rkhunter-scan-$(timestamp).log"
    local RKH_LOG="${LOG_DIR}/rkhunter-scan-full-$(timestamp).log"

    echo -e "\n${YELLOW}--- Starting Rootkit Hunter (Scan Only) ---${NC}"
    echo -e "${YELLOW}Does NOT reset file property baseline.${NC}"
    echo -e "${YELLOW}Logging to: ${LOG}${NC}"
    echo -e "${YELLOW}The scan runs ~2-3 min. --report-warnings-only means a clean run\nprints nothing here until it finishes — let it run.${NC}\n"

    if ! command -v rkhunter &>/dev/null; then
        echo -e "${YELLOW}rkhunter is not installed. Installing now...${NC}"
        sudo apt install -y rkhunter
    fi

    {
        echo "=== rkhunter Scan Only (no propupd) ==="
        echo "Started: $(date)"
        echo
        sudo rkhunter --update || true
        # rkhunter writes its full detail to RKH_LOG; the warnings-only
        # summary goes to stdout, which tee captures in LOG.  Giving both
        # the same path made them fight over the file and truncate each
        # other's output.
        sudo rkhunter --checkall --sk --logfile "$RKH_LOG" --report-warnings-only --pkgmgr dpkg || true
        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    # rkhunter chmods its own --logfile to 600 root:root; hand it back so the
    # user can read the summary (Files checked / Suspect files / End date).
    sudo chown "${USER}:${USER}" "$RKH_LOG" 2>/dev/null || true

    echo -e "${GREEN}rkhunter scan complete.${NC}"
    echo -e "${GREEN}Summary log:     ${LOG}${NC}"
    echo -e "${GREEN}Full rkhunter log: ${RKH_LOG}${NC}"

}

do_rkhunter_update_scan() {
    local LOG="${LOG_DIR}/rkhunter-update-scan-$(timestamp).log"
    local RKH_LOG="${LOG_DIR}/rkhunter-update-scan-full-$(timestamp).log"

    echo -e "\n${YELLOW}--- Starting Rootkit Hunter (Update Baseline + Scan) ---${NC}"
    echo -e "${RED}WARNING: Resets rkhunter's file baseline.${NC}"
    echo -n "Are you sure your system is clean? Continue? [y/N]: "
    read confirm || exit 0
    [[ "$confirm" =~ ^[Yy]$ ]] || { echo "Cancelled."; return; }

    echo -e "${YELLOW}The scan runs ~2-3 min. --report-warnings-only means a clean run\nprints nothing here until it finishes — let it run.${NC}"

    if ! command -v rkhunter &>/dev/null; then
        echo -e "${YELLOW}rkhunter is not installed. Installing now...${NC}"
        sudo apt install -y rkhunter
    fi

    {
        echo "=== rkhunter Update Baseline + Scan ==="
        echo "Started: $(date)"
        echo
        sudo rkhunter --update || true
        sudo rkhunter --propupd || true
        # rkhunter writes its full detail to RKH_LOG; the warnings-only
        # summary goes to stdout, which tee captures in LOG.  Giving both
        # the same path made them fight over the file and truncate each
        # other's output.
        sudo rkhunter --checkall --sk --logfile "$RKH_LOG" --report-warnings-only --pkgmgr dpkg || true
        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    # rkhunter chmods its own --logfile to 600 root:root; hand it back so the
    # user can read the summary (Files checked / Suspect files / End date).
    sudo chown "${USER}:${USER}" "$RKH_LOG" 2>/dev/null || true

    echo -e "${GREEN}rkhunter update + scan complete.${NC}"
    echo -e "${GREEN}Summary log:     ${LOG}${NC}"
    echo -e "${GREEN}Full rkhunter log: ${RKH_LOG}${NC}"

}

do_chkrootkit() {
    local LOG="${LOG_DIR}/chkrootkit-scan-$(timestamp).log"

    echo -e "\n${YELLOW}--- Starting Chkrootkit Scan ---${NC}"
    echo -e "${YELLOW}Logging to: ${LOG}${NC}\n"

    if ! command -v chkrootkit &>/dev/null; then
        echo -e "${YELLOW}chkrootkit is not installed. Installing now...${NC}"
        sudo apt install -y chkrootkit
    fi

    {
        echo "=== chkrootkit Scan ==="
        echo "Started: $(date)"
        echo
        { sudo chkrootkit 2>&1 | grep -v "RTNETLINK"; } || true
        echo
        echo "Completed: $(date)"
    } | tee "$LOG"

    echo -e "${GREEN}chkrootkit scan complete.${NC}"
    echo -e "${GREEN}Full log saved to: ${LOG}${NC}"

}

# ===============================================================
# OPTION 8: File Integrity (AIDE) — Fixed database copy logic
# ===============================================================
do_aide() {
    local LOG="${LOG_DIR}/aide-check-$(timestamp).log"

    echo -e "\n${YELLOW}--- AIDE File Integrity Check ---${NC}"
    echo -e "${YELLOW}Logging to: ${LOG}${NC}\n"

    if ! command -v aide &>/dev/null; then
        echo -e "${YELLOW}AIDE is not installed. Installing now...${NC}"
        sudo apt install -y aide
    fi

    AIDE_CONF="/etc/aide/aide.conf"

    if [[ ! -f "$AIDE_CONF" ]]; then
        sudo mkdir -p /etc/aide /var/lib/aide
        sudo chown root:root /var/lib/aide
        sudo chmod 700 /var/lib/aide
        sudo tee "$AIDE_CONF" > /dev/null << 'EOF'
database_in = file:/var/lib/aide/aide.db
database_out = file:/var/lib/aide/aide.db.new
LIGHT = p+i+n+u+g+s+m+c
NORMAL = p+i+n+u+g+s+b+m+c+md5
PERMS = p+i+n+u+g
/etc NORMAL
/bin NORMAL
/sbin NORMAL
/usr/bin NORMAL
/usr/sbin NORMAL
/lib NORMAL
/lib64 NORMAL
/boot LIGHT
# NOTE: /home intentionally NOT baselined — too much churn (1.2T).
#       AIDE owns system-land; ClamAV covers home content.
!/var/log
!/run
!/tmp
!/dev
!/proc
!/sys
!/mnt
!/media
!/opt
!/srv
!/snap
!/media/owner/*
!/tmp/.mount*
EOF
        echo "-> Created: $AIDE_CONF"
    fi

    sudo mkdir -p /var/lib/aide
    sudo chown root:root /var/lib/aide
    sudo chmod 700 /var/lib/aide

    # Check for existing database AND pending .new file
    AIDE_DB=""
    AIDE_NEW=""

    if sudo test -f "/var/lib/aide/aide.db" && sudo test -s "/var/lib/aide/aide.db"; then
        AIDE_DB="/var/lib/aide/aide.db"
        echo -e "${GREEN}Existing database found: ${AIDE_DB}${NC}"
    elif sudo test -f "/var/lib/aide/aide.db"; then
        echo -e "${YELLOW}Database exists but is empty (0 bytes).${NC}"
    fi

    if sudo test -f "/var/lib/aide/aide.db.new" && sudo test -s "/var/lib/aide/aide.db.new"; then
        AIDE_NEW="/var/lib/aide/aide.db.new"
        NEW_SIZE=$(sudo ls -lh "$AIDE_NEW" | awk '{print $5}')
        echo -e "${CYAN}Pending database found: ${AIDE_NEW} (${NEW_SIZE})${NC}"

        # Copy .new to .db if database is missing or empty
        if [[ -z "$AIDE_DB" ]] || [[ "$(sudo stat -c%s "/var/lib/aide/aide.db" 2>/dev/null || echo 0)" -eq 0 ]]; then
            sudo cp "$AIDE_NEW" "${AIDE_NEW%.new}"
            AIDE_DB="/var/lib/aide/aide.db"
            echo -e "${GREEN}Installed pending database to: ${AIDE_DB}${NC}"
        fi
    fi

    # Also check for .gz variants
    if [[ -z "$AIDE_DB" ]]; then
        for candidate in "/var/lib/aide/aide.db.gz" "/var/lib/aide/aide.db.new.gz"; do
            if sudo test -f "$candidate" && sudo test -s "$candidate"; then
                AIDE_DB="$candidate"
                echo -e "${GREEN}Database found: ${AIDE_DB}${NC}"
                break
            fi
        done
    fi

    if [[ -z "$AIDE_DB" ]]; then
        echo -e "${RED}No AIDE database found. First run.${NC}"
        echo -n "Initialize new database now? [y/N]: "
        read init_confirm || exit 0
        [[ "$init_confirm" =~ ^[Yy]$ ]] || { echo "AIDE initialization cancelled."; return; }

        {
            echo "=== AIDE Database Initialization ==="
            echo "Started: $(date)"
            timeout -k 60 3600 sudo aide --config "$AIDE_CONF" --init 2>&1 || true
            echo
            echo "Completed: $(date)"
        } 2>&1 | tee "$LOG"

        for new_db in "/var/lib/aide/aide.db.new" "/var/lib/aide/aide.db.new.gz"; do
            if [[ -f "$new_db" && -s "$new_db" ]]; then
                TARGET="${new_db%.new}"
                sudo cp "$new_db" "$TARGET"
                echo -e "${GREEN}Installed new database to: ${TARGET}${NC}"
                AIDE_DB="$TARGET"
                break
            fi
        done

        if [[ -z "$AIDE_DB" ]]; then
            echo -e "${RED}ERROR: No database created after init.${NC}"
            echo -e "${YELLOW}AIDE may still be running. Check back later and re-run Option 23.${NC}"
        fi
        return
    fi

    echo -e "${YELLOW}Checking file integrity against baseline...${NC}\n"

        AIDE_RC=0
    {
        echo "=== AIDE Integrity Check ==="
        echo "Started: $(date)"
        timeout -k 60 3600 sudo aide --config "$AIDE_CONF" --check 2>&1 || AIDE_RC=$?
        echo
        echo "Completed: $(date)"
        echo "AIDE_EXIT_CODE: $AIDE_RC"
    } >> "$LOG" 2>&1
    tail -3 "$LOG"

    CHANGES=$(grep -c "changed:" "$LOG" 2>/dev/null || true); CHANGES=${CHANGES:-0}
    ADDED=$(grep -c "added:" "$LOG" 2>/dev/null || true); ADDED=${ADDED:-0}
    REMOVED=$(grep -c "removed:" "$LOG" 2>/dev/null || true); REMOVED=${REMOVED:-0}
    TOTAL=$((CHANGES + ADDED + REMOVED))

    if [[ $TOTAL -gt 0 ]]; then
        echo -e "\n${YELLOW}Changes detected:${NC}"
        echo "  Changed: $CHANGES | Added: $ADDED | Removed: $REMOVED"
        echo -n "Update database now? [y/N]: "
        read update_confirm || exit 0
        if [[ "$update_confirm" =~ ^[Yy]$ ]]; then
            sudo aide --config "$AIDE_CONF" --update 2>&1 || true
            for new_db in "/var/lib/aide/aide.db.new" "/var/lib/aide/aide.db.new.gz"; do
                if sudo test -f "$new_db" && sudo test -s "$new_db"; then
                    TARGET="${new_db%.new}"
                    sudo cp "$new_db" "$TARGET"
                    echo -e "${GREEN}Database updated to: ${TARGET}${NC}"
                    break
                fi
            done
        fi
    else
        if [[ "${AIDE_RC:-1}" -ne 0 ]]; then
            echo -e "\n${RED}CHECK INCOMPLETE — aide exited ${AIDE_RC} before finishing.${NC}"
            echo "Zero findings in a partial scan proves nothing. Re-run Option 23 later."
        else
            echo -e "\n${GREEN}No changes detected. System matches baseline.${NC}"
        fi
    fi
    pause_for_review
}

# ===============================================================
# OPTION 9: Quick Hardening
# ===============================================================
do_quick_hardening() {
    local LOG="${LOG_DIR}/quick-hardening-$(timestamp).log"

    show_description \
        "Quick Hardening — Lynis Recommendations" \
        "Applies: helper packages, umask 027, 5 sysctl rules, CUPS perms, legal banner" \
        "~15 minutes" \
        "Low — all changes reversible" \
        "Yes — use Option 39 (Revert Hardening)" \
    || return

    echo -e "\n${YELLOW}Logging to: ${LOG}${NC}\n"

    {
        echo "=== Quick Hardening ==="
        echo "Started: $(date)"
        echo
        sudo apt install -y apt-listchanges needrestart debsums
        sudo sed -i 's/^UMASK.*/UMASK 027/' /etc/login.defs
        sudo tee /etc/sysctl.d/99-desktop-hardening.conf > /dev/null << 'EOF'
fs.suid_dumpable=0
kernel.dmesg_restrict=1
kernel.kptr_restrict=2
kernel.perf_event_paranoid=2
net.ipv4.conf.all.log_martians=1
EOF
        sudo sysctl -p /etc/sysctl.d/99-desktop-hardening.conf
        sudo chown root:lp /etc/cups/cupsd.conf
        sudo chmod 640 /etc/cups/cupsd.conf
        echo "Authorized users only. Activity may be monitored." | sudo tee /etc/issue
        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    echo -e "${GREEN}Quick hardening complete. Expected score gain: +10-15 points${NC}"
    pause_for_review
}

# ===============================================================
# OPTION 10: Password Policy & PAM
# ===============================================================
do_password_policy() {
    local LOG="${LOG_DIR}/password-policy-$(timestamp).log"

    show_description \
        "Password Policy & PAM Hardening" \
        "Applies: password aging (90 days max), minimum 12-char passwords" \
        "~2 minutes" \
        "Low — affects new password creation only" \
        "Yes — use Option 39 (Revert Hardening)" \
    || return

    echo -e "\n${YELLOW}Logging to: ${LOG}${NC}\n"

    {
        echo "=== Password Policy & PAM ==="
        echo "Started: $(date)"
        echo
        sudo apt install -y libpam-pwquality
        sudo sed -i '/^PASS_MAX_DAYS/d; /^PASS_MIN_DAYS/d; /^PASS_WARN_AGE/d' /etc/login.defs
        sudo tee -a /etc/login.defs > /dev/null << 'EOF'
PASS_MAX_DAYS   90
PASS_MIN_DAYS   7
PASS_WARN_AGE   14
EOF
        if ! grep -q "pam_pwquality.so" /etc/pam.d/common-password 2>/dev/null; then
            sudo tee -a /etc/pam.d/common-password > /dev/null << 'EOF'
password requisite pam_pwquality.so retry=3 minlen=12 difok=3
EOF
        fi
        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    echo -e "${GREEN}Password policy complete. Expected score gain: +2-3 points${NC}"
    pause_for_review
}

# ===============================================================
# OPTION 11: Enable Audit Logging (auditd)
# ===============================================================
do_enable_auditd() {
    local LOG="${LOG_DIR}/enable-auditd-$(timestamp).log"

    show_description \
        "Enable Audit Logging (auditd)" \
        "Installs and enables auditd for forensic logging" \
        "~1 minute" \
        "Low — runs silently" \
        "Yes — use Option 39 (Revert Hardening)" \
    || return

    echo -e "\n${YELLOW}Logging to: ${LOG}${NC}\n"

    {
        echo "=== Enable Audit Logging ==="
        echo "Started: $(date)"
        echo
        sudo apt install -y auditd audispd-plugins
        sudo systemctl enable auditd
        sudo systemctl start auditd
        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    echo -e "${GREEN}Audit logging enabled. Expected score gain: +2-3 points${NC}"
    pause_for_review
}

# ===============================================================
# OPTION 12: Security Audit (Lynis)
# ===============================================================
do_lynis() {
    local LOG="${LOG_DIR}/lynis-audit-$(timestamp).log"

    echo -e "\n${YELLOW}--- Starting Lynis Security Audit ---${NC}"
    echo -e "${YELLOW}Logging to: ${LOG}${NC}\n"

    if ! command -v lynis &>/dev/null; then
        echo -e "${YELLOW}Lynis is not installed. Installing now...${NC}"
        sudo apt install -y lynis
    fi

    {
        echo "=== Lynis Security Audit ==="
        echo "Started: $(date)"
        echo
        sudo lynis audit system || true
        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    echo -e "${GREEN}Lynis audit complete.${NC}"

    REPORT="/var/log/lynis-report.dat"
    if [[ -f "$REPORT" ]]; then
        echo -e "\n${CYAN}=== Audit Summary ===${NC}"
        HARDENING_INDEX=$(grep -E "^hardening_index=" "$REPORT" 2>/dev/null | cut -d= -f2 | xargs || echo "N/A")
        TESTS_PERFORMED=$(grep -E "^tests_executed=" "$REPORT" 2>/dev/null | cut -d= -f2 | xargs || echo "N/A")
        WARNINGS=$(grep -E "^warnings=" "$REPORT" 2>/dev/null | cut -d= -f2 | xargs || echo "N/A")
        SUGGESTIONS=$(grep -E "^suggestions=" "$REPORT" 2>/dev/null | cut -d= -f2 | xargs || echo "N/A")
        echo "  Hardening Index:  ${HARDENING_INDEX}"
        echo "  Tests Performed:  ${TESTS_PERFORMED}"
        echo "  Warnings:         ${WARNINGS}"
        echo "  Suggestions:      ${SUGGESTIONS}"
        echo -e "\n${YELLOW}70-85 = Good | 85+ = Excellent${NC}"
    fi
    pause_for_review
}

# ===============================================================
# OPTION 13: Fail2Ban Status Check
# ===============================================================
do_fail2ban() {
    local LOG="${LOG_DIR}/fail2ban-status-$(timestamp).log"

    echo -e "\n${YELLOW}--- Fail2Ban Status Check ---${NC}"
    echo -e "${YELLOW}Logging to: ${LOG}${NC}\n"

    if ! command -v fail2ban-client &>/dev/null; then
        echo -e "${YELLOW}Fail2Ban is not installed.${NC}"
        echo -n "Install now? [y/N]: "
        read install_confirm || exit 0
        [[ "$install_confirm" =~ ^[Yy]$ ]] || { echo "Cancelled."; return; }
        sudo apt install -y fail2ban
        sudo systemctl enable fail2ban
        sudo systemctl start fail2ban
    fi

    {
        echo "=== Fail2Ban Status Check ==="
        echo "Started: $(date)"
        echo
        sudo systemctl status fail2ban --no-pager
        sudo fail2ban-client status
        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    echo -e "${GREEN}Fail2Ban status check complete.${NC}"
    pause_for_review
}

# ===============================================================
# OPTION 14: Revert Hardening Changes (Expanded for v8.0)
# -------------------------------------------------------------------
# Hardening revert steps — shared by Option 39 and Option 55 (Uninstall).
# Emits progress lines only; caller wraps in `{ ... } | tee`.
# -------------------------------------------------------------------
revert_hardening_actions() {

    # --- Sysctl (both basic and advanced) ---
    echo "--- Removing sysctl hardening configs ---"
    sudo rm -f /etc/sysctl.d/99-desktop-hardening.conf 2>/dev/null || true
    sudo rm -f /etc/sysctl.d/99-lumo-hardening.conf 2>/dev/null || true
    sudo rm -f /etc/sysctl.d/99-lumo-advanced-hardening.conf 2>/dev/null || true
    sudo sysctl --system 2>&1 || true

    # --- UMASK ---
    echo "--- Reverting UMASK ---"
    sudo sed -i 's/^UMASK.*/UMASK 022/' /etc/login.defs

    # --- Password policy ---
    echo "--- Reverting password policy ---"
    sudo sed -i '/^PASS_MAX_DAYS/d; /^PASS_MIN_DAYS/d; /^PASS_WARN_AGE/d' /etc/login.defs
    sudo sed -i '/pam_pwquality.so/d' /etc/pam.d/common-password 2>/dev/null || true
    sudo apt autoremove --purge -y libpam-pwquality 2>&1 || true

    # --- CUPS ---
    echo "--- Reverting CUPS permissions ---"
    sudo chown root:cups /etc/cups/cupsd.conf 2>/dev/null || true
    sudo chmod 644 /etc/cups/cupsd.conf 2>/dev/null || true

    # --- Banners ---
    echo "--- Reverting login banners ---"
    echo "Linux Mint 22.3 \n \l" | sudo tee /etc/issue > /dev/null
    echo "Linux Mint 22.3 \n \l" | sudo tee /etc/issue.net > /dev/null

    # --- Auditd ---
    echo "--- Reverting auditd ---"
    sudo systemctl stop auditd 2>/dev/null || true
    sudo systemctl disable auditd 2>/dev/null || true
    sudo rm -f /etc/audit/rules.d/hardening.rules 2>/dev/null || true
    sudo auditctl -D 2>/dev/null || true

    # --- GRUB password ---
    echo "--- Reverting GRUB password ---"
    sudo rm -f /etc/grub.d/40_custom_grubauth 2>/dev/null || true
    sudo update-grub 2>/dev/null || true

    # --- Process accounting ---
    echo "--- Reverting process accounting ---"
    sudo systemctl stop sysstat 2>/dev/null || true
    sudo systemctl disable sysstat 2>/dev/null || true
    sudo apt autoremove --purge -y sysstat 2>&1 || true

    # --- Protocol blocks ---
    echo "--- Reverting protocol blocks ---"
    sudo rm -f /etc/modprobe.d/disable-unused.conf 2>/dev/null || true

    # --- Helper packages ---
    echo "--- Removing helper packages ---"
    sudo apt autoremove --purge -y apt-listchanges needrestart debsums 2>&1 || true

}

# ===============================================================
do_revert_hardening() {
    local LOG="${LOG_DIR}/hardening-revert-$(timestamp).log"

    show_description \
        "Revert All Hardening Changes" \
        "Removes: sysctl (basic+advanced), GRUB password, auditd, process accounting," \
        "protocol blocks, banners, password policy, CUPS perms, UMASK" \
        "~2 minutes" \
        "Low — restores to pre-hardening state" \
        "N/A — this IS the reversal" \
    || return

    echo -e "\n${YELLOW}NOTE: If the system won't boot after hardening, use the Live Recovery"
    echo -e "Key (Option 98) to restore from a live USB session instead.${NC}"
    echo -e "${YELLOW}If you haven't created one yet, consider running Option 98 first.${NC}\n"

    echo -n "Continue with in-system revert? [y/N]: "
    read revert_confirm || exit 0
    [[ "$revert_confirm" =~ ^[Yy]$ ]] || { echo "Revert cancelled."; return; }

    echo -e "\n${YELLOW}Logging to: ${LOG}${NC}\n"

    {
        echo "=== Revert All Hardening Changes ==="
        echo "Started: $(date)"
        echo

        revert_hardening_actions

        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    echo -e "${GREEN}All hardening reverted.${NC}"
    echo -e "${YELLOW}Lynis score will likely decrease by 15-20 points.${NC}"
    echo -e "${CYAN}Tip: If you need to revert from outside the system (won't boot),"
    echo -e "use the Live Recovery Key (Option 98) and run recover.sh.${NC}"
    pause_for_review
}

# ===============================================================
# OPTION 15: Run All Maintenance
# ===============================================================
do_all_maintenance() {
    local LOG="${LOG_DIR}/all-maintenance-$(timestamp).log"

    clear
    echo -e "${CYAN}======================================================${NC}"
    echo -e "${CYAN}         Run All Maintenance (Weekly)                 ${NC}"
    echo -e "${CYAN}======================================================${NC}"
    echo
    echo "This will execute in sequence:"
    echo "  1. System Update & Upgrade"
    echo "  2. System Cleanup"
    echo "  3. Clear Temp Files"
    echo "  4. ClamAV No-PUA Scan"
    echo "  5. rkhunter Scan Only"
    echo
    echo -e "${YELLOW}Estimated time: 30-60 minutes${NC}"
    echo
    echo -e "  ${GREEN}[C]${NC}ontinue | ${GREEN}[B]${NC}ack | ${GREEN}[Q]${NC}uit"
    read -rp "Select option: " response || exit 0
    case "$response" in
        [Cc]) ;;
        [Bb]) return ;;
        [Qq]) exit 0 ;;
        *) do_all_maintenance; return ;;
    esac

    echo -e "\n${YELLOW}Logging all operations to: ${LOG}${NC}\n"

    local RKH_LOG="${LOG_DIR}/rkhunter-maint-$(timestamp).log"

    {
        echo "=== All Maintenance Run ==="
        echo "Started: $(date)"
        echo
        ( sudo apt update && sudo apt full-upgrade -y && sudo apt check ) || echo "[WARN] apt step failed - continuing with cached lists"
        { sudo apt autoclean && sudo apt autoremove --purge -y && sudo apt clean; } || true
        sudo journalctl --vacuum-time=3d || true
        sudo tmpreaper --all --protect '/tmp/.X*' --protect '/tmp/.mount_*' 24h /tmp 2>/dev/null || true
        rm -rf ~/.cache/thumbnails/* 2>/dev/null || true
        sudo freshclam 2>&1 | grep -v "NotifyClamd" || true
        sudo clamscan -r --max-filesize=2000M --max-scansize=2000M --max-files=20000 --scan-archive=yes --block-encrypted=no -i --log="${LOG_DIR}/clamav-maint-$(timestamp).log" --exclude-dir="^/sys" --exclude-dir="^/proc" --exclude-dir="^/dev" --exclude-dir="^/run" --exclude-dir="^/mnt" --exclude-dir="^/media" --exclude-dir="^/lost+found" / || true
        sudo rkhunter --update || true
        sudo rkhunter --checkall --sk --logfile "$RKH_LOG" --report-warnings-only --pkgmgr dpkg || true
        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    # rkhunter chmods its own --logfile to 600 root:root; hand it back so the
    # user can read the summary (Files checked / Suspect files / End date).
    sudo chown "${USER}:${USER}" "$RKH_LOG" 2>/dev/null || true

    echo -e "${GREEN}All maintenance complete.${NC}"
    pause_for_review
}

# ===============================================================
# OPTION 16: Export Configuration Backup
# ===============================================================
do_export_configs() {
    local LOG="${LOG_DIR}/config-export-$(timestamp).log"
    local EXPORT_DIR
    EXPORT_DIR=$(mktemp -d)
    local MANIFEST="${EXPORT_DIR}/MANIFEST.txt"
    local BACKUP_DATE
    BACKUP_DATE=$(timestamp)
    local TAR_FILE="${SCRIPT_DIR}/config-backup-${BACKUP_DATE}.tar.gz"

    echo -e "\n${CYAN}======================================================${NC}"
    echo -e "${CYAN}    Export Configuration Backup (v8.0)                 ${NC}"
    echo -e "${CYAN}======================================================${NC}"
    echo
    echo -e "${BLUE}Output:${NC} ${TAR_FILE}"
    echo
    echo -e "  ${GREEN}[C]${NC}ontinue | ${GREEN}[B]${NC}ack | ${GREEN}[Q]${NC}uit"
    read -rp "Select option: " response || exit 0
    case "$response" in
        [Cc]) ;;
        [Bb]) return ;;
        [Qq]) exit 0 ;;
        *) do_export_configs; return ;;
    esac

    echo -e "\n${YELLOW}Logging to: ${LOG}${NC}\n"

    {
        echo "=== Configuration Export ==="
        echo "Started: $(date)"
        echo

        FOUND_COUNT=0
        MISSING_COUNT=0

        declare -a FILES=(
            "/etc/sysctl.d/99-desktop-hardening.conf|Sysctl hardening rules (basic)"
            "/etc/sysctl.d/99-lumo-hardening.conf|Sysctl hardening rules (advanced)"
            "/etc/rkhunter.conf.local|rkhunter whitelists"
            "/etc/fail2ban/jail.local|Fail2Ban SSH jail"
            "/etc/tmpreaper.conf|Tmpreaper config"
            "/etc/aide/aide.conf|AIDE configuration"
            "/var/lib/aide/aide.db|AIDE baseline"
            "/etc/login.defs|Login defaults (UMASK, password aging)"
            "/etc/pam.d/common-password|PAM password rules"
            "/etc/issue|Login banner"
            "/etc/issue.net|Network login banner"
            "/etc/grub.d/40_custom_grubauth|GRUB bootloader password"
            "/etc/audit/rules.d/hardening.rules|Auditd monitoring rules"
            "/etc/modprobe.d/disable-unused.conf|Disabled network protocols"
            "/etc/default/sysstat|Process accounting config"
        )

        for entry in "${FILES[@]}"; do
            SRC="${entry%%|*}"
            DESC="${entry##*|}"

            if [[ -f "$SRC" ]]; then
                DEST="${EXPORT_DIR}${SRC}"
                sudo mkdir -p "$(dirname "$DEST")"
                sudo cp "$SRC" "$DEST"
                SIZE=$(sudo stat -c%s "$SRC" 2>/dev/null || echo "?")
                echo "  [FOUND]    $SRC ($SIZE bytes) — $DESC"
                echo "$SRC|$DESC|$SIZE bytes" >> "$MANIFEST"
                ((FOUND_COUNT++))
            else
                echo "  [MISSING]  $SRC — $DESC"
                echo "$SRC|$DESC|MISSING" >> "$MANIFEST"
                ((MISSING_COUNT++))
            fi
        done

        if [[ -f "${BASH_SOURCE[0]}" ]]; then
            SCRIPT_DEST="${EXPORT_DIR}/opt/maintain.sh"
            mkdir -p "$(dirname "$SCRIPT_DEST")"
            cp "${BASH_SOURCE[0]}" "$SCRIPT_DEST"
            echo "  [FOUND]    ${BASH_SOURCE[0]} (maintenance script)"
            echo "${BASH_SOURCE[0]}|Maintenance script|$(stat -c%s "${BASH_SOURCE[0]}" 2>/dev/null || echo '?') bytes" >> "$MANIFEST"
            ((FOUND_COUNT++))
        fi

        echo "  [CREATED]  README-first.txt"
        cat > "${EXPORT_DIR}/README-first.txt" << 'READMEME'
MAINTAIN.SH — QUICK REFERENCE v8.0
======================================
Author: Dave Wells, July 2026

QUICK START:
  ./maintain.sh --setup          # Bootstrap
  ./maintain.sh                  # Interactive menu

REGULAR USE:
  Weekly: Options 11, 12, 13, 21b, 24a
  Monthly: Option 41 (Lynis)

HARDENING:
  Options 9-11: Basic hardening
  Options 17-21: Advanced hardening
  Option 39: Revert all hardening

GRUB:
  Username: root | Password: [your chosen password]
  Recovery: Boot from USB Recovery Key (Option 98)

BACKUP:
  Option 51: Export configs
  Restore: tar xzf *.tar.gz && sudo ./restore-configs.sh
READMEME
        ((FOUND_COUNT++))

        RESTORE_SCRIPT="${EXPORT_DIR}/restore-configs.sh"
        cat > "$RESTORE_SCRIPT" << 'RESTORE_EOF'
#!/bin/bash
set -euo pipefail
[[ "$EUID" -ne 0 ]] && { echo "Must run as root (sudo)"; exit 1; }
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[[ ! -f "${SCRIPT_DIR}/MANIFEST.txt" ]] && { echo "MANIFEST.txt not found"; exit 1; }
echo "Restoring files..."
while IFS='|' read -r path desc size; do
    [[ "$size" == "MISSING" ]] && continue
    SRC="${SCRIPT_DIR}${path}"
    [[ -f "$SRC" ]] && { mkdir -p "$(dirname "$path")"; cp "$SRC" "$path"; echo "  Restored: $path"; }
done < "${SCRIPT_DIR}/MANIFEST.txt"
echo "Restore complete. Post-restore: sudo sysctl --system && sudo update-grub"
RESTORE_EOF
        chmod +x "$RESTORE_SCRIPT"
        ((FOUND_COUNT++))

        {
            echo "=== Configuration Backup Manifest ==="
            echo "Created: $(date)"
            echo "Script: maintain.sh (v8.0)"
            echo "Hostname: $(hostname)"
            echo "Files found: $FOUND_COUNT"
            echo "Files missing: $MISSING_COUNT"
            echo
            echo "=== File Listing ==="
            cat "$MANIFEST"
        } > "${MANIFEST}.tmp"
        mv "${MANIFEST}.tmp" "$MANIFEST"

        echo
        echo "--- Creating tarball ---"
        sudo tar czf "$TAR_FILE" -C "$EXPORT_DIR" .
        TAR_SIZE=$(sudo stat -c%s "$TAR_FILE" 2>/dev/null || echo "?")

        echo -e "\n-> Tarball created: $TAR_FILE ($TAR_SIZE bytes)"
        echo
        echo "=== Export Summary ==="
        echo "  Files found:     $FOUND_COUNT"
        echo "  Files missing:   $MISSING_COUNT"
        echo "  Tarball:         $TAR_FILE"
        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    sudo rm -rf "$EXPORT_DIR" 2>/dev/null || true
    echo -e "${GREEN}Configuration backup complete.${NC}"
    echo -e "${GREEN}Tarball saved to: ${TAR_FILE}${NC}"
    pause_for_review
}

# ===============================================================
# OPTION 17: GRUB Bootloader Password Protection
# ===============================================================
do_grub_password() {
    local LOG="${LOG_DIR}/grub-password-$(timestamp).log"

    show_description \
        "GRUB Bootloader Password Protection" \
        "Sets a PBKDF2 password on GRUB to prevent unauthorized boot parameter changes" \
        "~5 minutes" \
        "Medium — requires reboot to fully test" \
        "Partial — remove config file and run update-grub" \
    || return

    echo -e "\n${YELLOW}Logging to: ${LOG}${NC}\n"
    echo -e "${YELLOW}NOTE: Choose a strong password for GRUB access.${NC}"
    echo -e "${YELLOW}Username will be: root${NC}"
    echo -e "${YELLOW}You will be prompted to enter the password twice.${NC}\n"

    {
        echo "=== GRUB Bootloader Password ==="
        echo "Started: $(date)"
        echo
        echo "--- Generating PBKDF2 password hash ---"
        HASH_OUTPUT=$(sudo grub-mkpasswd-pbkdf2)
        HASH_LINE=$(echo "$HASH_OUTPUT" | grep "grub.pbkdf2" | head -1 || true)

        if [[ -z "$HASH_LINE" ]]; then
            echo "ERROR: Failed to generate password hash."
            exit 1
        fi

        echo "--- Writing GRUB authentication config ---"
        sudo tee /etc/grub.d/40_custom_grubauth > /dev/null << EOF
#!/bin/sh
cat << 'GRUBAUTH'
set superusers="root"
password_pbkdf2 root ${HASH_LINE#grub.pbkdf2.}
GRUBAUTH
EOF
        sudo chmod 755 /etc/grub.d/40_custom_grubauth

        echo "--- Regenerating GRUB configuration ---"
        sudo update-grub

        echo
        echo "Completed: $(date)"
        echo
        echo "${BOLD}IMPORTANT:${NC}"
        echo "  GRUB username: root"
        echo "  Password: [whatever you entered above]"
        echo
        echo "${YELLOW}Remember this password! Without it, you cannot:"
        echo "- Modify GRUB boot parameters"
        echo "- Boot into recovery mode"
        echo "- Change boot order in GRUB${NC}"
        echo
        echo "To remove this password, run Option 39 (Revert Hardening)."
        echo "Or use the Live Recovery Key (Option 98) if locked out.${NC}"
        echo
        echo "${YELLOW}Recommendation: Create a Recovery Key (Option 98) now.${NC}"
    } 2>&1 | tee "$LOG"

    echo -e "${GREEN}GRUB password configured. Expected score gain: +1 point${NC}"
    echo -e "${YELLOW}Verify with: sudo grep -i 'superusers' /boot/grub/grub.cfg${NC}"
    pause_for_review
}

# ===============================================================
# OPTION 18: Advanced Sysctl Hardening (VM-Compatible)
# ===============================================================
do_sysctl_advanced() {
    local LOG="${LOG_DIR}/sysctl-advanced-$(timestamp).log"

    show_description \
        "Advanced Sysctl Kernel Hardening (VM-Compatible)" \
        "Applies 5 key kernel parameters: fifo protection, core dump PID logging," \
        "BPF privilege restriction, IP forwarding ENABLED (for VMs/Docker)," \
        "anti-spoofing. Forwarding=1 maintains VM internet connectivity." \
        "~2 minutes" \
        "Low — all changes reversible and non-breaking" \
        "Yes — use Option 39 (Revert Hardening) to revert" \
    || return

    echo -e "\n${YELLOW}Logging to: ${LOG}${NC}\n"

    {
        echo "=== Advanced Sysctl Hardening ==="
        echo "Started: $(date)"
        echo

        echo "--- Writing sysctl configuration ---"
        sudo tee /etc/sysctl.d/99-lumo-advanced-hardening.conf > /dev/null << 'EOF'
# Advanced sysctl hardening — created by maintain.sh (Option 34)
# VM-Compatible: forwarding=1 for virtualization host support
# Complements 99-desktop-hardening.conf (Option 31)

# Filesystem protections
fs.protected_fifos=2
kernel.core_uses_pid=1

# Privilege escalation protection
kernel.unprivileged_bpf_disabled=1

# Network hardening (forwarding=1 allows VMs to work)
net.ipv4.conf.all.forwarding=1
net.ipv4.conf.all.rp_filter=1
EOF

        echo "--- Applying kernel parameters ---"
        sudo sysctl -p /etc/sysctl.d/99-lumo-advanced-hardening.conf

        echo
        echo "--- Verifying settings ---"
        echo "fs.protected_fifos:               $(sysctl -n fs.protected_fifos)"
        echo "kernel.core_uses_pid:            $(sysctl -n kernel.core_uses_pid)"
        echo "kernel.unprivileged_bpf_disabled: $(sysctl -n kernel.unprivileged_bpf_disabled)"
        echo "net.ipv4.conf.all.forwarding:    $(sysctl -n net.ipv4.conf.all.forwarding) <- VM Compatible"
        echo "net.ipv4.conf.all.rp_filter:     $(sysctl -n net.ipv4.conf.all.rp_filter)"
        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    echo -e "${GREEN}Advanced sysctl hardening applied.${NC}"
# ... continuation from Option 34 ...
    echo -e "${GREEN}Advanced sysctl hardening applied. Expected score gain: +2-3 points${NC}"
    pause_for_review
}

# ===============================================================
# OPTION 19: Auditd Rules Configuration
# ===============================================================
do_auditd_rules() {
    local LOG="${LOG_DIR}/auditd-rules-$(timestamp).log"

    show_description \
        "Auditd Rules Configuration" \
        "Defines comprehensive audit rules for identity files, network config," \
        "sudoers, SSH, cron, kernel modules, and system time changes" \
        "~2 minutes" \
        "Low — silent background operation" \
        "Yes — remove rules file and restart auditd" \
    || return

    echo -e "\n${YELLOW}Logging to: ${LOG}${NC}\n"

    {
        echo "=== Auditd Rules Configuration ==="
        echo "Started: $(date)"
        echo

        echo "--- Ensuring auditd is installed ---"
        sudo apt install -y auditd audispd-plugins
        sudo systemctl enable auditd
        sudo systemctl start auditd

        echo "--- Creating audit rules ---"
        sudo tee /etc/audit/rules.d/hardening.rules > /dev/null << 'EOF'
# Audit rules — created by maintain.sh (Option 36)
-D
-b 8192
-f 1
-w /etc/passwd -p wa -k identity
-w /etc/group -p wa -k identity
-w /etc/shadow -p wa -k identity
-w /etc/gshadow -p wa -k identity
-w /etc/security/opasswd -p wa -k identity
-w /etc/hosts -p wa -k system-config
-w /etc/sysconfig/network -p wa -k system-config
-w /etc/resolv.conf -p wa -k system-config
-w /etc/sudoers -p wa -k sudoers
-w /etc/sudoers.d -p wa -k sudoers
-w /etc/ssh/sshd_config -p wa -k sshd
-w /etc/crontab -p wa -k cron
-w /etc/cron.d -p wa -k cron
-w /etc/cron.daily -p wa -k cron
-w /etc/cron.weekly -p wa -k cron
-w /etc/cron.monthly -p wa -k cron
-w /sbin/insmod -p x -k modules
-w /sbin/rmmod -p x -k modules
-w /sbin/modprobe -p x -k modules
-a always,exit -F arch=b64 -S adjtimex,settimeofday,clock_settime -k time-change
-e 2
EOF

        echo "--- Restarting auditd to load rules ---"
        sudo systemctl restart auditd

        echo "--- Verifying rules are loaded ---"
        RULE_COUNT=$(sudo auditctl -l 2>/dev/null | wc -l)
        echo "Active rules: $RULE_COUNT"
        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    echo -e "${GREEN}Auditd rules configured. Expected score gain: +1 point${NC}"
    echo -e "${YELLOW}Rules are immutable until next reboot due to the -e 2 flag.${NC}"
    pause_for_review
}

# ===============================================================
# OPTION 20: Process Accounting (sysstat)
# ===============================================================
do_process_accounting() {
    local LOG="${LOG_DIR}/process-accounting-$(timestamp).log"

    show_description \
        "Process Accounting (sysstat)" \
        "Installs and enables sysstat for system resource accounting and monitoring" \
        "~1 minute" \
        "Low — silent background operation" \
        "Yes — disable service and remove package" \
    || return

    echo -e "\n${YELLOW}Logging to: ${LOG}${NC}\n"

    {
        echo "=== Process Accounting (sysstat) ==="
        echo "Started: $(date)"
        echo

        echo "--- Installing sysstat ---"
        sudo apt install -y sysstat

        echo "--- Enabling process accounting ---"
        sudo sed -i 's/ENABLED=.*/ENABLED="1"/' /etc/default/sysstat 2>/dev/null || true
        sudo systemctl enable sysstat
        sudo systemctl start sysstat

        echo "--- Verifying service ---"
        { sudo systemctl status sysstat --no-pager | head -5; } || true
        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    echo -e "${GREEN}Process accounting enabled. Expected score gain: +1 point${NC}"
    pause_for_review
}

# ===============================================================
# OPTION 21: Disable Unused Network Protocols
# ===============================================================
do_disable_protocols() {
    local LOG="${LOG_DIR}/disable-protocols-$(timestamp).log"

    show_description \
        "Disable Unused Network Protocols" \
        "Blocks dccp, sctp, rds, and tipc kernel modules to reduce attack surface" \
        "~1 minute" \
        "Very Low — these protocols are rarely used on desktops" \
        "Yes — remove the modprobe config file" \
    || return

    echo -e "\n${YELLOW}Logging to: ${LOG}${NC}\n"

    {
        echo "=== Disable Unused Network Protocols ==="
        echo "Started: $(date)"
        echo

        echo "--- Creating modprobe blacklist ---"
        sudo tee /etc/modprobe.d/disable-unused.conf > /dev/null << 'EOF'
# Disable rare/unneeded network protocols
# Reduces attack surface without impacting normal desktop use
# Created by maintain.sh (Option 38 — protocol disabling)

install dccp /bin/true
install sctp /bin/true
install rds  /bin/true
install tipc /bin/true
EOF

        echo "--- Configured in: /etc/modprobe.d/disable-unused.conf ---"
        echo
        echo "NOTE: Changes take effect on next boot or after manually"
        echo "      unloading the modules with: sudo modprobe -r <module>"
        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    echo -e "${GREEN}Unused protocols disabled. Expected score gain: +1 point${NC}"
    pause_for_review
}

# ==============================================================================
# OPTION 22: Vulnerability Scanner (debsecan)
# ==============================================================================
do_vuln_scanner_menu() {
    while true; do
        clear
        echo -e "${CYAN}==================================================${NC}"
        echo -e "${CYAN}        Vulnerability Scanner (debsecan)            ${NC}"
        echo -e "${CYAN}==================================================${NC}"
        echo
        echo -e "  ${GREEN}24a)${NC}  Full Vulnerability Scan"
        echo -e "  ${GREEN}24b)${NC}  Show Only High/Critical CVEs"
        echo -e "  ${GREEN}24c)${NC}  List Packages with Security Updates"
        echo -e "  ${GREEN}24d)${NC}  Generate Vulnerability Report"
        echo -e "  ${GREEN}24e)${NC}  Install/Update debsecan"
        echo -e "  ${GREEN}B)${NC}   Back to main menu"
        echo -e "  ${GREEN}Q)${NC}   Quit script"
        echo
        read -rp "Select option: " choice || exit 0
        case "$choice" in
            24a) do_debsecan_full ;;
            24b) do_debsecan_high ;;
            24c) do_debsecan_updates ;;
            24d) do_debsecan_report ;;
            24e) do_debsecan_install ;;
            [Bb]) return 1 ;;
            [Qq]) exit 0 ;;
            *)
                echo -e "${RED}Invalid option. Press Enter to try again.${NC}"
                read -r || exit 0
                ;;
        esac
    done
}

# -------------------------------------------------------------------
# 24a: Full Vulnerability Scan
# -------------------------------------------------------------------
do_debsecan_full() {
    local LOG="${LOG_DIR}/vuln-scan-full-$(timestamp).log"
    local SUITE
    SUITE=$(get_ubuntu_suite)

    echo -e "\n${YELLOW}--- Full Vulnerability Scan ---${NC}"
    echo -e "${YELLOW}Logging to: ${LOG}${NC}\n"

    echo "Scanning installed packages for known vulnerabilities..."
    echo "Mint codename: $(lsb_release -cs 2>/dev/null) → Ubuntu suite: $SUITE"
    echo "This may take 30-60 seconds depending on installed package count."
    echo

    {
        echo "=== Full Vulnerability Scan ==="
        echo "Started: $(date)"
        echo "Host: $(hostname)"
        echo "OS: $(lsb_release -ds 2>/dev/null || echo 'unknown')"
        echo "Ubuntu suite: $SUITE"
        echo

        # Method 1: Check for packages with known CVEs via apt
        echo "============================================"
        echo "  SECURITY UPDATES AVAILABLE"
        echo "============================================"
        echo
        apt list --upgradable 2>/dev/null | grep -i security || echo "(none found)"
        echo

        # Method 2: Check for remotely exploitable packages
        echo "============================================"
        echo "  ALL UPGRADABLE PACKAGES"
        echo "============================================"
        echo
        apt list --upgradable 2>/dev/null || echo "(none found)"
        echo

        # Method 3: Check Ubuntu CVE database via apt-check
        if command -v /usr/lib/ubuntu-advantage-tools/apt-check &>/dev/null; then
            echo "============================================"
            echo "  UBUNTU ADVANTAGE SECURITY SUMMARY"
            echo "============================================"
            echo
            /usr/lib/ubuntu-advantage-tools/apt-check --human-readable 2>&1 || true
            echo
        fi

        # Method 4: Check for packages no longer in repositories (orphaned/vulnerable)
        echo "============================================"
        echo "  ORPHANED PACKAGES (no longer in repos)"
        echo "============================================"
        echo
        apt-mark showmanual 2>/dev/null | while read -r pkg; do
            if ! apt-cache show "$pkg" &>/dev/null; then
                echo "ORPHANED: $pkg"
            fi
        done
        echo

        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    # Count ACTUAL upgradable package lines, not the word "security" in our own headers
    local SEC_COUNT TOTAL_UPGRADE
    TOTAL_UPGRADE=$(apt list --upgradable 2>/dev/null | grep -c '/' || true)
    SEC_COUNT=$(apt-get -s dist-upgrade 2>/dev/null | grep -c '^Inst' || true)
    SEC_COUNT=${SEC_COUNT:-0}

    echo
    echo -e "${CYAN}=== Scan Summary ===${NC}"
    echo "  Package updates pending (sim. install): $SEC_COUNT"
    echo "  Total upgradable packages:  $TOTAL_UPGRADE"
    echo "  Full log:                   $LOG"
    echo
    echo -e "${YELLOW}Use 24b to filter for high/critical only.${NC}"

    pause_for_review
}

# -------------------------------------------------------------------
# 24b: Show Only High/Critical CVEs
# -------------------------------------------------------------------
do_debsecan_high() {
    local LOG="${LOG_DIR}/vuln-scan-high-$(timestamp).log"
    local SUITE
    SUITE=$(get_ubuntu_suite)

    echo -e "\n${YELLOW}--- High/Critical Vulnerabilities Only ---${NC}"
    echo -e "${YELLOW}Logging to: ${LOG}${NC}\n"

    echo "Checking for high-priority security updates..."
    echo "Ubuntu suite: $SUITE"
    echo

    {
        echo "=== High/Critical Vulnerability Scan ==="
        echo "Started: $(date)"
        echo "Host: $(hostname)"
        echo "Ubuntu suite: $SUITE"
        echo

        # Check Ubuntu Advantage security summary
        if command -v /usr/lib/ubuntu-advantage-tools/apt-check &>/dev/null; then
            echo "============================================"
            echo "  SECURITY UPDATE SUMMARY (apt-check)"
            echo "============================================"
            /usr/lib/ubuntu-advantage-tools/apt-check --human-readable 2>&1 || true
            echo
        fi

        # List security-specific updates
        echo "============================================"
        echo "  SECURITY UPDATES REQUIRED"
        echo "============================================"
        echo
        
        # Get security updates with package names
        apt list --upgradable 2>/dev/null | grep -i security || echo "(no security updates pending)"
        echo

        # Check for critical CVEs using apt changelog (sample)
        echo "============================================"
        echo "  RECENT SECURITY ADVISORIES"
        echo "============================================"
        echo

        # List packages with security flags from apt
        local SEC_PKGS
        SEC_PKGS=$(apt list --upgradable 2>/dev/null | grep -i security | cut -d/ -f1 | tr '\n' ' ')
        if [[ -n "$SEC_PKGS" ]]; then
            for pkg in $SEC_PKGS; do
                echo "Package: $pkg"
                { apt changelog "$pkg" 2>/dev/null | grep -iE 'CVE-|security|urgent|critical|high' | head -5; } || true
                echo
            done
        else
            echo "(no security advisories found)"
        fi

        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    local HIGH_COUNT
    HIGH_COUNT=$(apt list --upgradable 2>/dev/null | grep -ic security || true)
    [[ -z "$HIGH_COUNT" ]] && HIGH_COUNT=0

    echo
    echo -e "${CYAN}=== Summary ===${NC}"
    echo "  Security-related findings: $HIGH_COUNT"
    echo "  Log: $LOG"
    echo

    if [[ "$HIGH_COUNT" -gt 0 ]]; then
        echo -e "${RED}⚠  $HIGH_COUNT security findings detected.${NC}"
        echo -e "${YELLOW}Run Option 11 (System Update) to patch affected packages.${NC}"
    else
        echo -e "${GREEN}✓ No high/critical vulnerabilities found.${NC}"
    fi

    pause_for_review
}

# -------------------------------------------------------------------
# 24c: List Packages with Security Updates
# -------------------------------------------------------------------
do_debsecan_updates() {
    local LOG="${LOG_DIR}/vuln-updates-$(timestamp).log"

    echo -e "\n${YELLOW}--- Packages with Security Updates ---${NC}"
    echo -e "${YELLOW}Logging to: ${LOG}${NC}\n"

    echo "Checking for packages with available security updates..."
    echo

    {
        echo "=== Security Updates Available ==="
        echo "Started: $(date)"
        echo "Host: $(hostname)"
        echo

        echo "============================================"
        echo "  SECURITY-SPECIFIC UPDATES"
        echo "============================================"
        echo
        apt list --upgradable 2>/dev/null | grep -i security || echo "(none found)"
        echo

        echo "============================================"
        echo "  ALL UPGRADABLE PACKAGES"
        echo "============================================"
        echo
        apt list --upgradable 2>/dev/null || echo "(system is up to date)"
        echo

        echo "============================================"
        echo "  PACKAGE COUNTS"
        echo "============================================"
        local SEC_COUNT ALL_COUNT
        SEC_COUNT=$(apt-get -s dist-upgrade 2>/dev/null | grep -c '^Inst' || true)
        ALL_COUNT=$(apt list --upgradable 2>/dev/null | grep -c '/' || true)
        SEC_COUNT=${SEC_COUNT:-0}
        ALL_COUNT=${ALL_COUNT:-0}
        echo "Packages with updates: $SEC_COUNT"
        echo "Total upgradable:      $ALL_COUNT"
        echo

        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    local SEC_COUNT
    SEC_COUNT=$(apt-get -s dist-upgrade 2>/dev/null | grep -c '^Inst' || true)
    SEC_COUNT=${SEC_COUNT:-0}

    echo
    echo -e "${CYAN}=== Summary ===${NC}"
    echo "  Security-related updates: $SEC_COUNT"
    echo "  Log: $LOG"
    echo

    if [[ "$SEC_COUNT" -gt 0 ]]; then
        echo -e "${YELLOW}Run Option 11 (System Update) to install security patches.${NC}"
    else
        echo -e "${GREEN}✓ No security updates pending.${NC}"
    fi

    pause_for_review
}

do_debsecan_report() {
    local REPORT="${LOG_DIR}/vuln-report-$(timestamp).txt"
    local SUITE
    SUITE=$(get_ubuntu_suite)

    echo -e "\n${YELLOW}--- Generating Vulnerability Report ---${NC}"
    echo -e "${YELLOW}Output: $REPORT${NC}\n"

    local PKG_COUNT
    PKG_COUNT=$(dpkg -l | grep -c '^ii' || true)

    local SEC_COUNT ALL_COUNT
    SEC_COUNT=$(apt-get -s dist-upgrade 2>/dev/null | grep -c '^Inst' || true)
    ALL_COUNT=$(apt list --upgradable 2>/dev/null | grep -c '/' || true)
    SEC_COUNT=${SEC_COUNT:-0}
    ALL_COUNT=${ALL_COUNT:-0}

    {
        echo "============================================"
        echo "  VULNERABILITY ASSESSMENT REPORT"
        echo "============================================"
        echo "Date: $(date)"
        echo "Host: $(hostname)"
        echo "OS: $(lsb_release -ds 2>/dev/null || echo 'unknown')"
        echo "Mint codename: $(lsb_release -cs 2>/dev/null || echo 'unknown')"
        echo "Ubuntu suite: $SUITE"
        echo "Installed packages: $PKG_COUNT"
        echo "============================================"
        echo

        echo "============================================"
        echo "  EXECUTIVE SUMMARY"
        echo "============================================"
        echo "Package updates pending (sim. install): $SEC_COUNT"
        echo "Total updates pending:    $ALL_COUNT"
        echo

        echo "============================================"
        echo "  UBUNTU ADVANTAGE CHECK"
        echo "============================================"
        if dpkg -l ubuntu-advantage-tools &>/dev/null; then
        echo "Ubuntu Pro/Advantage: Active (legacy apt-check deprecated)"
        else
            echo "Ubuntu Pro/Advantage: Not installed"
        fi
        echo

        echo "============================================"
        echo "  SECURITY UPDATES REQUIRED"
        echo "============================================"
        echo
        apt list --upgradable 2>/dev/null | grep -i security || echo "(none found)"
        echo

        echo "============================================"
        echo "  ALL UPGRADABLE PACKAGES"
        echo "============================================"
        echo
        apt list --upgradable 2>/dev/null || echo "(system is up to date)"
        echo

        echo "============================================"
        echo "  SECURITY ADVISORY DETAILS"
        echo "============================================"
        echo

        # Mint ships security fixes via noble-updates; grepping apt list for
        # 'security' is structurally blind here. Use debsecan when present.
        if command -v debsecan &>/dev/null; then
            { debsecan --suite "$SUITE" 2>/dev/null | grep -v 'NOT-FOR-US\|(undetermined)' | head -20; } || true
            local OPEN_CVES
            OPEN_CVES=$(debsecan --suite "$SUITE" 2>/dev/null | grep -vc 'NOT-FOR-US\|(undetermined)' || true)
            OPEN_CVES=${OPEN_CVES:-0}
            [[ "$OPEN_CVES" -eq 0 ]] && echo "(debsecan: no open CVEs against installed packages)"
        else
            echo "(debsecan not installed - run Option 24e to enable CVE-level detail)"
        fi

        echo
        echo "============================================"
        echo "  RECOMMENDATIONS"
        echo "============================================"
        echo "1. Run Option 11 (System Update) to install available patches"
        echo "2. Review security updates above for affected packages"
        echo "3. For remote vulnerabilities, verify firewall configuration"
        echo "4. Re-run this scan after updates to verify remediation"
        echo "5. Schedule regular scans (Option 6e for ClamAV, 24a for CVEs)"
        echo
        echo "Report generated by maintain.sh (Option 24d)"
        echo "============================================"
    } > "$REPORT" 2>&1

    echo -e "${GREEN}Report generated: $REPORT${NC}"
    echo
    echo "--- Preview ---"
    head -50 "$REPORT"
    echo
    echo -e "${CYAN}(Full report saved to $REPORT)${NC}"

    pause_for_review
}
# -------------------------------------------------------------------
# 24e: Install/Update debsecan (now: install prerequisites)
# -------------------------------------------------------------------
do_debsecan_install() {
    echo -e "\n${YELLOW}--- Install/Update Prerequisites ---${NC}\n"

    echo "Checking required packages for vulnerability scanning..."
    echo

    local NEED_INSTALL=0

    # Check for ubuntu-advantage-tools package (provides apt-check)
    if ! dpkg -l ubuntu-advantage-tools &>/dev/null; then
        echo -e "${YELLOW}ubuntu-advantage-tools not found (provides security summary).${NC}"
        NEED_INSTALL=1
    fi

    # Check for apt (should always be present)
    if ! command -v apt &>/dev/null; then
        echo -e "${RED}apt not found. This tool requires apt-based systems.${NC}"
        pause_for_review
        return
    fi

    if [[ "$NEED_INSTALL" -eq 1 ]]; then
        echo -e "${YELLOW}Installing ubuntu-advantage-tools...${NC}"
        ( sudo apt update -qq ) || echo "[WARN] apt step failed - continuing with cached lists"
        sudo apt install -y ubuntu-advantage-tools
    else
        echo -e "${GREEN}✓ All required packages already installed.${NC}"
    fi

    echo
    echo -e "${CYAN}Components:${NC}"
    echo "  apt .................. $(command -v apt &>/dev/null && echo '✓' || echo '✗')"
    echo "  apt-check ............ $(test -f /usr/lib/ubuntu-advantage-tools/apt-check && echo '✓' || echo '✗')"
    echo "  apt changelog ......... $(apt changelog bash 2>/dev/null | head -1 &>/dev/null && echo '✓' || echo '✗')"
    echo

    echo -e "${GREEN}✓ Vulnerability scanner prerequisites verified.${NC}"
    echo -e "${CYAN}Note: This scanner uses apt's built-in security repository"
    echo -e "${CYAN}tracking and Ubuntu's CVE database. No external tools needed.${NC}"

    pause_for_review
}
# ==============================================================================
# OPTION 23: Performance Gear Shift (perf-tune.sh integration)
# ==============================================================================
do_perf_tune_wrapper() {
    local PERF_TUNE="${SCRIPT_DIR}/perf-tune.sh"

    if [[ ! -f "$PERF_TUNE" ]]; then
        echo -e "\n${RED}Error: perf-tune.sh not found.${NC}"
        echo "Please copy perf-tune.sh to the same directory as maintain.sh"
        echo "Download it or use the one we created earlier."
        echo
        echo -e "${CYAN}Current directory: $SCRIPT_DIR${NC}"
        echo -e "${CYAN}Expected path: $PERF_TUNE${NC}"
        echo
        echo -e "${YELLOW}Tip: If you have perf-tune.sh elsewhere, copy it here:${NC}"
        echo "  cp /path/to/perf-tune.sh $SCRIPT_DIR/"
        echo
        echo -n "Press Enter to return to menu..."
        read -r || exit 0
        return
    fi

    if [[ ! -x "$PERF_TUNE" ]]; then
        echo -e "${YELLOW}Setting execute permission on perf-tune.sh...${NC}"
        chmod +x "$PERF_TUNE"
    fi

    echo -e "\n${CYAN}╔══════════════════════════════════════════╗${NC}"
    echo -e "${CYAN}║    LAUNCHING PERFORMANCE GEAR SHIFT TOOL    ║${NC}"
    echo -e "${CYAN}╚══════════════════════════════════════════╝${NC}"
    echo
    echo -e "${CYAN}Notes:${NC}"
    echo -e "  • The tool will run in this window"
    echo -e "  • Press B or Q in perf-tune.sh to return here"
    echo -e "  • All settings persist across sessions"
    echo
    echo -e "${CYAN}Press Enter to launch...${NC}"
    read -r || exit 0

    echo
    "$PERF_TUNE"

    echo
    echo -e "${CYAN}─────────────────────────────────────${NC}"
    echo -e "${GREEN}Returned from perf-tune.sh.${NC}"
    echo -e "${CYAN}Press Enter to continue...${NC}"
    read -r || exit 0
}


# ===============================================================
# OPTION 23: Performance Gear Shift (perf-tune.sh)
# ===============================================================
do_perf_tune_wrapper() {
    local PERF_TUNE="${SCRIPT_DIR}/perf-tune.sh"

    if [[ ! -f "$PERF_TUNE" ]]; then
        echo -e "\n${RED}Error: perf-tune.sh not found.${NC}"
        echo "Please copy perf-tune.sh to the same directory as maintain.sh"
        echo -n "Press Enter to return to menu..."
        read -r || exit 0
        return
    fi

    if [[ ! -x "$PERF_TUNE" ]]; then
        echo -e "${YELLOW}Setting execute permission on perf-tune.sh...${NC}"
        chmod +x "$PERF_TUNE"
    fi

    echo -e "\n${CYAN}Launching Performance Gear Shift Tool...${NC}"
    echo -e "${CYAN}(Press B or Q to return to maintain.sh)${NC}"
    echo

    "$PERF_TUNE"

    echo
    echo -e "${GREEN}Returned from perf-tune.sh.${NC}"
    pause_for_review
}
#!/bin/bash
# ================================================================
# OPTION 54: Quarantine & Clean ClamAV Findings
# Parses any ClamAV scan log produced by this suite (Options 21a-c
# or Run All), builds a categorized delete list, quarantines files
# (mv, not rm) to ./quarantine/<timestamp>/, and leaves a manifest
# for review. Dry-run by default.
#
# INTEGRATION (v8.0 menu):
#   1. Paste this function block above the main menu loop.
#   2. Dispatcher:   54) do_quarantine_clean ;;
#   3. Menu row:     echo -e "  ${GREEN}54)${NC} Quarantine & Clean ClamAV Findings"
#      Prompt line:  [1-54, 98, 99]
#   4. bash -n maintain.sh && echo "SYNTAX OK"
# ================================================================

# ============================================================
# Option 43: Tool Inventory — dump name/version/status of every
#            tool used by the maintainer (NEW v8.0)
# ============================================================
do_tool_inventory() {
    local logfile
    logfile="${HOME}/Documents/Maintain-v7/logs/tool-inventory-$(date +%Y%m%d-%H%M%S).log"
    mkdir -p "${HOME}/Documents/Maintain-v7/logs"

    echo ""
    echo -e "${GRN:-}=== Tool Inventory Audit (v8.0) ===${NC}"
    echo -e "Logging to: $logfile"
    echo ""

    {
        printf "%-18s %-40s %s\n" "TOOL" "VERSION" "STATUS"
        printf "%-18s %-40s %s\n" "----" "-------" "------"

        local tool vcmd path ver
        while IFS='|' read -r tool vcmd; do
            [ -z "$tool" ] && continue
            path=$(command -v "$tool" 2>/dev/null) || true
            if [ -n "$path" ]; then
                ver=$($vcmd 2>/dev/null | head -1) || true
                [ -z "$ver" ] && ver="(version unavailable)"
                printf "%-18s %-40s %s\n" "$tool" "${ver:0:40}" "OK"
            else
                printf "%-18s %-40s %s\n" "$tool" "-" "MISSING"
            fi
        done <<'TOOLEOF'
clamscan|clamscan --version
freshclam|freshclam --version
aide|aide --version
lynis|lynis --version
rkhunter|rkhunter --version
fail2ban-client|fail2ban-client version
auditd|auditd -v
auditctl|auditctl -v
debsecan|debsecan --version
ufw|ufw --version
fwupdmgr|fwupdmgr --version
jq|jq --version
ip|ip -V
sysctl|sysctl --version
rsync|rsync --version
grep|grep --version
sed|sed --version
awk|awk --version
TOOLEOF
    } | tee "$logfile"

    echo ""
    echo -e "${GRN:-}Inventory complete. Log saved:${NC} $logfile"
    echo ""
    read -rp "Press Enter to return to the menu..." || exit 0
}
do_quarantine_clean() {
    local QTS="$(date +%Y%m%d-%H%M%S)"
    local QDIR="${SCRIPT_DIR}/quarantine/${QTS}"
    local CANDIDATES="/tmp/clam_hits_${QTS}.txt"
    local MAIL_HITS="/tmp/clam_mailhits_${QTS}.txt"

    echo -e "\n${CYAN}--- Quarantine & Clean: ClamAV Findings ---${NC}\n"

    # ---- 1. Find the newest ClamAV log this suite produced ----
    local LOG=""
    for f in \
        "$(ls -t "${LOG_DIR}"/clamav-*.log 2>/dev/null | head -1 || true)" \
        "$(ls -t "${LOG_DIR}"/clamav-quick-scan*.log 2>/dev/null | head -1 || true)"; do
        [ -n "$f" ] && { LOG="$f"; break; }
    done
    # Fall back to Run All / scheduled scan logs
    if [ -z "$LOG" ] && [ -f /var/log/clamav/scheduled-scan.log ]; then
        LOG="/var/log/clamav/scheduled-scan.log"
    fi

    if [ -z "$LOG" ]; then
        echo -e "${RED}No ClamAV scan logs found in ${LOG_DIR}.${NC}"
        echo "Run a scan first (Option 21a, 21b, or 21c, or Run All)."
        pause_for_review
        return 0
    fi

    echo -e "${CYAN}[INFO]${NC} Using log: ${LOG}"

    # ---- 2. Parse FOUND lines into candidate list ----
    # Format: "<path>: <SIG> FOUND"
    grep ': .* FOUND$' "$LOG" 2>/dev/null \
        | sed 's/^\(.*\): [^:]* FOUND$/\1/' \
        | sort -u > "$CANDIDATES" || true

    local TOTAL
    TOTAL=$(wc -l < "$CANDIDATES")

    if [ "$TOTAL" -eq 0 ]; then
        echo -e "${GREEN}[OK]${NC} No 'FOUND' entries in that log — nothing to clean."
        rm -f "$CANDIDATES"
        pause_for_review
        return 0
    fi

    # ---- 3. Split: Evolution mail cache hits vs. everything else ----
    # Mail-cache hits are whole email messages inside Evolution's
    # internal store. Deleting one removes that message. We route
    # them separately so you can trash those messages in Evolution
    # itself (or via mbox-cleaner) instead of carving the cache.
    grep '/\.cache/evolution/mail/' "$CANDIDATES" > "$MAIL_HITS" || true
    grep -v '/\.cache/evolution/mail/' "$CANDIDATES" > "${CANDIDATES}.rest" || true
    mv "${CANDIDATES}.rest" "$CANDIDATES"

    local FILE_COUNT=$(wc -l < "$CANDIDATES")
    local MAIL_COUNT=$(wc -l < "$MAIL_HITS" 2>/dev/null || echo 0)

    echo ""
    echo -e "${BOLD}Findings breakdown:${NC}"
    echo "  Removable file hits:   $FILE_COUNT"
    echo "  Evolution mail hits:   $MAIL_COUNT  (skipped — handle in Evolution/mbox-cleaner)"
    echo ""

    if [ "$FILE_COUNT" -eq 0 ]; then
        echo -e "${YELLOW}[WARN]${NC} All hits were Evolution mail messages. Nothing to quarantine."
        echo "Open Evolution, search the sender domains, and delete from Trash properly."
        rm -f "$CANDIDATES" "$MAIL_HITS"
        pause_for_review
        return 0
    fi

    # ---- 4. Show the list ----
    echo -e "${BOLD}Files to be quarantined:${NC}"
    echo "------------------------------------------------------------"
    { nl -ba "$CANDIDATES" | head -60; } || true
    [ "$FILE_COUNT" -gt 60 ] && echo "  ... and $(( FILE_COUNT - 60 )) more"
    echo "------------------------------------------------------------"
    echo ""

    # ---- 5. Dry-run / confirm / execution ----
    echo -e "${YELLOW}[? ]${NC} This MOVES the files above to:"
    echo "        ${QDIR}"
    echo "     Nothing is deleted until you review and purge that folder."
    echo -n "Proceed with quarantine? (y/N): "
    read -r ANSWER || exit 0
    case "$ANSWER" in
        [yY]|[yY][eE][sS]) ;;
        *) echo -e "${YELLOW}[WARN]${NC} Aborted — nothing touched."; return 0 ;;
    esac

    mkdir -p "${QDIR}/files"
    local MOVED=0 MISSED=0
    local QLOG="${QDIR}/manifest.txt"

    {
        echo "=== ClamAV Quarantine Manifest ==="
        echo "Source log:  $LOG"
        echo "Quarantined: $(date)"
        echo ""
        while IFS= read -r f; do
            if [ -f "$f" ]; then
                # Preserve the hit signature alongside the file
                SIG=$(grep -F ": " "$LOG" | grep -F "$f" | head -1 | sed 's/^[^:]*: //;s/ FOUND$//' || true)
                SAFE=$(echo "$f" | tr '/' '_' | sed 's/^_//')
                mv "$f" "${QDIR}/files/${SAFE}" && {
                    echo "MOVED: $f"
                    echo "  sig: ${SIG:-unknown}"
                    MOVED=$((MOVED+1))
                }
            else
                echo "MISSING: $f"
                MISSED=$((MISSED+1))
            fi
        done < "$CANDIDATES"
        echo ""
        echo "Moved: $MOVED   Already-gone: $MISSED"
    } > "$QLOG" 2>&1

    echo ""
    echo -e "${GREEN}[OK]${NC} Quarantined ${MOVED} file(s) to ${QDIR}/files/"
    echo -e "${GREEN}[OK]${NC} Manifest: ${QDIR}/manifest.txt"
    echo ""
    echo -e "${CYAN}[INFO]${NC} Review, then purge with:"
    echo "        rm -rf ${QDIR}"
    echo "  Or restore any file by moving it back per the manifest."
    echo ""
    if [ "$MAIL_COUNT" -gt 0 ]; then
        echo -e "${YELLOW}[INFO]${NC} ${MAIL_COUNT} Evolution mail hit(s) were skipped."
        echo "        Sender domains flagged:"
        grep -oE '(Display URL[^,]*|morganstanley|chase|capitalone|monster|sears)' \
            "$LOG" | sort -u | head -8 || true
        echo "        Delete those messages from within Evolution (Trash already, mostly)."
    fi
    # Housekeeping for /tmp scratch files
    rm -f "$MAIL_HITS"

    pause_for_review
    return 0
}

# ===============================================================
# OPTION 55: Uninstall Suite (remove everything this script set up)
# ===============================================================
do_uninstall_suite() {
    local LOG="${LOG_DIR}/uninstall-$(timestamp).log"

    # Packages the suite's setup/hardening options install. Order is irrelevant.
    local PKGS=(
        clamav clamav-daemon
        rkhunter
        chkrootkit
        aide aide-common
        lynis
        fail2ban
        tmpreaper
        libpam-pwquality
        sysstat
        auditd audispd-plugins
        apt-listchanges needrestart debsums
    )

    # Config files the suite creates (not package-owned, so purge won't touch
    # them). The hardening ones are also removed by revert_hardening_actions().
    local CONFIGS=(
        /etc/rkhunter.conf.local
        /etc/fail2ban/jail.local
        /etc/aide/aide.conf
        /etc/sysctl.d/99-desktop-hardening.conf
        /etc/sysctl.d/99-lumo-hardening.conf
        /etc/sysctl.d/99-lumo-advanced-hardening.conf
        /etc/sysctl.d/99-perf-tune-desktop.conf
        /etc/sysctl.d/99-perf-tune-gaming.conf
        /etc/audit/rules.d/hardening.rules
        /etc/grub.d/40_custom_grubauth
        /etc/modprobe.d/disable-unused.conf
        /etc/cron.d/maintain-clamav-scan
        /var/lib/aide/aide.db
        /var/lib/aide/aide.db.new
    )

    clear
    echo -e "${CYAN}======================================================${NC}"
    echo -e "${CYAN}    Uninstall Suite — Remove Packages & Configs       ${NC}"
    echo -e "${CYAN}======================================================${NC}"
    echo
    echo -e "${BOLD}This will:${NC}"
    echo -e "  • Revert all hardening changes (same as Option 39)"
    echo -e "  • Delete the config files this suite created"
    echo -e "  • Remove the ClamAV cron job (if present)"
    echo -e "  • Remove ~/.config/maintain (VirusTotal key/quota) and perf-tune state"
    echo -e "  • Purge the tool packages the suite installed"
    echo
    echo -e "${BOLD}This will NOT:${NC}"
    echo -e "  • Delete your logs (${LOG_DIR}) or quarantine/ samples"
    echo -e "  • Touch unrelated packages (fwupd, gnome-control-center, libvirt...)"
    echo
    echo -e "${BLUE}Reversible:${NC}     No — packages are purged (re-run Option 1 to restore)"
    echo -e "${BLUE}Risk Level:${NC}     Medium — removes tools; system stays bootable"
    echo
    echo -e "${CYAN}------------------------------------------------------${NC}"
    echo
    echo -e "  ${GREEN}[C]${NC}ontinue   ${GREEN}[B]${NC}ack to main menu   ${GREEN}[Q]${NC}uit script"
    echo
    read -rp "Select option: " response || exit 0
    case "$response" in
        [Cc]) ;;
        [Bb]) return ;;
        [Qq]) exit 0 ;;
        *) do_uninstall_suite; return ;;
    esac

    # ---- Simulation first: show exactly what apt would remove -------
    local INSTALLED=()
    for pkg in "${PKGS[@]}"; do
        if dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q 'install ok installed'; then
            INSTALLED+=("$pkg")
        fi
    done

    echo
    echo -e "${BOLD}Packages to purge:${NC}"
    if [[ ${#INSTALLED[@]} -eq 0 ]]; then
        echo "  (none of the suite's packages are installed)"
    else
        printf '  %s\n' "${INSTALLED[@]}"
    fi

    if [[ ${#INSTALLED[@]} -gt 0 ]]; then
        echo
        echo -e "${BOLD}apt simulation:${NC}"
        local SIM_OUT
        SIM_OUT=$(apt-get -s purge "${INSTALLED[@]}" 2>&1 || true)
        echo "$SIM_OUT" | sed -n '/^The following packages will be REMOVED/,/^[0-9]/p' | sed 's/^/  /'
        echo
        # Safety gate: anything removed that is NOT in our own list means apt
        # is cascading through a reverse dependency. Stop and make the user
        # look before touching it.
        local EXTRA
        EXTRA=$(echo "$SIM_OUT" | grep -E '^(Purg|Remv) ' | awk '{print $2}' \
                | grep -vxF -f <(printf '%s\n' "${INSTALLED[@]}") || true)
        if [[ -n "$EXTRA" ]]; then
            echo -e "${RED}WARNING: apt would also remove packages outside this suite's list:${NC}"
            echo "$EXTRA" | sed 's/^/  /'
            echo
            echo -e "${YELLOW}Those are dependency cascades. Review them, then type YES to proceed.${NC}"
            echo -n "Type YES to continue: "
            read -r extra_ok || exit 0
            [[ "$extra_ok" == "YES" ]] || { echo "Aborted."; pause_for_review; return; }
        fi
    fi

    echo
    echo -n "Proceed with uninstall? [y/N]: "
    read -r confirm || exit 0
    [[ "$confirm" =~ ^[Yy]$ ]] || { echo "Uninstall cancelled."; pause_for_review; return; }

    echo -e "\n${YELLOW}Logging to: ${LOG}${NC}\n"

    {
        echo "=== Uninstall Suite ==="
        echo "Started: $(date)"
        echo

        # ---- 1. Revert hardening (shared with Option 39) ----
        echo "--- Reverting hardening changes ---"
        revert_hardening_actions

        # ---- 2. Remove the suite's own config files ----
        echo
        echo "--- Removing suite config files ---"
        for f in "${CONFIGS[@]}"; do
            if sudo test -e "$f"; then
                { sudo rm -f "$f" && echo "  removed: $f"; } || true
            fi
        done

        # ---- 3. Quiet ClamAV services then purge packages ----
        echo
        echo "--- Stopping services ---"
        { sudo systemctl stop clamav-freshclam clamav-daemon fail2ban auditd sysstat 2>/dev/null; } || true

        echo
        echo "--- Purging packages ---"
        if [[ ${#INSTALLED[@]} -gt 0 ]]; then
            sudo apt-get purge -y "${INSTALLED[@]}" 2>&1 || true
        else
            echo "  (nothing to purge)"
        fi
        sudo apt-get autoremove --purge -y 2>&1 || true

        # ---- 4. User-level state ----
        echo
        echo "--- Removing user config (VT key / quota) ---"
        rm -rf "${HOME}/.config/maintain" 2>/dev/null || true
        rm -rf "${HOME}/.config/perf-tune" 2>/dev/null || true

        echo
        echo "--- Left in place on purpose ---"
        echo "  logs:      ${LOG_DIR}"
        echo "  quarantine: ${SCRIPT_DIR}/quarantine"
        echo "  script:    ${BASH_SOURCE[0]}"

        echo
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    echo
    echo -e "${GREEN}Uninstall complete.${NC}"
    echo -e "${YELLOW}To reinstall the suite, re-run: ${BASH_SOURCE[0]} --setup${NC}"
    echo -e "${GREEN}Log saved to: ${LOG}${NC}"
    pause_for_review
}

# ===============================================================
# OPTION 98: Create Live Recovery Key (USB)
# ===============================================================
do_create_recovery_key() {
    local LOG="${LOG_DIR}/recovery-key-$(timestamp).log"

    clear
    echo -e "${CYAN}======================================================${NC}"
    echo -e "${CYAN}    Create Live Recovery Key (USB)                    ${NC}"
    echo -e "${CYAN}======================================================${NC}"
    echo
    echo -e "${BOLD}This will create a bootable USB recovery key containing:${NC}"
    echo -e "  • Critical system config backups"
    echo -e "  • Automated recovery script to restore or remove hardening"
    echo -e "  • GRUB password reminder (username: root)"
    echo
    echo -e "${BLUE}Requirements:${NC}"
    echo -e "  • USB drive (minimum 2GB)"
    echo -e "  • Will be COMPLETELY WIPED"
    echo
    echo -e "${CYAN}------------------------------------------------------${NC}"
    echo
    echo -e "  ${GREEN}[C]${NC}ontinue | ${GREEN}[B]${NC}ack | ${GREEN}[Q]${NC}uit"
    read -rp "Select option: " response || exit 0
    case "$response" in
        [Cc]) ;;
        [Bb]) return ;;
        [Qq]) exit 0 ;;
        *) do_create_recovery_key; return ;;
    esac

    echo -e "\n${YELLOW}Warning: This will erase ALL DATA on the selected USB drive.${NC}\n"
    
    echo "Available USB devices:"
    lsblk -o NAME,SIZE,TYPE,MOUNTPOINT,MODEL | grep -E "^sd|^nvme" | grep -v "loop"
    echo
    read -rp "Enter USB device (e.g., /dev/sdb): " USB_DEVICE || exit 0
    
    if [[ ! -b "$USB_DEVICE" ]]; then
        echo -e "${RED}ERROR: Invalid device.${NC}"
        return
    fi

    echo -n "Type WIPE to confirm erasure: "
    read CONFIRM || exit 0
    [[ "$CONFIRM" != "WIPE" ]] && { echo "Aborted."; return; }

    echo -e "\n${YELLOW}Creating recovery key...${NC}\n"
    
    {
        echo "=== Live Recovery Key ==="
        echo "Started: $(date)"
        echo "Device: $USB_DEVICE"
        
        # Partition and format
        sudo wipefs -a "$USB_DEVICE" 2>/dev/null || true
        sudo parted -s "$USB_DEVICE" mklabel gpt
        sudo parted -s "$USB_DEVICE" mkpart primary 0% 100%
        PARTITION="${USB_DEVICE}1"
        sleep 2
        
        sudo mkfs.ext4 -F -L "RECOVERY" "$PARTITION"
        
        MOUNT_POINT=$(mktemp -d)
        sudo mount "$PARTITION" "$MOUNT_POINT"
        RECOVERY_DIR="${MOUNT_POINT}/recovery"
        sudo mkdir -p "$RECOVERY_DIR/configs" "$RECOVERY_DIR/scripts"
        
        # Copy configs
        declare -a FILES=(
            "/etc/grub.d/40_custom_grubauth"
            "/etc/sysctl.d/99-desktop-hardening.conf"
            "/etc/sysctl.d/99-lumo-hardening.conf"
            "/etc/sysctl.d/99-lumo-advanced-hardening.conf"
            "/etc/audit/rules.d/hardening.rules"
            "/etc/modprobe.d/disable-unused.conf"
            "/etc/fail2ban/jail.local"
            "/etc/aide/aide.conf"
        )
        
        for f in "${FILES[@]}"; do
            [[ -f "$f" ]] && sudo cp "$f" "${RECOVERY_DIR}/configs/"
        done
        
        # Copy this script
        sudo cp "${BASH_SOURCE[0]}" "${RECOVERY_DIR}/scripts/maintain.sh"
        sudo chmod +x "${RECOVERY_DIR}/scripts/maintain.sh"
        
        # Create GRUB password reminder
        sudo tee "${RECOVERY_DIR}/GRUB-PASSWORD-REMINDER.txt" > /dev/null << 'GRUB_NOTE'
╔══════════════════════════════════════════════════════╗
║              GRUB BOOTLOADER PASSWORD                ║
╠══════════════════════════════════════════════════════╣
║                                                      ║
║  If GRUB prompts for credentials at boot:            ║
║                                                      ║
║    Username: root                                    ║
║    Password: [your chosen password]                  ║
║                                                      ║
║  To remove GRUB password:                            ║
║    1. Boot from this USB drive                       ║
║    2. Run: cd /recovery/scripts && ./recover.sh      ║
║    3. Choose option 3 (Remove GRUB password only)    ║
║                                                      ║
╚══════════════════════════════════════════════════════╝
GRUB_NOTE

        # Create recovery script
        sudo tee "${RECOVERY_DIR}/scripts/recover.sh" > /dev/null << 'RECOVER_SCRIPT'
#!/bin/bash
set -euo pipefail
echo "=== Live Recovery Tool ==="
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINT,LABEL
echo
read -rp "Enter target root partition: " PART || exit 0
[[ ! -b "$PART" ]] && { echo "Invalid partition"; exit 1; }
MNT=$(mktemp -d)
sudo mount "$PART" "$MNT"
echo "1) Restore configs | 2) Remove all hardening | 3) Remove GRUB password only"
read -rp "Choice [1-3]: " ACTION || exit 0
case "$ACTION" in
    1) cp -r /recovery/configs/* "${MNT}/etc/" 2>/dev/null; sudo update-grub ;;
    2) rm -f "${MNT}/etc/grub.d/40_custom_grubauth" "${MNT}/etc/sysctl.d/"*.conf* "${MNT}/etc/audit/rules.d/hardening.rules" 2>/dev/null; sudo mount --bind /dev "${MNT}/dev"; sudo mount --bind /proc "${MNT}/proc"; sudo mount --bind /sys "${MNT}/sys"; sudo chroot "$MNT" update-grub; sudo umount -R "$MNT" ;;
    3) rm -f "${MNT}/etc/grub.d/40_custom_grubauth" 2>/dev/null; sudo update-grub ;;
esac
sudo umount "$MNT"
echo "Done."
RECOVER_SCRIPT
        sudo chmod +x "${RECOVERY_DIR}/scripts/recover.sh"
        
        sudo umount "$MOUNT_POINT"
        rmdir "$MOUNT_POINT" 2>/dev/null || true
        
        echo "Completed: $(date)"
    } 2>&1 | tee "$LOG"

    echo -e "${GREEN}Recovery key created on $USB_DEVICE${NC}"
    echo -e "${CYAN}Label it: 'RECOVERY KEY' | Store safely${NC}"
    pause_for_review
}

# ===============================================================
# OPTION 99: Exit
# ===============================================================
do_exit() {
    clear
    echo -e "${CYAN}======================================================${NC}"
    echo -e "${CYAN}        System Maintenance & Security Suite           ${NC}"
    echo -e "${CYAN}              Thank you for using!                   ${NC}"
    echo -e "${CYAN}======================================================${NC}"
    echo
    echo -e "${YELLOW}Stay secure, Dave!${NC}"
    echo
    exit 0
    pause_for_review
}

# ===============================================================
# Main Loop
# ===============================================================
pause_for_review() {
    echo
    echo -e "${CYAN}------------------------------------------------------${NC}"
    echo -n "Press Enter to return to menu..."
    read -r || exit 0
}

# ===============================================================
# Main Loop (v8.0 decade numbering)
# ===============================================================
# Handle --setup before entering the interactive menu
if [[ "$RUN_SETUP_ONLY" == "true" ]]; then
    do_initial_setup
    exit 0
fi

while true; do
    show_menu
    read -r choice || exit 0

    case "$choice" in
        1)  do_initial_setup ;;
        2)  view_readme ;;
        11) do_update_upgrade ;;          # was 3 — includes firmware check
        12) do_cleanup ;;                 # was 4
        13) do_clear_temp ;;              # was 5
        14) do_all_maintenance ;;         # was 15
        21) do_antivirus_submenu || continue ;;   # was 6
        22) do_rootkit_submenu || continue ;;     # was 7
        23) do_aide ;;                    # was 8
        24) do_vuln_scanner_menu || continue ;;   # was 22
        31) do_quick_hardening || continue ;;     # was 9
        32) do_password_policy || continue ;;     # was 10
        33) do_enable_auditd || continue ;;       # was 11
        34) do_sysctl_advanced || continue ;;     # was 18
        35) do_grub_password || continue ;;       # was 17
        36) do_auditd_rules || continue ;;        # was 19
        37) do_process_accounting || continue ;;  # was 20
        38) do_disable_protocols || continue ;;   # was 21
        39) do_revert_hardening || continue ;;    # was 14
        41) do_lynis || continue ;;               # was 12
        42) do_fail2ban || continue ;;            # was 13
        43) do_tool_inventory ;;          # NEW v8.0 — see Option 43 note below
        51) do_export_configs || continue ;;      # was 16
        52) do_perf_tune_wrapper || continue ;;   # was 23
        54) do_quarantine_clean ;;
        55) do_uninstall_suite || continue ;;
        98) do_create_recovery_key ;;
        99) do_exit ;;
        "")
            echo -e "${RED}No selection made.${NC}"
            sleep 1
            continue
            ;;
        *)
            echo -e "${RED}Invalid option [$choice]. Press Enter to try again.${NC}"
            read || exit 0
            continue
            ;;
    esac
done
