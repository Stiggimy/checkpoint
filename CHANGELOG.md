# Changelog

All notable changes to Checkpoint will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Planned
- **Desktop Companion GUI**: Standalone graphical dashboard for visual snapshot management and one-click system rollbacks.

## [0.15.0] — 2026-12-20

### Added
- **Full CLI Localization (`gettext`, English & Italian)**: Added GNU `gettext` localization across all CLI output, help text, prompts, and interactive FZF menus and wizards with graceful English fallback when `gettext` or a requested catalog is unavailable. Machine-readable `--porcelain` output and `[KEEP]` markers remain invariant. Select a language temporarily with `-L, --lang <code|auto>` (or `CHECKPOINT_LANG`), persistently via `UI_LANG` in `config` or **Interface Language** in `checkpoint config`, or automatically from the system locale. Ships with complete English (`en`) and Italian (`it`) catalogs.

### Changed
- **Faster Startup & Interactive Menu Performance**: Preloads compiled `.mo` translations into an in-memory cache (`$XDG_CACHE_HOME/checkpoint/i18n/`) to avoid per-string `gettext` subprocess forks, uses zero-fork CLI help wrapping, and caches `checkpoint config` preview panes for faster FZF navigation.
- **Refined Terminal Layout, Spacing & Copy**: Standardized section headings, visual dividers, and paragraph spacing across CLI output and interactive menus, and proofread English and Italian wording throughout for clearer, more natural descriptions and prompts.

### Fixed
- **FZF Menu Preview Descriptions**: Fixed quoted FZF placeholders in `checkpoint config`, backend, and profile menus so right-hand preview panes reliably display option descriptions and configuration details.
- **Localized Formatting Safety**: Hardened localized `printf` formatting against leading dashes (`--`) in translated strings so banners and section headers render cleanly without option-parsing errors.

## [0.14.1] — 2026-12-04

### Fixed
- **Safe Single-Backend & Profile `--dry-run`, Target Readiness Hints, and Non-Interactive Sudo Guards**: Fixed single-backend `checkpoint --dry-run` so it previews without creating, deleting, or cleaning up real snapshots; expanded target `INSTANCE_VARS` and `TARGET_MOUNT` in profile dry-run commands; added declarative `PROBE_FAIL_HINT` setup tips (`snapper`, `timeshift-btrfs`, `timeshift-rsync`); reported `CHECKPOINT_GROUP_STATUS="partial"` when optional targets are unready; skipped unready targets cleanly before paired pre-ID warnings or snapshot listings; validated profiles immediately on `checkpoint profile use`; guarded non-interactive `sudo` listing calls during `--dry-run`; and documented `--dry-run` (`-n`) for single-backend and profile workflows across `README.md` and `checkpoint.1`.

## [0.14.0] — 2026-12-04

### Added
- **Express & Comprehensive Backend/Profile Wizards + Draft Recovery**: Rebuilt `checkpoint backend` and `checkpoint profile` creation wizards with an **Express** setup mode (auto-inferring required binaries and matching catalog defaults from your snapshot command, or cloning profile templates in one step) alongside a **Comprehensive** walkthrough with plain-language guides, copy-paste examples, and safe premature-exit prompts (`[C] Continue`, `[S] Save partial draft` in `$XDG_STATE_HOME/checkpoint/drafts/`, or `[D] Discard`).
- **Declarative Multi-Target Snapshot Profiles & Workflow Orchestration**: Added `profiles.d/*.conf` profiles and `catalog/profiles/root-and-home.conf`, allowing users to compose multiple backend instances (e.g. `root` + `home` Snapper configs) or mixed drivers with per-target `VARS`, pre/post hooks, `stop`/`continue` failure policies, `-n, --dry-run` previews, group manifests in `$XDG_STATE_HOME/checkpoint/manifests/` (tracking per-target `pre`->`post` pairs), group-aware cleanup & `[KEEP]` protection, `-rc, --reconcile` (`-pm, --prune-manifests`), and explicit per-target `-rs, --restore` (`-tg, --target`) guards so personal data is never silently rolled back.
- **XDG Directory Overrides & One-Time Legacy Migration**: Added `lib/xdg.sh` with `CHECKPOINT_CATALOG_DIR` support, automatic one-time migration from legacy `~/.config/checkpoint`, `~/.local/share/checkpoint`, `~/.local/lib/checkpoint`, and `~/.cache/checkpoint` paths (without overwriting existing destinations), and shortened config path headers in `checkpoint config`.

### Fixed
- **Atomic Config Saves & CRLF-Safe Parsing**: Configuration writes now use a temporary file and atomic rename, and config/backend `.conf` parsing strips trailing carriage returns.
- **`NO_COLOR` Support**: Setting `NO_COLOR` now disables ANSI colors consistently across Checkpoint output, `install.sh`, changelog formatting, and attention banners without altering saved `USE_COLOR` preferences.

## [0.13.1] — 2026-11-23

### Added
- **Complete Short-Flag Parity**: Added short flag counterparts for every remaining CLI option and subcommand flag (`-r` for `--repair`, `-bk` for `--backend`, `-t` for `--type`, `-pi` for `--pre-id`, `-p` for `--porcelain`, `-L`/`-C`/`-u`/`-a` for changelog selectors, and `-p`/`-k`/`-n` for `uninstall`).

### Changed
- **Clearer README Examples**: Reorganized README documentation for plain-language clarity, pairing readable long flags with short shortcuts in Quick Start examples.

## [0.13.0] — 2026-11-23

### Added
- **Smart Stalled-Operation Timeout & Watchdog Supervisor (`STALL_TIMEOUT`)**: Added output activity watchdog monitoring to snapshot creation and deletion operations. If a snapshot command hangs (e.g. subvolume locks or unhandled driver freezes) with no output produced for the configured duration (`STALL_TIMEOUT`), Checkpoint alerts the user with an audible bell and provides an interactive prompt: `[W]ait` (extend timeout), `[T]erminate` (cleanly kill process tree and open retry/edit escalation menu), or `[A]bort`.
- **Watchdog Configuration Setting**: Added interactive configuration for `STALL_TIMEOUT` in `checkpoint config` under Error Handling.
- **Standalone Zero-Dependency Public Installer (`bootstrap.sh`) & Tarball Self-Update**: Added a one-line standalone public installer and self-update path that require only `bash`, `tar`, and `curl` or `wget` (no `git` or `gh` needed), while preserving Git-based fast-forward updates for `.git` checkouts. Supports fresh installation into XDG data directories, dangling symlink recovery, and safe repair of interrupted installs.
- **Clean Uninstaller (`uninstall.sh` / `checkpoint uninstall`)**: Added a dedicated per-user uninstaller supporting `--dry-run`, `--keep-config`, `--purge`, and `-y`/`--yes`, while preserving existing Snapper/Timeshift snapshots and custom backend recipes by default.
- **Self-Update Locking, Auto-Repair & `--repair`**: Added `flock` concurrency locking to self-update and background checks, automatic detection and repair of missing symlinks or man pages, diverged-branch recovery guidance, and an explicit `checkpoint self-update --repair` flag.
- **XDG-Aware Installer & Zsh PATH Setup**: Updated `install.sh` and `checkpoint` entrypoint to honor `XDG_DATA_HOME`, `XDG_CONFIG_HOME`, and `CHECKPOINT_DATA_DIR`, back up real files before symlinking, and configure `~/.local/bin` in `~/.zshrc` as well as `~/.bashrc`.

### Fixed
- **Incomplete Self-Update Installation Recovery**: Remember a failed installation after a successful Git pull and retry it on the next self-update, instead of incorrectly treating the update as complete.
- **Self-Update Cancellation and Local Work Protection**: Ctrl+C stops Git and its helper processes promptly. Self-update refuses detached HEADs, missing origin, and invalid Git checkouts before pulling; failures retain their exit status. Interactive runs offer automatic stashing when uncommitted tracked changes exist, while non-interactive runs refuse safely.
- **Self-Update Connectivity and Authentication Errors**: Public HTTPS installations automatically bypass local credential helpers so stalled helpers (such as GitHub CLI) cannot block updates; private checkouts retain configured HTTPS/SSH authentication with clear recovery guidance and bounded timeouts.
- **Self-Update Source Preservation**: Self-update keeps the configured origin unchanged and shows the source checkout and origin branch before pulling.

## [0.12.1] — 2026-11-03

### Fixed
- **Changelog Browser Preview Pane**: Resolved an issue where release notes failed to render in the right-hand preview pane of the interactive release notes browser (`checkpoint changelog` and configuration menu) due to literal single-quote wrapping in AWK target variable passing.

## [0.12.0] — 2026-11-03

### Added
- **Interactive Command Editor on Retry (`[E]dit`)**: Added an `[E]dit` option to the failure escalation prompt (`[R]etry | [E]dit | [S]kip | [A]bort`), pre-populating an interactive Readline prompt with the failing snapshot command so users can customize flags on the fly before retrying.
- **Arch Linux Packaging (`PKGBUILD`)**: Added VCS `PKGBUILD`, `.SRCINFO`, and `checkpoint-git.install` for system-wide Arch Linux installation (`makepkg -si`) in lockstep with Advance.

## [0.11.5] — 2026-11-02

### Fixed
- **Snapper D-Bus Lock Contention**: Added `--no-dbus` to the official Snapper driver recipe (`CREATE_CMD`, `LIST_CMD`, and `DELETE_CMD`), operating directly via the library/filesystem layer. This resolves `Config is in use` errors during post-update snapshot deletion and avoids background comparison latency.

## [0.11.4] — 2026-10-27

### Fixed
- **Snapper Cleanup in UTF-8 Locales**: Fixed empty snapshot lists and skipped cleanup caused by Unicode table separators. Snapshot descriptions containing `|` now retain their full text, including `[KEEP]` protection tags.

## [0.11.2] — 2026-10-24

### Fixed
- **Backend Selection Parser**: Resolved an issue in the interactive backend manager where unselected items had leading spaces causing field splitting to select an em-dash (`—`) instead of the chosen backend ID.
- **Backend Configuration Persistence**: Added immediate configuration saving (`save_config`) when activating backends in the backend manager (`checkpoint backend` or via settings), preventing changes from being discarded on exit.
- **Snapper Probe Privilege Independence**: Relaxed Snapper's `PROBE_ACTIVE_CMD` to check `/etc/snapper/configs/root` existence without requiring active sudo authentication, allowing Snapper to be properly detected as Available in unprivileged configuration menus and `auto` mode.
- **Catalog Symlink Auto-Resolution**: Prevented enrolled catalog symlinks in `~/.config/checkpoint/backends.d/` from shadowing higher-priority catalog backends during automatic driver resolution.

## [0.11.1] — 2026-10-23

### Added
- **Official Licensing (GNU GPLv3)**: Formally licensed the project under the GNU General Public License v3.0, adding official `LICENSE` file, and standard GNU copyright & warranty disclaimer notices to `--version` and source headers.
- **Dynamic CLI Help Layout Engine**: Implemented `print_help_entry` to dynamically calculate column spacing, wrap long option descriptions to terminal width, and align continuation lines.

### Fixed
- **CLI Help Formatting**: Replaced manual column padding in `checkpoint -h` with dynamic formatting that adapts to terminal width and emoji display settings.

## [0.11.0] — 2026-10-23

### Added
- **Interactive Custom Backend Wizard**: Added guided step-by-step setup (`checkpoint backend` or via `checkpoint config`) with both *Guided Walkthrough* and *Quick Setup*, smart binary inference (`REQUIRES_CMD`), storage format selection, listing/deletion configuration, and full Review & Edit screen.
- **Backend Driver Management Subsystem**: Added interactive management for snapshot backends, allowing switching active drivers, duplicating official catalog backends to custom recipes in `~/.config/checkpoint/backends.d/`, and in-place editing or deletion.

## [0.10.1] — 2026-10-23

### Fixed
- **CLI Help Menu Alignment**: Added dedicated `General:` section and aligned modifier and general option descriptions in `checkpoint -h` for uniform terminal presentation.

## [0.10.0] — 2026-10-23

### Added
- **Smart Self-Update Detector**: Added an asynchronous, non-blocking background update detector that queries upstream git tracking branches with a 6-hour cache, atomic cache storage, and customizable response behavior via `SELF_UPDATE_CHECK` (`prompt`, `notify`, `auto`, `off`).
- **Interactive Self-Update Prompt**: Added interactive prompt (`[Y/n/a/d]`) when new updates are detected, with one-touch immediate update and transparent re-execution of the original command, version skipping, and automatic mode switching.
- **Self-Update Preferences Hub**: Added dedicated `Self-Update Check` selector in `checkpoint config` (under *Error Handling*) with live mode previews and real-time FZF selector.
- **Self-Update Command Expansion (`selfupdate`, `-U`)**: Added `selfupdate` alongside `self-update`, along with `-U`, `--self-update`, and `--selfupdate` CLI flags for quick updates across option parsing, help text, man pages, and documentation.

## [0.9.35] — 2026-10-23

### Added
- **Backend Readiness Prober (`checkpoint check` / `-ch`)**: Added `check` subcommand and `-ch` / `--check` flags for instant pre-flight verification of snapshot backend readiness and CLI/porcelain IPC status.
- **Changelog Short Flag (`-c`)**: Added `-c` short flag for `--changelog` across CLI option parsing, help text, and documentation for quick access to formatted release notes and the interactive FZF browser.
- **XDG Base Directory Support**: Paths now respect `XDG_CONFIG_HOME` and `XDG_DATA_HOME` with declarative fallback.
- **Automatic `fzf` Dependency Installation**: Automatically installs `fzf` during `install.sh` and upon opening interactive menus (`checkpoint config`, `checkpoint -d`) using catalog package manager templates or official release fallback.
- **In-App Changelog Browser & Release Notes**: Added `checkpoint changelog` subcommand, `--changelog` flag, interactive FZF release notes browser in `checkpoint config`, and automatic "What's New" highlights after `checkpoint self-update`.

### Changed
- **FZF Menu & Preview Performance**: Cached static changelog preview buffers in `checkpoint config` and replaced full script re-invocations in the interactive changelog browser with direct `awk` section rendering.
- **Packaged Install Guard & Fast-Forward Self-Update**: `checkpoint self-update` now detects system-wide package installations, enforces `--ff-only` pulls, and aligns legacy repository remote URLs automatically.

### Fixed
- **Headless & WSL Notification Fallback**: Silenced stderr output from `notify-send` when the desktop DBus notification daemon is unavailable.

## [0.9.34] — 2026-10-21

### Added
- **Declarative Backend Catalog Engine**: Migrated snapshot backend drivers and detection rules to declarative catalog configuration files (`catalog/backends/*.conf`).
- **Tabular Snapshot Listing**: Added `checkpoint -l` / `--list` providing clean, formatted tabular summaries of snapshot IDs, dates, and descriptions.
- **Targeted Deletion Browser**: Added `checkpoint -d` interactive deletion browser and pattern matching for single and batch snapshot removals.
- **In-App Changelog Browser**: Added `checkpoint changelog` subcommand, `--changelog` flag, and interactive version browser in `checkpoint config`.

### Changed
- **Direct Terminal Input Handling**: Streamlined privilege escalation handling so interactive password input displays cleanly without terminal deadlocks or output buffering delays.
- **Hardened Self-Update Engine**: Explicitly pulls the current upstream tracking branch and cleanly aborts if network or pull errors occur.
- **Porcelain IPC Output Quoting**: Escaped quotes within porcelain machine-readable messages to guarantee strict key-value parsing contracts for caller applications.

### Fixed
- **Version-Aware Snapshot Pruning**: Switched snapshot age sorting to numerical version sorting (`sort -V -r`), ensuring snapshot IDs with multi-digit numbers are pruned in strict chronological order without data loss.
- **Settings Menu Escape Handling**: Fixed case-sensitivity matching in the interactive settings menu so pressing ESC exits reliably without looping.
- **Snapshot ANSI Output Formatting**: Resolved variable expansion in snapshot deletion lists, ensuring color highlights render correctly in terminal dialogs.

## [0.9.33] — 2026-10-20

### Added
- **Cross-Platform Shipping Support**: Integrated with native `ship.ps1` and `ship.sh` pipelines for lockstep version bumping and pre-flight validation.

## [0.9.25] — 2026-10-20

### Added
- **Unified Snapshot Backend Configuration**: Consolidated backend selection and snapshot device options in configuration files.
- **Dynamic Snapshot Retention Limits**: Supported configurable keep limits with runtime overrides via `-k` / `--keep`.

## [0.9.1] — 2026-10-15

### Added
- **Modular Multi-File Architecture**: Decomposed snapshot operations into modular libraries (`backend.sh`, `snapshot.sh`, `menu.sh`, `core.sh`, `config.sh`).
- **Paired Transactional Snapshots**: Supported `--type single|pre|post` and `--pre-id` linking for coordinated safety snapshots with Advance.
- **Multi-Backend Support**: Added drivers for Snapper BTRFS, Timeshift BTRFS, and Timeshift RSYNC backends.
