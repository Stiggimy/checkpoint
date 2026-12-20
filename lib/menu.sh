#!/usr/bin/env bash
# fzf --preview/--bind strings are single-quoted on purpose: fzf expands them.
# shellcheck disable=SC2016
# ==============================================================================
# Checkpoint Module: Interactive Settings & FZF Configuration Wizard
# ==============================================================================

if ! declare -f _chk_wizard_infer_backend_from_cmd >/dev/null 2>&1; then
    _chk_wiz_lib="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/wizard.sh"
    # shellcheck disable=SC1090
    [[ -f "$_chk_wiz_lib" ]] && source "$_chk_wiz_lib"
    unset _chk_wiz_lib
fi

manage_config() {
    if ! ensure_fzf; then return 1; fi
    local init_emoji=$USE_EMOJI; local init_color=$USE_COLOR; local init_limit=$DEFAULT_KEEP_LIMIT
    local init_keep=$ALWAYS_KEEP; local init_create=$ALWAYS_CREATE; local init_cleanup=$ALWAYS_CLEANUP
    local init_retries=$AUTO_RETRIES; local init_inf=$INFINITE_RETRIES
    local init_device=$SNAPSHOT_DEVICE
    local init_backend=$SNAPSHOT_BACKEND
    local init_profile=$SNAPSHOT_PROFILE
    local init_self_update_check=$SELF_UPDATE_CHECK
    local init_stall_timeout=$STALL_TIMEOUT
    local init_lang="${UI_LANG:-auto}"
    local last_idx=0
    local _prev_cache_key=""

    while true; do
        local _cur_prev_key="${UI_LANG:-auto}:${USE_EMOJI}:${USE_COLOR}"
        if [[ "$_cur_prev_key" != "$_prev_cache_key" ]]; then
        local prev_changelog
        prev_changelog=$(printf '%s\n%s\n\n%s\n\n%s\n' \
            "$(ui_heading "📜" "$(t "View Changelog / What's New")")" \
            "$(t "Browse version release notes and update history.")" \
            "$(t "Select this item to open the interactive version browser.")" \
            "$(display_changelog "latest" 2>/dev/null || true)")
        export CFG_PREV_CHANGELOG="$prev_changelog"

        local prev_dev
        prev_dev=$(printf '%s\n%s\n\n%s\n' \
            "$(ui_heading "🚧" "$(t "Features in Development (Upcoming)")")" \
            "$(t "Upcoming user-facing features planned for future releases.")" \
            "$(display_changelog "Unreleased" 2>/dev/null || true)")
        export CFG_PREV_DEV="$prev_dev"

        CFG_PREV_LIMIT="$(printf '%s\n%s\n\n%s\n\n%s\n%s\n\n%s\n%s\n\n%s' \
            "$(ui_heading "🔟" "$(t "Default Snapshot Limit")")" \
            "$(t "The maximum number of normal system snapshots to keep.")" \
            "$(t "When a new backup is created and this limit is exceeded, Checkpoint automatically deletes the oldest normal backup to prevent your disk from filling up.")" \
            "$(t "Important:")" \
            "$(t "Protected [KEEP] snapshots are NEVER counted toward this limit and are never auto-deleted.")" \
            "$(t "Example:")" \
            "$(t "Limit = 6. You have 6 backups. A 7th backup is taken; the 1st backup is safely pruned.")" \
            "$(t "Default: 6")")"
        CFG_PREV_KEEP="$(printf '%s\n%s\n\n%s\n%s\n\n%s\n%s\n\n%s' \
            "$(ui_heading "🔒" "$(t "Always Mark as [KEEP]")")" \
            "$(t "Permanently locks EVERY new snapshot created with the [KEEP] tag by default.")" \
            "$(t "Why use this?")" \
            "$(t "Guarantees no backups are ever automatically deleted.")" \
            "$(t "Warning:")" \
            "$(t "Because auto-cleanup will ignore them, your hard drive will eventually fill up unless you delete old backups manually via \"checkpoint -d\".")" \
            "$(t "Default: false")")"
        CFG_PREV_CREATE="$(printf '%s\n%s\n\n%s\n\n%s' \
            "$(ui_heading "🆕" "$(t "Always Create Snapshot")")" \
            "$(t "When ON, simply running \"checkpoint\" without flags will immediately create a new system snapshot.")" \
            "$(t "When OFF, running \"checkpoint\" without flags displays the interactive dashboard and backup list.")" \
            "$(t "Default: true")")"
        CFG_PREV_CLEAN="$(printf '%s\n%s\n\n%s' \
            "$(ui_heading "🧹" "$(t "Always Run Cleanup")")" \
            "$(t "When ON, running \"checkpoint\" without flags automatically prunes old unkept snapshots exceeding your limit.")" \
            "$(t "Default: true")")"
        CFG_PREV_BACKEND="$(printf '%s\n%s\n\n%s\n%s\n%s\n%s\n%s\n\n%s' \
            "$(ui_heading "🔌" "$(t "Snapshot Backend Management")")" \
            "$(t "Manage snapshot drivers, select the active backend orchestrator, or create custom snapshot backends via the guided wizard.")" \
            "$(t "• auto: Auto-detects the best installed backend (Snapper, Timeshift BTRFS, or Timeshift RSYNC).")" \
            "$(t "• timeshift-btrfs: Timeshift BTRFS subvolume mode.")" \
            "$(t "• timeshift-rsync: Timeshift RSYNC hardlink mode.")" \
            "$(t "• snapper: Snapper BTRFS subvolume mode.")" \
            "$(t "• custom: User-defined snapshot drivers in backends.d/")" \
            "$(t "Press Enter to open the Backend Manager.")")"
        CFG_PREV_PROFILE="$(printf '%s\n%s\n\n%s\n%s\n\n%s' \
            "$(ui_heading "🧩" "$(t "Multi-Target Snapshot Profile")")" \
            "$(t "Compose multiple snapshot targets or backend instances into one coordinated workflow (for example, snapshotting both / and /home with separate Snapper configs).")" \
            "$(t "• none: Standard single-backend mode (default).")" \
            "$(t "• Profiles live in ~/.config/checkpoint/profiles.d/*.conf or catalog/profiles/.")" \
            "$(t "Press Enter to manage or activate profiles.")")"
        CFG_PREV_DEVICE="$(printf '%s\n%s\n\n%s' \
            "$(ui_heading "💾" "$(t "Target Backup Device")")" \
            "$(t "Override the partition or external drive used to store snapshots (e.g. /dev/sdb1 or UUID).")" \
            "$(t "Leave blank/default to use your primary system partition or Timeshift default drive.")")"
        CFG_PREV_RETRIES="$(printf '%s\n%s\n\n%s' \
            "$(ui_heading "🔟" "$(t "Auto-Retries Limit")")" \
            "$(t "Number of times failed snapshot operations will be silently retried before prompting the user.")" \
            "$(t "Default: 1")")"
        CFG_PREV_STALL="$(printf '%s\n%s\n\n%s\n    %s\n\n%s' \
            "$(ui_heading "⏱️" "$(t "Stalled Operation Watchdog (STALL_TIMEOUT)")")" \
            "$(t "Monitors snapshot commands for output activity and triggers a stall alert if no progress is made for this timeframe.")" \
            "$(t "• If a snapshot freezes (e.g. filesystem lock or hung driver), Checkpoint alerts you with an audible bell and prompt:")" \
            "$(t "[W] Wait (extend time) | [T] Terminate & Escalate | [A] Abort")" \
            "$(t "Default: 0 (disabled)")")"
        CFG_PREV_INF="$(printf '%s\n%s\n\n%s' \
            "$(ui_heading "♾️" "$(t "Infinite Retries Mode")")" \
            "$(t "If enabled, snapshot commands loop endlessly until success (useful for unattended backup jobs on flaky hardware).")" \
            "$(t "Default: false")")"
        CFG_PREV_UPDATE="$(printf '%s\n%s\n\n%s\n%s\n%s\n%s\n%s\n\n%s' \
            "$(ui_heading "🔄" "$(t "Self-Update Check")")" \
            "$(t "Controls how Checkpoint checks for new versions and commits from GitHub.")" \
            "$(t "Modes:")" \
            "$(t "• prompt: Interactive banner asking [Y/n/a/d] when updates are found (Default)")" \
            "$(t "• notify: Non-intrusive notification banner only (never pauses CLI)")" \
            "$(t "• auto: Silently and automatically update Checkpoint before running tasks")" \
            "$(t "• off: Disable automatic update checks entirely")" \
            "$(t "Default: prompt")")"
        CFG_PREV_EMOJI="$(printf '%s\n%s\n\n%s' \
            "$(ui_heading "🎨" "$(t "Terminal Icons / Emojis")")" \
            "$(t "Display graphical icons. Disable if your terminal font shows empty boxes or question marks.")" \
            "$(t "Default: true")")"
        CFG_PREV_COLOR="$(printf '%s\n%s\n\n%s' \
            "$(ui_heading "🌈" "$(t "ANSI Syntax Colors")")" \
            "$(t "Color-codes commands, statuses, and headers for clarity.")" \
            "$(t "Default: true")")"
        CFG_PREV_LANG="$(printf '%s\n%s\n\n%s\n%s\n%s\n\n%s' \
            "$(ui_heading "🌐" "$(t "Interface Language")")" \
            "$(t "Choose the display language for Checkpoint menus and messages.")" \
            "$(t "• auto: Follow your system locale (LC_ALL / LANG).")" \
            "$(t "• en: English (built-in default).")" \
            "$(t "• Other installed languages from locale/*.mo.")" \
            "$(t "Default: auto")")"
        CFG_PREV_SAVE="$(printf '%s\n%s' \
            "$(ui_heading "💾" "$(t "Save and Return")")" \
            "$(t "Apply all changes to the Checkpoint configuration file permanently.")")"
        CFG_PREV_DISCARD="$(printf '%s\n%s' \
            "$(ui_heading "❌" "$(t "Discard and Exit")")" \
            "$(t "Close the menu and discard all changes made during this session.")")"
        CFG_PREV_HEADER="$(printf '%s\n%s' \
            "$(t "Section Header")" \
            "$(t "Select a setting below to see detailed explanations and examples.")")"
        CFG_PREV_DEFAULT="$(t "Select an option to see details and examples.")"
        export CFG_PREV_LIMIT CFG_PREV_KEEP CFG_PREV_CREATE CFG_PREV_CLEAN CFG_PREV_BACKEND \
            CFG_PREV_PROFILE CFG_PREV_DEVICE CFG_PREV_RETRIES CFG_PREV_STALL CFG_PREV_INF \
            CFG_PREV_UPDATE CFG_PREV_EMOJI CFG_PREV_COLOR CFG_PREV_LANG CFG_PREV_SAVE \
            CFG_PREV_DISCARD CFG_PREV_HEADER CFG_PREV_DEFAULT
        _prev_cache_key="$_cur_prev_key"
        fi

        local s_em; s_em="$(t "[OFF]")"; [[ "$USE_EMOJI" == true ]] && s_em="$(t "[ON ]")"
        local s_col; s_col="$(t "[OFF]")"; [[ "$USE_COLOR" == true ]] && s_col="$(t "[ON ]")"
        local s_lim="[$DEFAULT_KEEP_LIMIT]"
        local s_keep; s_keep="$(t "[OFF]")"; [[ "$ALWAYS_KEEP" == true ]] && s_keep="$(t "[ON ]")"
        local s_create; s_create="$(t "[OFF]")"; [[ "$ALWAYS_CREATE" == true ]] && s_create="$(t "[ON ]")"
        local s_clean; s_clean="$(t "[OFF]")"; [[ "$ALWAYS_CLEANUP" == true ]] && s_clean="$(t "[ON ]")"
        local s_backend="[$SNAPSHOT_BACKEND]"
        local s_prof="[${SNAPSHOT_PROFILE:-$(t "none")}]"
        local s_dev="[${SNAPSHOT_DEVICE:-$(t "default")}]"
        local s_ret="[$AUTO_RETRIES]"
        local s_stall; s_stall="$(t "[OFF]")"
        [[ -n "$STALL_TIMEOUT" && "$STALL_TIMEOUT" =~ ^[0-9]+$ && "$STALL_TIMEOUT" -gt 0 ]] && s_stall="[${STALL_TIMEOUT}s]"
        local s_inf; s_inf="$(t "[OFF]")"; [[ "$INFINITE_RETRIES" == true ]] && s_inf="$(t "[ON ]")"
        local s_upd="[${SELF_UPDATE_CHECK^^}]"
        local s_lang="[${UI_LANG:-auto}]"

        local opt=(
            "hdr_ret"$'\t'"$(t "--- RETENTION & PROTECTION ---")"
            "limit"$'\t'"$(e 🔟)$(t "Default Snapshot Limit")      $s_lim"
            "keep"$'\t'"$(e 🔒)$(t "Always Mark as [KEEP]")       $s_keep"
            "hdr_eng"$'\t'"$(t "--- SNAPSHOT ENGINE & TARGET ---")"
            "create"$'\t'"$(e 🆕)$(t "Always Create Snapshot")      $s_create"
            "cleanup"$'\t'"$(e 🧹)$(t "Always Run Cleanup")          $s_clean"
            "backend"$'\t'"$(e 🔌)$(t "Snapshot Backend")            $s_backend"
            "profile"$'\t'"$(e 🧩)$(t "Snapshot Profile")            $s_prof"
            "device"$'\t'"$(e 💾)$(t "Target Backup Device")        $s_dev"
            "hdr_err"$'\t'"$(t "--- ERROR HANDLING ---")"
            "retries"$'\t'"$(e 🔟)$(t "Auto-Retries Limit")          $s_ret"
            "stall"$'\t'"$(e ⏱️)$(t "Stalled Operation Watchdog")   $s_stall"
            "infinite"$'\t'"$(e ♾️)$(t "Infinite Retries Mode")       $s_inf"
            "update"$'\t'"$(e 🔄)$(t "Self-Update Check")           $s_upd"
            "hdr_vis"$'\t'"$(t "--- VISUAL STYLING ---")"
            "emoji"$'\t'"$(e 🎨)$(t "Terminal Icons / Emojis")     $s_em"
            "color"$'\t'"$(e 🌈)$(t "ANSI Syntax Colors")          $s_col"
            "ui_lang"$'\t'"$(e 🌐)$(t "Interface Language")          $s_lang"
            "hdr_info"$'\t'"$(t "--- INFORMATION ---")"
            "changelog"$'\t'"$(e 📜)$(t "View Changelog / What's New")"
            "dev"$'\t'"$(e 🚧)$(t "Features in Development")     $(t "[Preview]")"
            "sep"$'\t'"---"
            "save"$'\t'"$(e ✅)$(t "Save and Return")"
            "discard"$'\t'"$(e ❌)$(t "Discard and Exit")"
        )

        local bind_args=()
        [[ $last_idx -gt 0 ]] && bind_args=(--bind "start:pos($((last_idx + 1)))")

        local cfg_hdr
        cfg_hdr="$(tf "Checkpoint Settings (%s)" "$(tilde_path "$CONFIG_FILE")")"

        local choice
        choice=$(printf "%s\n" "${opt[@]}" | fzf --delimiter=$'\t' --with-nth=2.. --height 21 --reverse "${bind_args[@]}" \
            --header "$cfg_hdr" \
            --preview 'case {1} in
                changelog) printf "%s\n" "$CFG_PREV_CHANGELOG" ;;
                dev)       printf "%s\n" "$CFG_PREV_DEV" ;;
                limit)     printf "%s\n" "$CFG_PREV_LIMIT" ;;
                keep)      printf "%s\n" "$CFG_PREV_KEEP" ;;
                create)    printf "%s\n" "$CFG_PREV_CREATE" ;;
                cleanup)   printf "%s\n" "$CFG_PREV_CLEAN" ;;
                backend)   printf "%s\n" "$CFG_PREV_BACKEND" ;;
                profile)   printf "%s\n" "$CFG_PREV_PROFILE" ;;
                device)    printf "%s\n" "$CFG_PREV_DEVICE" ;;
                retries)   printf "%s\n" "$CFG_PREV_RETRIES" ;;
                stall)     printf "%s\n" "$CFG_PREV_STALL" ;;
                infinite)  printf "%s\n" "$CFG_PREV_INF" ;;
                update)    printf "%s\n" "$CFG_PREV_UPDATE" ;;
                emoji)     printf "%s\n" "$CFG_PREV_EMOJI" ;;
                color)     printf "%s\n" "$CFG_PREV_COLOR" ;;
                ui_lang)   printf "%s\n" "$CFG_PREV_LANG" ;;
                save)      printf "%s\n" "$CFG_PREV_SAVE" ;;
                discard)   printf "%s\n" "$CFG_PREV_DISCARD" ;;
                hdr_*)     printf "%s\n" "$CFG_PREV_HEADER" ;;
                *)         printf "%s\n" "$CFG_PREV_DEFAULT" ;;
            esac' --preview-window=right:55%:wrap)

        local key="${choice%%$'\t'*}"
        [[ -z "$choice" ]] && key="discard"

        local idx=0
        for item in "${opt[@]}"; do
            if [[ "${item%%$'\t'*}" == "$key" ]]; then last_idx=$idx; break; fi
            ((idx++))
        done

        case "$key" in
            limit)
                local input_limit
                read -r -p "$(tf "Enter new limit (number, current: %s): " "$DEFAULT_KEEP_LIMIT")" input_limit
                input_limit=$(trim "$input_limit")
                [[ "$input_limit" =~ ^[0-9]+$ ]] && DEFAULT_KEEP_LIMIT="$input_limit" ;;
            keep) [[ "$ALWAYS_KEEP" == true ]] && ALWAYS_KEEP=false || ALWAYS_KEEP=true ;;
            create) [[ "$ALWAYS_CREATE" == true ]] && ALWAYS_CREATE=false || ALWAYS_CREATE=true ;;
            cleanup) [[ "$ALWAYS_CLEANUP" == true ]] && ALWAYS_CLEANUP=false || ALWAYS_CLEANUP=true ;;
            backend)
                manage_backends_menu
                init_backend=$SNAPSHOT_BACKEND
                ;;
            profile)
                manage_profiles_menu
                init_profile=$SNAPSHOT_PROFILE
                ;;
            device)
                local input_dev
                local cur_dev="${SNAPSHOT_DEVICE:-$(t "default")}"
                echo -n "$(tf "Enter target backup device (e.g. /dev/sdb1 or UUID, or leave blank to clear, current: %s): " "$cur_dev")"
                read -r input_dev
                SNAPSHOT_DEVICE=$(trim "$input_dev")
                ;;
            retries)
                local input_retries
                read -r -p "$(tf "Enter retry limit (0 for always ask, current: %s): " "$AUTO_RETRIES")" input_retries
                input_retries=$(trim "$input_retries")
                [[ "$input_retries" =~ ^[0-9]+$ ]] && AUTO_RETRIES="$input_retries" ;;
            stall)
                local cur_st_disp
                cur_st_disp="$(t "0 (disabled)")"
                [[ -n "$STALL_TIMEOUT" && "$STALL_TIMEOUT" =~ ^[0-9]+$ && "$STALL_TIMEOUT" -gt 0 ]] && cur_st_disp="${STALL_TIMEOUT}s"
                printf '%s\n' "$(tf "Enter default inactivity timeout (e.g. 180s, 3m, 0 to disable) [current: %s]:" "$cur_st_disp")"
                local input_st
                read -r input_st
                input_st=$(trim "$input_st")
                if [[ "$input_st" == "0" || "$input_st" == "off" || "$input_st" == "disable"* ]]; then
                    STALL_TIMEOUT=0
                    ui_ok "$(t "Stalled operation watchdog disabled.")"
                elif [[ -n "$input_st" ]]; then
                    local parsed_st
                    parsed_st=$(parse_duration "$input_st")
                    if [[ "$parsed_st" =~ ^[0-9]+$ ]]; then
                        STALL_TIMEOUT="$parsed_st"
                        ui_ok "$(tf "Stalled operation watchdog set to %ss." "$STALL_TIMEOUT")"
                    else
                        ui_warn "$(t "Invalid duration format. Example: 180s, 3m, 300.")"
                    fi
                fi
                ;;
            infinite) [[ "$INFINITE_RETRIES" == true ]] && INFINITE_RETRIES=false || INFINITE_RETRIES=true ;;
            update)
                local modes=(
                    "prompt"$'\t'"$(e 💬)$(t "prompt  — Interactive banner: ask [Y/n/a/d] when update is available (Default)")"
                    "notify"$'\t'"$(e 🔔)$(t "notify  — Notification banner only (never pauses execution)")"
                    "auto"$'\t'"$(e ⚡)$(t "auto    — Automatically update before running tasks")"
                    "off"$'\t'"$(e 🚫)$(t "off     — Disable automatic self-update checks")"
                )
                local m_choice
                m_choice=$(printf "%s\n" "${modes[@]}" | fzf --delimiter=$'\t' --with-nth=2.. --height 10 --reverse \
                    --header "$(tf "Select Self-Update Check Mode (Current: %s)" "$SELF_UPDATE_CHECK")")
                local m_key="${m_choice%%$'\t'*}"
                case "$m_key" in
                    prompt|notify|auto|off) SELF_UPDATE_CHECK="$m_key" ;;
                esac
                ;;
            emoji) [[ "$USE_EMOJI" == true ]] && USE_EMOJI=false || USE_EMOJI=true ;;
            color) [[ "$USE_COLOR" == true ]] && USE_COLOR=false || USE_COLOR=true; setup_colors ;;
            ui_lang)
                local lang_pick
                lang_pick=$(i18n_available_langs | fzf --height 10 --reverse \
                    --header "$(tf "Select Interface Language (Current: %s)" "${UI_LANG:-auto}")")
                if [[ -n "$lang_pick" ]]; then
                    UI_LANG="$lang_pick"
                    i18n_init "$UI_LANG"
                fi
                ;;
            changelog)
                browse_changelog_interactive
                local r=$?
                if [[ $r -eq 2 ]]; then
                    echo ""
                    read -rp "$(t "Press Enter to return to settings menu...")" _dummy
                fi
                ;;
            dev)
                echo ""
                display_changelog "Unreleased"
                echo ""
                read -rp "$(t "Press Enter to return to settings menu...")" _dummy
                ;;
            save) save_config; ui_ok "$(t "Configuration updated.")"; break ;;
            discard)
                USE_EMOJI=$init_emoji; USE_COLOR=$init_color; DEFAULT_KEEP_LIMIT=$init_limit
                ALWAYS_KEEP=$init_keep; ALWAYS_CREATE=$init_create; ALWAYS_CLEANUP=$init_cleanup
                AUTO_RETRIES=$init_retries; INFINITE_RETRIES=$init_inf
                SNAPSHOT_DEVICE=$init_device
                SNAPSHOT_BACKEND=$init_backend
                SNAPSHOT_PROFILE=$init_profile
                SELF_UPDATE_CHECK=$init_self_update_check
                STALL_TIMEOUT=$init_stall_timeout
                UI_LANG="$init_lang"
                i18n_init "$UI_LANG"
                ui_info "$(t "Changes discarded.")"; break ;;
            *) continue ;;
        esac
    done
}

# ==============================================================================
# Checkpoint Backend Management & Custom Backend Wizard
# ==============================================================================

_get_backend_conf_val() {
    local file="$1"
    local key="$2"
    [[ ! -f "$file" ]] && return 1
    local val=""
    while IFS='=' read -r k v || [[ -n "$k" ]]; do
        [[ -z "$k" || "$k" == \#* ]] && continue
        k="${k#"${k%%[![:space:]]*}"}"; k="${k%"${k##*[![:space:]]}"}"
        if [[ "$k" == "$key" ]]; then
            v="${v#"${v%%[![:space:]]*}"}"; v="${v%"${v##*[![:space:]]}"}"
            if [[ "$v" == \"*\" && "$v" =~ ^\".*\"$ ]]; then
                v="${v#\"}"; v="${v%\"}"
            elif [[ "$v" == \'*\' && "$v" =~ ^\'.*\'$ ]]; then
                v="${v#\'}"; v="${v%\'}"
            fi
            val="$v"
            break
        fi
    done < "$file"
    echo "$val"
}

_render_backend_preview() {
    local conf="$1"
    if [[ ! -f "$conf" ]]; then
        printf '%s\n' "$(t "No configuration file found.")"
        return 1
    fi
    local b_id b_name b_emoji b_fmt b_boot b_pair b_req b_probe b_pri b_create b_list b_del b_parser
    b_id=$(_get_backend_conf_val "$conf" "BACKEND_ID")
    b_name=$(_get_backend_conf_val "$conf" "NAME")
    b_emoji=$(_get_backend_conf_val "$conf" "EMOJI")
    b_fmt=$(_get_backend_conf_val "$conf" "STORAGE_FORMAT")
    b_boot=$(_get_backend_conf_val "$conf" "CAP_BOOTABLE_SUBVOL")
    b_pair=$(_get_backend_conf_val "$conf" "CAP_PAIRED_PRE_POST")
    b_req=$(_get_backend_conf_val "$conf" "REQUIRES_CMD")
    b_probe=$(_get_backend_conf_val "$conf" "PROBE_ACTIVE_CMD")
    b_pri=$(_get_backend_conf_val "$conf" "PRIORITY")
    b_create=$(_get_backend_conf_val "$conf" "CREATE_CMD")
    b_list=$(_get_backend_conf_val "$conf" "LIST_CMD")
    b_del=$(_get_backend_conf_val "$conf" "DELETE_CMD")
    b_parser=$(_get_backend_conf_val "$conf" "LIST_PARSER")

    local req_status
    req_status="$(t "N/A")"
    if [[ -n "$b_req" ]]; then
        if command -v "$b_req" >/dev/null 2>&1; then
            req_status="$(tf "Installed (%s)" "$(command -v "$b_req")")"
        else
            req_status="$(tf "Missing from PATH (%s)" "$b_req")"
        fi
    fi

    local probe_status
    probe_status="$(t "N/A")"
    if [[ -n "$b_probe" ]]; then
        if eval "$b_probe" >/dev/null 2>&1; then
            probe_status="$(t "Active / Verified")"
        else
            probe_status="$(t "Inactive / Check Failed")"
        fi
    fi

    local none_lbl
    none_lbl="$(t "(none)")"
    ui_heading "${b_emoji:-📸}" "${b_name} (${b_id})"
    echo -e "$(tf "Storage Format:      %s" "${b_fmt:-custom}")"
    echo -e "$(tf "Required Binary:     %s [%s]" "${b_req:-$(t "none")}" "$req_status")"
    echo -e "$(tf "Probe Status:        %s" "$probe_status")"
    echo -e "$(tf "Priority:            %s" "${b_pri:-0}")"
    echo -e "$(tf "Bootable Subvolume:  %s" "${b_boot:-false}")"
    echo -e "$(tf "Paired Pre/Post:     %s" "${b_pair:-false}")"
    echo -e "$(tf "Config Location:     %s" "$conf")"
    ui_rule 46
    echo -e "$(t "Create Command:")\n  ${b_create:-$none_lbl}"
    echo -e "$(t "List Command:")\n  ${b_list:-$none_lbl}"
    echo -e "$(t "Delete Command:")\n  ${b_del:-$none_lbl}"
    [[ -n "$b_parser" ]] && echo -e "$(t "List Parser:")\n  ${b_parser}"
}

_backend_wizard_advanced_menu() {
    ADV_PREV_BOOTABLE="$(printf '%s\n%s' "$(ui_heading "🚀" "$(t "Bootable Subvolume")")" "$(t "Flag indicating whether this snapshot backend creates bootable filesystem snapshots capable of bootloader integration.")")"
    ADV_PREV_PAIRED="$(printf '%s\n%s' "$(ui_heading "🔄" "$(t "Paired Pre/Post Tracking")")" "$(t "Enables Checkpoint/Advance paired rollback transaction hooks (taking matched pre-update and post-update snapshots).")")"
    ADV_PREV_PROBE="$(printf '%s\n%s' "$(ui_heading "🔍" "$(t "Active Probe Command")")" "$(t "Command evaluated during auto-probe to test if the backend is configured on the host machine.")")"
    ADV_PREV_PRIORITY="$(printf '%s\n%s' "$(ui_heading "🔢" "$(t "Auto-Detection Priority")")" "$(t "Integer priority used by auto-mode when multiple backends are available. Higher numbers take precedence.")")"
    ADV_PREV_PRECREATE="$(printf '%s\n%s' "$(ui_heading "⚡" "$(t "Pre-Create Hook Command")")" "$(t "Command evaluated immediately before snapshot creation (e.g. unmounting stale mount points).")")"
    ADV_PREV_REGEX="$(printf '%s\n%s' "$(ui_heading "🆔" "$(t "Extract ID Regex Pattern")")" "$(t "Regular expression used to extract created snapshot ID from create command stdout/stderr.")")"
    ADV_PREV_SUBVOL="$(printf '%s\n%s' "$(ui_heading "📁" "$(t "Subvolume Path Template")")" "$(t "Filesystem path template to snapshot subvolume (e.g. \"\${ROOT_SUBVOL}/.snapshots/\${SNAPSHOT_ID}/snapshot\").")")"
    ADV_PREV_RESTORE="$(printf '%s\n%s' "$(ui_heading "⏪" "$(t "Restore Command")")" "$(t "Command executed by checkpoint restore. Use \$SNAPSHOT as placeholder for the chosen snapshot ID.")")"
    ADV_PREV_IVARS="$(printf '%s\n%s' "$(ui_heading "🧩" "$(t "Instance Variables")")" "$(t "Comma-separated env var names (e.g. SNAPSHOT_DEVICE) that multi-target profiles can override per target.")")"
    ADV_PREV_DEFAULT="$(t "Select an advanced setting to configure.")"
    export ADV_PREV_BOOTABLE ADV_PREV_PAIRED ADV_PREV_PROBE ADV_PREV_PRIORITY ADV_PREV_PRECREATE \
        ADV_PREV_REGEX ADV_PREV_SUBVOL ADV_PREV_RESTORE ADV_PREV_IVARS ADV_PREV_DEFAULT

    while true; do
        local none_disp
        none_disp="$(t "(none)")"
        local adv_opts=(
            "bootable"$'\t'"$(e 🚀)$(t "Bootable Subvolume Subsystem")  [$b_bootable]"
            "paired"$'\t'"$(e 🔄)$(t "Paired Pre/Post Tracking")     [$b_paired]"
            "probe"$'\t'"$(e 🔍)$(t "Active Probe Command")         [${b_probe:-$none_disp}]"
            "priority"$'\t'"$(e 🔢)$(t "Auto-Detection Priority")      [$b_priority]"
            "precreate"$'\t'"$(e ⚡)$(t "Pre-Create Hook Command")      [${b_pre_create:-$none_disp}]"
            "regex"$'\t'"$(e 🆔)$(t "Extract ID Regex Pattern")     [${b_extract_regex:-$none_disp}]"
            "subvol"$'\t'"$(e 📁)$(t "Subvolume Path Template")      [${b_subvol_template:-$none_disp}]"
            "restore"$'\t'"$(e ⏪)$(t "Restore Command")              [${b_restore:-$none_disp}]"
            "ivars"$'\t'"$(e 🧩)$(t "Instance Variables")           [${b_instance_vars:-$none_disp}]"
            "sep"$'\t'"---"
            "return"$'\t'"$(e ↩️)$(t "Return to Review Screen")"
        )
        local adv_choice
        adv_choice=$(printf "%s\n" "${adv_opts[@]}" | fzf --delimiter=$'\t' --with-nth=2.. --height 16 --reverse \
            --header "$(t "Advanced Backend Capabilities & Driver Hooks")" \
            --preview 'case {1} in
                bootable)  printf "%s\n" "$ADV_PREV_BOOTABLE" ;;
                paired)    printf "%s\n" "$ADV_PREV_PAIRED" ;;
                probe)     printf "%s\n" "$ADV_PREV_PROBE" ;;
                priority)  printf "%s\n" "$ADV_PREV_PRIORITY" ;;
                precreate) printf "%s\n" "$ADV_PREV_PRECREATE" ;;
                regex)     printf "%s\n" "$ADV_PREV_REGEX" ;;
                subvol)    printf "%s\n" "$ADV_PREV_SUBVOL" ;;
                restore)   printf "%s\n" "$ADV_PREV_RESTORE" ;;
                ivars)     printf "%s\n" "$ADV_PREV_IVARS" ;;
                *)         printf "%s\n" "$ADV_PREV_DEFAULT" ;;
            esac' --preview-window=right:55%:wrap)

        local adv_key="${adv_choice%%$'\t'*}"
        [[ -z "$adv_choice" || "$adv_key" == "return" ]] && break

        local none_word
        none_word="$(t "none")"
        case "$adv_key" in
            bootable)
                [[ "$b_bootable" == "true" ]] && b_bootable="false" || b_bootable="true" ;;
            paired)
                [[ "$b_paired" == "true" ]] && b_paired="false" || b_paired="true" ;;
            probe)
                echo -n "$(tf "Enter Probe Command [current: %s, 'none' to clear]: " "${b_probe:-$none_word}")"
                local n_pr; read -r n_pr; n_pr=$(trim "$n_pr")
                if [[ "$n_pr" == "none" || "$n_pr" == "-" ]]; then b_probe=""
                elif [[ -n "$n_pr" ]]; then b_probe="$n_pr"; fi ;;
            priority)
                echo -n "$(tf "Enter Priority [current: %s]: " "$b_priority")"
                local n_pri; read -r n_pri; n_pri=$(trim "$n_pri")
                [[ "$n_pri" =~ ^[0-9]+$ ]] && b_priority="$n_pri" ;;
            precreate)
                echo -n "$(tf "Enter Pre-Create Command [current: %s, 'none' to clear]: " "${b_pre_create:-$none_word}")"
                local n_pc; read -r n_pc; n_pc=$(trim "$n_pc")
                if [[ "$n_pc" == "none" || "$n_pc" == "-" ]]; then b_pre_create=""
                elif [[ -n "$n_pc" ]]; then b_pre_create="$n_pc"; fi ;;
            regex)
                echo -n "$(tf "Enter Extract ID Regex [current: %s, 'none' to clear]: " "${b_extract_regex:-$none_word}")"
                local n_rx; read -r n_rx; n_rx=$(trim "$n_rx")
                if [[ "$n_rx" == "none" || "$n_rx" == "-" ]]; then b_extract_regex=""
                elif [[ -n "$n_rx" ]]; then b_extract_regex="$n_rx"; fi ;;
            subvol)
                echo -n "$(tf "Enter Subvolume Path Template [current: %s, 'none' to clear]: " "${b_subvol_template:-$none_word}")"
                local n_tm; read -r n_tm; n_tm=$(trim "$n_tm")
                if [[ "$n_tm" == "none" || "$n_tm" == "-" ]]; then b_subvol_template=""
                elif [[ -n "$n_tm" ]]; then b_subvol_template="$n_tm"; fi ;;
            restore)
                echo -n "$(tf "Enter Restore Command (use \$SNAPSHOT) [current: %s, 'none' to clear]: " "${b_restore:-$none_word}")"
                local n_rs; read -r n_rs; n_rs=$(trim "$n_rs")
                if [[ "$n_rs" == "none" || "$n_rs" == "-" ]]; then b_restore=""
                elif [[ -n "$n_rs" ]]; then b_restore="$n_rs"; fi ;;
            ivars)
                echo -n "$(tf "Enter Instance Variable names (comma-separated) [current: %s, 'none' to clear]: " "${b_instance_vars:-$none_word}")"
                local n_iv; read -r n_iv; n_iv=$(trim "$n_iv")
                if [[ "$n_iv" == "none" || "$n_iv" == "-" ]]; then b_instance_vars=""
                elif [[ -n "$n_iv" ]]; then b_instance_vars="$n_iv"; fi ;;
        esac
    done
}

_chk_backend_sync_locals_to_wiz() {
    WIZ_B_ID="$b_id"
    WIZ_B_NAME="$b_name"
    WIZ_B_EMOJI="$b_emoji"
    WIZ_B_STORAGE="$b_storage"
    WIZ_B_BOOTABLE="$b_bootable"
    WIZ_B_PAIRED="$b_paired"
    WIZ_B_REQUIRES="$b_requires"
    WIZ_B_PROBE="$b_probe"
    WIZ_B_PRIORITY="$b_priority"
    WIZ_B_CREATE="$b_create"
    WIZ_B_LIST="$b_list"
    WIZ_B_DELETE="$b_delete"
    WIZ_B_PARSER="$b_parser"
    WIZ_B_PRE_CREATE="$b_pre_create"
    WIZ_B_EXTRACT_REGEX="$b_extract_regex"
    WIZ_B_SUBVOL_TEMPLATE="$b_subvol_template"
    WIZ_B_RESTORE="$b_restore"
    WIZ_B_INSTANCE_VARS="$b_instance_vars"
}

_chk_backend_sync_wiz_to_locals() {
    b_id="$WIZ_B_ID"
    b_name="$WIZ_B_NAME"
    b_emoji="${WIZ_B_EMOJI:-📸}"
    b_storage="${WIZ_B_STORAGE:-custom}"
    b_bootable="${WIZ_B_BOOTABLE:-false}"
    b_paired="${WIZ_B_PAIRED:-false}"
    b_requires="$WIZ_B_REQUIRES"
    b_probe="$WIZ_B_PROBE"
    b_priority="${WIZ_B_PRIORITY:-15}"
    b_create="$WIZ_B_CREATE"
    b_list="$WIZ_B_LIST"
    b_delete="$WIZ_B_DELETE"
    b_parser="$WIZ_B_PARSER"
    b_pre_create="$WIZ_B_PRE_CREATE"
    b_extract_regex="$WIZ_B_EXTRACT_REGEX"
    b_subvol_template="$WIZ_B_SUBVOL_TEMPLATE"
    b_restore="$WIZ_B_RESTORE"
    b_instance_vars="$WIZ_B_INSTANCE_VARS"
}

backend_wizard() {
    local edit_conf="$1"
    local is_edit=false
    [[ -n "$edit_conf" && -f "$edit_conf" ]] && is_edit=true

    _chk_wizard_reset_backend_fields
    local b_id="" b_name="" b_emoji="📸" b_storage="custom"
    local b_bootable="false" b_paired="false" b_requires=""
    local b_probe="" b_priority="15" b_create="" b_list=""
    local b_delete="" b_parser="" b_pre_create="" b_extract_regex=""
    local b_subvol_template="" b_restore="" b_instance_vars=""
    local resumed_draft="" has_progress=false

    local _bwiz_sigint=false
    local _prev_bsig
    _prev_bsig=$(trap -p SIGINT || true)
    trap '_bwiz_sigint=true' SIGINT

    _chk_bwiz_cleanup_trap() {
        if [[ -n "$_prev_bsig" ]]; then
            eval "$_prev_bsig"
        else
            trap - SIGINT
        fi
    }

    if [[ "$is_edit" == true ]]; then
        has_progress=true
        b_id=$(_get_backend_conf_val "$edit_conf" "BACKEND_ID")
        b_name=$(_get_backend_conf_val "$edit_conf" "NAME")
        b_emoji=$(_get_backend_conf_val "$edit_conf" "EMOJI")
        b_storage=$(_get_backend_conf_val "$edit_conf" "STORAGE_FORMAT")
        b_bootable=$(_get_backend_conf_val "$edit_conf" "CAP_BOOTABLE_SUBVOL")
        b_paired=$(_get_backend_conf_val "$edit_conf" "CAP_PAIRED_PRE_POST")
        b_requires=$(_get_backend_conf_val "$edit_conf" "REQUIRES_CMD")
        b_probe=$(_get_backend_conf_val "$edit_conf" "PROBE_ACTIVE_CMD")
        b_priority=$(_get_backend_conf_val "$edit_conf" "PRIORITY")
        b_create=$(_get_backend_conf_val "$edit_conf" "CREATE_CMD")
        b_list=$(_get_backend_conf_val "$edit_conf" "LIST_CMD")
        b_delete=$(_get_backend_conf_val "$edit_conf" "DELETE_CMD")
        b_parser=$(_get_backend_conf_val "$edit_conf" "LIST_PARSER")
        b_pre_create=$(_get_backend_conf_val "$edit_conf" "PRE_CREATE_CMD")
        b_extract_regex=$(_get_backend_conf_val "$edit_conf" "EXTRACT_ID_REGEX")
        b_subvol_template=$(_get_backend_conf_val "$edit_conf" "SUBVOL_PATH_TEMPLATE")
        b_restore=$(_get_backend_conf_val "$edit_conf" "RESTORE_CMD")
        b_instance_vars=$(_get_backend_conf_val "$edit_conf" "INSTANCE_VARS")
    else
        # Check for saved partial backend drafts
        local -a bd_rows=()
        local bd_line
        while IFS= read -r bd_line; do
            [[ -n "$bd_line" ]] && bd_rows+=("$bd_line")
        done < <(_chk_wizard_list_backend_drafts)

        if [[ ${#bd_rows[@]} -gt 0 ]]; then
            local bd_opts=()
            local d_path d_name d_cmd d_saved
            for bd_line in "${bd_rows[@]}"; do
                IFS='|' read -r d_path d_name d_cmd d_saved <<< "$bd_line"
                bd_opts+=("$(tf "%sResume Draft: %s — %s (saved %s)" "$(e 📝)" "$d_name" "$d_cmd" "$d_saved")"$'\t'"resume:$d_path")
            done
            bd_opts+=("$(e ✨)$(t "Start Fresh (New Snapshot Backend)")"$'\t'"fresh")
            bd_opts+=("$(e 🗑️)$(t "Delete All Saved Backend Drafts")"$'\t'"clear")
            bd_opts+=("$(e ❌)$(t "Cancel")"$'\t'"cancel")

            local bd_pick
            bd_pick=$(printf "%s\n" "${bd_opts[@]}" | fzf --delimiter=$'\t' --with-nth=1 --height 12 --reverse \
                --header "$(t "Saved Partial Backend Drafts Found")")
            local bd_meta="${bd_pick#*$'\t'}"
            if [[ -z "$bd_pick" || "$bd_meta" == "cancel" ]]; then
                _chk_bwiz_cleanup_trap
                ui_info "$(t "Wizard cancelled.")"
                return 0
            elif [[ "$bd_meta" == "clear" ]]; then
                for bd_line in "${bd_rows[@]}"; do
                    IFS='|' read -r d_path _ _ _ <<< "$bd_line"
                    _chk_wizard_delete_draft "$d_path"
                done
                ui_ok "$(t "Cleared saved backend drafts.")"
            elif [[ "$bd_meta" == resume:* ]]; then
                resumed_draft="${bd_meta#resume:}"
                if _chk_wizard_load_backend_draft "$resumed_draft"; then
                    _chk_backend_sync_wiz_to_locals
                    has_progress=true
                    ui_ok "$(tf "Resumed draft '%s'." "${b_name:-$b_id}")"
                fi
            fi
        fi

        ui_info "$(t "Add New Snapshot Backend Wizard")"
        echo -e "${C_DIM}$(t "Enter your snapshot command and Checkpoint will auto-fill what it can.")${C_RESET}\n"

        BWIZ_PREV_EXPRESS="$(printf '%s\n%s\n%s\n%s' \
            "$(ui_heading "⚡" "$(t "Express Setup (Fastest)")")" \
            "$(t "1. Enter the command used to create a snapshot.")" \
            "$(t "2. Checkpoint automatically detects the tool binary, generates a clean ID, and pulls matching list/delete/restore defaults from catalog recipes when available.")" \
            "$(t "3. Confirm the name & ID and save in one click (or review/tweak any field).")")"
        BWIZ_PREV_COMP="$(printf '%s\n%s\n%s\n%s\n%s\n%s\n\n%s' \
            "$(ui_heading "🧭" "$(t "Comprehensive Walkthrough")")" \
            "$(t "Step-by-step guided setup with plain-language explanations and copy-paste examples for every setting:")" \
            "$(t "• Create command & auto-detected binary")" \
            "$(t "• Storage format & capabilities")" \
            "$(t "• Listing, deletion & active check commands")" \
            "$(t "• Full Review & Save screen")" \
            "$(t "You can save a partial draft anytime if you exit early.")")"
        export BWIZ_PREV_EXPRESS BWIZ_PREV_COMP

        local wiz_modes=(
            "express"$'\t'"$(e ⚡)$(t "Express Setup (Recommended)    — Enter create command; auto-infers defaults in 1–2 steps")"
            "comprehensive"$'\t'"$(e 🧭)$(t "Comprehensive Walkthrough      — Step-by-step setup with plain-language guides & examples")"
        )
        local w_choice
        w_choice=$(printf "%s\n" "${wiz_modes[@]}" | fzf --delimiter=$'\t' --with-nth=2.. --height 8 --reverse \
            --header "$(t "Select Setup Mode")" \
            --preview 'case {1} in
                express)       printf "%s\n" "$BWIZ_PREV_EXPRESS" ;;
                comprehensive) printf "%s\n" "$BWIZ_PREV_COMP" ;;
            esac' --preview-window=right:55%:wrap)

        local w_key="${w_choice%%$'\t'*}"
        if [[ -z "$w_choice" || "$_bwiz_sigint" == true ]]; then
            _bwiz_sigint=false
            if [[ "$has_progress" == true ]]; then
                _chk_backend_sync_locals_to_wiz
                _chk_wizard_confirm_exit "backend" true "$resumed_draft"
                [[ "$WIZ_EXIT_ACTION" != "continue" ]] && { _chk_bwiz_cleanup_trap; return 0; }
            else
                _chk_bwiz_cleanup_trap
                ui_info "$(t "Wizard cancelled.")"
                return 0
            fi
        fi

        local is_express=true
        [[ "$w_key" == "comprehensive" ]] && is_express=false

        # Step 1 (Command-First): Create Snapshot Command
        while true; do
            echo -e "\n${C_BOLD}$(t "Step 1: Create Snapshot Command")${C_RESET}"
            printf '%s\n' "$(t "What command creates a snapshot with your tool?")"
            printf '%s\n' "$(t "Placeholders you can use: \$COMMENT (snapshot label), \$SNAP_TYPE, \$PRE_ID")"
            echo -e "${C_DIM}$(t "Copy-paste examples:  sudo zfs snapshot pool/root@\$COMMENT   |   sudo mytool create \"\$COMMENT\"")${C_RESET}"
            local c_prompt
            c_prompt="$(t "Create Command")"
            [[ -n "$b_create" ]] && c_prompt="$(tf "Create Command [Enter to keep: %s]" "$b_create")"
            echo -n "${c_prompt}: "
            local in_create=""
            if ! read -r in_create || [[ "$_bwiz_sigint" == true ]]; then
                _bwiz_sigint=false
                _chk_backend_sync_locals_to_wiz
                _chk_wizard_confirm_exit "backend" "$has_progress" "$resumed_draft"
                [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
                _chk_bwiz_cleanup_trap
                return 0
            fi
            in_create=$(trim "$in_create")
            if [[ -z "$in_create" ]]; then
                if [[ -n "$b_create" ]]; then
                    break
                fi
                _chk_backend_sync_locals_to_wiz
                _chk_wizard_confirm_exit "backend" "$has_progress" "$resumed_draft"
                [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
                _chk_bwiz_cleanup_trap
                [[ "$has_progress" != true ]] && ui_info "$(t "Wizard cancelled.")"
                return 0
            fi

            if [[ "$in_create" != "$b_create" || -z "$resumed_draft" ]]; then
                _chk_wizard_infer_backend_from_cmd "$in_create"
                _chk_backend_sync_wiz_to_locals
            fi
            has_progress=true
            break
        done

        # Show auto-detected settings card
        echo -e "\n${C_CYAN}${C_BOLD}$(t "Auto-Detected Backend Settings:")${C_RESET}"
        echo "  • $(tf "Create command:  %s" "$b_create")"
        echo "  • $(tf "Required binary: %s" "${b_requires:-$(t "(none detected)")}")"
        echo "  • $(tf "Suggested ID:    %s" "$b_id")"
        echo "  • $(tf "Storage format:  %s" "$b_storage")"
        echo "  • $(tf "List command:    %s" "${b_list:-$(t "(not configured yet)")}")"
        echo "  • $(tf "Delete command:  %s" "${b_delete:-$(t "(not configured yet)")}")"
        if [[ -n "$WIZ_B_INFER_NOTES" ]]; then
            while IFS= read -r nline; do
                [[ -n "$nline" ]] && echo -e "  ${C_DIM}ℹ $nline${C_RESET}"
            done <<< "$WIZ_B_INFER_NOTES"
        fi

        # Step 2: Confirm Display Name & Backend ID
        local def_name="${b_name:-$(t "Custom Backend")}"
        while true; do
            echo -e "\n${C_BOLD}$(t "Step 2: Display Name & Short ID")${C_RESET}"
            echo -n "$(tf "Display Name [Enter for '%s']: " "$def_name")"
            local in_name=""
            if ! read -r in_name || [[ "$_bwiz_sigint" == true ]]; then
                _bwiz_sigint=false
                _chk_backend_sync_locals_to_wiz
                _chk_wizard_confirm_exit "backend" true "$resumed_draft"
                [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
                _chk_bwiz_cleanup_trap
                return 0
            fi
            in_name=$(trim "$in_name")
            [[ -n "$in_name" ]] && b_name="$in_name" || b_name="$def_name"
            break
        done

        local def_id="${b_id:-custom-backend}"
        while true; do
            echo -n "$(tf "Backend ID (letters, numbers, '-', '_') [Enter for '%s']: " "$def_id")"
            local in_id=""
            if ! read -r in_id || [[ "$_bwiz_sigint" == true ]]; then
                _bwiz_sigint=false
                _chk_backend_sync_locals_to_wiz
                _chk_wizard_confirm_exit "backend" true "$resumed_draft"
                [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
                _chk_bwiz_cleanup_trap
                return 0
            fi
            in_id=$(trim "$in_id")
            [[ -z "$in_id" ]] && in_id="$def_id"
            if [[ ! "$in_id" =~ ^[a-zA-Z0-9_-]+$ ]]; then
                ui_error "$(t "Use only letters, numbers, hyphens, and underscores.")"
                continue
            fi
            in_id="${in_id,,}"
            local c_dir
            c_dir=$(get_backends_catalog_dir)
            if [[ -f "$BACKENDS_USER_DIR/${in_id}.conf" || ( -n "$c_dir" && -f "$c_dir/${in_id}.conf" ) ]]; then
                ui_error "$(tf "Backend ID '%s' already exists. Choose another ID." "$in_id")"
                continue
            fi
            b_id="$in_id"
            break
        done

        if [[ "$is_express" == true ]]; then
            while true; do
                local exp_opts=(
                    "save_active"$'\t'"$(e 🚀)$(tf "Save & Set as Active Backend    — Save '%s' and switch to it now" "$b_name")"
                    "save"$'\t'"$(e 💾)$(t "Save Backend (Keep Current)     — Save without changing your active backend")"
                    "review"$'\t'"$(e 🔧)$(t "Review / Customize Any Field    — Add or edit list, delete, restore, or probe commands")"
                    "exit"$'\t'"$(e ❌)$(t "Exit Wizard                     — Save a partial draft or discard")"
                )
                local exp_pick
                exp_pick=$(printf "%s\n" "${exp_opts[@]}" | fzf --delimiter=$'\t' --with-nth=2.. --height 9 --reverse \
                    --header "$(tf "Express Summary for '%s' (%s)" "$b_name" "$b_id")")
                local exp_key="${exp_pick%%$'\t'*}"
                if [[ -z "$exp_pick" || "$exp_key" == "exit" || "$_bwiz_sigint" == true ]]; then
                    _bwiz_sigint=false
                    _chk_backend_sync_locals_to_wiz
                    _chk_wizard_confirm_exit "backend" true "$resumed_draft"
                    [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
                    _chk_bwiz_cleanup_trap
                    return 0
                elif [[ "$exp_key" == "save_active" ]]; then
                    save_custom_backend "$b_id" "$b_name" "$b_emoji" "$b_storage" "$b_bootable" "$b_paired" "$b_requires" "$b_probe" "$b_priority" "$b_create" "$b_list" "$b_delete" "$b_parser" "$b_pre_create" "$b_extract_regex" "$b_subvol_template" "" "$b_restore" "$b_instance_vars"
                    SNAPSHOT_BACKEND="$b_id"
                    save_config
                    _chk_wizard_delete_draft "$resumed_draft"
                    ui_ok "$(tf "Custom backend '%s' (%s) saved and set as active backend." "$b_name" "$b_id")"
                    _chk_bwiz_cleanup_trap
                    return 0
                elif [[ "$exp_key" == "save" ]]; then
                    save_custom_backend "$b_id" "$b_name" "$b_emoji" "$b_storage" "$b_bootable" "$b_paired" "$b_requires" "$b_probe" "$b_priority" "$b_create" "$b_list" "$b_delete" "$b_parser" "$b_pre_create" "$b_extract_regex" "$b_subvol_template" "" "$b_restore" "$b_instance_vars"
                    _chk_wizard_delete_draft "$resumed_draft"
                    ui_ok "$(tf "Custom backend '%s' (%s) saved." "$b_name" "$b_id")"
                    _chk_bwiz_cleanup_trap
                    return 0
                else
                    break
                fi
            done
        else
            # Comprehensive Walkthrough (pre-filled from inference; ESC offers safe draft exit)
            # Step 3: Binary Check
            while true; do
                local req_disp="${b_requires:-$(t "(none)")}"
                echo -e "\n${C_BOLD}$(t "Step 3: Required Program Check (REQUIRES_CMD)")${C_RESET}"
                printf '%s\n' "$(t "Checkpoint verifies this command exists before running.")"
                echo -e "${C_DIM}$(tf "Tip: Press Enter to keep '%s', or type 'none' to clear." "$req_disp")${C_RESET}"
                echo -n "$(tf "Required binary [Enter to keep '%s']: " "$req_disp")"
                local in_req=""
                if ! read -r in_req || [[ "$_bwiz_sigint" == true ]]; then
                    _bwiz_sigint=false
                    _chk_backend_sync_locals_to_wiz
                    _chk_wizard_confirm_exit "backend" true "$resumed_draft"
                    [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
                    _chk_bwiz_cleanup_trap
                    return 0
                fi
                in_req=$(trim "$in_req")
                if [[ "$in_req" == "none" || "$in_req" == "-" || "$in_req" == "clear" ]]; then
                    b_requires=""
                elif [[ -n "$in_req" ]]; then
                    b_requires="$in_req"
                fi
                break
            done

            # Step 4: Storage Format & Capabilities
            while true; do
                echo -e "\n${C_BOLD}$(t "Step 4: Storage Format & Capabilities")${C_RESET}"
                local fmt_choices=(
                    "btrfs"$'\t'"$(t "btrfs    — BTRFS subvolume copy-on-write snapshotting")"
                    "zfs"$'\t'"$(t "zfs      — ZFS dataset snapshotting")"
                    "rsync"$'\t'"$(t "rsync    — File-based hardlink rsync snapshotting")"
                    "lvm"$'\t'"$(t "lvm      — LVM thin-pool volume snapshotting")"
                    "custom"$'\t'"$(t "custom   — Generic or custom snapshot mechanism")"
                )
                local sel_fmt
                sel_fmt=$(printf "%s\n" "${fmt_choices[@]}" | fzf --delimiter=$'\t' --with-nth=2.. --height 8 --reverse \
                    --header "$(tf "Select Storage Format for '%s' (Current: %s)" "$b_name" "$b_storage")")
                if [[ -z "$sel_fmt" || "$_bwiz_sigint" == true ]]; then
                    _bwiz_sigint=false
                    _chk_backend_sync_locals_to_wiz
                    _chk_wizard_confirm_exit "backend" true "$resumed_draft"
                    [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
                    _chk_bwiz_cleanup_trap
                    return 0
                fi
                local fmt_key="${sel_fmt%%$'\t'*}"
                case "$fmt_key" in
                    zfs|rsync|lvm|btrfs) b_storage="$fmt_key" ;;
                    *)                   b_storage="custom" ;;
                esac
                break
            done

            echo -n "$(tf "Is this snapshot format bootable from your bootloader menu? [y/N] (current: %s): " "$b_bootable")"
            local in_boot=""
            read -r in_boot || true
            i18n_is_yes "${in_boot:0:1}" && b_bootable="true"

            echo -n "$(tf "Does this tool support linked pre/post update pairs? [y/N] (current: %s): " "$b_paired")"
            local in_pair=""
            read -r in_pair || true
            i18n_is_yes "${in_pair:0:1}" && b_paired="true"

            # Step 5: Listing, Deletion & Restore
            local none_disp
            none_disp="$(t "(none)")"
            echo -e "\n${C_BOLD}$(t "Step 5: Snapshot List, Delete & Restore Commands")${C_RESET}"
            echo -e "${C_DIM}$(t "Copy-paste example (List):   sudo zfs list -t snapshot -o name,creation -H")${C_RESET}"
            echo -n "$(tf "List Command [Enter to keep '%s']: " "${b_list:-$none_disp}")"
            local in_list=""
            read -r in_list || true
            in_list=$(trim "$in_list")
            [[ -n "$in_list" ]] && b_list="$in_list"

            if [[ -n "$b_list" ]]; then
                echo -n "$(tf "List Parser pipeline producing 'ID | DESCRIPTION' [Enter to keep '%s']: " "${b_parser:-$(t "(raw)")}")"
                local in_parser=""
                read -r in_parser || true
                in_parser=$(trim "$in_parser")
                [[ -n "$in_parser" ]] && b_parser="$in_parser"
            fi

            echo -e "${C_DIM}$(t "Copy-paste example (Delete): sudo zfs destroy \"\$SNAPSHOT\"")${C_RESET}"
            echo -n "$(tf "Delete Command (use \$SNAPSHOT) [Enter to keep '%s']: " "${b_delete:-$none_disp}")"
            local in_del=""
            read -r in_del || true
            in_del=$(trim "$in_del")
            [[ -n "$in_del" ]] && b_delete="$in_del"

            # Step 6: Active Probe & Priority
            echo -e "\n${C_BOLD}$(t "Step 6: Readiness Check (PROBE_ACTIVE_CMD) & Priority")${C_RESET}"
            printf '%s\n' "$(t "Optional command returning 0 only when this backend is ready on this machine.")"
            echo -n "$(tf "Probe Command [Enter to keep '%s']: " "${b_probe:-$none_disp}")"
            local in_probe=""
            read -r in_probe || true
            in_probe=$(trim "$in_probe")
            [[ -n "$in_probe" ]] && b_probe="$in_probe"

            echo -n "$(tf "Auto-detection Priority (higher wins) [Enter for %s]: " "$b_priority")"
            local in_pri=""
            read -r in_pri || true
            in_pri=$(trim "$in_pri")
            [[ "$in_pri" =~ ^[0-9]+$ ]] && b_priority="$in_pri"
        fi
    fi

    # Review & Save Screen with Safe Exit
    local last_r_idx=0
    while true; do
        local none_disp none_word
        none_disp="$(t "(none)")"
        none_word="$(t "none")"

        BREV_PREV_ID="$(printf '%s\n%s\n\n%s' "$(ui_heading "🆔" "$(t "Backend Identifier")")" "$(t "Unique configuration slug (used for config filename ~/.config/checkpoint/backends.d/<id>.conf).")" "$(tf "Current: %s" "$b_id")")"
        BREV_PREV_NAME="$(printf '%s\n%s\n\n%s' "$(ui_heading "🏷️" "$(t "Display Name")")" "$(t "Human-readable label shown in menus and dashboards.")" "$(tf "Current: %s" "$b_name")")"
        BREV_PREV_EMOJI="$(printf '%s\n%s\n\n%s' "$(ui_heading "📸" "$(t "Terminal Emoji")")" "$(t "Visual icon prefix used for this backend in interactive CLI outputs.")" "$(tf "Current: %s" "$b_emoji")")"
        BREV_PREV_STORAGE="$(printf '%s\n%s\n\n%s' "$(ui_heading "💾" "$(t "Storage Format")")" "$(t "Filesystem snapshot engine type (btrfs, zfs, rsync, lvm, custom).")" "$(tf "Current: %s" "$b_storage")")"
        BREV_PREV_REQ="$(printf '%s\n%s\n\n%s' "$(ui_heading "⚙️" "$(t "Required Binary (REQUIRES_CMD)")")" "$(t "Executable that must exist in PATH before this backend can run.")" "$(tf "Current: %s" "${b_requires:-$none_disp}")")"
        BREV_PREV_CREATE="$(printf '%s\n%s\n%s\n\n%s\n%s' "$(ui_heading "➕" "$(t "Create Snapshot Command")")" "$(t "Command executed to take a new snapshot.")" "$(t "Placeholders: \$COMMENT, \$SNAP_TYPE, \$PRE_ID")" "$(t "Current:")" "$b_create")"
        BREV_PREV_LIST="$(printf '%s\n%s\n\n%s\n%s' "$(ui_heading "📋" "$(t "List Snapshots Command")")" "$(t "Command executed to output snapshot history.")" "$(t "Current:")" "${b_list:-$none_disp}")"
        BREV_PREV_DELETE="$(printf '%s\n%s\n%s\n\n%s\n%s' "$(ui_heading "🗑️" "$(t "Delete Snapshot Command")")" "$(t "Command executed to delete an old snapshot.")" "$(t "Placeholder: \$SNAPSHOT")" "$(t "Current:")" "${b_delete:-$none_disp}")"
        BREV_PREV_PARSER="$(printf '%s\n%s\n\n%s\n%s' "$(ui_heading "🔍" "$(t "List Parser Pipeline")")" "$(t "Awk or shell pipeline that converts list command output to \"ID | DESCRIPTION\" lines.")" "$(t "Current:")" "${b_parser:-$none_disp}")"
        BREV_PREV_ADV="$(printf '%s\n%s' "$(ui_heading "🛠️" "$(t "Advanced Capabilities & Hooks")")" "$(t "Configure subvolume templates, restore command, instance variables, regex ID extractors, pre-create commands, bootable flags, and probe commands.")")"
        BREV_PREV_SAVE_ACT="$(printf '%s\n%s' "$(ui_heading "🚀" "$(t "Save and Activate")")" "$(tf "Writes the backend configuration to backends.d/<id>.conf and immediately sets SNAPSHOT_BACKEND=\"%s\"." "$b_id")")"
        BREV_PREV_SAVE="$(printf '%s\n%s' "$(ui_heading "💾" "$(t "Save Backend")")" "$(t "Writes the backend configuration to backends.d/<id>.conf without switching active driver.")")"
        BREV_PREV_CANCEL="$(printf '%s\n%s' "$(ui_heading "❌" "$(t "Cancel / Save Draft")")" "$(t "Save your progress as a partial draft to resume later, discard, or keep editing.")")"
        BREV_PREV_DEFAULT="$(t "Select a field to modify it.")"
        export BREV_PREV_ID BREV_PREV_NAME BREV_PREV_EMOJI BREV_PREV_STORAGE BREV_PREV_REQ \
            BREV_PREV_CREATE BREV_PREV_LIST BREV_PREV_DELETE BREV_PREV_PARSER BREV_PREV_ADV \
            BREV_PREV_SAVE_ACT BREV_PREV_SAVE BREV_PREV_CANCEL BREV_PREV_DEFAULT

        local r_opts=(
            "hdr_basic"$'\t'"$(t "--- BASIC IDENTIFICATION ---")"
            "id"$'\t'"$(e 🆔)[1] $(t "Backend ID:")            $b_id"
            "name"$'\t'"$(e 🏷️)[2] $(t "Display Name:")          $b_name"
            "emoji"$'\t'"$(e 📸)[3] $(t "Terminal Emoji:")        $b_emoji"
            "hdr_drv"$'\t'"$(t "--- DRIVER SPECIFICATION ---")"
            "storage"$'\t'"$(e 💾)[4] $(t "Storage Format:")        $b_storage"
            "requires"$'\t'"$(e ⚙️)[5] $(t "Required Binary:")       ${b_requires:-$none_disp}"
            "create"$'\t'"$(e ➕)[6] $(t "Create Command:")        ${b_create:-$none_disp}"
            "list"$'\t'"$(e 📋)[7] $(t "List Command:")          ${b_list:-$none_disp}"
            "delete"$'\t'"$(e 🗑️)[8] $(t "Delete Command:")        ${b_delete:-$none_disp}"
            "parser"$'\t'"$(e 🔍)[9] $(t "List Parser Pipeline:")  ${b_parser:-$none_disp}"
            "hdr_adv"$'\t'"$(t "--- ADVANCED PROPERTIES ---")"
            "adv"$'\t'"$(e 🛠️)[A] $(t "Advanced Capabilities & Templates...")"
            "sep"$'\t'"---"
            "save"$'\t'"$(e 💾)$(t "Save Custom Backend")"
            "save_active"$'\t'"$(e 🚀)$(t "Save and Set as Active Backend")"
            "cancel"$'\t'"$(e ❌)$(t "Cancel / Save Draft")"
        )

        local r_bind=()
        [[ $last_r_idx -gt 0 ]] && r_bind=(--bind "start:pos($((last_r_idx + 1)))")

        local r_choice
        r_choice=$(printf "%s\n" "${r_opts[@]}" | fzf --delimiter=$'\t' --with-nth=2.. --height 20 --reverse "${r_bind[@]}" \
            --header "$(tf "Review Backend: %s (%s)" "$b_name" "$b_id")" \
            --preview 'case {1} in
                id)          printf "%s\n" "$BREV_PREV_ID" ;;
                name)        printf "%s\n" "$BREV_PREV_NAME" ;;
                emoji)       printf "%s\n" "$BREV_PREV_EMOJI" ;;
                storage)     printf "%s\n" "$BREV_PREV_STORAGE" ;;
                requires)    printf "%s\n" "$BREV_PREV_REQ" ;;
                create)      printf "%s\n" "$BREV_PREV_CREATE" ;;
                list)        printf "%s\n" "$BREV_PREV_LIST" ;;
                delete)      printf "%s\n" "$BREV_PREV_DELETE" ;;
                parser)      printf "%s\n" "$BREV_PREV_PARSER" ;;
                adv)         printf "%s\n" "$BREV_PREV_ADV" ;;
                save_active) printf "%s\n" "$BREV_PREV_SAVE_ACT" ;;
                save)        printf "%s\n" "$BREV_PREV_SAVE" ;;
                cancel)      printf "%s\n" "$BREV_PREV_CANCEL" ;;
                *)           printf "%s\n" "$BREV_PREV_DEFAULT" ;;
            esac' --preview-window=right:55%:wrap)

        local r_key="${r_choice%%$'\t'*}"
        if [[ -z "$r_choice" || "$r_key" == "cancel" || "$_bwiz_sigint" == true ]]; then
            _bwiz_sigint=false
            _chk_backend_sync_locals_to_wiz
            _chk_wizard_confirm_exit "backend" "$has_progress" "$resumed_draft"
            [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
            _chk_bwiz_cleanup_trap
            return 0
        fi

        local idx=0
        for item in "${r_opts[@]}"; do
            if [[ "${item%%$'\t'*}" == "$r_key" ]]; then last_r_idx=$idx; break; fi
            ((idx++))
        done

        case "$r_key" in
            id)
                echo -n "$(tf "Enter Backend ID [current: %s]: " "$b_id")"
                local n_id; read -r n_id; n_id=$(trim "$n_id")
                if [[ -n "$n_id" && "$n_id" =~ ^[a-zA-Z0-9_-]+$ ]]; then b_id="${n_id,,}"; fi ;;
            name)
                echo -n "$(tf "Enter Display Name [current: %s]: " "$b_name")"
                local n_name; read -r n_name; n_name=$(trim "$n_name")
                [[ -n "$n_name" ]] && b_name="$n_name" ;;
            emoji)
                echo -n "$(tf "Enter Terminal Emoji [current: %s]: " "$b_emoji")"
                local n_em; read -r n_em; n_em=$(trim "$n_em")
                [[ -n "$n_em" ]] && b_emoji="$n_em" ;;
            storage)
                local sf_opt=("btrfs" "zfs" "rsync" "lvm" "custom")
                local sf_c
                sf_c=$(printf "%s\n" "${sf_opt[@]}" | fzf --height 8 --reverse --header "$(tf "Select Storage Format (Current: %s)" "$b_storage")")
                [[ -n "$sf_c" ]] && b_storage="$sf_c" ;;
            requires)
                echo -n "$(tf "Enter Required Binary in PATH [current: %s, 'none' to clear]: " "${b_requires:-$none_word}")"
                local n_req; read -r n_req; n_req=$(trim "$n_req")
                if [[ "$n_req" == "none" || "$n_req" == "-" ]]; then b_requires=""
                elif [[ -n "$n_req" ]]; then b_requires="$n_req"; fi ;;
            create)
                echo -n "$(tf "Enter Create Command [current: %s]: " "$b_create")"
                local n_cr; read -r n_cr; n_cr=$(trim "$n_cr")
                [[ -n "$n_cr" ]] && b_create="$n_cr" ;;
            list)
                echo -n "$(tf "Enter List Command [current: %s, 'none' to clear]: " "${b_list:-$none_word}")"
                local n_ls; read -r n_ls; n_ls=$(trim "$n_ls")
                if [[ "$n_ls" == "none" || "$n_ls" == "-" ]]; then b_list=""
                elif [[ -n "$n_ls" ]]; then b_list="$n_ls"; fi ;;
            delete)
                echo -n "$(tf "Enter Delete Command [current: %s, 'none' to clear]: " "${b_delete:-$none_word}")"
                local n_dl; read -r n_dl; n_dl=$(trim "$n_dl")
                if [[ "$n_dl" == "none" || "$n_dl" == "-" ]]; then b_delete=""
                elif [[ -n "$n_dl" ]]; then b_delete="$n_dl"; fi ;;
            parser)
                echo -n "$(tf "Enter List Parser Pipeline [current: %s, 'none' to clear]: " "${b_parser:-$none_word}")"
                local n_ps; read -r n_ps; n_ps=$(trim "$n_ps")
                if [[ "$n_ps" == "none" || "$n_ps" == "-" ]]; then b_parser=""
                elif [[ -n "$n_ps" ]]; then b_parser="$n_ps"; fi ;;
            adv)
                _backend_wizard_advanced_menu
                ;;
            save)
                save_custom_backend "$b_id" "$b_name" "$b_emoji" "$b_storage" "$b_bootable" "$b_paired" "$b_requires" "$b_probe" "$b_priority" "$b_create" "$b_list" "$b_delete" "$b_parser" "$b_pre_create" "$b_extract_regex" "$b_subvol_template" "" "$b_restore" "$b_instance_vars"
                _chk_wizard_delete_draft "$resumed_draft"
                ui_ok "$(tf "Custom backend '%s' (%s) saved." "$b_name" "$b_id")"
                break ;;
            save_active)
                save_custom_backend "$b_id" "$b_name" "$b_emoji" "$b_storage" "$b_bootable" "$b_paired" "$b_requires" "$b_probe" "$b_priority" "$b_create" "$b_list" "$b_delete" "$b_parser" "$b_pre_create" "$b_extract_regex" "$b_subvol_template" "" "$b_restore" "$b_instance_vars"
                SNAPSHOT_BACKEND="$b_id"
                save_config
                _chk_wizard_delete_draft "$resumed_draft"
                ui_ok "$(tf "Custom backend '%s' (%s) saved and set as active backend." "$b_name" "$b_id")"
                break ;;
        esac
    done
    _chk_bwiz_cleanup_trap
    return 0
}

manage_backends_menu() {
    if ! ensure_fzf; then return 1; fi

    while true; do
        local cat_dir
        cat_dir=$(get_backends_catalog_dir)
        local cur_backend="$SNAPSHOT_BACKEND"
        local active_file
        active_file=$(resolve_active_backend)
        local active_driver
        active_driver="$(t "None")"
        [[ -n "$active_file" ]] && active_driver=$(basename "$active_file" .conf)

        BMGR_PREV_SELECT="$(printf '%s\n%s\n%s\n\n%s' \
            "$(ui_heading "⚡" "$(t "Active Backend Selection")")" \
            "$(tf "Currently configured: %s" "$cur_backend")" \
            "$(tf "Currently resolved:   %s" "$active_driver")" \
            "$(t "Select to change active backend driver between \"auto\" and installed backends.")")"
        BMGR_PREV_ADD="$(printf '%s\n%s' \
            "$(ui_heading "➕" "$(t "Custom Backend Wizard")")" \
            "$(t "Launch guided step-by-step wizard to create, configure, and register a new custom snapshot driver (ZFS, BTRFS, RSYNC, LVM, or custom scripts).")")"
        BMGR_PREV_RETURN="$(printf '%s%s' "$(e ↩️)" "$(t "Return to settings dashboard.")")"
        BMGR_PREV_DEFAULT="$(t "Select an option to view details or manage.")"
        export BMGR_PREV_SELECT BMGR_PREV_ADD BMGR_PREV_RETURN BMGR_PREV_DEFAULT

        local opt=(
            "hdr_active"$'\t'"$(t "--- ACTIVE DRIVER SETTING ---")"
            "active_select"$'\t'"$(e ⚡)$(tf "Active Backend Selection    [%s] (Active: %s)" "$cur_backend" "$active_driver")"
            "hdr_wiz"$'\t'"$(t "--- WIZARD ACTIONS ---")"
            "add_custom"$'\t'"$(e ➕)$(t "Add Custom Backend (Wizard)  [Create New Driver]")"
        )

        local user_confs=()
        if [[ -d "$BACKENDS_USER_DIR" ]]; then
            for f in "$BACKENDS_USER_DIR"/*.conf; do
                [[ ! -f "$f" ]] && continue
                if [[ -L "$f" && -n "$cat_dir" ]]; then
                    local link_target
                    link_target=$(readlink -f "$f" 2>/dev/null || true)
                    [[ "$link_target" == "$cat_dir"/* ]] && continue
                fi
                user_confs+=("$f")
            done
        fi

        if [[ ${#user_confs[@]} -gt 0 ]]; then
            opt+=("hdr_user"$'\t'"$(t "--- USER CUSTOM BACKENDS (backends.d/) ---")")
            for f in "${user_confs[@]}"; do
                local u_id u_name u_fmt
                u_id=$(basename "$f" .conf)
                u_name=$(_get_backend_conf_val "$f" "NAME")
                u_fmt=$(_get_backend_conf_val "$f" "STORAGE_FORMAT")
                opt+=("backend:${u_id}"$'\t'"$(e 🛠️)${u_name:-$u_id}  [$u_id | $u_fmt]")
            done
        fi

        local cat_confs=()
        if [[ -n "$cat_dir" && -d "$cat_dir" ]]; then
            for f in "$cat_dir"/*.conf; do
                [[ -f "$f" ]] && cat_confs+=("$f")
            done
        fi

        if [[ ${#cat_confs[@]} -gt 0 ]]; then
            opt+=("hdr_cat"$'\t'"$(t "--- OFFICIAL CATALOG BACKENDS ---")")
            for f in "${cat_confs[@]}"; do
                local c_id c_name
                c_id=$(basename "$f" .conf)
                c_name=$(_get_backend_conf_val "$f" "NAME")
                local p_label
                p_label="$(t "Inactive")"
                if probe_backend_conf "$f"; then
                    p_label="$(t "Available")"
                fi
                opt+=("backend:${c_id}"$'\t'"$(e 📦)${c_name:-$c_id}  [$c_id | $p_label]")
            done
        fi

        opt+=(
            "sep"$'\t'"---"
            "return"$'\t'"$(e ↩️)$(t "Return to Main Menu")"
        )

        local choice
        choice=$(printf "%s\n" "${opt[@]}" | fzf --delimiter=$'\t' --with-nth=2.. --height 20 --reverse \
            --header "$(tf "Backends (Active: %s -> %s)" "$cur_backend" "$active_driver")" \
            --preview 'case {1} in
                active_select) printf "%s\n" "$BMGR_PREV_SELECT" ;;
                add_custom)    printf "%s\n" "$BMGR_PREV_ADD" ;;
                backend:*)
                    sel_id={1}
                    sel_id="${sel_id#backend:}"
                    user_conf="'"$BACKENDS_USER_DIR"'/${sel_id}.conf"
                    cat_conf="'"$cat_dir"'/${sel_id}.conf"
                    if [[ -f "$user_conf" ]]; then
                        _render_backend_preview "$user_conf"
                    elif [[ -f "$cat_conf" ]]; then
                        _render_backend_preview "$cat_conf"
                    else
                        echo "Backend: ${sel_id}"
                    fi
                    ;;
                return)        printf "%s\n" "$BMGR_PREV_RETURN" ;;
                *)             printf "%s\n" "$BMGR_PREV_DEFAULT" ;;
            esac' --preview-window=right:55%:wrap)

        local key="${choice%%$'\t'*}"
        [[ -z "$choice" || "$key" == "return" ]] && break

        case "$key" in
            active_select)
                local b_all=("auto")
                local b_desc=("$(t "Auto-probe the best available installed driver")")
                if [[ -d "$BACKENDS_USER_DIR" ]]; then
                    for f in "$BACKENDS_USER_DIR"/*.conf; do
                        [[ -f "$f" ]] || continue
                        if [[ -L "$f" && -n "$cat_dir" ]]; then
                            local link_target
                            link_target=$(readlink -f "$f" 2>/dev/null || true)
                            [[ "$link_target" == "$cat_dir"/* ]] && continue
                        fi
                        local bid; bid=$(basename "$f" .conf)
                        b_all+=("$bid")
                        b_desc+=("$(tf "Custom: %s" "$(_get_backend_conf_val "$f" "NAME")")")
                    done
                fi
                if [[ -n "$cat_dir" && -d "$cat_dir" ]]; then
                    for f in "$cat_dir"/*.conf; do
                        [[ -f "$f" ]] || continue
                        local bid; bid=$(basename "$f" .conf)
                        if [[ " ${b_all[*]} " != *" $bid "* ]]; then
                            b_all+=("$bid")
                            b_desc+=("$(tf "Catalog: %s" "$(_get_backend_conf_val "$f" "NAME")")")
                        fi
                    done
                fi

                local b_menu_items=()
                for i in "${!b_all[@]}"; do
                    local mark=" "
                    [[ "${b_all[$i]}" == "$SNAPSHOT_BACKEND" ]] && mark="✔"
                    b_menu_items+=("${b_all[$i]}"$'\t'"$mark ${b_all[$i]} — ${b_desc[$i]}")
                done

                local sel_b
                sel_b=$(printf "%s\n" "${b_menu_items[@]}" | fzf --delimiter=$'\t' --with-nth=2.. --height 12 --reverse \
                    --header "$(tf "Select Active Snapshot Backend (Current: %s)" "$SNAPSHOT_BACKEND")")
                if [[ -n "$sel_b" ]]; then
                    local picked="${sel_b%%$'\t'*}"
                    if [[ -n "$picked" ]]; then
                        SNAPSHOT_BACKEND="$picked"
                        save_config
                        ui_ok "$(tf "Active backend set to: %s" "$SNAPSHOT_BACKEND")"
                    fi
                fi
                ;;
            add_custom)
                backend_wizard
                ;;
            backend:*)
                local target_id="${key#backend:}"
                local u_target="$BACKENDS_USER_DIR/${target_id}.conf"
                local c_target="$cat_dir/${target_id}.conf"

                if [[ -f "$u_target" ]]; then
                    local actions=(
                        "activate"$'\t'"$(e ⚡)$(t "Set as Active Backend")"
                        "edit"$'\t'"$(e ✏️)$(t "Edit Backend (Open Wizard)")"
                        "duplicate"$'\t'"$(e 📋)$(t "Duplicate Backend")"
                        "delete"$'\t'"$(e 🗑️)$(t "Delete Custom Backend")"
                        "cancel"$'\t'"$(e ↩️)$(t "Cancel")"
                    )
                    local act
                    act=$(printf "%s\n" "${actions[@]}" | fzf --delimiter=$'\t' --with-nth=2.. --height 8 --reverse --header "$(tf "Manage Custom Backend: %s" "$target_id")")
                    local act_key="${act%%$'\t'*}"
                    case "$act_key" in
                        activate)
                            SNAPSHOT_BACKEND="$target_id"
                            save_config
                            ui_ok "$(tf "Active backend set to '%s'." "$target_id")" ;;
                        edit)
                            backend_wizard "$u_target" ;;
                        duplicate)
                            echo -n "$(t "Enter new Backend ID for copy: ")"
                            local dup_id; read -r dup_id; dup_id=$(trim "$dup_id")
                            if [[ -n "$dup_id" ]]; then
                                echo -n "$(t "Enter display name for copy: ")"
                                local dup_name; read -r dup_name; dup_name=$(trim "$dup_name")
                                duplicate_backend "$u_target" "$dup_id" "${dup_name:-$dup_id}"
                                ui_ok "$(tf "Duplicated to '%s'." "$dup_id")"
                            fi ;;
                        delete)
                            echo -n "$(tf "Are you sure you want to delete custom backend '%s'? [y/N]: " "$target_id")"
                            local confirm; read -r confirm
                            if i18n_is_yes "${confirm:0:1}"; then
                                delete_custom_backend "$target_id"
                                if [[ "$SNAPSHOT_BACKEND" == "$target_id" ]]; then
                                    SNAPSHOT_BACKEND="auto"
                                    save_config
                                fi
                                ui_ok "$(tf "Deleted custom backend '%s'." "$target_id")"
                            fi ;;
                    esac
                elif [[ -f "$c_target" ]]; then
                    local actions=(
                        "activate"$'\t'"$(e ⚡)$(t "Set as Active Backend")"
                        "duplicate"$'\t'"$(e 📋)$(t "Duplicate & Customize (Copy to User Backends)")"
                        "cancel"$'\t'"$(e ↩️)$(t "Cancel")"
                    )
                    local act
                    act=$(printf "%s\n" "${actions[@]}" | fzf --delimiter=$'\t' --with-nth=2.. --height 8 --reverse --header "$(tf "Catalog Backend: %s" "$target_id")")
                    local act_key="${act%%$'\t'*}"
                    case "$act_key" in
                        activate)
                            SNAPSHOT_BACKEND="$target_id"
                            save_config
                            ui_ok "$(tf "Active backend set to '%s'." "$target_id")" ;;
                        duplicate)
                            local cat_bname
                            cat_bname="$(_get_backend_conf_val "$c_target" "NAME")"
                            echo -n "$(tf "Enter custom Backend ID [Enter for '%s-custom']: " "$target_id")"
                            local dup_id; read -r dup_id; dup_id=$(trim "$dup_id")
                            [[ -z "$dup_id" ]] && dup_id="${target_id}-custom"
                            echo -n "$(tf "Enter display name [Enter for 'Custom %s']: " "$cat_bname")"
                            local dup_name; read -r dup_name; dup_name=$(trim "$dup_name")
                            [[ -z "$dup_name" ]] && dup_name="Custom $cat_bname"
                            duplicate_backend "$c_target" "$dup_id" "$dup_name"
                            ui_ok "$(tf "Created custom backend '%s'. You can now edit its commands." "$dup_id")"
                            backend_wizard "$BACKENDS_USER_DIR/${dup_id}.conf"
                            ;;
                    esac
                fi
                ;;
        esac
    done
}

# ==============================================================================
# Checkpoint Multi-Target Profile Manager
# ==============================================================================

profile_wizard() {
    _chk_wizard_reset_profile_fields
    local prof_id="" prof_name="" prof_desc="" def_on_fail="stop"
    local -a t_ids=()
    local -A w_name=() w_backend=() w_role=() w_primary=() w_mount=() w_vars=() w_fail=()
    local has_primary=false
    local resumed_draft="" has_progress=false

    local _pwiz_sigint=false
    local _prev_psig
    _prev_psig=$(trap -p SIGINT || true)
    trap '_pwiz_sigint=true' SIGINT

    _chk_pwiz_cleanup_trap() {
        if [[ -n "$_prev_psig" ]]; then
            eval "$_prev_psig"
        else
            trap - SIGINT
        fi
    }

    _chk_profile_sync_locals_to_wiz() {
        WIZ_P_ID="$prof_id"
        WIZ_P_NAME="$prof_name"
        WIZ_P_DESC="$prof_desc"
        WIZ_P_ON_FAILURE="$def_on_fail"
        WIZ_P_HAS_PRIMARY="$has_primary"
        local tcsv="" body="" t
        for t in "${t_ids[@]}"; do
            tcsv="${tcsv:+$tcsv,}$t"
            body+="TARGET_${t}_NAME=${w_name[$t]:-}"$'\n'
            body+="TARGET_${t}_BACKEND=${w_backend[$t]:-}"$'\n'
            body+="TARGET_${t}_ROLE=${w_role[$t]:-system}"$'\n'
            body+="TARGET_${t}_PRIMARY=${w_primary[$t]:-false}"$'\n'
            body+="TARGET_${t}_MOUNT=${w_mount[$t]:-}"$'\n'
            body+="TARGET_${t}_VARS=${w_vars[$t]:-}"$'\n'
            [[ -n "${w_fail[$t]:-}" ]] && body+="TARGET_${t}_ON_FAILURE=${w_fail[$t]}"$'\n'
        done
        WIZ_P_TARGETS="$tcsv"
        WIZ_P_BODY="$body"
    }

    _chk_profile_load_wiz_to_locals() {
        prof_id="$WIZ_P_ID"
        prof_name="$WIZ_P_NAME"
        prof_desc="$WIZ_P_DESC"
        def_on_fail="${WIZ_P_ON_FAILURE:-stop}"
        has_primary="${WIZ_P_HAS_PRIMARY:-false}"
        t_ids=()
        w_name=(); w_backend=(); w_role=(); w_primary=(); w_mount=(); w_vars=(); w_fail=()
        if [[ -n "$WIZ_P_TARGETS" ]]; then
            IFS=',' read -r -a t_ids <<< "$WIZ_P_TARGETS"
        fi
        local k v rest tid
        while IFS='=' read -r k v || [[ -n "$k" ]]; do
            [[ -z "$k" ]] && continue
            rest="${k#TARGET_}"
            for field in NAME BACKEND ROLE PRIMARY MOUNT VARS ON_FAILURE; do
                if [[ "$rest" == *"_${field}" ]]; then
                    tid="${rest%_"${field}"}"
                    case "$field" in
                        NAME) w_name["$tid"]="$v" ;;
                        BACKEND) w_backend["$tid"]="$v" ;;
                        ROLE) w_role["$tid"]="$v" ;;
                        PRIMARY) w_primary["$tid"]="$v" ;;
                        MOUNT) w_mount["$tid"]="$v" ;;
                        VARS) w_vars["$tid"]="$v" ;;
                        ON_FAILURE) w_fail["$tid"]="$v" ;;
                    esac
                    break
                fi
            done
        done <<< "$WIZ_P_BODY"
    }

    # Check for saved partial profile drafts
    local -a pd_rows=()
    local pd_line
    while IFS= read -r pd_line; do
        [[ -n "$pd_line" ]] && pd_rows+=("$pd_line")
    done < <(_chk_wizard_list_profile_drafts)

    if [[ ${#pd_rows[@]} -gt 0 ]]; then
        local pd_opts=()
        local d_path d_name d_targets d_saved
        for pd_line in "${pd_rows[@]}"; do
            IFS='|' read -r d_path d_name d_targets d_saved <<< "$pd_line"
            pd_opts+=("$(tf "%sResume Draft: %s — targets: %s (saved %s)" "$(e 📝)" "$d_name" "$d_targets" "$d_saved")"$'\t'"resume:$d_path")
        done
        pd_opts+=("$(e ✨)$(t "Start Fresh (New Profile)")"$'\t'"fresh")
        pd_opts+=("$(e 🗑️)$(t "Delete All Saved Profile Drafts")"$'\t'"clear")
        pd_opts+=("$(e ❌)$(t "Cancel")"$'\t'"cancel")

        local pd_pick
        pd_pick=$(printf "%s\n" "${pd_opts[@]}" | fzf --delimiter=$'\t' --with-nth=1 --height 12 --reverse \
            --header "$(t "Saved Partial Profile Drafts Found")")
        local pd_meta="${pd_pick#*$'\t'}"
        if [[ -z "$pd_pick" || "$pd_meta" == "cancel" ]]; then
            _chk_pwiz_cleanup_trap
            ui_info "$(t "Cancelled.")"
            return 0
        elif [[ "$pd_meta" == "clear" ]]; then
            for pd_line in "${pd_rows[@]}"; do
                IFS='|' read -r d_path _ _ _ <<< "$pd_line"
                _chk_wizard_delete_draft "$d_path"
            done
            ui_ok "$(t "Cleared saved profile drafts.")"
        elif [[ "$pd_meta" == resume:* ]]; then
            resumed_draft="${pd_meta#resume:}"
            if _chk_wizard_load_profile_draft "$resumed_draft"; then
                _chk_profile_load_wiz_to_locals
                has_progress=true
                ui_ok "$(tf "Resumed profile draft '%s'." "${prof_name:-${prof_id:-$(t "unnamed")}}")"
            fi
        fi
    fi

    echo -e "\n${C_CYAN}${C_BOLD}$(t "=== Create Multi-Target Snapshot Profile ===")${C_RESET}"
    printf '%s\n' "$(t "A profile lets one command snapshot multiple locations or tools in sequence")"
    printf '%s\n' "$(t "(for example, your system files and your personal files).")"
    echo ""

    PWIZ_PREV_EXPRESS="$(printf '%s\n%s\n%s' \
        "$(ui_heading "⚡" "$(t "Express Profile Setup")")" \
        "$(t "• Quickly copy & customize an official template profile (when available), OR")" \
        "$(t "• Add targets with automatic defaults (first target = primary system, extra targets = protected data role).")")"
    PWIZ_PREV_COMP="$(printf '%s\n%s\n%s\n%s\n%s' \
        "$(ui_heading "🧭" "$(t "Comprehensive Profile Setup")")" \
        "$(t "Full step-by-step control over:")" \
        "$(t "• Profile ID, description & default failure policy")" \
        "$(t "• Per-target backend, role, mount path, instance variables & failure rules")" \
        "$(t "• Partial draft saving if you exit early")")"
    export PWIZ_PREV_EXPRESS PWIZ_PREV_COMP

    local pwiz_modes=(
        "express"$'\t'"$(e ⚡)$(t "Express Setup (Recommended)    — Clone a template in 1 click or build fast with smart defaults")"
        "comprehensive"$'\t'"$(e 🧭)$(t "Comprehensive Walkthrough      — Step-by-step setup with per-target roles, mounts & failure policies")"
    )
    local pw_choice
    pw_choice=$(printf "%s\n" "${pwiz_modes[@]}" | fzf --delimiter=$'\t' --with-nth=2.. --height 8 --reverse \
        --header "$(t "Select Profile Setup Mode")" \
        --preview 'case {1} in
            express)       printf "%s\n" "$PWIZ_PREV_EXPRESS" ;;
            comprehensive) printf "%s\n" "$PWIZ_PREV_COMP" ;;
        esac' --preview-window=right:55%:wrap)

    local pw_key="${pw_choice%%$'\t'*}"
    if [[ -z "$pw_choice" || "$_pwiz_sigint" == true ]]; then
        _pwiz_sigint=false
        if [[ "$has_progress" == true ]]; then
            _chk_profile_sync_locals_to_wiz
            _chk_wizard_confirm_exit "profile" true "$resumed_draft"
            [[ "$WIZ_EXIT_ACTION" != "continue" ]] && { _chk_pwiz_cleanup_trap; return 0; }
        else
            _chk_pwiz_cleanup_trap
            ui_info "$(t "Cancelled.")"
            return 0
        fi
    fi

    local is_express=true
    [[ "$pw_key" == "comprehensive" ]] && is_express=false

    # Express template fast-path (when starting fresh and catalog profiles exist)
    if [[ "$is_express" == true && -z "$resumed_draft" ]]; then
        local cat_pdir=""
        cat_pdir=$(get_profiles_catalog_dir)
        local -a tpl_opts=()
        tpl_opts+=("$(e 🛠️)$(t "Build Custom Multi-Target Profile (Express)")"$'\t'"custom")
        if [[ -n "$cat_pdir" && -d "$cat_pdir" ]]; then
            local tp
            for tp in "$cat_pdir"/*.conf; do
                [[ -f "$tp" ]] || continue
                local tid_c tname_c
                tid_c=$(basename "$tp" .conf)
                tname_c=$(grep '^NAME=' "$tp" 2>/dev/null | head -n 1 | cut -d'=' -f2- | tr -d '\r' | sed -E 's/^["'\'']|["'\'']$//g')
                tpl_opts+=("$(tf "%sClone Template: %s (%s)" "$(e 📋)" "${tname_c:-$tid_c}" "$tid_c")"$'\t'"tpl:$tid_c")
            done
        fi

        if [[ ${#tpl_opts[@]} -gt 1 ]]; then
            local tpl_pick
            tpl_pick=$(printf "%s\n" "${tpl_opts[@]}" | fzf --delimiter=$'\t' --with-nth=1 --height 10 --reverse \
                --header "$(t "Express: Clone a Ready Template or Build Custom")")
            local tpl_meta="${tpl_pick#*$'\t'}"
            if [[ -z "$tpl_pick" || "$_pwiz_sigint" == true ]]; then
                _chk_pwiz_cleanup_trap
                ui_info "$(t "Cancelled.")"
                return 0
            elif [[ "$tpl_meta" == tpl:* ]]; then
                local src_tpl="${tpl_meta#tpl:}"
                local new_pid="" new_pname=""
                read -rp "$(tf "New Profile ID [Enter for '%s-custom']: " "$src_tpl")" new_pid || true
                new_pid=$(trim "$new_pid")
                [[ -z "$new_pid" ]] && new_pid="${src_tpl}-custom"
                read -rp "$(t "Display Name (optional): ")" new_pname || true
                new_pname=$(trim "$new_pname")
                if profile_copy "$src_tpl" "$new_pid" "$new_pname"; then
                    echo ""
                    profile_validate_targets "$new_pid" false || true
                    echo ""
                    local act_tpl=""
                    read -rp "$(tf "Activate profile '%s' as your default now? [y/N]: " "$new_pid")" act_tpl || true
                    if i18n_is_yes "${act_tpl:0:1}"; then
                        SNAPSHOT_PROFILE="$new_pid"
                        save_config
                        ui_ok "$(tf "Active snapshot profile set to '%s'." "$new_pid")"
                    fi
                fi
                _chk_pwiz_cleanup_trap
                return 0
            fi
        fi
    fi

    # Profile ID & Name
    local user_dir="${PROFILES_USER_DIR:-$CHECKPOINT_CONFIG_DIR/profiles.d}"
    while true; do
        local pid_prompt
        pid_prompt="$(t "Profile ID (short name, e.g. my-backup)")"
        [[ -n "$prof_id" ]] && pid_prompt="$(tf "Profile ID (short name, e.g. my-backup) [Enter to keep '%s']" "$prof_id")"
        echo -n "${pid_prompt}: "
        local in_pid=""
        if ! read -r in_pid || [[ "$_pwiz_sigint" == true ]]; then
            _pwiz_sigint=false
            _chk_profile_sync_locals_to_wiz
            _chk_wizard_confirm_exit "profile" "$has_progress" "$resumed_draft"
            [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
            _chk_pwiz_cleanup_trap
            return 0
        fi
        in_pid=$(trim "$in_pid")
        [[ -z "$in_pid" && -n "$prof_id" ]] && in_pid="$prof_id"
        if [[ -z "$in_pid" ]]; then
            _chk_profile_sync_locals_to_wiz
            _chk_wizard_confirm_exit "profile" "$has_progress" "$resumed_draft"
            [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
            _chk_pwiz_cleanup_trap
            [[ "$has_progress" != true ]] && ui_info "$(t "Cancelled.")"
            return 0
        fi
        if [[ ! "$in_pid" =~ ^[A-Za-z0-9_-]+$ ]]; then
            ui_warn "$(t "Use only letters, numbers, '-' or '_'.")"
            continue
        fi
        if [[ -e "$user_dir/${in_pid}.conf" ]]; then
            ui_warn "$(tf "Profile '%s' already exists in %s. Choose another ID." "$in_pid" "$(tilde_path "$user_dir")")"
            continue
        fi
        prof_id="$in_pid"
        has_progress=true
        break
    done

    local def_pname="${prof_name:-$prof_id}"
    read -rp "$(tf "Display Name [Enter for '%s']: " "$def_pname")" prof_name || true
    prof_name=$(trim "$prof_name")
    [[ -z "$prof_name" ]] && prof_name="$def_pname"

    if [[ "$is_express" != true ]]; then
        read -rp "$(tf "Short Description (optional) [%s]: " "$prof_desc")" in_pdesc || true
        in_pdesc=$(trim "${in_pdesc:-}")
        [[ -n "$in_pdesc" ]] && prof_desc="$in_pdesc"

        while true; do
            local fail_choice=""
            fail_choice=$(printf '%s\n' \
                "stop"$'\t'"$(t "stop     — Stop right away if a target fails (Recommended for critical system targets)")" \
                "continue"$'\t'"$(t "continue — Keep snapshotting other targets if one fails, and report partial results")" | \
                fzf --delimiter=$'\t' --with-nth=2.. --height 6 --reverse --header "$(tf "Default Failure Policy for this Profile (Current: %s)" "$def_on_fail")")
            if [[ -z "$fail_choice" || "$_pwiz_sigint" == true ]]; then
                _pwiz_sigint=false
                _chk_profile_sync_locals_to_wiz
                _chk_wizard_confirm_exit "profile" true "$resumed_draft"
                [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
                _chk_pwiz_cleanup_trap
                return 0
            fi
            local fail_key="${fail_choice%%$'\t'*}"
            [[ "$fail_key" == "continue" ]] && def_on_fail="continue" || def_on_fail="stop"
            break
        done
    fi

    # Discover available backend recipes dynamically (user + catalog)
    local cat_dir=""
    cat_dir=$(get_backends_catalog_dir)
    local -a avail_backends=()
    local -A seen_bids=()
    local bconf bid
    for bconf in "$BACKENDS_USER_DIR"/*.conf "$cat_dir"/*.conf; do
        [[ -f "$bconf" ]] || continue
        bid=$(basename "$bconf" .conf)
        [[ -n "${seen_bids[$bid]:-}" ]] && continue
        seen_bids["$bid"]=1
        avail_backends+=("$bid")
    done

    if [[ ${#avail_backends[@]} -eq 0 ]]; then
        ui_error "$(t "No snapshot backend recipes found. Create or install a backend first.")"
        _chk_pwiz_cleanup_trap
        return 1
    fi

    while true; do
        echo -e "\n${C_BOLD}$(tf "--- Add Target #%d ---" "$(( ${#t_ids[@]} + 1 ))")${C_RESET}"
        local tid=""
        while true; do
            local t_hint
            t_hint="$(t "Enter empty to finish")"
            [[ ${#t_ids[@]} -eq 0 ]] && t_hint="$(t "e.g. system, data, drive2")"
            echo -n "$(tf "Target ID (%s): " "$t_hint")"
            if ! read -r tid || [[ "$_pwiz_sigint" == true ]]; then
                _pwiz_sigint=false
                _chk_profile_sync_locals_to_wiz
                _chk_wizard_confirm_exit "profile" true "$resumed_draft"
                [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
                _chk_pwiz_cleanup_trap
                return 0
            fi
            tid=$(trim "$tid")
            if [[ -z "$tid" ]]; then
                if [[ ${#t_ids[@]} -eq 0 ]]; then
                    _chk_profile_sync_locals_to_wiz
                    _chk_wizard_confirm_exit "profile" true "$resumed_draft"
                    [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
                    _chk_pwiz_cleanup_trap
                    return 0
                fi
                break 2
            fi
            if [[ ! "$tid" =~ ^[A-Za-z0-9_-]+$ ]]; then
                ui_warn "$(t "Use only letters, numbers, '-' or '_'.")"
                continue
            fi
            local dup=false ex
            for ex in "${t_ids[@]}"; do
                [[ "$ex" == "$tid" ]] && dup=true
            done
            [[ "$dup" == true ]] && { ui_warn "$(tf "Target ID '%s' already added." "$tid")"; continue; }
            break
        done

        local sel_backend=""
        sel_backend=$(printf '%s\n' "${avail_backends[@]}" | fzf --height 10 --reverse --header "$(tf "Choose backend driver for target '%s'" "$tid")")
        if [[ -z "$sel_backend" || "$_pwiz_sigint" == true ]]; then
            _pwiz_sigint=false
            _chk_profile_sync_locals_to_wiz
            _chk_wizard_confirm_exit "profile" true "$resumed_draft"
            [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
            _chk_pwiz_cleanup_trap
            return 0
        fi

        local t_name="$tid" t_role="system" t_mount="" t_primary="false" t_fail=""
        if [[ "$is_express" == true ]]; then
            if [[ "$has_primary" != true ]]; then
                t_primary="true"
                t_role="system"
                has_primary=true
            else
                t_role="data"
            fi
            read -rp "$(t "Location label / mount path (optional, e.g. / or /home): ")" t_mount || true
            t_mount=$(trim "$t_mount")
        else
            read -rp "$(tf "Friendly target name [Enter for '%s']: " "$tid")" t_name || true
            t_name=$(trim "$t_name")
            [[ -z "$t_name" ]] && t_name="$tid"

            local role_choice=""
            role_choice=$(printf '%s\n' \
                "system"$'\t'"$(t "system — Operating system files (eligible as primary target)")" \
                "data"$'\t'"$(t "data   — Personal files/documents (extra restore safety warnings)")" \
                "custom"$'\t'"$(t "custom — Other storage location or auxiliary target")" | \
                fzf --delimiter=$'\t' --with-nth=2.. --height 7 --reverse --header "$(tf "Role for target '%s'" "$tid")")
            local role_key="${role_choice%%$'\t'*}"
            case "$role_key" in
                data|custom) t_role="$role_key" ;;
                *)           t_role="system" ;;
            esac

            read -rp "$(t "Mount path or location label (informational, e.g. / or /home, optional): ")" t_mount || true
            t_mount=$(trim "$t_mount")

            if [[ "$has_primary" != true ]]; then
                local p_ans=""
                read -rp "$(tf "Make '%s' the primary target (used as default snapshot ID for integrations)? [Y/n]: " "$tid")" p_ans || true
                if [[ ! "$p_ans" =~ ^[Nn]$ ]]; then
                    t_primary="true"
                    has_primary=true
                fi
            fi

            local tf_choice=""
            tf_choice=$(printf '%s\n' \
                "inherit"$'\t'"$(tf "inherit  — Use profile default (%s)" "$def_on_fail")" \
                "stop"$'\t'"$(tf "stop     — Stop remaining targets if '%s' fails" "$tid")" \
                "continue"$'\t'"$(tf "continue — Continue with remaining targets if '%s' fails" "$tid")" | \
                fzf --delimiter=$'\t' --with-nth=2.. --height 7 --reverse --header "$(tf "Failure behavior if '%s' fails" "$tid")")
            local tf_key="${tf_choice%%$'\t'*}"
            case "$tf_key" in
                stop|continue) t_fail="$tf_key" ;;
            esac
        fi

        # Dynamically inspect INSTANCE_VARS from the chosen backend recipe
        local t_vars=""
        if load_backend_by_id "$sel_backend" && [[ -n "${BACKEND_INSTANCE_VARS:-}" ]]; then
            echo -e "  $(tf "Backend '%s' supports instance variable(s):" "$sel_backend") ${C_CYAN}${BACKEND_INSTANCE_VARS}${C_RESET}"
            local vname vval
            local -a ivars=()
            IFS=', ' read -r -a ivars <<< "$BACKEND_INSTANCE_VARS"
            for vname in "${ivars[@]}"; do
                vname=$(trim "$vname")
                [[ -z "$vname" ]] && continue
                read -rp "  $(tf "Value for %s (leave blank to use backend default): " "$vname")" vval || true
                vval=$(trim "$vval")
                if [[ -n "$vval" ]]; then
                    t_vars="${t_vars:+$t_vars;}${vname}=${vval}"
                fi
            done
        elif [[ "$is_express" != true ]]; then
            local extra_vars=""
            read -rp "$(t "Optional KEY=VALUE instance vars separated by ';' (leave blank if none): ")" extra_vars || true
            t_vars=$(trim "$extra_vars")
        fi

        t_ids+=("$tid")
        w_name["$tid"]="$t_name"
        w_backend["$tid"]="$sel_backend"
        w_role["$tid"]="$t_role"
        w_primary["$tid"]="$t_primary"
        w_mount["$tid"]="$t_mount"
        w_vars["$tid"]="$t_vars"
        w_fail["$tid"]="$t_fail"

        local more=""
        read -rp "$(tf "Add another target to '%s'? [y/N]: " "$prof_id")" more || true
        i18n_is_yes "${more:0:1}" || break
    done

    if [[ ${#t_ids[@]} -eq 0 ]]; then
        ui_info "$(t "No targets added; profile not saved.")"
        _chk_pwiz_cleanup_trap
        return 0
    fi

    mkdir -p "$user_dir"
    local dest_file="$user_dir/${prof_id}.conf"
    local tmp_file="${dest_file}.tmp.$$"
    local targets_csv=""
    local tid
    for tid in "${t_ids[@]}"; do
        targets_csv="${targets_csv:+$targets_csv,}$tid"
    done

    {
        echo "SCHEMA_VERSION=1"
        echo "PROFILE_ID=$prof_id"
        echo "NAME=\"$prof_name\""
        echo "DESCRIPTION=\"$prof_desc\""
        echo "TARGETS=$targets_csv"
        echo "ON_FAILURE=$def_on_fail"
        echo "PRE_HOOK="
        echo "POST_HOOK="
        for tid in "${t_ids[@]}"; do
            echo ""
            echo "TARGET_${tid}_NAME=\"${w_name[$tid]}\""
            echo "TARGET_${tid}_BACKEND=${w_backend[$tid]}"
            echo "TARGET_${tid}_ROLE=${w_role[$tid]}"
            echo "TARGET_${tid}_PRIMARY=${w_primary[$tid]}"
            echo "TARGET_${tid}_ENABLED=true"
            echo "TARGET_${tid}_MOUNT=\"${w_mount[$tid]}\""
            echo "TARGET_${tid}_VARS=\"${w_vars[$tid]}\""
            [[ -n "${w_fail[$tid]}" ]] && echo "TARGET_${tid}_ON_FAILURE=${w_fail[$tid]}"
        done
    } > "$tmp_file" && mv -f "$tmp_file" "$dest_file"

    _chk_wizard_delete_draft "$resumed_draft"
    ui_ok "$(tf "Saved profile '%s' to %s." "$prof_id" "$(tilde_path "$dest_file")")"
    echo ""
    profile_validate_targets "$prof_id" false || true
    echo ""
    local act_now=""
    read -rp "$(tf "Activate profile '%s' as your default now? [y/N]: " "$prof_id")" act_now || true
    if i18n_is_yes "${act_now:0:1}"; then
        SNAPSHOT_PROFILE="$prof_id"
        save_config
        ui_ok "$(tf "Active snapshot profile set to '%s'." "$prof_id")"
    fi
    _chk_pwiz_cleanup_trap
    return 0
}

manage_profiles_menu() {
    if ! ensure_fzf; then return 1; fi
    while true; do
        local rows=()
        local cur_label="${SNAPSHOT_PROFILE:-$(t "none (single-backend default)")}"
        local user_dir="${PROFILES_USER_DIR:-$CHECKPOINT_CONFIG_DIR/profiles.d}"
        local prev_single
        prev_single="$(printf '%s\n%s\n\n%s' \
            "$(ui_heading "" "$(t "Single-Backend Mode (Default)")")" \
            "$(t "Uses one snapshot driver (Auto / Snapper / Timeshift) for your main system.")" \
            "$(t "Choose this if you only want simple, single-drive backups without custom multi-target profiles.")")"
        prev_single="${prev_single//$'\n'/\\n}"
        local prev_create
        prev_create="$(printf '%s\n%s\n\n%s' \
            "$(ui_heading "" "$(t "Guided Profile Creator")")" \
            "$(t "Walks you through combining multiple snapshot locations or drivers into one named profile.")" \
            "$(tf "Profiles are saved in %s." "$(tilde_path "$user_dir")")")"
        prev_create="${prev_create//$'\n'/\\n}"

        rows+=("single"$'\t'"$(e 🔄)$(t "Use Single-Backend Default (Disable Active Profile)")"$'\t'"$prev_single")
        rows+=("create"$'\t'"$(e ➕)$(t "Create New Profile (Guided Setup)")"$'\t'"$prev_create")

        local pid psource pname ptargets ppath
        while IFS='|' read -r pid psource pname ptargets ppath; do
            [[ -z "$pid" ]] && continue
            local active=""
            [[ "${SNAPSHOT_PROFILE:-}" == "$pid" ]] && active=" $(t "[ACTIVE]")"
            local pdesc="" pfail="stop"
            pdesc=$(grep '^DESCRIPTION=' "$ppath" 2>/dev/null | head -n 1 | cut -d'=' -f2- | tr -d '\r' | sed -E 's/^["'\'']|["'\'']$//g')
            pfail=$(grep '^ON_FAILURE=' "$ppath" 2>/dev/null | head -n 1 | cut -d'=' -f2- | tr -d '\r')
            local prev
            prev="$(printf '%s\n%s\n%s\n%s' \
                "$(ui_heading "🧩" "${pname} (${pid})")" \
                "$(tf "Source:  %s (%s)" "$psource" "$(tilde_path "$ppath")")" \
                "$(tf "Targets: %s" "$ptargets")" \
                "$(tf "Policy:  %s on failure" "${pfail:-stop}")")"
            [[ -n "$pdesc" ]] && prev+=$'\n\n'"$pdesc"
            prev+=$'\n\n'"$(t "Press Enter to activate, test, dry-run, copy, or inspect this profile.")"
            prev="${prev//$'\n'/\\n}"
            rows+=("profile:${pid}"$'\t'"$(e 🧩)[$pid | $psource]$active — $pname ($(tf "targets: %s" "$ptargets"))"$'\t'"$prev")
        done < <(list_available_profiles)

        rows+=("back"$'\t'"$(e ↩️)$(t "Back")"$'\t'"$(t "Return to the previous menu.")")

        local choice
        choice=$(printf "%s\n" "${rows[@]}" | fzf --delimiter=$'\t' --with-nth=2 --height 16 --reverse \
            --header "$(tf "Profiles (Active: %s)" "$cur_label")" \
            --preview 'printf "%b\n" {3}' --preview-window=right:55%:wrap)
        local key="${choice%%$'\t'*}"
        [[ -z "$choice" || "$key" == "back" ]] && break

        if [[ "$key" == "single" ]]; then
            SNAPSHOT_PROFILE=""
            save_config
            ui_ok "$(t "Reverted to single-backend default mode.")"
            continue
        fi

        if [[ "$key" == "create" ]]; then
            profile_wizard
            continue
        fi

        local sel_id="${key#profile:}"
        [[ -z "$sel_id" ]] && continue

        local acts=(
            "activate"$'\t'"$(e ⚡)$(t "Set as Active Profile")"
            "validate"$'\t'"$(e 🔍)$(t "Validate Targets (Preflight Check)")"
            "dryrun"$'\t'"$(e 🧪)$(t "Preview Dry-Run Plan")"
            "show"$'\t'"$(e 📋)$(t "Show Full Profile Details")"
            "duplicate"$'\t'"$(e 📄)$(t "Duplicate & Customize (Copy to profiles.d/)")"
        )
        [[ -f "$user_dir/${sel_id}.conf" ]] && acts+=("delete"$'\t'"$(e 🗑️)$(t "Delete Custom Profile")")
        acts+=("cancel"$'\t'"$(e ↩️)$(t "Cancel")")

        local act
        act=$(printf "%s\n" "${acts[@]}" | fzf --delimiter=$'\t' --with-nth=2.. --height 10 --reverse --header "$(tf "Profile: %s" "$sel_id")")
        local act_key="${act%%$'\t'*}"
        case "$act_key" in
            activate)
                SNAPSHOT_PROFILE="$sel_id"
                save_config
                ui_ok "$(tf "Active snapshot profile set to '%s'." "$sel_id")"
                echo ""
                profile_validate_targets "$sel_id" false || true
                echo ""
                read -rp "$(t "Press Enter to continue...")" _dummy ;;
            validate)
                echo ""
                profile_validate_targets "$sel_id" false || true
                echo ""
                read -rp "$(t "Press Enter to continue...")" _dummy ;;
            dryrun)
                echo ""
                profile_print_dry_run "create" "$sel_id" "single" "$(t "Dry-run preview")" || true
                echo ""
                read -rp "$(t "Press Enter to continue...")" _dummy ;;
            show)
                echo ""
                profile_cli show "$sel_id" || true
                echo ""
                read -rp "$(t "Press Enter to continue...")" _dummy ;;
            duplicate)
                local new_pid="" new_pname=""
                read -rp "$(tf "New Profile ID [Enter for '%s-custom']: " "$sel_id")" new_pid
                new_pid=$(trim "$new_pid")
                [[ -z "$new_pid" ]] && new_pid="${sel_id}-custom"
                read -rp "$(t "Display Name (optional): ")" new_pname
                new_pname=$(trim "$new_pname")
                profile_copy "$sel_id" "$new_pid" "$new_pname" || true
                read -rp "$(t "Press Enter to continue...")" _dummy ;;
            delete)
                profile_delete "$sel_id" false || true
                read -rp "$(t "Press Enter to continue...")" _dummy ;;
        esac
    done
}
