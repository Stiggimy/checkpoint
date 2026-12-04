#!/usr/bin/env bash
# ==============================================================================
# Checkpoint Module: Interactive Settings & FZF Configuration Wizard
# ==============================================================================

if ! declare -f _chk_wizard_infer_backend_from_cmd >/dev/null 2>&1; then
    _chk_wiz_lib="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/wizard.sh"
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
    local last_idx=0
    local prev_changelog
    prev_changelog=$(cat <<EOF
$(e 📜)View Changelog / What's New
──────────────────────────────
Browse version release notes and update history.

Select this item to open the interactive version browser.

$(display_changelog "latest" 2>/dev/null || true)
EOF
)
    export CFG_PREV_CHANGELOG="$prev_changelog"

    local prev_dev
    prev_dev=$(cat <<EOF
$(e 🚧)Features in Development (Upcoming)
──────────────────────────────────────
Upcoming user-facing features planned for future releases.

$(display_changelog "Unreleased" 2>/dev/null || true)
EOF
)
    export CFG_PREV_DEV="$prev_dev"

    while true; do
        local s_em="[OFF]"; [[ "$USE_EMOJI" == true ]] && s_em="[ON ]"
        local s_col="[OFF]"; [[ "$USE_COLOR" == true ]] && s_col="[ON ]"
        local s_lim="[$DEFAULT_KEEP_LIMIT]"
        local s_keep="[OFF]"; [[ "$ALWAYS_KEEP" == true ]] && s_keep="[ON ]"
        local s_create="[OFF]"; [[ "$ALWAYS_CREATE" == true ]] && s_create="[ON ]"
        local s_clean="[OFF]"; [[ "$ALWAYS_CLEANUP" == true ]] && s_clean="[ON ]"
        local s_backend="[$SNAPSHOT_BACKEND]"
        local s_prof="[${SNAPSHOT_PROFILE:-none}]"
        local s_dev="[${SNAPSHOT_DEVICE:-default}]"
        local s_ret="[$AUTO_RETRIES]"
        local s_stall="[OFF]"
        [[ -n "$STALL_TIMEOUT" && "$STALL_TIMEOUT" =~ ^[0-9]+$ && "$STALL_TIMEOUT" -gt 0 ]] && s_stall="[${STALL_TIMEOUT}s]"
        local s_inf="[OFF]"; [[ "$INFINITE_RETRIES" == true ]] && s_inf="[ON ]"
        local s_upd="[${SELF_UPDATE_CHECK^^}]"

        local opt=(
            "--- RETENTION & PROTECTION ---"
            "$(e 🔟)Default Snapshot Limit      $s_lim"
            "$(e 🔒)Always Mark as [KEEP]       $s_keep"
            "--- SNAPSHOT ENGINE & TARGET ---"
            "$(e 🆕)Always Create Snapshot      $s_create"
            "$(e 🧹)Always Run Cleanup          $s_clean"
            "$(e 🔌)Snapshot Backend            $s_backend"
            "$(e 🧩)Snapshot Profile            $s_prof"
            "$(e 💾)Target Backup Device        $s_dev"
            "--- ERROR HANDLING ---"
            "$(e 🔟)Auto-Retries Limit          $s_ret"
            "$(e ⏱️)Stalled Operation Watchdog   $s_stall"
            "$(e ♾️)Infinite Retries Mode       $s_inf"
            "$(e 🔄)Self-Update Check           $s_upd"
            "--- VISUAL STYLING ---"
            "$(e 🎨)Terminal Icons / Emojis     $s_em"
            "$(e 🌈)ANSI Syntax Colors          $s_col"
            "--- INFORMATION ---"
            "$(e 📜)View Changelog / What's New"
            "$(e 🚧)Features in Development     [Preview]"
            "---"
            "$(e ✅)Save and Return"
            "$(e ❌)Discard and Exit"
        )
        
        local bind_args=()
        [[ $last_idx -gt 0 ]] && bind_args=(--bind "start:pos($((last_idx + 1)))")

        local choice
        choice=$(printf "%s\n" "${opt[@]}" | fzf --height 20 --reverse "${bind_args[@]}" \
            --header "--- Checkpoint Configuration ($(tilde_path "$CONFIG_FILE")) ---" \
            --preview 'case "{}" in 
                *Changelog*|*What*New*)
                    printf "%s\n" "$CFG_PREV_CHANGELOG"
                    ;;
                *Features*in*Development*)
                    printf "%s\n" "$CFG_PREV_DEV" ;;
                *Limit*)
                    echo -e "🔟 Default Snapshot Limit\n─────────────────────────\nThe maximum number of normal system snapshots to keep.\n\nWhen a new backup is created and this limit is exceeded, Checkpoint automatically deletes the oldest normal backup to prevent your disk from filling up.\n\nImportant:\nProtected [KEEP] snapshots are NEVER counted toward this limit and are never auto-deleted.\n\nExample:\nLimit = 6. You have 6 backups. A 7th backup is taken; the 1st backup is safely pruned.\n\nDefault: 6" ;;
                *Always*Mark*KEEP*|*\[KEEP\]*)
                    echo -e "🔒 Always Mark as [KEEP]\n────────────────────────\nPermanently locks EVERY new snapshot created with the [KEEP] tag by default.\n\nWhy use this?\nGuarantees no backups are ever automatically deleted.\n\nWarning:\nBecause auto-cleanup will ignore them, your hard drive will eventually fill up unless you delete old backups manually via \"checkpoint -d\".\n\nDefault: false" ;;
                *Always*Create*)
                    echo -e "🆕 Always Create Snapshot\n─────────────────────────\nWhen ON, simply running \"checkpoint\" without flags will immediately create a new system snapshot.\n\nWhen OFF, running \"checkpoint\" without flags displays the interactive dashboard and backup list.\n\nDefault: true" ;;
                *Always*Run*Cleanup*|*Cleanup*)
                    echo -e "🧹 Always Run Cleanup\n─────────────────────\nWhen ON, running \"checkpoint\" without flags automatically prunes old unkept snapshots exceeding your limit.\n\nDefault: true" ;;
                *Snapshot*Backend*|*Backend*)
                    echo -e "🔌 Snapshot Backend Management\n──────────────────────────────\nManage snapshot drivers, select the active backend orchestrator, or create custom snapshot backends via the guided wizard.\n\n• auto: Auto-detects the best installed backend (Snapper, Timeshift BTRFS, or Timeshift RSYNC).\n• timeshift-btrfs: Timeshift BTRFS subvolume mode.\n• timeshift-rsync: Timeshift RSYNC hardlink mode.\n• snapper: Snapper BTRFS subvolume mode.\n• custom: User-defined snapshot drivers in backends.d/\n\nPress Enter to open the Backend Manager." ;;
                *Snapshot*Profile*|*Profile*)
                    echo -e "🧩 Multi-Target Snapshot Profile\n────────────────────────────────\nCompose multiple snapshot targets or backend instances into one coordinated workflow (for example, snapshotting both / and /home with separate Snapper configs).\n\n• none: Standard single-backend mode (default).\n• Profiles live in ~/.config/checkpoint/profiles.d/*.conf or catalog/profiles/.\n\nPress Enter to manage or activate profiles." ;;
                *Backup*Device*|*Device*)
                    echo -e "💾 Target Backup Device\n───────────────────────\nOverride the partition or external drive used to store snapshots (e.g. /dev/sdb1 or UUID).\n\nLeave blank/default to use your primary system partition or Timeshift default drive." ;;
                *Auto-Retries*)
                    echo -e "🔟 Auto-Retries Limit\n─────────────────────\nNumber of times failed snapshot operations will be silently retried before prompting the user.\n\nDefault: 1" ;;
                *Stalled*Watchdog*|*Stalled*Operation*)
                    echo -e "⏱️ Stalled Operation Watchdog (STALL_TIMEOUT)\n─────────────────────────────────────────────\nMonitors snapshot commands for output activity and triggers a stall alert if no progress is made for this timeframe.\n\n• If a snapshot freezes (e.g. filesystem lock or hung driver), Checkpoint alerts you with an audible bell and prompt:\n    [W] Wait (extend time) | [T] Terminate & Escalate | [A] Abort\n\nDefault: 0 (disabled)" ;;
                *Infinite*)
                    echo -e "♾️ Infinite Retries Mode\n────────────────────────\nIf enabled, snapshot commands loop endlessly until success (useful for unattended backup jobs on flaky hardware).\n\nDefault: false" ;;
                *Self-Update*)
                    echo -e "🔄 Self-Update Check\n────────────────────\nControls how Checkpoint checks for new versions and commits from GitHub.\n\nModes:\n• prompt: Interactive banner asking [Y/n/a/d] when updates are found (Default)\n• notify: Non-intrusive notification banner only (never pauses CLI)\n• auto: Silently and automatically update Checkpoint before running tasks\n• off: Disable automatic update checks entirely\n\nDefault: prompt" ;;
                *Icons*|*Emojis*)
                    echo -e "🎨 Terminal Icons / Emojis\n──────────────────────────\nDisplay graphical icons (🎨, 🔒, ✅, ⚠️). Disable if your terminal font shows empty boxes or question marks.\n\nDefault: true" ;;
                *Colors*)
                    echo -e "🌈 ANSI Syntax Colors\n─────────────────────\nColor-codes commands, statuses, and headers for clarity.\n\nDefault: true" ;;
                *Save*)
                    echo -e "💾 Save and Return\n──────────────────\nApply all changes to the Checkpoint configuration file permanently." ;;
                *Discard*)
                    echo -e "❌ Discard and Exit\n───────────────────\nClose the menu and discard all changes made during this session." ;;
                ---*)
                    echo -e "Section Header\nSelect a setting below to see detailed explanations and examples." ;;
                *) echo -e "Select an option to see details and examples." ;;
            esac' --preview-window=right:55%:wrap)
        
        [[ -z "$choice" ]] && choice="Discard and Exit"

        local idx=0
        for item in "${opt[@]}"; do
            if [[ "$item" == "$choice" ]]; then last_idx=$idx; break; fi
            ((idx++))
        done

        case "$choice" in
            *"Default Snapshot Limit"*)
                local input_limit
                read -p "Enter new limit (number, current: $DEFAULT_KEEP_LIMIT): " input_limit
                input_limit=$(trim "$input_limit")
                [[ "$input_limit" =~ ^[0-9]+$ ]] && DEFAULT_KEEP_LIMIT="$input_limit" ;;
            *"Always Mark as [KEEP]"*) [[ "$ALWAYS_KEEP" == true ]] && ALWAYS_KEEP=false || ALWAYS_KEEP=true ;;
            *"Always Create Snapshot"*) [[ "$ALWAYS_CREATE" == true ]] && ALWAYS_CREATE=false || ALWAYS_CREATE=true ;;
            *"Always Run Cleanup"*) [[ "$ALWAYS_CLEANUP" == true ]] && ALWAYS_CLEANUP=false || ALWAYS_CLEANUP=true ;;
            *"Snapshot Backend"*)
                manage_backends_menu
                init_backend=$SNAPSHOT_BACKEND
                ;;
            *"Snapshot Profile"*)
                manage_profiles_menu
                init_profile=$SNAPSHOT_PROFILE
                ;;
            *"Target Backup Device"*) 
                local input_dev
                echo -n "Enter target backup device (e.g. /dev/sdb1 or UUID, or leave blank to clear, current: ${SNAPSHOT_DEVICE:-default}): "
                read -r input_dev
                SNAPSHOT_DEVICE=$(trim "$input_dev")
                ;;
            *"Auto-Retries Limit"*)
                local input_retries
                read -p "Enter retry limit (0 for always ask, current: $AUTO_RETRIES): " input_retries
                input_retries=$(trim "$input_retries")
                [[ "$input_retries" =~ ^[0-9]+$ ]] && AUTO_RETRIES="$input_retries" ;;
            *"Stalled Operation Watchdog"*)
                local cur_st_disp="0 (disabled)"
                [[ -n "$STALL_TIMEOUT" && "$STALL_TIMEOUT" =~ ^[0-9]+$ && "$STALL_TIMEOUT" -gt 0 ]] && cur_st_disp="${STALL_TIMEOUT}s"
                echo "Enter default inactivity timeout (e.g. 180s, 3m, 0 to disable) [current: $cur_st_disp]:"
                local input_st
                read -r input_st
                input_st=$(trim "$input_st")
                if [[ "$input_st" == "0" || "$input_st" == "off" || "$input_st" == "disable"* ]]; then
                    STALL_TIMEOUT=0
                    ui_ok "Stalled operation watchdog disabled."
                elif [[ -n "$input_st" ]]; then
                    local parsed_st
                    parsed_st=$(parse_duration "$input_st")
                    if [[ "$parsed_st" =~ ^[0-9]+$ ]]; then
                        STALL_TIMEOUT="$parsed_st"
                        ui_ok "Stalled operation watchdog set to ${STALL_TIMEOUT}s."
                    else
                        ui_warn "Invalid duration format. Example: 180s, 3m, 300."
                    fi
                fi
                ;;
            *"Infinite Retries Mode"*) [[ "$INFINITE_RETRIES" == true ]] && INFINITE_RETRIES=false || INFINITE_RETRIES=true ;;
            *"Self-Update Check"*)
                local modes=(
                    "$(e 💬)prompt  — Interactive banner: ask [Y/n/a/d] when update is available (Default)"
                    "$(e 🔔)notify  — Notification banner only (never pauses execution)"
                    "$(e ⚡)auto    — Automatically update before running tasks"
                    "$(e 🚫)off     — Disable automatic self-update checks"
                )
                local m_choice
                m_choice=$(printf "%s\n" "${modes[@]}" | fzf --height 10 --reverse \
                    --header "Select Self-Update Check Mode (Current: $SELF_UPDATE_CHECK)")
                case "$m_choice" in
                    *prompt*) SELF_UPDATE_CHECK="prompt" ;;
                    *notify*) SELF_UPDATE_CHECK="notify" ;;
                    *auto*)   SELF_UPDATE_CHECK="auto" ;;
                    *off*)    SELF_UPDATE_CHECK="off" ;;
                esac
                ;;
            *"Terminal Icons / Emojis"*) [[ "$USE_EMOJI" == true ]] && USE_EMOJI=false || USE_EMOJI=true ;;
            *"ANSI Syntax Colors"*) [[ "$USE_COLOR" == true ]] && USE_COLOR=false || USE_COLOR=true; setup_colors ;;
            *"View Changelog"*|*"What's New"*)
                browse_changelog_interactive
                local r=$?
                if [[ $r -eq 2 ]]; then
                    echo ""
                    read -rp "Press Enter to return to settings menu..." _dummy
                fi
                ;;
            *"Features in Development"*)
                echo ""
                display_changelog "Unreleased"
                echo ""
                read -rp "Press Enter to return to settings menu..." _dummy
                ;;
            *"Save and Return"*) save_config; ui_ok "Configuration updated."; break ;;
            *"Discard and Exit"*)
                USE_EMOJI=$init_emoji; USE_COLOR=$init_color; DEFAULT_KEEP_LIMIT=$init_limit
                ALWAYS_KEEP=$init_keep; ALWAYS_CREATE=$init_create; ALWAYS_CLEANUP=$init_cleanup
                AUTO_RETRIES=$init_retries; INFINITE_RETRIES=$init_inf
                SNAPSHOT_DEVICE=$init_device
                SNAPSHOT_BACKEND=$init_backend
                SNAPSHOT_PROFILE=$init_profile
                SELF_UPDATE_CHECK=$init_self_update_check
                STALL_TIMEOUT=$init_stall_timeout
                ui_info "Changes discarded."; break ;;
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
        echo "No configuration file found."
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

    local req_status="N/A"
    if [[ -n "$b_req" ]]; then
        if command -v "$b_req" >/dev/null 2>&1; then
            req_status="Installed ($(command -v "$b_req"))"
        else
            req_status="Missing from PATH ($b_req)"
        fi
    fi

    local probe_status="N/A"
    if [[ -n "$b_probe" ]]; then
        if eval "$b_probe" >/dev/null 2>&1; then
            probe_status="Active / Verified"
        else
            probe_status="Inactive / Check Failed"
        fi
    fi

    echo -e "${b_emoji:-📸} ${b_name} (${b_id})"
    echo -e "──────────────────────────────────────────────"
    echo -e "Storage Format:      ${b_fmt:-custom}"
    echo -e "Required Binary:     ${b_req:-none} [${req_status}]"
    echo -e "Probe Status:        ${probe_status}"
    echo -e "Priority:            ${b_pri:-0}"
    echo -e "Bootable Subvolume:  ${b_boot:-false}"
    echo -e "Paired Pre/Post:     ${b_pair:-false}"
    echo -e "Config Location:     ${conf}"
    echo -e "──────────────────────────────────────────────"
    echo -e "Create Command:\n  ${b_create:-(none)}"
    echo -e "List Command:\n  ${b_list:-(none)}"
    echo -e "Delete Command:\n  ${b_del:-(none)}"
    [[ -n "$b_parser" ]] && echo -e "List Parser:\n  ${b_parser}"
}

_backend_wizard_advanced_menu() {
    while true; do
        local adv_opts=(
            "$(e 🚀)Bootable Subvolume Subsystem  [$b_bootable]"
            "$(e 🔄)Paired Pre/Post Tracking     [$b_paired]"
            "$(e 🔍)Active Probe Command         [${b_probe:-(none)}]"
            "$(e 🔢)Auto-Detection Priority      [$b_priority]"
            "$(e ⚡)Pre-Create Hook Command      [${b_pre_create:-(none)}]"
            "$(e 🆔)Extract ID Regex Pattern     [${b_extract_regex:-(none)}]"
            "$(e 📁)Subvolume Path Template      [${b_subvol_template:-(none)}]"
            "$(e ⏪)Restore Command              [${b_restore:-(none)}]"
            "$(e 🧩)Instance Variables           [${b_instance_vars:-(none)}]"
            "---"
            "$(e ↩️)Return to Review Screen"
        )
        local adv_choice
        adv_choice=$(printf "%s\n" "${adv_opts[@]}" | fzf --height 16 --reverse \
            --header "Advanced Backend Capabilities & Driver Hooks" \
            --preview 'case "{}" in
                *Bootable*)
                    echo -e "🚀 Bootable Subvolume\n──────────────────────\nFlag indicating whether this snapshot backend creates bootable filesystem snapshots capable of bootloader integration." ;;
                *Paired*)
                    echo -e "🔄 Paired Pre/Post Tracking\n───────────────────────────\nEnables Checkpoint/Advance paired rollback transaction hooks (taking matched pre-update and post-update snapshots)." ;;
                *Probe*)
                    echo -e "🔍 Active Probe Command\n───────────────────────\nCommand evaluated during auto-probe to test if the backend is configured on the host machine." ;;
                *Priority*)
                    echo -e "🔢 Auto-Detection Priority\n───────────────────────────\nInteger priority used by auto-mode when multiple backends are available. Higher numbers take precedence." ;;
                *Pre-Create*)
                    echo -e "⚡ Pre-Create Hook Command\n──────────────────────────\nCommand evaluated immediately before snapshot creation (e.g. unmounting stale mount points)." ;;
                *Extract*ID*)
                    echo -e "🆔 Extract ID Regex Pattern\n───────────────────────────\nRegular expression used to extract created snapshot ID from create command stdout/stderr." ;;
                *Subvolume*Path*)
                    echo -e "📁 Subvolume Path Template\n──────────────────────────\nFilesystem path template to snapshot subvolume (e.g. \"\${ROOT_SUBVOL}/.snapshots/\${SNAPSHOT_ID}/snapshot\")." ;;
                *Restore*Command*)
                    echo -e "⏪ Restore Command\n──────────────────\nCommand executed by checkpoint restore. Use \$SNAPSHOT as placeholder for the chosen snapshot ID." ;;
                *Instance*Variables*)
                    echo -e "🧩 Instance Variables\n─────────────────────\nComma-separated env var names (e.g. SNAPSHOT_DEVICE) that multi-target profiles can override per target." ;;
                *) echo "Select an advanced setting to configure." ;;
            esac' --preview-window=right:55%:wrap)

        [[ -z "$adv_choice" || "$adv_choice" == *"Return"* ]] && break

        case "$adv_choice" in
            *"Bootable Subvolume"*)
                [[ "$b_bootable" == "true" ]] && b_bootable="false" || b_bootable="true" ;;
            *"Paired Pre/Post"*)
                [[ "$b_paired" == "true" ]] && b_paired="false" || b_paired="true" ;;
            *"Active Probe Command"*)
                echo -n "Enter Probe Command [current: ${b_probe:-none}, 'none' to clear]: "
                local n_pr; read -r n_pr; n_pr=$(trim "$n_pr")
                if [[ "$n_pr" == "none" || "$n_pr" == "-" ]]; then b_probe=""
                elif [[ -n "$n_pr" ]]; then b_probe="$n_pr"; fi ;;
            *"Auto-Detection Priority"*)
                echo -n "Enter Priority [current: $b_priority]: "
                local n_pri; read -r n_pri; n_pri=$(trim "$n_pri")
                [[ "$n_pri" =~ ^[0-9]+$ ]] && b_priority="$n_pri" ;;
            *"Pre-Create Hook"*)
                echo -n "Enter Pre-Create Command [current: ${b_pre_create:-none}, 'none' to clear]: "
                local n_pc; read -r n_pc; n_pc=$(trim "$n_pc")
                if [[ "$n_pc" == "none" || "$n_pc" == "-" ]]; then b_pre_create=""
                elif [[ -n "$n_pc" ]]; then b_pre_create="$n_pc"; fi ;;
            *"Extract ID Regex"*)
                echo -n "Enter Extract ID Regex [current: ${b_extract_regex:-none}, 'none' to clear]: "
                local n_rx; read -r n_rx; n_rx=$(trim "$n_rx")
                if [[ "$n_rx" == "none" || "$n_rx" == "-" ]]; then b_extract_regex=""
                elif [[ -n "$n_rx" ]]; then b_extract_regex="$n_rx"; fi ;;
            *"Subvolume Path Template"*)
                echo -n "Enter Subvolume Path Template [current: ${b_subvol_template:-none}, 'none' to clear]: "
                local n_tm; read -r n_tm; n_tm=$(trim "$n_tm")
                if [[ "$n_tm" == "none" || "$n_tm" == "-" ]]; then b_subvol_template=""
                elif [[ -n "$n_tm" ]]; then b_subvol_template="$n_tm"; fi ;;
            *"Restore Command"*)
                echo -n "Enter Restore Command (use \$SNAPSHOT) [current: ${b_restore:-none}, 'none' to clear]: "
                local n_rs; read -r n_rs; n_rs=$(trim "$n_rs")
                if [[ "$n_rs" == "none" || "$n_rs" == "-" ]]; then b_restore=""
                elif [[ -n "$n_rs" ]]; then b_restore="$n_rs"; fi ;;
            *"Instance Variables"*)
                echo -n "Enter Instance Variable names (comma-separated) [current: ${b_instance_vars:-none}, 'none' to clear]: "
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
                bd_opts+=("$(e 📝)Resume Draft: $d_name — $d_cmd (saved $d_saved)"$'\t'"resume:$d_path")
            done
            bd_opts+=("$(e ✨)Start Fresh (New Snapshot Backend)"$'\t'"fresh")
            bd_opts+=("$(e 🗑️)Delete All Saved Backend Drafts"$'\t'"clear")
            bd_opts+=("$(e ❌)Cancel"$'\t'"cancel")

            local bd_pick
            bd_pick=$(printf "%s\n" "${bd_opts[@]}" | fzf --delimiter=$'\t' --with-nth=1 --height 12 --reverse \
                --header "Saved Partial Backend Drafts Found")
            local bd_meta="${bd_pick#*$'\t'}"
            if [[ -z "$bd_pick" || "$bd_meta" == "cancel" ]]; then
                _chk_bwiz_cleanup_trap
                ui_info "Wizard cancelled."
                return 0
            elif [[ "$bd_meta" == "clear" ]]; then
                for bd_line in "${bd_rows[@]}"; do
                    IFS='|' read -r d_path _ _ _ <<< "$bd_line"
                    _chk_wizard_delete_draft "$d_path"
                done
                ui_ok "Cleared saved backend drafts."
            elif [[ "$bd_meta" == resume:* ]]; then
                resumed_draft="${bd_meta#resume:}"
                if _chk_wizard_load_backend_draft "$resumed_draft"; then
                    _chk_backend_sync_wiz_to_locals
                    has_progress=true
                    ui_ok "Resumed draft '${b_name:-$b_id}'."
                fi
            fi
        fi

        ui_info "Add New Snapshot Backend Wizard"
        echo -e "${C_DIM}Enter your snapshot command and Checkpoint will auto-fill what it can.${C_RESET}\n"

        local wiz_modes=(
            "$(e ⚡)Express Setup (Recommended)    — Enter create command; auto-infers defaults in 1–2 steps"
            "$(e 🧭)Comprehensive Walkthrough      — Step-by-step setup with plain-language guides & examples"
        )
        local w_choice
        w_choice=$(printf "%s\n" "${wiz_modes[@]}" | fzf --height 8 --reverse \
            --header "Select Setup Mode" \
            --preview 'case "{}" in
                *Express*)
                    echo -e "⚡ Express Setup (Fastest)\n──────────────────────────\n1. Enter the command used to create a snapshot.\n2. Checkpoint automatically detects the tool binary, generates a clean ID, and pulls matching list/delete/restore defaults from catalog recipes when available.\n3. Confirm the name & ID and save in one click (or review/tweak any field)." ;;
                *Comprehensive*)
                    echo -e "🧭 Comprehensive Walkthrough\n────────────────────────────\nStep-by-step guided setup with plain-language explanations and copy-paste examples for every setting:\n• Create command & auto-detected binary\n• Storage format & capabilities\n• Listing, deletion & active check commands\n• Full Review & Save screen\n\nYou can save a partial draft anytime if you exit early." ;;
            esac' --preview-window=right:55%:wrap)

        if [[ -z "$w_choice" || "$_bwiz_sigint" == true ]]; then
            _bwiz_sigint=false
            if [[ "$has_progress" == true ]]; then
                _chk_backend_sync_locals_to_wiz
                _chk_wizard_confirm_exit "backend" true "$resumed_draft"
                [[ "$WIZ_EXIT_ACTION" != "continue" ]] && { _chk_bwiz_cleanup_trap; return 0; }
            else
                _chk_bwiz_cleanup_trap
                ui_info "Wizard cancelled."
                return 0
            fi
        fi

        local is_express=true
        [[ "$w_choice" == *"Comprehensive"* ]] && is_express=false

        # Step 1 (Command-First): Create Snapshot Command
        while true; do
            echo -e "\n${C_BOLD}Step 1: Create Snapshot Command${C_RESET}"
            echo "What command creates a snapshot with your tool?"
            echo "Placeholders you can use: \$COMMENT (snapshot label), \$SNAP_TYPE, \$PRE_ID"
            echo -e "${C_DIM}Copy-paste examples:  sudo zfs snapshot pool/root@\$COMMENT   |   sudo mytool create \"\$COMMENT\"${C_RESET}"
            local c_prompt="Create Command"
            [[ -n "$b_create" ]] && c_prompt+=" [Enter to keep: $b_create]"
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
                [[ "$has_progress" != true ]] && ui_info "Wizard cancelled."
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
        echo -e "\n${C_CYAN}${C_BOLD}Auto-Detected Backend Settings:${C_RESET}"
        echo "  • Create command:  $b_create"
        echo "  • Required binary: ${b_requires:-(none detected)}"
        echo "  • Suggested ID:    $b_id"
        echo "  • Storage format:  $b_storage"
        echo "  • List command:    ${b_list:-(not configured yet)}"
        echo "  • Delete command:  ${b_delete:-(not configured yet)}"
        if [[ -n "$WIZ_B_INFER_NOTES" ]]; then
            while IFS= read -r nline; do
                [[ -n "$nline" ]] && echo -e "  ${C_DIM}ℹ $nline${C_RESET}"
            done <<< "$WIZ_B_INFER_NOTES"
        fi

        # Step 2: Confirm Display Name & Backend ID
        local def_name="${b_name:-Custom Backend}"
        while true; do
            echo -e "\n${C_BOLD}Step 2: Display Name & Short ID${C_RESET}"
            echo -n "Display Name [Enter for '$def_name']: "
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
            echo -n "Backend ID (letters, numbers, '-', '_') [Enter for '$def_id']: "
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
                ui_error "Use only letters, numbers, hyphens, and underscores."
                continue
            fi
            in_id="${in_id,,}"
            local c_dir
            c_dir=$(get_backends_catalog_dir)
            if [[ -f "$BACKENDS_USER_DIR/${in_id}.conf" || ( -n "$c_dir" && -f "$c_dir/${in_id}.conf" ) ]]; then
                ui_error "Backend ID '$in_id' already exists. Choose another ID."
                continue
            fi
            b_id="$in_id"
            break
        done

        if [[ "$is_express" == true ]]; then
            while true; do
                local exp_opts=(
                    "$(e 🚀)Save & Set as Active Backend    — Save '$b_name' and switch to it now"
                    "$(e 💾)Save Backend (Keep Current)     — Save without changing your active backend"
                    "$(e 🔧)Review / Customize Any Field    — Add or edit list, delete, restore, or probe commands"
                    "$(e ❌)Exit Wizard                     — Save a partial draft or discard"
                )
                local exp_pick
                exp_pick=$(printf "%s\n" "${exp_opts[@]}" | fzf --height 9 --reverse \
                    --header "Express Summary for '$b_name' ($b_id)")
                if [[ -z "$exp_pick" || "$exp_pick" == *"Exit Wizard"* || "$_bwiz_sigint" == true ]]; then
                    _bwiz_sigint=false
                    _chk_backend_sync_locals_to_wiz
                    _chk_wizard_confirm_exit "backend" true "$resumed_draft"
                    [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
                    _chk_bwiz_cleanup_trap
                    return 0
                elif [[ "$exp_pick" == *"Save & Set as Active"* ]]; then
                    save_custom_backend "$b_id" "$b_name" "$b_emoji" "$b_storage" "$b_bootable" "$b_paired" "$b_requires" "$b_probe" "$b_priority" "$b_create" "$b_list" "$b_delete" "$b_parser" "$b_pre_create" "$b_extract_regex" "$b_subvol_template" "" "$b_restore" "$b_instance_vars"
                    SNAPSHOT_BACKEND="$b_id"
                    save_config
                    _chk_wizard_delete_draft "$resumed_draft"
                    ui_ok "Custom backend '$b_name' ($b_id) saved and set as active backend."
                    _chk_bwiz_cleanup_trap
                    return 0
                elif [[ "$exp_pick" == *"Save Backend"* ]]; then
                    save_custom_backend "$b_id" "$b_name" "$b_emoji" "$b_storage" "$b_bootable" "$b_paired" "$b_requires" "$b_probe" "$b_priority" "$b_create" "$b_list" "$b_delete" "$b_parser" "$b_pre_create" "$b_extract_regex" "$b_subvol_template" "" "$b_restore" "$b_instance_vars"
                    _chk_wizard_delete_draft "$resumed_draft"
                    ui_ok "Custom backend '$b_name' ($b_id) saved."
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
                echo -e "\n${C_BOLD}Step 3: Required Program Check (REQUIRES_CMD)${C_RESET}"
                echo "Checkpoint verifies this command exists before running."
                echo -e "${C_DIM}Tip: Press Enter to keep '${b_requires:-(none)}', or type 'none' to clear.${C_RESET}"
                echo -n "Required binary [Enter to keep '${b_requires:-(none)}']: "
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
                echo -e "\n${C_BOLD}Step 4: Storage Format & Capabilities${C_RESET}"
                local fmt_choices=(
                    "btrfs    — BTRFS subvolume copy-on-write snapshotting"
                    "zfs      — ZFS dataset snapshotting"
                    "rsync    — File-based hardlink rsync snapshotting"
                    "lvm      — LVM thin-pool volume snapshotting"
                    "custom   — Generic or custom snapshot mechanism"
                )
                local sel_fmt
                sel_fmt=$(printf "%s\n" "${fmt_choices[@]}" | fzf --height 8 --reverse \
                    --header "Select Storage Format for '$b_name' (Current: $b_storage)")
                if [[ -z "$sel_fmt" || "$_bwiz_sigint" == true ]]; then
                    _bwiz_sigint=false
                    _chk_backend_sync_locals_to_wiz
                    _chk_wizard_confirm_exit "backend" true "$resumed_draft"
                    [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
                    _chk_bwiz_cleanup_trap
                    return 0
                fi
                case "$sel_fmt" in
                    *zfs*)    b_storage="zfs" ;;
                    *rsync*)  b_storage="rsync" ;;
                    *lvm*)    b_storage="lvm" ;;
                    *btrfs*)  b_storage="btrfs" ;;
                    *)        b_storage="custom" ;;
                esac
                break
            done

            echo -n "Is this snapshot format bootable from your bootloader menu? [y/N] (current: $b_bootable): "
            local in_boot=""
            read -r in_boot || true
            [[ "${in_boot,,}" == "y" || "${in_boot,,}" == "yes" ]] && b_bootable="true"

            echo -n "Does this tool support linked pre/post update pairs? [y/N] (current: $b_paired): "
            local in_pair=""
            read -r in_pair || true
            [[ "${in_pair,,}" == "y" || "${in_pair,,}" == "yes" ]] && b_paired="true"

            # Step 5: Listing, Deletion & Restore
            echo -e "\n${C_BOLD}Step 5: Snapshot List, Delete & Restore Commands${C_RESET}"
            echo -e "${C_DIM}Copy-paste example (List):   sudo zfs list -t snapshot -o name,creation -H${C_RESET}"
            echo -n "List Command [Enter to keep '${b_list:-(none)}']: "
            local in_list=""
            read -r in_list || true
            in_list=$(trim "$in_list")
            [[ -n "$in_list" ]] && b_list="$in_list"

            if [[ -n "$b_list" ]]; then
                echo -n "List Parser pipeline producing 'ID | DESCRIPTION' [Enter to keep '${b_parser:-(raw)}']: "
                local in_parser=""
                read -r in_parser || true
                in_parser=$(trim "$in_parser")
                [[ -n "$in_parser" ]] && b_parser="$in_parser"
            fi

            echo -e "${C_DIM}Copy-paste example (Delete): sudo zfs destroy \"\$SNAPSHOT\"${C_RESET}"
            echo -n "Delete Command (use \$SNAPSHOT) [Enter to keep '${b_delete:-(none)}']: "
            local in_del=""
            read -r in_del || true
            in_del=$(trim "$in_del")
            [[ -n "$in_del" ]] && b_delete="$in_del"

            # Step 6: Active Probe & Priority
            echo -e "\n${C_BOLD}Step 6: Readiness Check (PROBE_ACTIVE_CMD) & Priority${C_RESET}"
            echo "Optional command returning 0 only when this backend is ready on this machine."
            echo -n "Probe Command [Enter to keep '${b_probe:-(none)}']: "
            local in_probe=""
            read -r in_probe || true
            in_probe=$(trim "$in_probe")
            [[ -n "$in_probe" ]] && b_probe="$in_probe"

            echo -n "Auto-detection Priority (higher wins) [Enter for $b_priority]: "
            local in_pri=""
            read -r in_pri || true
            in_pri=$(trim "$in_pri")
            [[ "$in_pri" =~ ^[0-9]+$ ]] && b_priority="$in_pri"
        fi
    fi

    # Review & Save Screen with Safe Exit
    local last_r_idx=0
    while true; do
        local r_opts=(
            "--- BASIC IDENTIFICATION ---"
            "$(e 🆔)[1] Backend ID:            $b_id"
            "$(e 🏷️)[2] Display Name:          $b_name"
            "$(e 📸)[3] Terminal Emoji:        $b_emoji"
            "--- DRIVER SPECIFICATION ---"
            "$(e 💾)[4] Storage Format:        $b_storage"
            "$(e ⚙️)[5] Required Binary:       ${b_requires:-(none)}"
            "$(e ➕)[6] Create Command:        ${b_create:-(none)}"
            "$(e 📋)[7] List Command:          ${b_list:-(none)}"
            "$(e 🗑️)[8] Delete Command:        ${b_delete:-(none)}"
            "$(e 🔍)[9] List Parser Pipeline:  ${b_parser:-(none)}"
            "--- ADVANCED PROPERTIES ---"
            "$(e 🛠️)[A] Advanced Capabilities & Templates..."
            "---"
            "$(e 💾)Save Custom Backend"
            "$(e 🚀)Save and Set as Active Backend"
            "$(e ❌)Cancel / Save Draft"
        )

        local r_bind=()
        [[ $last_r_idx -gt 0 ]] && r_bind=(--bind "start:pos($((last_r_idx + 1)))")

        local r_choice
        r_choice=$(printf "%s\n" "${r_opts[@]}" | fzf --height 20 --reverse "${r_bind[@]}" \
            --header "Review & Configure Snapshot Backend: $b_name ($b_id)" \
            --preview 'case "{}" in
                *Backend*ID*)
                    echo -e "🆔 Backend Identifier\n──────────────────────\nUnique configuration slug (used for config filename ~/.config/checkpoint/backends.d/<id>.conf).\n\nCurrent: '"$b_id"'" ;;
                *Display*Name*)
                    echo -e "🏷️ Display Name\n───────────────\nHuman-readable label shown in menus and dashboards.\n\nCurrent: '"$b_name"'" ;;
                *Terminal*Emoji*)
                    echo -e "📸 Terminal Emoji\n─────────────────\nVisual icon prefix used for this backend in interactive CLI outputs.\n\nCurrent: '"$b_emoji"'" ;;
                *Storage*Format*)
                    echo -e "💾 Storage Format\n─────────────────\nFilesystem snapshot engine type (btrfs, zfs, rsync, lvm, custom).\n\nCurrent: '"$b_storage"'" ;;
                *Required*Binary*)
                    echo -e "⚙️ Required Binary (REQUIRES_CMD)\n────────────────────────────────\nExecutable that must exist in PATH before this backend can run.\n\nCurrent: '"${b_requires:-(none)}"'" ;;
                *Create*Command*)
                    echo -e "➕ Create Snapshot Command\n──────────────────────────\nCommand executed to take a new snapshot.\nPlaceholders: \$COMMENT, \$SNAP_TYPE, \$PRE_ID\n\nCurrent:\n'"$b_create"'" ;;
                *List*Command*)
                    echo -e "📋 List Snapshots Command\n─────────────────────────\nCommand executed to output snapshot history.\n\nCurrent:\n'"${b_list:-(none)}"'" ;;
                *Delete*Command*)
                    echo -e "🗑️ Delete Snapshot Command\n─────────────────────────\nCommand executed to delete an old snapshot.\nPlaceholder: \$SNAPSHOT\n\nCurrent:\n'"${b_delete:-(none)}"'" ;;
                *List*Parser*)
                    echo -e "🔍 List Parser Pipeline\n───────────────────────\nAwk or shell pipeline that converts list command output to \"ID | DESCRIPTION\" lines.\n\nCurrent:\n'"${b_parser:-(none)}"'" ;;
                *Advanced*Capabilities*)
                    echo -e "🛠️ Advanced Capabilities & Hooks\n────────────────────────────────\nConfigure subvolume templates, restore command, instance variables, regex ID extractors, pre-create commands, bootable flags, and probe commands." ;;
                *Save*and*Set*Active*)
                    echo -e "🚀 Save and Activate\n────────────────────\nWrites the backend configuration to backends.d/<id>.conf and immediately sets SNAPSHOT_BACKEND=\"'"$b_id"'\"." ;;
                *Save*Custom*Backend*)
                    echo -e "💾 Save Backend\n──────────────\nWrites the backend configuration to backends.d/<id>.conf without switching active driver." ;;
                *Cancel*)
                    echo -e "❌ Cancel / Save Draft\n──────────────────────\nSave your progress as a partial draft to resume later, discard, or keep editing." ;;
                *) echo -e "Select a field to modify it." ;;
            esac' --preview-window=right:55%:wrap)

        if [[ -z "$r_choice" || "$r_choice" == *"Cancel"* || "$_bwiz_sigint" == true ]]; then
            _bwiz_sigint=false
            _chk_backend_sync_locals_to_wiz
            _chk_wizard_confirm_exit "backend" "$has_progress" "$resumed_draft"
            [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
            _chk_bwiz_cleanup_trap
            return 0
        fi

        local idx=0
        for item in "${r_opts[@]}"; do
            if [[ "$item" == "$r_choice" ]]; then last_r_idx=$idx; break; fi
            ((idx++))
        done

        case "$r_choice" in
            *"[1] Backend ID"*)
                echo -n "Enter Backend ID [current: $b_id]: "
                local n_id; read -r n_id; n_id=$(trim "$n_id")
                if [[ -n "$n_id" && "$n_id" =~ ^[a-zA-Z0-9_-]+$ ]]; then b_id="${n_id,,}"; fi ;;
            *"[2] Display Name"*)
                echo -n "Enter Display Name [current: $b_name]: "
                local n_name; read -r n_name; n_name=$(trim "$n_name")
                [[ -n "$n_name" ]] && b_name="$n_name" ;;
            *"[3] Terminal Emoji"*)
                echo -n "Enter Terminal Emoji [current: $b_emoji]: "
                local n_em; read -r n_em; n_em=$(trim "$n_em")
                [[ -n "$n_em" ]] && b_emoji="$n_em" ;;
            *"[4] Storage Format"*)
                local sf_opt=("btrfs" "zfs" "rsync" "lvm" "custom")
                local sf_c
                sf_c=$(printf "%s\n" "${sf_opt[@]}" | fzf --height 8 --reverse --header "Select Storage Format (Current: $b_storage)")
                [[ -n "$sf_c" ]] && b_storage="$sf_c" ;;
            *"[5] Required Binary"*)
                echo -n "Enter Required Binary in PATH [current: ${b_requires:-none}, 'none' to clear]: "
                local n_req; read -r n_req; n_req=$(trim "$n_req")
                if [[ "$n_req" == "none" || "$n_req" == "-" ]]; then b_requires=""
                elif [[ -n "$n_req" ]]; then b_requires="$n_req"; fi ;;
            *"[6] Create Command"*)
                echo -n "Enter Create Command [current: $b_create]: "
                local n_cr; read -r n_cr; n_cr=$(trim "$n_cr")
                [[ -n "$n_cr" ]] && b_create="$n_cr" ;;
            *"[7] List Command"*)
                echo -n "Enter List Command [current: ${b_list:-none}, 'none' to clear]: "
                local n_ls; read -r n_ls; n_ls=$(trim "$n_ls")
                if [[ "$n_ls" == "none" || "$n_ls" == "-" ]]; then b_list=""
                elif [[ -n "$n_ls" ]]; then b_list="$n_ls"; fi ;;
            *"[8] Delete Command"*)
                echo -n "Enter Delete Command [current: ${b_delete:-none}, 'none' to clear]: "
                local n_dl; read -r n_dl; n_dl=$(trim "$n_dl")
                if [[ "$n_dl" == "none" || "$n_dl" == "-" ]]; then b_delete=""
                elif [[ -n "$n_dl" ]]; then b_delete="$n_dl"; fi ;;
            *"[9] List Parser Pipeline"*)
                echo -n "Enter List Parser Pipeline [current: ${b_parser:-none}, 'none' to clear]: "
                local n_ps; read -r n_ps; n_ps=$(trim "$n_ps")
                if [[ "$n_ps" == "none" || "$n_ps" == "-" ]]; then b_parser=""
                elif [[ -n "$n_ps" ]]; then b_parser="$n_ps"; fi ;;
            *"[A] Advanced Capabilities"*)
                _backend_wizard_advanced_menu
                ;;
            *"Save Custom Backend"*)
                save_custom_backend "$b_id" "$b_name" "$b_emoji" "$b_storage" "$b_bootable" "$b_paired" "$b_requires" "$b_probe" "$b_priority" "$b_create" "$b_list" "$b_delete" "$b_parser" "$b_pre_create" "$b_extract_regex" "$b_subvol_template" "" "$b_restore" "$b_instance_vars"
                _chk_wizard_delete_draft "$resumed_draft"
                ui_ok "Custom backend '$b_name' ($b_id) saved."
                break ;;
            *"Save and Set as Active Backend"*)
                save_custom_backend "$b_id" "$b_name" "$b_emoji" "$b_storage" "$b_bootable" "$b_paired" "$b_requires" "$b_probe" "$b_priority" "$b_create" "$b_list" "$b_delete" "$b_parser" "$b_pre_create" "$b_extract_regex" "$b_subvol_template" "" "$b_restore" "$b_instance_vars"
                SNAPSHOT_BACKEND="$b_id"
                save_config
                _chk_wizard_delete_draft "$resumed_draft"
                ui_ok "Custom backend '$b_name' ($b_id) saved and set as active backend."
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
        local active_driver="None"
        [[ -n "$active_file" ]] && active_driver=$(basename "$active_file" .conf)

        local opt=(
            "--- ACTIVE DRIVER SETTING ---"
            "$(e ⚡)Active Backend Selection    [$cur_backend] (Active: $active_driver)"
            "--- WIZARD ACTIONS ---"
            "$(e ➕)Add Custom Backend (Wizard)  [Create New Driver]"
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
            opt+=("--- USER CUSTOM BACKENDS (backends.d/) ---")
            for f in "${user_confs[@]}"; do
                local u_id u_name u_fmt
                u_id=$(basename "$f" .conf)
                u_name=$(_get_backend_conf_val "$f" "NAME")
                u_fmt=$(_get_backend_conf_val "$f" "STORAGE_FORMAT")
                opt+=("$(e 🛠️)${u_name:-$u_id}  [$u_id | $u_fmt]")
            done
        fi

        local cat_confs=()
        if [[ -n "$cat_dir" && -d "$cat_dir" ]]; then
            for f in "$cat_dir"/*.conf; do
                [[ -f "$f" ]] && cat_confs+=("$f")
            done
        fi

        if [[ ${#cat_confs[@]} -gt 0 ]]; then
            opt+=("--- OFFICIAL CATALOG BACKENDS ---")
            for f in "${cat_confs[@]}"; do
                local c_id c_name
                c_id=$(basename "$f" .conf)
                c_name=$(_get_backend_conf_val "$f" "NAME")
                local p_label="Inactive"
                if probe_backend_conf "$f"; then
                    p_label="Available"
                fi
                opt+=("$(e 📦)${c_name:-$c_id}  [$c_id | $p_label]")
            done
        fi

        opt+=(
            "---"
            "$(e ↩️)Return to Main Menu"
        )

        local choice
        choice=$(printf "%s\n" "${opt[@]}" | fzf --height 20 --reverse \
            --header "--- Checkpoint Backend Management (Active: $cur_backend -> $active_driver) ---" \
            --preview 'case "{}" in
                *Active*Backend*Selection*)
                    echo -e "⚡ Active Backend Selection\n──────────────────────────\nCurrently configured: '"$cur_backend"'\nCurrently resolved:   '"$active_driver"'\n\nSelect to change active backend driver between \"auto\" and installed backends." ;;
                *Add*Custom*Backend*)
                    echo -e "➕ Custom Backend Wizard\n────────────────────────\nLaunch guided step-by-step wizard to create, configure, and register a new custom snapshot driver (ZFS, BTRFS, RSYNC, LVM, or custom scripts)." ;;
                *\[*\|*)
                    sel_id=$(echo "{}" | grep -oE "\[[^|]+ \|" | sed -E "s/\[([a-zA-Z0-9_-]+) \|/\1/")
                    user_conf="'"$BACKENDS_USER_DIR"'/${sel_id}.conf"
                    cat_conf="'"$cat_dir"'/${sel_id}.conf"
                    if [[ -f "$user_conf" ]]; then
                        _render_backend_preview "$user_conf"
                    elif [[ -f "$cat_conf" ]]; then
                        _render_backend_preview "$cat_conf"
                    else
                        echo "Backend details for: ${sel_id}"
                    fi
                    ;;
                *Return*)
                    echo -e "↩️ Return to settings dashboard." ;;
                *) echo "Select an option to view details or manage." ;;
            esac' --preview-window=right:55%:wrap)

        [[ -z "$choice" || "$choice" == *"Return"* ]] && break

        case "$choice" in
            *"Active Backend Selection"*)
                local b_all=("auto")
                local b_desc=("Auto-probe the best available installed driver")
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
                        b_desc+=("Custom: $(_get_backend_conf_val "$f" "NAME")")
                    done
                fi
                if [[ -n "$cat_dir" && -d "$cat_dir" ]]; then
                    for f in "$cat_dir"/*.conf; do
                        [[ -f "$f" ]] || continue
                        local bid; bid=$(basename "$f" .conf)
                        if [[ " ${b_all[*]} " != *" $bid "* ]]; then
                            b_all+=("$bid")
                            b_desc+=("Catalog: $(_get_backend_conf_val "$f" "NAME")")
                        fi
                    done
                fi

                local b_menu_items=()
                for i in "${!b_all[@]}"; do
                    local mark=" "
                    [[ "${b_all[$i]}" == "$SNAPSHOT_BACKEND" ]] && mark="✔"
                    b_menu_items+=("$mark ${b_all[$i]} — ${b_desc[$i]}")
                done

                local sel_b
                sel_b=$(printf "%s\n" "${b_menu_items[@]}" | fzf --height 12 --reverse \
                    --header "Select Active Snapshot Backend (Current: $SNAPSHOT_BACKEND)")
                if [[ -n "$sel_b" ]]; then
                    local picked
                    picked=$(echo "$sel_b" | sed -E 's/^[ ✔*]+//; s/ [—–-].*//')
                    if [[ -n "$picked" ]]; then
                        SNAPSHOT_BACKEND="$picked"
                        save_config
                        ui_ok "Active backend set to: $SNAPSHOT_BACKEND"
                    fi
                fi
                ;;
            *"Add Custom Backend"*)
                backend_wizard
                ;;
            *"["*"|"*)
                local target_id
                target_id=$(echo "$choice" | grep -oE "\[[^|]+ \|" | sed -E "s/\[([a-zA-Z0-9_-]+) \|/\1/")
                local u_target="$BACKENDS_USER_DIR/${target_id}.conf"
                local c_target="$cat_dir/${target_id}.conf"

                if [[ -f "$u_target" ]]; then
                    local actions=(
                        "$(e ⚡)Set as Active Backend"
                        "$(e ✏️)Edit Backend (Open Wizard)"
                        "$(e 📋)Duplicate Backend"
                        "$(e 🗑️)Delete Custom Backend"
                        "$(e ↩️)Cancel"
                    )
                    local act
                    act=$(printf "%s\n" "${actions[@]}" | fzf --height 8 --reverse --header "Manage Custom Backend: $target_id")
                    case "$act" in
                        *"Set as Active"*)
                            SNAPSHOT_BACKEND="$target_id"
                            save_config
                            ui_ok "Active backend set to '$target_id'." ;;
                        *"Edit Backend"*)
                            backend_wizard "$u_target" ;;
                        *"Duplicate"*)
                            echo -n "Enter new Backend ID for copy: "
                            local dup_id; read -r dup_id; dup_id=$(trim "$dup_id")
                            if [[ -n "$dup_id" ]]; then
                                echo -n "Enter display name for copy: "
                                local dup_name; read -r dup_name; dup_name=$(trim "$dup_name")
                                duplicate_backend "$u_target" "$dup_id" "${dup_name:-$dup_id}"
                                ui_ok "Duplicated to '$dup_id'."
                            fi ;;
                        *"Delete"*)
                            echo -n "Are you sure you want to delete custom backend '$target_id'? [y/N]: "
                            local confirm; read -r confirm
                            if [[ "${confirm,,}" == "y" || "${confirm,,}" == "yes" ]]; then
                                delete_custom_backend "$target_id"
                                if [[ "$SNAPSHOT_BACKEND" == "$target_id" ]]; then
                                    SNAPSHOT_BACKEND="auto"
                                    save_config
                                fi
                                ui_ok "Deleted custom backend '$target_id'."
                            fi ;;
                    esac
                elif [[ -f "$c_target" ]]; then
                    local actions=(
                        "$(e ⚡)Set as Active Backend"
                        "$(e 📋)Duplicate & Customize (Copy to User Backends)"
                        "$(e ↩️)Cancel"
                    )
                    local act
                    act=$(printf "%s\n" "${actions[@]}" | fzf --height 8 --reverse --header "Catalog Backend: $target_id")
                    case "$act" in
                        *"Set as Active"*)
                            SNAPSHOT_BACKEND="$target_id"
                            save_config
                            ui_ok "Active backend set to '$target_id'." ;;
                        *"Duplicate & Customize"*)
                            echo -n "Enter custom Backend ID [Enter for '${target_id}-custom']: "
                            local dup_id; read -r dup_id; dup_id=$(trim "$dup_id")
                            [[ -z "$dup_id" ]] && dup_id="${target_id}-custom"
                            echo -n "Enter display name [Enter for 'Custom $(_get_backend_conf_val "$c_target" "NAME")']: "
                            local dup_name; read -r dup_name; dup_name=$(trim "$dup_name")
                            [[ -z "$dup_name" ]] && dup_name="Custom $(_get_backend_conf_val "$c_target" "NAME")"
                            duplicate_backend "$c_target" "$dup_id" "$dup_name"
                            ui_ok "Created custom backend '$dup_id'. You can now edit its commands."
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
            pd_opts+=("$(e 📝)Resume Draft: $d_name — targets: $d_targets (saved $d_saved)"$'\t'"resume:$d_path")
        done
        pd_opts+=("$(e ✨)Start Fresh (New Profile)"$'\t'"fresh")
        pd_opts+=("$(e 🗑️)Delete All Saved Profile Drafts"$'\t'"clear")
        pd_opts+=("$(e ❌)Cancel"$'\t'"cancel")

        local pd_pick
        pd_pick=$(printf "%s\n" "${pd_opts[@]}" | fzf --delimiter=$'\t' --with-nth=1 --height 12 --reverse \
            --header "Saved Partial Profile Drafts Found")
        local pd_meta="${pd_pick#*$'\t'}"
        if [[ -z "$pd_pick" || "$pd_meta" == "cancel" ]]; then
            _chk_pwiz_cleanup_trap
            ui_info "Cancelled."
            return 0
        elif [[ "$pd_meta" == "clear" ]]; then
            for pd_line in "${pd_rows[@]}"; do
                IFS='|' read -r d_path _ _ _ <<< "$pd_line"
                _chk_wizard_delete_draft "$d_path"
            done
            ui_ok "Cleared saved profile drafts."
        elif [[ "$pd_meta" == resume:* ]]; then
            resumed_draft="${pd_meta#resume:}"
            if _chk_wizard_load_profile_draft "$resumed_draft"; then
                _chk_profile_load_wiz_to_locals
                has_progress=true
                ui_ok "Resumed profile draft '${prof_name:-${prof_id:-unnamed}}'."
            fi
        fi
    fi

    echo -e "\n${C_CYAN}${C_BOLD}=== Create Multi-Target Snapshot Profile ===${C_RESET}"
    echo "A profile lets one command snapshot multiple locations or tools in sequence"
    echo "(for example, your system files and your personal files)."
    echo ""

    local pwiz_modes=(
        "$(e ⚡)Express Setup (Recommended)    — Clone a template in 1 click or build fast with smart defaults"
        "$(e 🧭)Comprehensive Walkthrough      — Step-by-step setup with per-target roles, mounts & failure policies"
    )
    local pw_choice
    pw_choice=$(printf "%s\n" "${pwiz_modes[@]}" | fzf --height 8 --reverse \
        --header "Select Profile Setup Mode" \
        --preview 'case "{}" in
            *Express*)
                echo -e "⚡ Express Profile Setup\n────────────────────────\n• Quickly copy & customize an official template profile (when available), OR\n• Add targets with automatic defaults (first target = primary system, extra targets = protected data role)." ;;
            *Comprehensive*)
                echo -e "🧭 Comprehensive Profile Setup\n──────────────────────────────\nFull step-by-step control over:\n• Profile ID, description & default failure policy\n• Per-target backend, role, mount path, instance variables & failure rules\n• Partial draft saving if you exit early" ;;
        esac' --preview-window=right:55%:wrap)

    if [[ -z "$pw_choice" || "$_pwiz_sigint" == true ]]; then
        _pwiz_sigint=false
        if [[ "$has_progress" == true ]]; then
            _chk_profile_sync_locals_to_wiz
            _chk_wizard_confirm_exit "profile" true "$resumed_draft"
            [[ "$WIZ_EXIT_ACTION" != "continue" ]] && { _chk_pwiz_cleanup_trap; return 0; }
        else
            _chk_pwiz_cleanup_trap
            ui_info "Cancelled."
            return 0
        fi
    fi

    local is_express=true
    [[ "$pw_choice" == *"Comprehensive"* ]] && is_express=false

    # Express template fast-path (when starting fresh and catalog profiles exist)
    if [[ "$is_express" == true && -z "$resumed_draft" ]]; then
        local cat_pdir=""
        cat_pdir=$(get_profiles_catalog_dir)
        local -a tpl_opts=()
        tpl_opts+=("$(e 🛠️)Build Custom Multi-Target Profile (Express)"$'\t'"custom")
        if [[ -n "$cat_pdir" && -d "$cat_pdir" ]]; then
            local tp
            for tp in "$cat_pdir"/*.conf; do
                [[ -f "$tp" ]] || continue
                local tid_c tname_c
                tid_c=$(basename "$tp" .conf)
                tname_c=$(grep '^NAME=' "$tp" 2>/dev/null | head -n 1 | cut -d'=' -f2- | tr -d '\r' | sed -E 's/^["'\'']|["'\'']$//g')
                tpl_opts+=("$(e 📋)Clone Template: ${tname_c:-$tid_c} ($tid_c)"$'\t'"tpl:$tid_c")
            done
        fi

        if [[ ${#tpl_opts[@]} -gt 1 ]]; then
            local tpl_pick
            tpl_pick=$(printf "%s\n" "${tpl_opts[@]}" | fzf --delimiter=$'\t' --with-nth=1 --height 10 --reverse \
                --header "Express: Clone a Ready Template or Build Custom")
            local tpl_meta="${tpl_pick#*$'\t'}"
            if [[ -z "$tpl_pick" || "$_pwiz_sigint" == true ]]; then
                _chk_pwiz_cleanup_trap
                ui_info "Cancelled."
                return 0
            elif [[ "$tpl_meta" == tpl:* ]]; then
                local src_tpl="${tpl_meta#tpl:}"
                local new_pid="" new_pname=""
                read -rp "New Profile ID [Enter for '${src_tpl}-custom']: " new_pid || true
                new_pid=$(trim "$new_pid")
                [[ -z "$new_pid" ]] && new_pid="${src_tpl}-custom"
                read -rp "Display Name (optional): " new_pname || true
                new_pname=$(trim "$new_pname")
                if profile_copy "$src_tpl" "$new_pid" "$new_pname"; then
                    echo ""
                    profile_validate_targets "$new_pid" false || true
                    echo ""
                    local act_tpl=""
                    read -rp "Activate profile '$new_pid' as your default now? [y/N]: " act_tpl || true
                    if [[ "$act_tpl" =~ ^[Yy]$ ]]; then
                        SNAPSHOT_PROFILE="$new_pid"
                        save_config
                        ui_ok "Active snapshot profile set to '$new_pid'."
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
        local pid_prompt="Profile ID (short name, e.g. my-backup)"
        [[ -n "$prof_id" ]] && pid_prompt+=" [Enter to keep '$prof_id']"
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
            [[ "$has_progress" != true ]] && ui_info "Cancelled."
            return 0
        fi
        if [[ ! "$in_pid" =~ ^[A-Za-z0-9_-]+$ ]]; then
            ui_warn "Use only letters, numbers, '-' or '_'."
            continue
        fi
        if [[ -e "$user_dir/${in_pid}.conf" ]]; then
            ui_warn "Profile '$in_pid' already exists in $(tilde_path "$user_dir"). Choose another ID."
            continue
        fi
        prof_id="$in_pid"
        has_progress=true
        break
    done

    local def_pname="${prof_name:-$prof_id}"
    read -rp "Display Name [Enter for '$def_pname']: " prof_name || true
    prof_name=$(trim "$prof_name")
    [[ -z "$prof_name" ]] && prof_name="$def_pname"

    if [[ "$is_express" != true ]]; then
        read -rp "Short Description (optional) [${prof_desc}]: " in_pdesc || true
        in_pdesc=$(trim "${in_pdesc:-}")
        [[ -n "$in_pdesc" ]] && prof_desc="$in_pdesc"

        while true; do
            local fail_choice=""
            fail_choice=$(printf '%s\n' \
                "stop     — Stop right away if a target fails (Recommended for critical system targets)" \
                "continue — Keep snapshotting other targets if one fails, and report partial results" | \
                fzf --height 6 --reverse --header "Default Failure Policy for this Profile (Current: $def_on_fail)")
            if [[ -z "$fail_choice" || "$_pwiz_sigint" == true ]]; then
                _pwiz_sigint=false
                _chk_profile_sync_locals_to_wiz
                _chk_wizard_confirm_exit "profile" true "$resumed_draft"
                [[ "$WIZ_EXIT_ACTION" == "continue" ]] && continue
                _chk_pwiz_cleanup_trap
                return 0
            fi
            [[ "$fail_choice" == continue* ]] && def_on_fail="continue" || def_on_fail="stop"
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
        ui_error "No snapshot backend recipes found. Create or install a backend first."
        _chk_pwiz_cleanup_trap
        return 1
    fi

    while true; do
        echo -e "\n${C_BOLD}--- Add Target #$(( ${#t_ids[@]} + 1 )) ---${C_RESET}"
        local tid=""
        while true; do
            local t_hint="Enter empty to finish"
            [[ ${#t_ids[@]} -eq 0 ]] && t_hint="e.g. system, data, drive2"
            echo -n "Target ID ($t_hint): "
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
                ui_warn "Use only letters, numbers, '-' or '_'."
                continue
            fi
            local dup=false ex
            for ex in "${t_ids[@]}"; do
                [[ "$ex" == "$tid" ]] && dup=true
            done
            [[ "$dup" == true ]] && { ui_warn "Target ID '$tid' already added."; continue; }
            break
        done

        local sel_backend=""
        sel_backend=$(printf '%s\n' "${avail_backends[@]}" | fzf --height 10 --reverse --header "Choose backend driver for target '$tid'")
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
            read -rp "Location label / mount path (optional, e.g. / or /home): " t_mount || true
            t_mount=$(trim "$t_mount")
        else
            read -rp "Friendly target name [Enter for '$tid']: " t_name || true
            t_name=$(trim "$t_name")
            [[ -z "$t_name" ]] && t_name="$tid"

            local role_choice=""
            role_choice=$(printf '%s\n' \
                "system — Operating system files (eligible as primary target)" \
                "data   — Personal files/documents (extra restore safety warnings)" \
                "custom — Other storage location or auxiliary target" | \
                fzf --height 7 --reverse --header "Role for target '$tid'")
            case "$role_choice" in
                data*) t_role="data" ;;
                custom*) t_role="custom" ;;
                *) t_role="system" ;;
            esac

            read -rp "Mount path or location label (informational, e.g. / or /home, optional): " t_mount || true
            t_mount=$(trim "$t_mount")

            if [[ "$has_primary" != true ]]; then
                local p_ans=""
                read -rp "Make '$tid' the primary target (used as default snapshot ID for integrations)? [Y/n]: " p_ans || true
                if [[ ! "$p_ans" =~ ^[Nn]$ ]]; then
                    t_primary="true"
                    has_primary=true
                fi
            fi

            local tf_choice=""
            tf_choice=$(printf '%s\n' \
                "inherit  — Use profile default ($def_on_fail)" \
                "stop     — Stop remaining targets if '$tid' fails" \
                "continue — Continue with remaining targets if '$tid' fails" | \
                fzf --height 7 --reverse --header "Failure behavior if '$tid' fails")
            case "$tf_choice" in
                stop*) t_fail="stop" ;;
                continue*) t_fail="continue" ;;
            esac
        fi

        # Dynamically inspect INSTANCE_VARS from the chosen backend recipe
        local t_vars=""
        if load_backend_by_id "$sel_backend" && [[ -n "${BACKEND_INSTANCE_VARS:-}" ]]; then
            echo -e "  Backend '$sel_backend' supports instance variable(s): ${C_CYAN}${BACKEND_INSTANCE_VARS}${C_RESET}"
            local vname vval
            local -a ivars=()
            IFS=', ' read -r -a ivars <<< "$BACKEND_INSTANCE_VARS"
            for vname in "${ivars[@]}"; do
                vname=$(trim "$vname")
                [[ -z "$vname" ]] && continue
                read -rp "  Value for $vname (leave blank to use backend default): " vval || true
                vval=$(trim "$vval")
                if [[ -n "$vval" ]]; then
                    t_vars="${t_vars:+$t_vars;}${vname}=${vval}"
                fi
            done
        elif [[ "$is_express" != true ]]; then
            local extra_vars=""
            read -rp "Optional KEY=VALUE instance vars separated by ';' (leave blank if none): " extra_vars || true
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
        read -rp "Add another target to '$prof_id'? [y/N]: " more || true
        [[ ! "$more" =~ ^[Yy]$ ]] && break
    done

    if [[ ${#t_ids[@]} -eq 0 ]]; then
        ui_info "No targets added; profile not saved."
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
    ui_ok "Saved profile '$prof_id' to $(tilde_path "$dest_file")."
    echo ""
    profile_validate_targets "$prof_id" false || true
    echo ""
    local act_now=""
    read -rp "Activate profile '$prof_id' as your default now? [y/N]: " act_now || true
    if [[ "$act_now" =~ ^[Yy]$ ]]; then
        SNAPSHOT_PROFILE="$prof_id"
        save_config
        ui_ok "Active snapshot profile set to '$prof_id'."
    fi
    _chk_pwiz_cleanup_trap
    return 0
}

manage_profiles_menu() {
    if ! ensure_fzf; then return 1; fi
    while true; do
        local rows=()
        local cur_label="${SNAPSHOT_PROFILE:-none (single-backend default)}"
        rows+=("$(e 🔄)Use Single-Backend Default (Disable Active Profile)"$'\t'"Single-Backend Mode (Default)\n─────────────────────────────\nUses one snapshot driver (Auto / Snapper / Timeshift) for your main system.\n\nChoose this if you only want simple, single-drive backups without custom multi-target profiles.")
        rows+=("$(e ➕)Create New Profile (Guided Setup)"$'\t'"Guided Profile Creator\n──────────────────────\nWalks you through combining multiple snapshot locations or drivers into one named profile.\n\nProfiles are saved in $(tilde_path "${PROFILES_USER_DIR:-$CHECKPOINT_CONFIG_DIR/profiles.d}").")

        local pid psource pname ptargets ppath
        while IFS='|' read -r pid psource pname ptargets ppath; do
            [[ -z "$pid" ]] && continue
            local active=""
            [[ "${SNAPSHOT_PROFILE:-}" == "$pid" ]] && active=" [ACTIVE]"
            local pdesc="" pfail="stop"
            pdesc=$(grep '^DESCRIPTION=' "$ppath" 2>/dev/null | head -n 1 | cut -d'=' -f2- | tr -d '\r' | sed -E 's/^["'\'']|["'\'']$//g')
            pfail=$(grep '^ON_FAILURE=' "$ppath" 2>/dev/null | head -n 1 | cut -d'=' -f2- | tr -d '\r')
            local prev="🧩 $pname ($pid)\n────────────────────\nSource:  $psource ($(tilde_path "$ppath"))\nTargets: $ptargets\nPolicy:  ${pfail:-stop} on failure"
            [[ -n "$pdesc" ]] && prev+="\n\n$pdesc"
            prev+="\n\nPress Enter to activate, test, dry-run, copy, or inspect this profile."
            rows+=("$(e 🧩)[$pid | $psource]$active — $pname (targets: $ptargets)"$'\t'"$prev")
        done < <(list_available_profiles)

        rows+=("$(e ↩️)Back"$'\t'"Return to the previous menu.")

        local choice
        choice=$(printf "%s\n" "${rows[@]}" | fzf --delimiter=$'\t' --with-nth=1 --height 16 --reverse \
            --header "--- Multi-Target Profiles (Active: $cur_label) ---" \
            --preview 'printf "%b\n" {2}' --preview-window=right:55%:wrap)
        [[ -z "$choice" || "$choice" == *"Back"* ]] && break

        local label="${choice%%$'\t'*}"

        if [[ "$label" == *"Use Single-Backend Default"* ]]; then
            SNAPSHOT_PROFILE=""
            save_config
            ui_ok "Reverted to single-backend default mode."
            continue
        fi

        if [[ "$label" == *"Create New Profile"* ]]; then
            profile_wizard
            continue
        fi

        local sel_id
        sel_id=$(echo "$label" | grep -oE "\[[^|]+ \|" | sed -E "s/\[([a-zA-Z0-9_-]+) \|/\1/")
        [[ -z "$sel_id" ]] && continue

        local user_dir="${PROFILES_USER_DIR:-$CHECKPOINT_CONFIG_DIR/profiles.d}"
        local acts=(
            "$(e ⚡)Set as Active Profile"
            "$(e 🔍)Validate Targets (Preflight Check)"
            "$(e 🧪)Preview Dry-Run Plan"
            "$(e 📋)Show Full Profile Details"
            "$(e 📄)Duplicate & Customize (Copy to profiles.d/)"
        )
        [[ -f "$user_dir/${sel_id}.conf" ]] && acts+=("$(e 🗑️)Delete Custom Profile")
        acts+=("$(e ↩️)Cancel")

        local act
        act=$(printf "%s\n" "${acts[@]}" | fzf --height 10 --reverse --header "Profile: $sel_id")
        case "$act" in
            *"Set as Active"*)
                SNAPSHOT_PROFILE="$sel_id"
                save_config
                ui_ok "Active snapshot profile set to '$sel_id'."
                echo ""
                profile_validate_targets "$sel_id" false || true
                echo ""
                read -rp "Press Enter to continue..." _dummy ;;
            *"Validate Targets"*)
                echo ""
                profile_validate_targets "$sel_id" false || true
                echo ""
                read -rp "Press Enter to continue..." _dummy ;;
            *"Preview Dry-Run"*)
                echo ""
                profile_print_dry_run "create" "$sel_id" "single" "Dry-run preview" || true
                echo ""
                read -rp "Press Enter to continue..." _dummy ;;
            *"Show Full Profile Details"*)
                echo ""
                profile_cli show "$sel_id" || true
                echo ""
                read -rp "Press Enter to continue..." _dummy ;;
            *"Duplicate & Customize"*)
                local new_pid="" new_pname=""
                read -rp "New Profile ID [Enter for '${sel_id}-custom']: " new_pid
                new_pid=$(trim "$new_pid")
                [[ -z "$new_pid" ]] && new_pid="${sel_id}-custom"
                read -rp "Display Name (optional): " new_pname
                new_pname=$(trim "$new_pname")
                profile_copy "$sel_id" "$new_pid" "$new_pname" || true
                read -rp "Press Enter to continue..." _dummy ;;
            *"Delete Custom Profile"*)
                profile_delete "$sel_id" false || true
                read -rp "Press Enter to continue..." _dummy ;;
        esac
    done
}
