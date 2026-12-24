# maintain.sh v8.0 — System Maintenance & Security Suite

**Author:** Dave Wells  
**Launch Date:** July 2026  
**Compatibility:** Debian/Ubuntu-based Linux (tested on Linux Mint 22.3 "Zena")  
**License:** GPL — Free software, NO WARRANTY. Use at your own risk.

---

## Quick Start

```bash
# Bootstrap on new machine (installs all tools)
./maintain.sh --setup

# Interactive menu
./maintain.sh
```

## Recommended Usage Cadence

| Frequency  | Actions                                              | Menu Options    |
|------------|------------------------------------------------------|-----------------|
| Weekly     | Update, cleanup, temp clear, ClamAV No-PUA, rkhunter | 11, 12, 13, 21b, 22a |
| Monthly    | Full security audit, AIDE check                     | 41, 23          |
| Quarterly  | Vulnerability scan, config export backup             | 24a, 51         |
| As needed  | Hardening changes, recovery key creation              | 31-39, 98       |

---

## Menu Layout Overview

### SETUP (1-9)

| Option | Description                                                              |
|--------|--------------------------------------------------------------------------|
| 1      | Initial Setup & Configuration Bootstrap (clamav, rkhunter, chkrootkit, aide, lynis, fail2ban, tmpreaper) |
| 2      | View README (Installation & Config Guide)                                 |

### MAINTENANCE (11-19)

| Option | Description                                                              |
|--------|--------------------------------------------------------------------------|
| 11     | System Update & Upgrade (`apt full-upgrade`, includes firmware check)   |
| 12     | System Cleanup (`apt autoclean`, `autoremove`, journal vacuum)           |
| 13     | Clear Temp Files (protects FUSE mounts like Joplin AppImage)             |
| 14     | Run All Maintenance (weekly automation)                                  |

### SCANS & INTEGRITY (21-29)

| Option | Description                                      |
|--------|--------------------------------------------------|
| 21     | Antivirus Scan & VirusTotal (submenu: 21a-21i)   |
| 22     | Rootkit Detection (submenu: 22a-22c)             |
| 23     | File Integrity Check (AIDE)                      |
| 24     | Vulnerability Scanner (debsecan, submenu: 24a-24e) |

#### Antivirus Submenu (Option 21)

| Option | Description                                                                |
|--------|----------------------------------------------------------------------------|
| 21a    | ClamAV Deep Scan (Full System + PUA)                                       |
| 21b    | ClamAV Deep Scan (Full System - No PUA) - **Recommended for regular use**   |
| 21c    | ClamAV Quick Scan (Home Directory)                                         |
| 21d    | Update ClamAV Database Only                                                |
| 21e    | Create Scheduled Scan (cron job)                                           |
| 21f    | Remove Scheduled Scan (cron job)                                           |
| 21g    | Query Flagged Files in VirusTotal (hash lookup only)                      |
| 21h    | Update VirusTotal API Key                                                  |
| 21i    | Upload Unknown Files to VirusTotal (4/day free tier limit)                |

#### Rootkit Detection Submenu (Option 22)

| Option | Description                              |
|--------|------------------------------------------|
| 22a    | Rootkit Hunter - Scan Only               |
| 22b    | Rootkit Hunter - Update Baseline + Scan  |
| 22c    | Chkrootkit Scan                          |

#### Vulnerability Scanner Submenu (Option 24)

| Option | Description                                |
|--------|--------------------------------------------|
| 24a    | Full Vulnerability Scan                    |
| 24b    | Show Only High/Critical CVEs               |
| 24c    | List Packages with Security Updates        |
| 24d    | Generate Vulnerability Report              |
| 24e    | Install/Update debsecan                    |

### HARDENING (31-39)

| Option | Description                                          | Score Gain  |
|--------|------------------------------------------------------|-------------|
| 31     | Quick Hardening (Lynis recommendations)               | +10-15 pts  |
| 32     | Password Policy & PAM                                 | +2-3 pts    |
| 33     | Enable Audit Logging (auditd)                         | +2-3 pts    |
| 34     | Advanced Sysctl Hardening (VM-Compatible)             | +2-3 pts    |
| 35     | GRUB Bootloader Password Protection                   | +1 pt       |
| 36     | Auditd Rules Configuration                            | +1 pt       |
| 37     | Process Accounting (sysstat)                          | +1 pt       |
| 38     | Disable Unused Protocols (dccp, sctp, rds, tipc)      | +1 pt       |
| 39     | Revert All Hardening Changes                          | —           |

**Total Potential Hardening:** +21-27 points

### AUDIT & STATUS (41-49)

| Option | Description                                    |
|--------|------------------------------------------------|
| 41     | Security Audit (Lynis with score extraction)   |
| 42     | Fail2Ban Status                                |
| 43     | Tool & State Inventory                         |

### UTILITIES (51-59)

| Option | Description                               |
|--------|-------------------------------------------|
| 51     | Export Configuration Backup (tarball)     |
| 52     | Performance Gear Shift (`perf-tune.sh`)   |
| 54     | Quarantine & Clean ClamAV Findings        |
| 55     | Uninstall Suite (remove packages & configs) |

### RECOVERY

| Option | Description                              |
|--------|------------------------------------------|
| 98     | Create Live Recovery Key (bootable USB)  |

### EXIT

| Option | Description                        |
|--------|------------------------------------|
| 99     | Exit (always last, never changes)  |

---

## Configuration Files Managed

| Path                                              | Purpose                                    |
|---------------------------------------------------|--------------------------------------------|
| `/etc/rkhunter.conf.local`                        | rkhunter whitelists (false positive reduction) |
| `/etc/fail2ban/jail.local`                        | SSH brute-force protection                  |
| `/etc/aide/aide.conf`                              | File integrity monitoring rules             |
| `/var/lib/aide/aide.db`                            | AIDE baseline database                      |
| `/etc/sysctl.d/99-desktop-hardening.conf`          | Kernel hardening (basic)                    |
| `/etc/sysctl.d/99-lumo-hardening.conf`             | Kernel hardening (manual/advanced)          |
| `/etc/sysctl.d/99-lumo-advanced-hardening.conf`     | Kernel hardening (VM-compatible)            |
| `/etc/login.defs`                                  | UMASK, password aging                       |
| `/etc/pam.d/common-password`                       | PAM password quality                        |
| `/etc/issue`                                       | Login banner                                |
| `/etc/issue.net`                                   | Network login banner                        |
| `/etc/grub.d/40_custom_grubauth`                    | GRUB bootloader password                    |
| `/etc/audit/rules.d/hardening.rules`               | Audit monitoring rules                      |
| `/etc/modprobe.d/disable-unused.conf`              | Disabled network protocols                  |
| `/etc/cups/cupsd.conf`                              | CUPS permissions                            |
| `~/.config/maintain/vt-api.conf`                    | VirusTotal API key (perms 0600)             |

---

## Hardening Score Impact (Lynis)

| Score Range | Rating          |
|-------------|-----------------|
| 70-85       | Good            |
| 85+         | Excellent       |
| < 70        | Needs hardening |

---

## GRUB Password Protection

Option 35 sets a GRUB bootloader password.

| Item     | Value                                                                  |
|----------|------------------------------------------------------------------------|
| Username | `root`                                                                 |
| Password | chosen during setup                                                    |
| Config   | `/etc/grub.d/40_custom_grubauth`                                      |
| Recovery | Boot from Recovery Key (Option 98), run `recover.sh`, option 3        |

> ⚠️ **Without the GRUB password, you cannot:** modify boot parameters, boot into recovery mode, or change boot order in GRUB.
>
> **Recommendation:** Create a Recovery Key (Option 98) immediately after setting GRUB password.

---

## Recovery Key (Option 98)

Creates a bootable USB recovery drive containing:

- Critical system config backups
- Automated recovery script (`recover.sh`)
- GRUB password reminder file (`GRUB-PASSWORD-REMINDER.txt`)
- Copy of `maintain.sh`

**Use when:**

- System won't boot
- GRUB password is lost
- Need to restore configs from another system

---

## Backup & Restore

### Backup (Option 51)

```bash
# Creates tarball in script directory
./maintain.sh  # select Option 51
# Output: config-backup-YYYYMMDD-HHMMSS.tar.gz
```

### Restore

```bash
tar xzf config-backup-YYYYMMDD-HHMMSS.tar.gz -C /target/root
cd extracted-configs
sudo ./restore-configs.sh
# Post-restore:
sudo sysctl --system && sudo update-grub
```

---

## Logs

All operations log to `./logs/` with timestamped filenames:

```
logs/
├── initial-setup-20260801-143022.log
├── apt-update-20260801-143500.log
├── clamav-deep-scan-20260801-150000.log
├── rkhunter-scan-20260801-160000.log
├── lynis-audit-20260801-170000.log
└── ...
```

---

## Safety Notes

| Feature              | Note                                                                  |
|----------------------|-----------------------------------------------------------------------|
| AIDE Initialization  | First-run baseline may take 3-10 minutes                               |
| VirusTotal Free Tier | 4 file submissions/day, ~4 queries/minute, 15s delay enforced         |
| GRUB Password        | Cannot be removed without Option 39 or USB Recovery Key               |
| AIDE Exclusions      | `/tmp/.mount_*`, `/var/log`, `/run`, `/dev`, `/proc`, `/sys`, `/mnt`, `/media` |

---

*Stay Secure — Stay Informed*  
Built with care by Dave Wells, July 2026
