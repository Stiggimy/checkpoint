#!/usr/bin/env bash
# ==============================================================================
# Checkpoint Module: Snapshot Engine & CLI Dispatcher
# ==============================================================================

ensure_menu_loaded() {
    if ! declare -f manage_config >/dev/null 2>&1; then
        if [[ -f "$LIB_DIR/menu.sh" ]]; then
            source "$LIB_DIR/menu.sh"
        else
            ui_error "$(tf "Menu library not found at %s" "$LIB_DIR/menu.sh")"
            exit 1
        fi
    fi
}

_self_update_tarball() {
    local force_repair="${1:-false}"
    if ! command -v tar >/dev/null 2>&1; then
        ui_error "$(t "Self-update requires tar.")"
        return 1
    fi
    if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
        ui_error "$(t "Self-update requires either curl or wget.")"
        return 1
    fi

    local ch_file="$SOURCE_DIR/.install-channel"
    local ch_channel="public" ch_archive="" ch_raw=""
    while IFS='=' read -r k v || [[ -n "$k" ]]; do
        case "$k" in
            CHANNEL) ch_channel="$v" ;;
            ARCHIVE_URL) ch_archive="$v" ;;
            RAW_SCRIPT_URL) ch_raw="$v" ;;
        esac
    done < "$ch_file"
    if [[ "$ch_channel" != "public" ]]; then
        ui_error "$(tf "Unsupported install channel '%s' in %s." "$ch_channel" "$ch_file")"
        return 1
    fi

    local archive_url="${CHECKPOINT_ARCHIVE_URL:-${ch_archive:-https://github.com/Stiggimy/checkpoint/archive/refs/heads/master.tar.gz}}"
    local raw_url="${CHECKPOINT_RAW_SCRIPT_URL:-${ch_raw:-https://raw.githubusercontent.com/Stiggimy/checkpoint/master/checkpoint}}"
    local cache_dir="${CHECKPOINT_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/checkpoint}"
    local install_pending="$cache_dir/self_update.install-pending"
    local lock_file="$cache_dir/self_update.lock"
    local old_ver="$VERSION" old_build="${BUILD:-0}"

    (
        if command -v flock >/dev/null 2>&1; then
            mkdir -p "$cache_dir" || exit 1
            exec 9>"$lock_file"
            flock -n 9 || {
                ui_error "$(t "Another Checkpoint self-update is already in progress.")"
                exit 1
            }
        fi

        local needs_repair="$force_repair"
        local launcher="$HOME/.local/bin/checkpoint"
        if [[ "$needs_repair" != true && -L "$launcher" && "$(readlink -f "$launcher" 2>/dev/null || true)" == "$SOURCE_DIR/checkpoint" ]]; then
            local data_dir="${CHECKPOINT_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/checkpoint}"
            local man_file="${XDG_DATA_HOME:-$HOME/.local/share}/man/man1/checkpoint.1"
            if [[ ! -d "$data_dir/catalog" || ! -f "$man_file" || ( ! -d "$data_dir/lib" && ! -d "$HOME/.local/lib/checkpoint" ) ]]; then
                needs_repair=true
            fi
        fi

        ui_info "$(t "Checking for Checkpoint updates...")"
        local parent_dir
        parent_dir=$(dirname "$SOURCE_DIR")
        local staging
        staging=$(mktemp -d "$parent_dir/.update.XXXXXXXX") || exit 1
        trap 'rm -rf -- "$staging"' EXIT

        local rem_ver="" rem_build="" is_newer=false
        if _http_download_file "$raw_url" "$staging/remote_script"; then
            rem_ver=$(grep '^VERSION=' "$staging/remote_script" 2>/dev/null | head -n 1 | cut -d'"' -f2)
            rem_build=$(grep '^BUILD=' "$staging/remote_script" 2>/dev/null | head -n 1 | cut -d'"' -f2)
            if _version_is_newer "$old_ver" "$old_build" "$rem_ver" "$rem_build"; then
                is_newer=true
            fi
        elif [[ "$needs_repair" != true && ! -f "$install_pending" ]]; then
            exit 1
        fi

        if [[ "$is_newer" != true && ! -f "$install_pending" && "$needs_repair" != true ]]; then
            exit 10
        fi

        if [[ "$is_newer" == true ]]; then
            local rem_build_suffix=""
            [[ -n "$rem_build" ]] && rem_build_suffix=" $(tf "(build %s)" "$rem_build")"
            ui_info "$(tf "Downloading Checkpoint v%s%s..." "$rem_ver" "$rem_build_suffix")"
            _http_download_file "$archive_url" "$staging/archive.tar.gz" || exit $?
            mkdir -p "$staging/extract"
            tar -xzf "$staging/archive.tar.gz" -C "$staging/extract" || {
                ui_error "$(t "Failed to extract Checkpoint update archive.")"
                exit 1
            }
            local extracted
            extracted=$(find "$staging/extract" -mindepth 1 -maxdepth 1 -type d | head -n 1)
            if [[ -z "$extracted" || ! -f "$extracted/checkpoint" || ! -f "$extracted/install.sh" ]]; then
                ui_error "$(t "Downloaded archive is missing required Checkpoint files.")"
                exit 1
            fi
            {
                echo "CHANNEL=public"
                echo "METHOD=tarball"
                echo "ARCHIVE_URL=$archive_url"
                echo "RAW_SCRIPT_URL=$raw_url"
            } > "$extracted/.install-channel"
            chmod +x "$extracted/checkpoint" "$extracted/install.sh"
            [[ -f "$extracted/uninstall.sh" ]] && chmod +x "$extracted/uninstall.sh"
            [[ -f "$extracted/bootstrap.sh" ]] && chmod +x "$extracted/bootstrap.sh"

            mv -- "$SOURCE_DIR" "$staging/prev" || exit 1
            if ! mv -T -- "$extracted" "$SOURCE_DIR"; then
                mv -- "$staging/prev" "$SOURCE_DIR" 2>/dev/null || true
                ui_error "$(tf "Failed to replace %s; restored previous installation." "$SOURCE_DIR")"
                exit 1
            fi
        elif [[ -f "$install_pending" ]]; then
            ui_info "$(t "Retrying pending installation...")"
        else
            ui_info "$(t "Repairing Checkpoint installation...")"
        fi

        local cur_ver cur_build
        cur_ver=$(grep '^VERSION=' "$SOURCE_DIR/checkpoint" 2>/dev/null | head -n 1 | cut -d'"' -f2)
        cur_build=$(grep '^BUILD=' "$SOURCE_DIR/checkpoint" 2>/dev/null | head -n 1 | cut -d'"' -f2)
        if ! mkdir -p "$(dirname "$install_pending")" || ! printf '%s+%s\n' "${cur_ver:-$old_ver}" "${cur_build:-$old_build}" > "$install_pending"; then
            ui_error "$(t "Cannot record pending installation. Self-update stopped before running the installer.")"
            exit 1
        fi
        local install_status=0
        (cd "$SOURCE_DIR" && ./install.sh --quiet) || install_status=$?
        if [[ "$install_status" -ne 0 ]]; then
            ui_error "$(t "Update download completed, but installation failed. Retry self-update to finish installation.")"
            exit "$install_status"
        fi
        if ! rm -f "$install_pending"; then
            ui_error "$(t "Installation completed, but pending-install state could not be cleared.")"
            exit 1
        fi
    )
    local sub_code=$?
    if [[ $sub_code -eq 10 ]]; then
        ui_ok "$(tf "Checkpoint is already up to date (v%s)." "$VERSION")"
        rm -f "$cache_dir/self_update.cache"
        return 0
    elif [[ $sub_code -ne 0 ]]; then
        return "$sub_code"
    fi

    local new_ver new_build
    new_ver=$(grep '^VERSION=' "$SOURCE_DIR/checkpoint" 2>/dev/null | head -n 1 | cut -d'"' -f2)
    new_build=$(grep '^BUILD=' "$SOURCE_DIR/checkpoint" 2>/dev/null | head -n 1 | cut -d'"' -f2)
    new_ver="${new_ver:-$VERSION}"
    new_build="${new_build:-$old_build}"

    if [[ "$old_ver" != "$new_ver" || "$old_build" != "$new_build" ]]; then
        echo ""
        ui_ok "$(tf "Checkpoint updated successfully to v%s!" "$new_ver")"
        echo ""
        ui_info "${C_BOLD}$(tf "What's New in v%s:" "$new_ver")${C_RESET}"
        display_changelog "$new_ver" || display_changelog "latest"
        echo ""
    else
        ui_ok "$(tf "Checkpoint installation repaired (v%s)." "$new_ver")"
    fi
    rm -f "$cache_dir/self_update.cache"
}

self_update() {
    local force_repair=false
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -r|--repair) force_repair=true; shift ;;
            *) ui_error "$(tf "Unknown self-update option: %s" "$1")"; return 1 ;;
        esac
    done

    detect_source_dir
    if [[ ! -d "$SOURCE_DIR" ]]; then
        ui_error "$(t "Source repo not found.")"
        ui_info "$(tf "Reinstall public Checkpoint with: %s" "curl -fsSL https://raw.githubusercontent.com/Stiggimy/checkpoint/master/bootstrap.sh | bash")"
        return 1
    fi
    if [[ ! -x "$SOURCE_DIR/install.sh" ]]; then
        ui_error "$(tf "No installer found in %s." "$SOURCE_DIR")"
        ui_info "$(t "This copy of Checkpoint was installed by a package manager; update it with your system package manager instead.")"
        return 1
    fi

    if [[ -f "$SOURCE_DIR/.install-channel" && ! -e "$SOURCE_DIR/.git" ]]; then
        _self_update_tarball "$force_repair"
        return $?
    fi

    if ! command -v git >/dev/null 2>&1; then
        ui_error "$(t "Git is required for self-update.")"
        return 1
    fi
    # Let Git test its configured destination and transport directly. General
    # connectivity probes can fail even when the repository is reachable.
    local cache_dir="${CHECKPOINT_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/checkpoint}"
    local install_pending="$cache_dir/self_update.install-pending"
    local lock_file="$cache_dir/self_update.lock"
    local old_ver="$VERSION"
    local old_commit
    if ! old_commit=$(git -C "$SOURCE_DIR" rev-parse --verify HEAD 2>/dev/null); then
        ui_error "$(t "Self-update requires a Git checkout with a valid commit.")"
        return 1
    fi
    (
        cd "$SOURCE_DIR" || exit 1
        if command -v flock >/dev/null 2>&1; then
            mkdir -p "$cache_dir" || exit 1
            exec 9>"$lock_file"
            flock -n 9 || {
                ui_error "$(t "Another Checkpoint self-update is already in progress.")"
                exit 1
            }
        fi
        local branch
        if ! branch=$(git symbolic-ref --quiet --short HEAD); then
            ui_error "$(t "Self-update cannot update a detached HEAD. Switch to the branch you want to update first.")"
            ui_info "$(tf "Run: %s" "git -C \"$SOURCE_DIR\" checkout master")"
            exit 1
        fi
        if ! git diff --quiet HEAD --; then
            ui_error "$(t "Self-update stopped: uncommitted tracked changes exist. Commit or stash your changes, then retry.")"
            git status --short --untracked-files=no >&2 || true
            if [[ -t 0 && -t 1 ]]; then
                echo -n -e "${C_BOLD}$(t "Stash these local changes automatically and continue updating? [y/N]: ")${C_RESET}"
                local stash_choice=""
                read -r -n 1 stash_choice
                echo ""
                if i18n_is_yes "$stash_choice"; then
                    local stash_label
                    stash_label="checkpoint self-update auto-stash $(date +%Y-%m-%d_%H%M%S)"
                    if git stash push -m "$stash_label"; then
                        ui_ok "$(tf "Stashed local changes as '%s'." "$stash_label")"
                        ui_info "$(tf "Restore them later with: %s" "git -C \"$SOURCE_DIR\" stash pop")"
                    else
                        ui_error "$(t "Could not stash local changes. Self-update stopped.")"
                        exit 1
                    fi
                else
                    ui_info "$(t "Self-update cancelled. Local changes were preserved.")"
                    exit 1
                fi
            else
                ui_info "$(tf "To save them and retry: %s" "git -C \"$SOURCE_DIR\" stash push -m \"before self-update\"")"
                exit 1
            fi
        fi
        if ! git remote get-url origin >/dev/null 2>&1; then
            ui_error "$(t "Self-update requires a configured origin remote. No remote was changed.")"
            ui_info "$(tf "For public installs, run: %s" "git -C \"$SOURCE_DIR\" remote add origin https://github.com/Stiggimy/checkpoint.git")"
            exit 1
        fi
        ui_info "$(tf "Checking for updates in %s (origin/%s)..." "$SOURCE_DIR" "$branch")"
        local pull_rc=0
        _self_update_git -c advice.diverging=false pull --progress --ff-only origin "$branch" || pull_rc=$?
        if [[ "$pull_rc" -ne 0 ]]; then
            local ahead_cnt=0
            ahead_cnt=$(git rev-list --count "origin/$branch..HEAD" 2>/dev/null || echo 0)
            if [[ "$ahead_cnt" -gt 0 ]]; then
                ui_info "$(tf "Your local branch has %s commit(s) not on origin/%s." "$ahead_cnt" "$branch")"
                ui_info "$(tf "Review with: %s" "git -C \"$SOURCE_DIR\" log --oneline origin/$branch..HEAD")"
                ui_info "$(tf "To discard local commits and match origin/%s: %s" "$branch" "git -C \"$SOURCE_DIR\" reset --hard origin/$branch")"
            fi
            exit "$pull_rc"
        fi
        if ! git rev-parse --abbrev-ref --symbolic-full-name "@{u}" >/dev/null 2>&1; then
            git branch --set-upstream-to="origin/$branch" "$branch" >/dev/null 2>&1 || true
        fi
        local cur_commit
        cur_commit=$(git rev-parse HEAD 2>/dev/null || true)

        local needs_repair="$force_repair"
        local launcher="$HOME/.local/bin/checkpoint"
        if [[ "$needs_repair" != true && -L "$launcher" && "$(readlink -f "$launcher" 2>/dev/null || true)" == "$SOURCE_DIR/checkpoint" ]]; then
            local data_dir="${CHECKPOINT_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/checkpoint}"
            local man_file="${XDG_DATA_HOME:-$HOME/.local/share}/man/man1/checkpoint.1"
            if [[ ! -d "$data_dir/catalog" || ! -f "$man_file" || ( ! -d "$data_dir/lib" && ! -d "$HOME/.local/lib/checkpoint" ) ]]; then
                needs_repair=true
            fi
        fi

        if [[ -n "$old_commit" && "$old_commit" == "$cur_commit" && ! -f "$install_pending" && "$needs_repair" != true ]]; then
            exit 10
        fi
        if [[ "$old_commit" == "$cur_commit" ]]; then
            if [[ -f "$install_pending" ]]; then
                ui_info "$(t "Retrying pending installation...")"
            else
                ui_info "$(t "Repairing Checkpoint installation...")"
            fi
        fi
        if ! mkdir -p "$(dirname "$install_pending")" || ! printf '%s\n' "$cur_commit" > "$install_pending"; then
            ui_error "$(t "Cannot record pending installation. Self-update stopped before running the installer.")"
            exit 1
        fi
        local install_status=0
        ./install.sh --quiet || install_status=$?
        if [[ "$install_status" -ne 0 ]]; then
            ui_error "$(t "Git update completed, but installation failed. Retry self-update to finish installation.")"
            exit "$install_status"
        fi
        if ! rm -f "$install_pending"; then
            ui_error "$(t "Installation completed, but pending-install state could not be cleared.")"
            exit 1
        fi
    )
    local sub_code=$?
    if [[ $sub_code -eq 10 ]]; then
        ui_ok "$(tf "Checkpoint is already up to date (v%s)." "$VERSION")"
        rm -f "$cache_dir/self_update.cache"
        return 0
    elif [[ $sub_code -ne 0 ]]; then
        return "$sub_code"
    fi

    local new_commit
    new_commit=$(git -C "$SOURCE_DIR" rev-parse HEAD 2>/dev/null || true)
    local new_ver
    new_ver=$(grep '^VERSION=' "$SOURCE_DIR/checkpoint" 2>/dev/null | head -n 1 | cut -d'"' -f2)
    new_ver="${new_ver:-$VERSION}"

    if [[ "$old_ver" != "$new_ver" || ("$old_commit" != "$new_commit" && -n "$old_commit") ]]; then
        echo ""
        ui_ok "$(tf "Checkpoint updated successfully to v%s!" "$new_ver")"
        echo ""
        ui_info "${C_BOLD}$(tf "What's New in v%s:" "$new_ver")${C_RESET}"
        display_changelog "$new_ver" || display_changelog "latest"
        echo ""
    else
        ui_ok "$(tf "Checkpoint installation repaired (v%s)." "$new_ver")"
    fi
    rm -f "$cache_dir/self_update.cache"
}

ensure_sudo() {
    if ! sudo -n true 2>/dev/null; then
        [[ "$PORCELAIN" != true ]] && request_attention "$(t "Sudo required.")"
    fi
    sudo -v || { [[ "$PORCELAIN" != true ]] && close_attention; exit 1; }
    [[ "$PORCELAIN" != true ]] && close_attention
}

run_checkpoint() {
    local _cli_lang=""
    local -a _filtered_args=()
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -L|--lang)
                if [[ -n "${2:-}" && "$2" != -* ]]; then
                    _cli_lang="$2"; shift 2
                else
                    ui_error "$(t "Flag -L/--lang requires a language code (e.g. en, it, auto).")"; exit 1
                fi ;;
            --lang=*)
                _cli_lang="${1#*=}"; shift ;;
            *)
                _filtered_args+=("$1"); shift ;;
        esac
    done
    set -- "${_filtered_args[@]}"

    load_config
    i18n_init "$_cli_lang"
    setup_colors

    if [[ "$1" == "check" || "$1" == "--check" || "$1" == "-ch" ]]; then
        shift
        local is_porcelain=false
        local check_target_csv=""
        while [[ $# -gt 0 ]]; do
            case "$1" in
                -p|--porcelain) is_porcelain=true; shift ;;
                -pr|--profile)
                    if [[ -n "${2:-}" && "$2" != -* ]]; then
                        if [[ "$2" == "none" || "$2" == "single" || "$2" == "off" ]]; then
                            SNAPSHOT_PROFILE=""
                        else
                            SNAPSHOT_PROFILE="$2"
                        fi
                        shift 2
                    else
                        ui_error "$(tf "Flag %s requires a profile name." "$1")"; return 1
                    fi ;;
                -tg|--target)
                    if [[ -n "${2:-}" && "$2" != -* ]]; then
                        check_target_csv="${check_target_csv:+$check_target_csv,}$2"; shift 2
                    else
                        ui_error "$(tf "Flag %s requires a target ID." "$1")"; return 1
                    fi ;;
                -bk|--backend)
                    if [[ -n "${2:-}" && "$2" != -* ]]; then
                        SNAPSHOT_BACKEND="$2"; SNAPSHOT_PROFILE=""; shift 2
                    else
                        ui_error "$(tf "Flag %s requires a backend name." "$1")"; return 1
                    fi ;;
                *) shift ;;
            esac
        done
        if profile_is_active; then
            profile_validate_targets "$SNAPSHOT_PROFILE" "$is_porcelain" "$check_target_csv"
            return $?
        fi
        load_backend
        if [[ -n "$BACKEND_ID" ]]; then
            local missing_bin=""
            if [[ -n "$BACKEND_REQUIRES_CMD" ]] && ! command -v "$BACKEND_REQUIRES_CMD" >/dev/null 2>&1; then
                missing_bin="$BACKEND_REQUIRES_CMD"
            fi
            if [[ -z "$missing_bin" ]]; then
                if [[ "$is_porcelain" == true ]]; then
                    backend_porcelain_output "ok" "" ""
                else
                    ui_ok "$(tf "Active snapshot backend: %s (%s)" "${BACKEND_NAME:-$BACKEND_ID}" "$BACKEND_ID")"
                fi
                return 0
            fi
        fi
        if [[ "$is_porcelain" == true ]]; then
            backend_porcelain_output "error" "" "No snapshot backend configured or installed."
        else
            ui_warn "$(t "No snapshot backend configured or installed.")"
        fi
        return 1
    fi

    if [[ "$1" == "profile" || "$1" == "profiles" ]]; then
        profile_cli "${@:2}"
        return $?
    fi

    if [[ "$1" == "changelog" ]]; then
        show_changelog "$2"
        return $?
    fi
    if [[ "$1" == "config" ]]; then
        ensure_menu_loaded
        manage_config
        return 0
    fi
    if [[ "$1" == "backend" || "$1" == "backends" ]]; then
        ensure_menu_loaded
        manage_backends_menu
        return 0
    fi
    if [[ "$1" == "self-update" || "$1" == "selfupdate" ]]; then
        shift
        self_update "$@"
        return $?
    fi
    if [[ "$1" == "uninstall" ]]; then
        shift
        detect_source_dir
        if [[ -x "$SOURCE_DIR/uninstall.sh" ]]; then
            exec "$SOURCE_DIR/uninstall.sh" "$@"
        else
            ui_error "$(tf "No uninstaller found in %s." "$SOURCE_DIR")"
            ui_info "$(t "This copy of Checkpoint was installed by a package manager; remove it with your system package manager instead.")"
            exit 1
        fi
    fi

    local DO_CREATE=${ALWAYS_CREATE:-true}
    local DO_CLEANUP=${ALWAYS_CLEANUP:-true}
    local TEMP_LIMIT=${DEFAULT_KEEP_LIMIT:-6}
    local COMMENT="Manual snapshot"
    local PROTECT=${ALWAYS_KEEP:-false}
    local FORCE_DELETE=false
    local SPEC_DELETE=false
    local LIST_ONLY=false
    local DELETE_PATTERN=""
    local PORCELAIN=false
    local SNAP_TYPE="single"
    local PRE_ID=""
    local TARGET_FILTER_CSV=""
    local DRY_RUN=false
    local DO_RECONCILE=false
    local PRUNE_MANIFESTS=false
    local DO_RESTORE=false
    local RESTORE_QUERY=""
    local BACKEND_EXPLICIT_OVERRIDE=false
    local PROFILE_EXPLICIT_OVERRIDE=false

    while [[ $# -gt 0 ]]; do
        case "$1" in
            create) DO_CREATE=true; shift ;;
            restore)
                DO_RESTORE=true; DO_CREATE=false; DO_CLEANUP=false; shift
                if [[ -n "${1:-}" && "$1" != -* ]]; then
                    RESTORE_QUERY="$1"; shift
                fi ;;
            -pr|--profile)
                if [[ -n "${2:-}" && "$2" != -* ]]; then
                    if [[ "$2" == "none" || "$2" == "single" || "$2" == "off" ]]; then
                        SNAPSHOT_PROFILE=""
                    else
                        SNAPSHOT_PROFILE="$2"
                    fi
                    PROFILE_EXPLICIT_OVERRIDE=true
                    shift 2
                else
                    ui_error "$(tf "Flag %s requires a profile name." "$1")"; exit 1
                fi ;;
            -tg|--target)
                if [[ -n "${2:-}" && "$2" != -* ]]; then
                    TARGET_FILTER_CSV="${TARGET_FILTER_CSV:+$TARGET_FILTER_CSV,}$2"; shift 2
                else
                    ui_error "$(tf "Flag %s requires a target ID." "$1")"; exit 1
                fi ;;
            -n|--dry-run) DRY_RUN=true; shift ;;
            -rc|--reconcile) DO_RECONCILE=true; DO_CREATE=false; DO_CLEANUP=false; shift ;;
            -pm|--prune-manifests) PRUNE_MANIFESTS=true; shift ;;
            -rs|--restore)
                DO_RESTORE=true; DO_CREATE=false; DO_CLEANUP=false
                if [[ -n "${2:-}" && "$2" != -* ]]; then
                    RESTORE_QUERY="$2"; shift 2
                else
                    shift
                fi ;;
            -p|--porcelain) PORCELAIN=true; shift ;;
            -t|--type)
                if [[ -n "$2" && "$2" != -* ]]; then
                    SNAP_TYPE="$2"; shift 2
                else
                    ui_error "$(t "Flag --type requires an argument (single|pre|post).")"; exit 1
                fi ;;
            -pi|--pre-id)
                if [[ -n "$2" && "$2" != -* ]]; then
                    PRE_ID="$2"; shift 2
                else
                    ui_error "$(tf "Flag %s requires an ID." "$1")"; exit 1
                fi ;;
            -bk|--backend)
                if [[ -n "$2" && "$2" != -* ]]; then
                    SNAPSHOT_BACKEND="$2"; BACKEND_EXPLICIT_OVERRIDE=true; shift 2
                else
                    ui_error "$(tf "Flag %s requires a backend name." "$1")"; exit 1
                fi ;;
            -nc|--no-cleanup) DO_CLEANUP=false; shift ;;
            -cl|--cleanup-only) DO_CREATE=false; DO_CLEANUP=true; shift ;;
            -l|--list) LIST_ONLY=true; DO_CREATE=false; DO_CLEANUP=false; shift ;;
            -m|--comment)
                if [[ -n "$2" && "$2" != -* ]]; then
                    COMMENT="$2"; shift 2
                    while [[ -n "$1" && "$1" != -* ]]; do COMMENT+=" $1"; shift; done
                    DO_CREATE=true
                else
                    ui_error "$(t "Flag -m requires a string.")"; exit 1
                fi ;;
            -ks|--keep-snapshot) PROTECT=true; shift ;;
            -f|--force-delete) FORCE_DELETE=true; shift ;;
            -k|--keep)
                if [[ "$2" =~ ^[0-9]+$ ]]; then
                    TEMP_LIMIT="$2"; shift 2
                else
                    ui_error "$(t "Flag -k requires a number.")"; exit 1
                fi ;;
            -d|--delete)
                SPEC_DELETE=true; DO_CREATE=false; DO_CLEANUP=false
                if [[ -n "$2" && "$2" != -* ]]; then
                    DELETE_PATTERN="$2"; shift 2
                else
                    shift
                fi ;;
            -r|--rsync)
                local r_id
                r_id=$(find_backend_by_format "rsync")
                SNAPSHOT_BACKEND="${r_id:-timeshift-rsync}"
                BACKEND_EXPLICIT_OVERRIDE=true
                shift ;;
            -b|--btrfs)
                local b_id
                b_id=$(find_backend_by_format "btrfs")
                # shellcheck disable=SC2034
                SNAPSHOT_BACKEND="${b_id:-timeshift-btrfs}"
                BACKEND_EXPLICIT_OVERRIDE=true
                shift ;;
            -sd|--snapshot-device)
                if [[ -n "$2" && "$2" != -* ]]; then
                    # shellcheck disable=SC2034
                    SNAPSHOT_DEVICE="$2"; shift 2
                else
                    ui_error "$(t "Flag -sd requires a device.")"; exit 1
                fi ;;
            -L|--lang)
                if [[ -n "${2:-}" && "$2" != -* ]]; then
                    _cli_lang="$2"; i18n_init "$_cli_lang"; shift 2
                else
                    ui_error "$(t "Flag -L/--lang requires a language code (e.g. en, it, auto).")"; exit 1
                fi ;;
            --lang=*)
                _cli_lang="${1#*=}"; i18n_init "$_cli_lang"; shift ;;
            -v|--verbose|--debug)
                # shellcheck disable=SC2034
                VERBOSE=true; shift ;;
            -V|--version)
                cat <<EOF
Checkpoint v$VERSION${BUILD:+ (build $BUILD)}
Copyright (C) 2026 Stiggimy <https://github.com/Stiggimy/checkpoint>
License GPLv3+: GNU GPL version 3 or later <https://gnu.org/licenses/gpl.html>.
This is free software: you are free to change and redistribute it.
There is NO WARRANTY, to the extent permitted by law.
EOF
                exit 0 ;;
            -U|--self-update|--selfupdate)
                shift
                self_update "$@"
                exit $? ;;
            -c=*|--changelog=*)
                show_changelog "${1#*=}"; exit $? ;;
            -c|--changelog)
                if [[ "$2" =~ ^(-L|--latest|-a|--all|all|-C|current|--current|-u|--unreleased|-h|--help|-V|--version)$ || ( -n "$2" && "$2" != -* ) ]]; then
                    show_changelog "$2"; exit $?
                else
                    show_changelog; exit $?
                fi ;;
            -ch|--check)
                run_checkpoint check "${@:2}"
                exit $? ;;
            -h|--help)
                echo -e "${C_YELLOW}${C_BOLD}Checkpoint v$VERSION${BUILD:+ (build $BUILD)}${C_RESET}"
                echo -e "$(tf "Usage: %s" "${C_GREEN}checkpoint [OPTIONS] [SUBCOMMAND]${C_RESET}")"
                echo ""
                echo -e "${C_BOLD}$(t "Snapshot Actions:")${C_RESET}"
                print_help_entry "📸" "$C_CYAN" "create" "$(t "Create snapshot (default action).")"
                print_help_entry "🔍" "$C_CYAN" "-ch,  --check" "$(t "Verify snapshot backend readiness.")"
                print_help_entry "🆕" "$C_CYAN" "-nc,  --no-cleanup" "$(t "Create snapshot without running cleanup.")"
                print_help_entry "🧹" "$C_CYAN" "-cl,  --cleanup-only" "$(tf "Run cleanup logic only (keeping last %s)." "$DEFAULT_KEEP_LIMIT")"
                print_help_entry "📋" "$C_CYAN" "-l,   --list" "$(t "List existing snapshots in a clean table.")"
                print_help_entry "🗑️" "$C_CYAN" "-d,   --delete [query]" "$(t "Interactive deletion menu or delete snapshots matching text.")"
                print_help_entry "⏪" "$C_CYAN" "-rs,  --restore [query]" "$(t "Roll back a snapshot (confirms each target; never rolls back personal data silently).")"
                print_help_entry "🔍" "$C_CYAN" "-rc,  --reconcile" "$(t "Compare saved profile records against real snapshots on disk.")"
                print_help_entry "🧪" "$C_CYAN" "-n,   --dry-run" "$(t "Preview what would run without creating, deleting, or restoring snapshots.")"
                echo ""
                echo -e "${C_BOLD}$(t "Modifiers:")${C_RESET}"
                print_help_entry "💬" "$C_PURP" "-m,   --comment <msg>" "$(t "Add a custom description to the snapshot.")"
                print_help_entry "🔒" "$C_PURP" "-ks,  --keep-snapshot" "$(t "Mark as [KEEP] (won't be auto-deleted).")"
                print_help_entry "🔥" "$C_PURP" "-f,   --force-delete" "$(t "Override protection and delete [KEEP] snapshots.")"
                print_help_entry "🔟" "$C_PURP" "-k,   --keep <N>" "$(t "Temporary retention override limit.")"
                print_help_entry "⏱️" "$C_PURP" "-r,   --rsync" "$(t "Force RSYNC snapshot mode.")"
                print_help_entry "⚡" "$C_PURP" "-b,   --btrfs" "$(t "Force BTRFS snapshot mode.")"
                print_help_entry "💾" "$C_PURP" "-sd,  --snapshot-device <dev>" "$(t "Override backup device path/UUID.")"
                print_help_entry "🔌" "$C_PURP" "-bk,  --backend <name>" "$(t "Select snapshot backend (e.g. snapper, timeshift-btrfs).")"
                print_help_entry "🧩" "$C_PURP" "-pr,  --profile <name>" "$(t "Coordinate multiple snapshot targets via a profile (or 'none' for single-backend).")"
                print_help_entry "🎯" "$C_PURP" "-tg,  --target <id>" "$(t "Limit a profile action to specific target ID(s) (repeatable).")"
                print_help_entry "🧹" "$C_PURP" "-pm,  --prune-manifests" "$(t "Remove outdated profile records when running -rc/--reconcile.")"
                print_help_entry "🏷️" "$C_PURP" "-t,   --type <type>" "$(t "Snapshot phase for paired backups (single, pre, post).")"
                print_help_entry "🔗" "$C_PURP" "-pi,  --pre-id <id>" "$(t "Link a post snapshot to its matching pre snapshot ID.")"
                print_help_entry "🤖" "$C_PURP" "-p,   --porcelain" "$(t "Print machine-readable KEY=\"VALUE\" metadata for scripts and Advance.")"
                echo ""
                echo -e "${C_BOLD}$(t "General:")${C_RESET}"
                print_help_entry "🔄" "$C_PURP" "-U,   --self-update, --selfupdate" "$(t "Update Checkpoint and reinstall (add -r/--repair to repair install).")"
                print_help_entry "📜" "$C_PURP" "-c,   --changelog [ver]" "$(t "View release notes or open FZF browser.")"
                print_help_entry "🌐" "$C_PURP" "-L,   --lang <code|auto>" "$(t "Override display language (e.g. en, it, auto).")"
                print_help_entry "ℹ️" "$C_PURP" "-V,   --version" "$(t "Print version information and exit.")"
                print_help_entry "🔍" "$C_PURP" "-v,   --verbose, --debug" "$(t "Enable detailed execution logs.")"
                print_help_entry "❓" "$C_PURP" "-h,   --help" "$(t "Display command usage and options.")"
                echo ""
                echo -e "${C_BOLD}$(t "Subcommands:")${C_RESET}"
                print_help_entry "🔍" "$C_GREEN" "check" "$(t "Verify snapshot backend or profile readiness.")"
                print_help_entry "⚙️" "$C_GREEN" "config" "$(t "Interactive settings menu.")"
                print_help_entry "🔌" "$C_GREEN" "backend, backends" "$(t "Interactive backend management and custom wizard.")"
                print_help_entry "🧩" "$C_GREEN" "profile, profiles [cmd]" "$(t "Manage multi-target profiles (list, show, check, use, copy, delete, reconcile; run 'profile --help').")"
                print_help_entry "⏪" "$C_GREEN" "restore [query]" "$(t "Roll back a snapshot with per-target confirmation guards.")"
                print_help_entry "📜" "$C_GREEN" "changelog [version]" "$(t "View changelog or open interactive release notes browser.")"
                print_help_entry "🔄" "$C_GREEN" "self-update [-r|--repair]" "$(t "Update Checkpoint and reinstall (or repair install).")"
                print_help_entry "🗑️" "$C_GREEN" "uninstall [OPTIONS]" "$(t "Uninstall per-user Checkpoint installation (see --help).")"
                return 0 ;;
            *) ui_error "$(tf "Unknown option: %s" "$1")"; exit 1 ;;
        esac
    done

    if [[ "$PORCELAIN" == true ]]; then
        USE_COLOR=false
        USE_EMOJI=false
        setup_colors
    fi

    if [[ "$PORCELAIN" == false ]]; then
        check_for_tool_updates "$@"
    fi

    local use_profile=false
    if profile_is_active && [[ "$BACKEND_EXPLICIT_OVERRIDE" != true || "$PROFILE_EXPLICIT_OVERRIDE" == true ]]; then
        use_profile=true
    fi

    if [[ "$use_profile" == true ]]; then
        [[ "$PROTECT" == true ]] && COMMENT="$COMMENT [KEEP]"
        if [[ "$DO_RECONCILE" == true ]]; then
            [[ "$DRY_RUN" != true ]] && ensure_sudo
            profile_reconcile "$SNAPSHOT_PROFILE" "$PRUNE_MANIFESTS" "$DRY_RUN"
            exit $?
        fi
        if [[ "$DO_RESTORE" == true ]]; then
            [[ "$DRY_RUN" != true ]] && ensure_sudo
            profile_restore_snapshot "$SNAPSHOT_PROFILE" "$RESTORE_QUERY" "$DRY_RUN" "$TARGET_FILTER_CSV" "$FORCE_DELETE"
            exit $?
        fi
        if [[ "$LIST_ONLY" == true ]]; then
            [[ "$DRY_RUN" != true ]] && ensure_sudo
            profile_list_snapshots "$SNAPSHOT_PROFILE" "$PORCELAIN" "$TARGET_FILTER_CSV" "$DRY_RUN"
            exit $?
        fi
        if [[ "$SPEC_DELETE" == true ]]; then
            [[ "$DRY_RUN" != true ]] && ensure_sudo
            profile_delete_snapshot "$SNAPSHOT_PROFILE" "$DELETE_PATTERN" "$FORCE_DELETE" "$DRY_RUN" "$TARGET_FILTER_CSV"
            exit $?
        fi
        if [[ "$DO_CREATE" == true ]]; then
            [[ "$DRY_RUN" != true ]] && ensure_sudo
            profile_create_snapshots "$SNAPSHOT_PROFILE" "$SNAP_TYPE" "$COMMENT" "$PRE_ID" "$PROTECT" "$PORCELAIN" "$DRY_RUN" "$TARGET_FILTER_CSV" || exit 1
        fi
        if [[ "$DO_CLEANUP" == true && "$DRY_RUN" != true ]]; then
            ensure_sudo
            profile_cleanup_snapshots "$SNAPSHOT_PROFILE" "$TEMP_LIMIT" "$FORCE_DELETE" "$PORCELAIN" "$DRY_RUN" "$TARGET_FILTER_CSV"
        elif [[ "$DO_CLEANUP" == true && "$DO_CREATE" != true ]]; then
            profile_cleanup_snapshots "$SNAPSHOT_PROFILE" "$TEMP_LIMIT" "$FORCE_DELETE" "$PORCELAIN" "$DRY_RUN" "$TARGET_FILTER_CSV"
        fi
        [[ "$PORCELAIN" != true && "$DRY_RUN" != true ]] && ui_ok "$(t "Tasks completed.")"
        return 0
    fi

    load_backend

    [[ "$PROTECT" == true ]] && COMMENT="$COMMENT [KEEP]"

    if [[ -z "$BACKEND_REQUIRES_CMD" ]] || ! command -v "$BACKEND_REQUIRES_CMD" >/dev/null 2>&1; then
        local missing_bin="${BACKEND_REQUIRES_CMD:-unknown}"
        local b_label="${BACKEND_NAME:-$(t "None configured")}"
        if [[ -z "$BACKEND_ID" ]]; then
            if [[ "$PORCELAIN" == true ]]; then
                backend_porcelain_output "error" "" "No snapshot backend configured or installed."
                exit 1
            else
                ui_error "$(t "No snapshot backend configured or installed. Install Timeshift or Snapper to enable snapshots.")"
                exit 1
            fi
        fi
        if [[ "$PORCELAIN" == true ]]; then
            backend_porcelain_output "error" "" "Required binary '$missing_bin' for backend '${BACKEND_ID:-unknown}' is missing."
            exit 1
        else
            ui_error "$(tf "Snapshot backend binary '%s' (%s) is missing." "$missing_bin" "$b_label")"
            exit 1
        fi
    fi

    if [[ "$DO_RECONCILE" == true ]]; then
        ui_info "$(t "Manifest reconciliation applies to multi-target profiles (-pr/--profile <name>).")"
        exit 0
    fi

    if [[ "$DO_RESTORE" == true ]]; then
        if [[ -z "$RESTORE_QUERY" ]]; then
            ui_error "$(t "Specify a snapshot ID to restore: checkpoint restore <id>")"
            exit 1
        fi
        if [[ -z "$BACKEND_RESTORE_CMD" ]]; then
            ui_error "$(tf "Backend '%s' does not define RESTORE_CMD." "$BACKEND_ID")"
            exit 1
        fi
        if [[ "$DRY_RUN" == true ]]; then
            printf '%s\n' "$(tf "[dry-run] Would restore %s snapshot '%s': %s" "$BACKEND_ID" "$RESTORE_QUERY" "${BACKEND_RESTORE_CMD//\$SNAPSHOT/$RESTORE_QUERY}")"
            exit 0
        fi
        if [[ "$FORCE_DELETE" != true ]]; then
            local confirm=""
            echo -n -e "${C_BOLD}${C_RED}$(tf "Restore snapshot '%s' on %s? [y/N] " "$RESTORE_QUERY" "$BACKEND_NAME")${C_RESET}"
            read -r confirm
            ! i18n_is_yes "$confirm" && { ui_info "$(t "Restore cancelled.")"; exit 0; }
        fi
        ensure_sudo
        backend_restore_snapshot "$RESTORE_QUERY" && ui_ok "$(tf "Snapshot '%s' restored." "$RESTORE_QUERY")"
        exit $?
    fi

    if [[ "$SPEC_DELETE" == false && "$LIST_ONLY" == false && "$DRY_RUN" != true ]]; then
        ensure_sudo
    fi

    if [[ "$LIST_ONLY" == true ]]; then
        if [[ "$DRY_RUN" == true ]]; then
            local lp=false
            [[ -t 0 ]] && lp=true
            if ! _profile_can_run_sudo_cmd "${BACKEND_LIST_CMD:-}" "$lp"; then
                ui_warn "$(t "Skipping snapshot list in non-interactive dry-run mode (sudo required).")"
                exit 0
            fi
        else
            ensure_sudo
        fi

        local SNAPS
        SNAPS=$(backend_list_snapshots)
        if [[ "$PORCELAIN" == true ]]; then
            [[ -n "$SNAPS" ]] && echo -e "$SNAPS"
            exit 0
        fi

        echo -e "\n$(e 📋)${C_CYAN}${C_BOLD}$(tf "[Snapshots: %s]" "$BACKEND_NAME")${C_RESET}"
        if [[ -z "$SNAPS" ]]; then
            ui_info "$(tf "No snapshots found for backend %s." "$BACKEND_NAME")"
            exit 0
        fi
        echo -e "${C_BOLD}  $(printf '%-22s' "$(t "SNAPSHOT ID")")  ${C_BLUE}│${C_RESET}${C_BOLD}  $(t "DESCRIPTION")${C_RESET}"
        echo -e "  $(ui_rule 24)${C_BLUE}┼${C_RESET}$(ui_rule 40)"
        while IFS='|' read -r s_id s_desc; do
            s_id=$(trim "$s_id")
            s_desc=$(trim "$s_desc")
            [[ -z "$s_id" ]] && continue
            local tag_color="$C_RESET"
            [[ "$s_desc" == *"[KEEP]"* ]] && tag_color="$C_PURP"
            printf "  ${C_YELLOW}%-22s${C_RESET}  ${C_BLUE}│${C_RESET}  ${tag_color}%s${C_RESET}\n" "$s_id" "$s_desc"
        done <<< "$SNAPS"
        echo ""
        exit 0
    fi

    if [[ "$SPEC_DELETE" == true ]]; then
        echo -e "\n$(e 🗑️)${C_CYAN}${C_BOLD}$(tf "[Phase: Targeted Deletion (%s)]" "$BACKEND_NAME")${C_RESET}"
        local SNAPS=""
        if [[ "$DRY_RUN" == true ]]; then
            local sp=false
            [[ -t 0 ]] && sp=true
            if ! _profile_can_run_sudo_cmd "${BACKEND_LIST_CMD:-}" "$sp"; then
                ui_warn "$(t "Skipping live snapshot lookup in non-interactive dry-run mode (sudo required).")"
                exit 0
            fi
        else
            ensure_sudo
        fi
        ui_debug "$(t "Listing snapshots...")"
        SNAPS=$(backend_list_snapshots)
        [[ -z "$SNAPS" ]] && { ui_info "$(t "No snapshots found.")"; exit 0; }

        local FORMATTED_SNAPS=""
        local COLOR_SNAPS=""
        while IFS='|' read -r s_id s_desc; do
            s_id=$(trim "$s_id")
            s_desc=$(trim "$s_desc")
            [[ -z "$s_id" ]] && continue

            local plain_row
            plain_row=$(printf "%-22s  |  %s" "$s_id" "$s_desc")
            if [[ -z "$FORMATTED_SNAPS" ]]; then
                FORMATTED_SNAPS="$plain_row"
            else
                FORMATTED_SNAPS+=$'\n'"$plain_row"
            fi

            local tag_color="$C_RESET"
            [[ "$s_desc" == *"[KEEP]"* ]] && tag_color="$C_PURP"
            local color_row
            color_row=$(printf "${C_YELLOW}%-22s${C_RESET}  ${C_BLUE}|${C_RESET}  ${tag_color}%s${C_RESET}" "$s_id" "$s_desc")
            if [[ -z "$COLOR_SNAPS" ]]; then
                COLOR_SNAPS="$color_row"
            else
                COLOR_SNAPS+=$'\n'"$color_row"
            fi
        done <<< "$SNAPS"

        local TARGET=""
        if [[ -z "$DELETE_PATTERN" ]]; then
            if ! ensure_fzf; then
                ui_error "$(t "fzf is required for interactive selection. Provide a pattern: checkpoint -d <pattern>")"
                exit 1
            fi
            if [[ ! -t 0 ]]; then
                ui_error "$(t "Interactive deletion menu requires a terminal. Provide a pattern: checkpoint -d <pattern>")"
                exit 1
            fi
            local del_prompt
            del_prompt="$(t "Delete > ")"
            [[ "$USE_EMOJI" == true ]] && del_prompt="🗑️  $(t "Delete > ")"
            if [[ "$USE_COLOR" == true ]]; then
                TARGET=$(echo -e "$COLOR_SNAPS" | fzf --ansi --height 45% --reverse --header "$(t "Select snapshot to delete (ESC to cancel)")" --prompt "$del_prompt")
            else
                TARGET=$(echo -e "$FORMATTED_SNAPS" | fzf --height 45% --reverse --header "$(t "Select snapshot to delete (ESC to cancel)")" --prompt "$del_prompt")
            fi
        else
            TARGET=$(echo -e "$FORMATTED_SNAPS" | grep -i "$DELETE_PATTERN" | head -n 1)
        fi

        if [[ -z "$TARGET" ]]; then
            if [[ -n "$DELETE_PATTERN" ]]; then
                ui_info "$(tf "No snapshots matched '%s'." "$DELETE_PATTERN")"
            else
                ui_info "$(t "Cancelled.")"
            fi
            exit 0
        fi
        
        # Clean ANSI escapes if color was used
        local TARGET_CLEAN
        TARGET_CLEAN=$(echo "$TARGET" | sed -E "s/\x1B\[[0-9;]*[a-zA-Z]//g")
        local T_NAME
        T_NAME=$(echo "$TARGET_CLEAN" | cut -d'|' -f1 | tr -d ' ')
        local T_COMM
        T_COMM=$(echo "$TARGET_CLEAN" | cut -d'|' -f2- | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        if [[ "$T_COMM" == *"[KEEP]"* && "$FORCE_DELETE" != "true" ]]; then
            ui_error "$(t "Snapshot protected ([KEEP]). Use -f/--force-delete to override.")"
            exit 1
        fi
        
        echo -e "\n${C_BOLD}$(t "Targeted Deletion")${C_RESET}\n$(ui_rule 50)"
        echo -e "  $(t "Backend:")     ${C_CYAN}${BACKEND_NAME}${C_RESET}"
        echo -e "  $(t "Snapshot ID:") ${C_YELLOW}${T_NAME}${C_RESET}"
        echo -e "  $(t "Description:") ${C_CYAN}${T_COMM}${C_RESET}"
        if [[ "$T_COMM" == *"[KEEP]"* ]]; then
            echo -e "  $(t "Protection:")  ${C_PURP}$(t "Protected [KEEP] (Force Override Active)")${C_RESET}"
        fi
        ui_rule 50
        if [[ "$DRY_RUN" == true ]]; then
            ui_info "$(tf "[dry-run] Would delete snapshot '%s' on %s." "$T_NAME" "$BACKEND_NAME")"
            exit 0
        fi
        local q_i
        q_i="$(e ❓)"
        [[ "$USE_EMOJI" == false ]] && q_i="${C_BOLD}${C_YELLOW}[CONFIRM]${C_RESET} "
        echo -n -e "${q_i}${C_BOLD}${C_RED}$(tf "Permanently delete snapshot '%s'? [y/N] " "$T_NAME")${C_RESET}"
        read -r confirm
        if i18n_is_yes "$confirm"; then 
            backend_delete_snapshot "$T_NAME" && ui_ok "$(tf "Snapshot '%s' deleted successfully." "$T_NAME")"
        else
            ui_info "$(t "Deletion aborted.")"
        fi
        exit 0
    fi
 
    if [[ "$DO_CREATE" == true ]]; then
        if [[ "$DRY_RUN" == true ]]; then
            local rendered_cmd
            rendered_cmd=$(_profile_render_template "${BACKEND_CREATE_CMD:-}" "" "")
            if [[ "$PORCELAIN" == true ]]; then
                backend_porcelain_output "ok" "" "dry-run"
            else
                echo -e "\n$(e 🔍)${C_CYAN}${C_BOLD}$(tf "[Dry Run: create — %s (%s)]" "$BACKEND_NAME" "$BACKEND_ID")${C_RESET}"
                echo "  $(tf "Command: %s" "$rendered_cmd")"
                if _profile_probe_current_backend "" ""; then
                    echo "  $(t "Status:  ready")"
                else
                    echo "  $(tf "Status:  NOT READY — %s" "$PROF_PROBE_ERR")"
                    [[ -n "$PROF_PROBE_HINT" ]] && echo "  $(tf "Hint:    %s" "$PROF_PROBE_HINT")"
                fi
            fi
        else
            if [[ "$PORCELAIN" != true ]]; then
                echo -e "\n$(e 📸)${C_CYAN}${C_BOLD}$(tf "[Phase: Create Snapshot (%s)]" "$BACKEND_NAME")${C_RESET}"
                ui_info "$(t "Creating snapshot...")"
            fi
            if backend_create_snapshot "$SNAP_TYPE" "$COMMENT" "$PRE_ID"; then
                if [[ "$PORCELAIN" == true ]]; then
                    backend_porcelain_output "ok" "$CREATED_SNAP_ID" ""
                else
                    ui_ok "$(tf "Snapshot created: %s" "${CREATED_SNAP_ID:-$(t "done")}")"
                fi
            else
                if [[ "$PORCELAIN" == true ]]; then
                    backend_porcelain_output "error" "" "Failed to create snapshot with backend $BACKEND_ID"
                fi
                exit 1
            fi
        fi
    fi
 
    if [[ "$DO_CLEANUP" == true ]]; then
        if [[ "$DRY_RUN" == true ]]; then
            if [[ "$PORCELAIN" != true ]]; then
                echo -e "\n$(e 🧹)${C_CYAN}${C_BOLD}$(tf "[Phase: Cleanup (%s)]" "$BACKEND_NAME")${C_RESET}"
            fi
            if [[ "$DO_CREATE" == true ]]; then
                [[ "$PORCELAIN" != true ]] && ui_info "$(tf "[dry-run] Would run cleanup (Limit: %s normal snapshot(s))." "$TEMP_LIMIT")"
            else
                local cp=false
                [[ -t 0 ]] && cp=true
                if ! _profile_can_run_sudo_cmd "${BACKEND_LIST_CMD:-}" "$cp"; then
                    [[ "$PORCELAIN" != true ]] && ui_warn "$(t "Skipping live cleanup preview in non-interactive dry-run mode (sudo required).")"
                    return 0
                fi
                local RAW
                RAW=$(backend_list_snapshots)
                local ALL=()
                mapfile -t ALL <<< "$RAW"
                local COUNT=0
                local S_NAME S_COMM
                for LINE in "${ALL[@]}"; do
                    [[ -z "$LINE" ]] && continue
                    S_NAME="${LINE%%|*}"
                    S_COMM="${LINE#*|}"
                    S_NAME=$(trim "$S_NAME")
                    S_COMM=$(trim "$S_COMM")
                    if [[ "$S_COMM" == *"[KEEP]"* && "$FORCE_DELETE" != "true" ]]; then
                        continue
                    fi
                    ((COUNT++))
                    if [[ $COUNT -gt $TEMP_LIMIT ]]; then
                        [[ "$PORCELAIN" != true ]] && echo "  $(tf "[dry-run] Would delete: %s" "$S_NAME")"
                    fi
                done
                [[ "$PORCELAIN" != true ]] && ui_info "$(t "[dry-run] No snapshots deleted.")"
            fi
            return 0
        fi
        if [[ "$PORCELAIN" != true ]]; then
            echo -e "\n$(e 🧹)${C_CYAN}${C_BOLD}$(tf "[Phase: Cleanup (%s)]" "$BACKEND_NAME")${C_RESET}"
            ui_info "$(tf "Cleaning up (Limit: %s normal)..." "$TEMP_LIMIT")"
        fi
        local RAW
        RAW=$(backend_list_snapshots)
        local ALL=()
        mapfile -t ALL <<< "$RAW"
        local COUNT=0
        local DEL=0
        local SKIPPED=0
        for LINE in "${ALL[@]}"; do
            [[ -z "$LINE" ]] && continue
            local S_NAME="${LINE%%|*}"
            local S_COMM="${LINE#*|}"
            S_NAME=$(trim "$S_NAME")
            S_COMM=$(trim "$S_COMM")
            if [[ "$S_COMM" == *"[KEEP]"* && "$FORCE_DELETE" != "true" ]]; then
                ((SKIPPED++))
                continue
            fi
            ((COUNT++))
            if [[ $COUNT -gt $TEMP_LIMIT ]]; then
                [[ "$PORCELAIN" != true ]] && echo -e "$(e 🗑️)${C_RED}$(t "Deleting:")${C_RESET} ${C_YELLOW}$S_NAME${C_RESET}"
                backend_delete_snapshot "$S_NAME" && ((DEL++))
            fi
        done
        if [[ "$PORCELAIN" != true ]]; then
            [[ $SKIPPED -gt 0 ]] && ui_info "$(tf "Skipped %s protected [KEEP] snapshots." "$SKIPPED")"
            ui_ok "$(tf "Cleanup finished. %s deleted." "${C_GREEN}${DEL}${C_RESET}")"
        fi
    fi
    [[ "$PORCELAIN" != true ]] && ui_ok "$(t "Tasks completed.")"
    return 0
}
