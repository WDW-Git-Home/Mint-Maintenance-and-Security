# Changelog — maintain.sh

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [8.0] — 2026-12-22

### Changed
- Renumbered the whole menu to a decade layout: SETUP 1-9, MAINTENANCE 11-19,
  SCANS & INTEGRITY 21-29, HARDENING 31-39, AUDIT & STATUS 41-49,
  UTILITIES 51-59, 98 Recovery, 99 Exit
- Submenus renumbered to match: antivirus 6a-6i -> 21a-21i,
  rootkit 7a-7c -> 22a-22c, vulnerability 22a-e -> 24a-24e
- Fixed the rootkit submenu B-key returning a scan instead of Back
- Script file renamed maintain-v7.sh -> maintain.sh (version no longer in name)
- AIDE baseline is now system-only (was 271 MB of home-directory churn,
  1.2 MB after: /home no longer baselined; ClamAV covers home content)
- AIDE check verdicts are exit-code-aware: a killed or incomplete scan can no
  longer report "System matches baseline"
- Firmware check treats fwupd's <24h "already fresh" skip as healthy, not a failure
- Vulnerability counts unified via apt-get -s simulation (grep -ci security was
  counting the script's own headers and was blind to Mint's update pockets)
- .gitignore: quarantine/ ignored (malware samples + absolute machine paths)

### Added
- Option 55: Uninstall Suite — reverts hardening, removes the suite's config
  files, purges the packages it installed (simulates first and stops if apt
  would remove anything outside the suite's list), clears
  ~/.config/maintain and ~/.config/perf-tune. Logs and quarantine/ remain
- Hardening revert steps factored into revert_hardening_actions(), shared
  by Option 39 and Option 55
- Option 43: Tool & State Inventory — name/version/status of every tool the
  suite uses, honest MISSING rows, log to logs/tool-inventory-*.log
- Option 54: Quarantine & Clean ClamAV Findings
- CLAIM gating check before PACE enrollment in the AIDE-adjacent checklist flow

### Fixed
- All scan/cleanup exits are now non-fatal: clamscan exit 1 (virus found),
  rkhunter warnings, chkrootkit, lynis, aide --update, apt/ journalctl
  chain, tmpreaper, thumbnail rm, sudo rm cleanup paths
- Pipelines and command substitutions no longer kill the script on SIGPIPE
  (head) or no-match exits (ls, grep): ls -t|head -1, grep|head -1, |head caps
- Ctrl-D at any prompt exits cleanly (42 read sites) instead of tripping
  the ERR trap with "Command failed at line X"
- Option 13 (Clear Temp Files) no longer exits the script: find on root-owned
  /tmp entries returned 1 under set -euo pipefail
- AIDE: sudo-aware DB detection (700 root-only /var/lib/aide was invisible to
  the non-root test, causing a false "First run" on every run)
- Option 43 no longer dies on fail2ban-client's root-only version check
- grep -c || echo 0 double-zero arithmetic crash in the AIDE report
- Console "menu layout" in README.md is now generated from the real menu
- rkhunter local overrides now land in /etc/rkhunter.conf.local (read
  automatically) instead of an rkhunter.conf.d/ directory plus an INCLUDE=
  line that rkhunter 1.4.6 does not understand
- Dropped invalid rkhunter options (ACCOUNT_WHITELIST, GROUP_WHITELIST,
  MAIL-TO) and set MIRRORS_MODE=0 / UPDATE_MIRRORS=1 so --update no
  longer fails with "no required mirrors in mirrors.dat"
- rkhunter scans write full detail to a separate *-full-*.log instead of
  sharing (and truncating) the same path tee is writing the summary to
  (22a/22b)

### Security
- AIDE database excluded /home churn: 271 MB -> 1.2 MB, init 60+ min -> 2 s
- Firmware metadata freshness now reported honestly (no crying wolf)
- Timeout escalation: timeout -k 60 everywhere so SIGTERM-trapping tools
  (aide) get SIGKILL instead of orphaning

---

## [7.7] — 2026-07-xx

### Added
- Vulnerability Scanner module (Option 22) with submenu:
  - Full vulnerability scan (22a)
  - High/Critical CVE filter (22b)
  - Security updates listing (22c)
  - Vulnerability report generation (22d)
  - Prerequisites installation/check (22e)
- Performance Gear Shift launcher (Option 23) — integrates `perf-tune.sh`
- VirusTotal upload quota tracking (daily limit enforcement)
- Extended README documentation with usage examples
- Man-page style documentation (`maintain.8`)
- Comprehensive troubleshooting guide

### Changed
- Renamed Option 6 menu entries for clarity (6a-6i)
- Improved AIDE database recovery logic (handles `.gz` variants)
- Enhanced GRUB password lockout warnings with recovery instructions
- Updated rkhunter whitelists for LibreOffice and GNOME terminal
- Refactored `get_ubuntu_suite()` for better Linux Mint codename mapping

### Fixed
- Temp file cleanup now excludes `/tmp/.mount_*` (prevents Joplin FUSE mount errors)
- AIDE init timeout handling with descriptive error messages
- ClamAV deep scan log file path consistency
- Option 15 (Run All Maintenance) logging aggregation
- Syntax error in `do_revert_hardening()` sysctl removal

### Security
- AIDE config excludes ephemeral network mounts to prevent hangs
- VT API key storage enforces `0600` permissions
- VirusTotal uploads enforce daily quota limit (4/day free tier)
- GRUB password uses PBKDF2 hashing (strong encryption)

### Known Issues
- `apt-check` may return empty on Mint without ubuntu-advantage-tools installed
- AIDE still reports permission denied on active AppImage mounts (excluded post-scan)
- VirusTwo free tier rate limits: 4 uploads/day, ~4 queries/min

---

## [7.6] — 2026-06-xx

### Added
- Live Recovery Key creation (Option 98)
- Automated backup restore script (`restore-configs.sh`)
- GRUB bootloader password protection (Option 17)
- Advanced sysctl hardening with VM compatibility (Option 18)
- Auditd rules configuration (Option 19)
- Process accounting via sysstat (Option 20)
- Unused protocol disabling (Option 21)

### Changed
- Consolidated all security scans into single monolithic script
- Moved logs to `./logs/` relative to script location
- Standardized confirmation dialogs across all modules

### Fixed
- Fail2Ban SSH jail configuration persistence
- tmpreaper protection for X11 socket files
- Lynis score extraction after audit

---

## [7.5] — 2026-05-xx

### Added
- Initial script framework
- Option 1 initial setup bootstrap
- ClamAV integration (deep and quick scans)
- Rootkit detection (rkhunter + chkrootkit)
- AIDE file integrity monitoring
- Lynis security audit integration
- Fail2Ban SSH brute-force protection

### Changed
- Split antivirus into submenu (6a-6d)
- Improved logging to separate timestamped files

---

## [1.0] — 2024-xx-xx

### Added
- Initial release concept (separate scripts for each task)

---

## Version Legend

| Major.Minor | Type | Description |
|-------------|------|-------------|
| **7.x** | Feature releases | New modules, major enhancements |
| **7.0.x** | Patch releases | Bug fixes, security patches |

---

## Authors & Contributors

- **Dave Wells** — Lead developer, St. Louis, MO
- **Contributors** — None yet (open to PRs)

---

## License

Free software under GPL. NO WARRANTY. Use at your own risk.