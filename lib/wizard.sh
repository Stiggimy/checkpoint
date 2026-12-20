#!/usr/bin/env bash
# ==============================================================================
# lib/wizard.sh — Express/Comprehensive backend & profile inference and drafts
# Part of Checkpoint Universal Modular System Snapshot Manager
# ==============================================================================

_chk_wizard_drafts_dir() {
    local state_dir="${CHECKPOINT_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/checkpoint}"
    printf '%s/drafts\n' "$state_dir"
}

_chk_wizard_strip_quotes() {
    local val="$1"
    if [[ "$val" == \"*\" && "$val" =~ ^\".*\"$ ]]; then
        val="${val#\"}"; val="${val%\"}"
    elif [[ "$val" == \'*\' && "$val" =~ ^\'.*\'$ ]]; then
        val="${val#\'}"; val="${val%\'}"
    fi
    printf '%s' "$val"
}

_chk_wizard_slug() {
    local raw="$1"
    local slug="${raw,,}"
    slug="${slug//[^a-z0-9_-]/_}"
    while [[ "$slug" == *__* ]]; do
        slug="${slug//__/_}"
    done
    slug="${slug#_}"
    slug="${slug%_}"
    if [[ -z "$slug" ]]; then
        local ts
        ts=$(date +%Y%m%d-%H%M%S)
        slug="draft-${ts}-$$"
    fi
    printf '%s\n' "$slug"
}

_chk_wizard_reset_backend_fields() {
    WIZ_B_ID=""
    WIZ_B_NAME=""
    WIZ_B_EMOJI="📸"
    WIZ_B_STORAGE="custom"
    WIZ_B_BOOTABLE="false"
    WIZ_B_PAIRED="false"
    WIZ_B_REQUIRES=""
    WIZ_B_PROBE=""
    WIZ_B_PRIORITY="15"
    WIZ_B_CREATE=""
    WIZ_B_LIST=""
    WIZ_B_DELETE=""
    WIZ_B_PARSER=""
    WIZ_B_PRE_CREATE=""
    WIZ_B_EXTRACT_REGEX=""
    WIZ_B_SUBVOL_TEMPLATE=""
    WIZ_B_RESTORE=""
    WIZ_B_INSTANCE_VARS=""
    WIZ_B_INFER_NOTES=""
    WIZ_B_DRAFT_FILE=""
    export WIZ_B_ID WIZ_B_NAME WIZ_B_EMOJI WIZ_B_STORAGE WIZ_B_BOOTABLE WIZ_B_PAIRED
    export WIZ_B_REQUIRES WIZ_B_PROBE WIZ_B_PRIORITY WIZ_B_CREATE WIZ_B_LIST WIZ_B_DELETE
    export WIZ_B_PARSER WIZ_B_PRE_CREATE WIZ_B_EXTRACT_REGEX WIZ_B_SUBVOL_TEMPLATE
    export WIZ_B_RESTORE WIZ_B_INSTANCE_VARS WIZ_B_INFER_NOTES WIZ_B_DRAFT_FILE
}

_chk_wizard_save_backend_draft() {
    local target_file="${1:-${WIZ_B_DRAFT_FILE:-}}"
    local drafts_dir
    drafts_dir=$(_chk_wizard_drafts_dir)
    mkdir -p "$drafts_dir"

    if [[ -z "$target_file" ]]; then
        local basis="${WIZ_B_ID:-${WIZ_B_REQUIRES:-}}"
        local slug
        slug=$(_chk_wizard_slug "$basis")
        target_file="$drafts_dir/backend-${slug}.draft"
        if [[ -e "$target_file" ]]; then
            local ts
            ts=$(date +%Y%m%d-%H%M%S)
            target_file="$drafts_dir/backend-${slug}-${ts}-$$.draft"
        fi
    fi

    local saved_at
    saved_at=$(date '+%Y-%m-%d %H:%M:%S')
    local tmp_file="${target_file}.tmp.$$"
    {
        printf 'KIND=backend\n'
        printf 'SAVED_AT=%s\n' "$saved_at"
        printf 'B_ID=%s\n' "${WIZ_B_ID:-}"
        printf 'B_NAME=%s\n' "${WIZ_B_NAME:-}"
        printf 'B_EMOJI=%s\n' "${WIZ_B_EMOJI:-📸}"
        printf 'B_STORAGE=%s\n' "${WIZ_B_STORAGE:-custom}"
        printf 'B_BOOTABLE=%s\n' "${WIZ_B_BOOTABLE:-false}"
        printf 'B_PAIRED=%s\n' "${WIZ_B_PAIRED:-false}"
        printf 'B_REQUIRES=%s\n' "${WIZ_B_REQUIRES:-}"
        printf 'B_PROBE=%s\n' "${WIZ_B_PROBE:-}"
        printf 'B_PRIORITY=%s\n' "${WIZ_B_PRIORITY:-15}"
        printf 'B_CREATE=%s\n' "${WIZ_B_CREATE:-}"
        printf 'B_LIST=%s\n' "${WIZ_B_LIST:-}"
        printf 'B_DELETE=%s\n' "${WIZ_B_DELETE:-}"
        printf 'B_PARSER=%s\n' "${WIZ_B_PARSER:-}"
        printf 'B_PRE_CREATE=%s\n' "${WIZ_B_PRE_CREATE:-}"
        printf 'B_EXTRACT_REGEX=%s\n' "${WIZ_B_EXTRACT_REGEX:-}"
        printf 'B_SUBVOL_TEMPLATE=%s\n' "${WIZ_B_SUBVOL_TEMPLATE:-}"
        printf 'B_RESTORE=%s\n' "${WIZ_B_RESTORE:-}"
        printf 'B_INSTANCE_VARS=%s\n' "${WIZ_B_INSTANCE_VARS:-}"
    } > "$tmp_file" && mv -f "$tmp_file" "$target_file"

    WIZ_B_DRAFT_FILE="$target_file"
    printf '%s\n' "$target_file"
}

_chk_wizard_list_backend_drafts() {
    local drafts_dir
    drafts_dir=$(_chk_wizard_drafts_dir)
    [[ ! -d "$drafts_dir" ]] && return 0

    local entries=""
    local df mtime d_id d_name d_cmd d_saved key val
    for df in "$drafts_dir"/backend-*.draft; do
        [[ -f "$df" ]] || continue
        d_id="" d_name="" d_cmd="" d_saved=""
        while IFS='=' read -r key val || [[ -n "$key" ]]; do
            key="${key%$'\r'}"; val="${val%$'\r'}"
            case "$key" in
                B_ID) d_id="$val" ;;
                B_NAME) d_name="$val" ;;
                B_CREATE) d_cmd="$val" ;;
                SAVED_AT) d_saved="$val" ;;
            esac
        done < "$df"
        mtime=$(stat -c '%Y' "$df" 2>/dev/null || echo 0)
        [[ "$mtime" =~ ^[0-9]+$ ]] || mtime=0
        entries+="${mtime}|${df}|${d_name:-${d_id:-$(t "(unnamed)")}}|${d_cmd:-$(t "(no command)")}|${d_saved:-$(t "unknown")}"$'\n'
    done
    [[ -z "$entries" ]] && return 0
    printf '%s' "$entries" | sort -t'|' -k1,1nr | cut -d'|' -f2-
}

_chk_wizard_load_backend_draft() {
    local df="$1"
    [[ ! -f "$df" ]] && return 1
    _chk_wizard_reset_backend_fields
    WIZ_B_DRAFT_FILE="$df"

    local key val
    while IFS='=' read -r key val || [[ -n "$key" ]]; do
        [[ -z "$key" || "$key" == \#* ]] && continue
        key="${key%$'\r'}"; val="${val%$'\r'}"
        case "$key" in
            B_ID) WIZ_B_ID="$val" ;;
            B_NAME) WIZ_B_NAME="$val" ;;
            B_EMOJI) [[ -n "$val" ]] && WIZ_B_EMOJI="$val" ;;
            B_STORAGE) [[ -n "$val" ]] && WIZ_B_STORAGE="$val" ;;
            B_BOOTABLE) [[ -n "$val" ]] && WIZ_B_BOOTABLE="$val" ;;
            B_PAIRED) [[ -n "$val" ]] && WIZ_B_PAIRED="$val" ;;
            B_REQUIRES) WIZ_B_REQUIRES="$val" ;;
            B_PROBE) WIZ_B_PROBE="$val" ;;
            B_PRIORITY) [[ -n "$val" ]] && WIZ_B_PRIORITY="$val" ;;
            B_CREATE) WIZ_B_CREATE="$val" ;;
            B_LIST) WIZ_B_LIST="$val" ;;
            B_DELETE) WIZ_B_DELETE="$val" ;;
            B_PARSER) WIZ_B_PARSER="$val" ;;
            B_PRE_CREATE) WIZ_B_PRE_CREATE="$val" ;;
            B_EXTRACT_REGEX) WIZ_B_EXTRACT_REGEX="$val" ;;
            B_SUBVOL_TEMPLATE) WIZ_B_SUBVOL_TEMPLATE="$val" ;;
            B_RESTORE) WIZ_B_RESTORE="$val" ;;
            B_INSTANCE_VARS) WIZ_B_INSTANCE_VARS="$val" ;;
        esac
    done < "$df"
    return 0
}

# --- Profile Draft Storage ---

_chk_wizard_reset_profile_fields() {
    WIZ_P_ID=""
    WIZ_P_NAME=""
    WIZ_P_DESC=""
    WIZ_P_ON_FAILURE="stop"
    WIZ_P_TARGETS=""
    WIZ_P_HAS_PRIMARY="false"
    WIZ_P_BODY=""
    WIZ_P_DRAFT_FILE=""
    export WIZ_P_ID WIZ_P_NAME WIZ_P_DESC WIZ_P_ON_FAILURE
    export WIZ_P_TARGETS WIZ_P_HAS_PRIMARY WIZ_P_BODY WIZ_P_DRAFT_FILE
}

_chk_wizard_save_profile_draft() {
    local target_file="${1:-${WIZ_P_DRAFT_FILE:-}}"
    local drafts_dir
    drafts_dir=$(_chk_wizard_drafts_dir)
    mkdir -p "$drafts_dir"

    if [[ -z "$target_file" ]]; then
        local slug
        slug=$(_chk_wizard_slug "${WIZ_P_ID:-profile}")
        target_file="$drafts_dir/profile-${slug}.draft"
        if [[ -e "$target_file" ]]; then
            local ts
            ts=$(date +%Y%m%d-%H%M%S)
            target_file="$drafts_dir/profile-${slug}-${ts}-$$.draft"
        fi
    fi

    local saved_at
    saved_at=$(date '+%Y-%m-%d %H:%M:%S')
    local tmp_file="${target_file}.tmp.$$"
    {
        printf 'KIND=profile\n'
        printf 'SAVED_AT=%s\n' "$saved_at"
        printf 'P_ID=%s\n' "${WIZ_P_ID:-}"
        printf 'P_NAME=%s\n' "${WIZ_P_NAME:-}"
        printf 'P_DESC=%s\n' "${WIZ_P_DESC:-}"
        printf 'P_ON_FAILURE=%s\n' "${WIZ_P_ON_FAILURE:-stop}"
        printf 'P_TARGETS=%s\n' "${WIZ_P_TARGETS:-}"
        printf 'P_HAS_PRIMARY=%s\n' "${WIZ_P_HAS_PRIMARY:-false}"
        if [[ -n "${WIZ_P_BODY:-}" ]]; then
            printf '%s\n' "$WIZ_P_BODY"
        fi
    } > "$tmp_file" && mv -f "$tmp_file" "$target_file"

    WIZ_P_DRAFT_FILE="$target_file"
    printf '%s\n' "$target_file"
}

_chk_wizard_list_profile_drafts() {
    local drafts_dir
    drafts_dir=$(_chk_wizard_drafts_dir)
    [[ ! -d "$drafts_dir" ]] && return 0

    local entries=""
    local df mtime d_id d_name d_targets d_saved key val
    for df in "$drafts_dir"/profile-*.draft; do
        [[ -f "$df" ]] || continue
        d_id="" d_name="" d_targets="" d_saved=""
        while IFS='=' read -r key val || [[ -n "$key" ]]; do
            key="${key%$'\r'}"; val="${val%$'\r'}"
            case "$key" in
                P_ID) d_id="$val" ;;
                P_NAME) d_name="$val" ;;
                P_TARGETS) d_targets="$val" ;;
                SAVED_AT) d_saved="$val" ;;
            esac
        done < "$df"
        mtime=$(stat -c '%Y' "$df" 2>/dev/null || echo 0)
        [[ "$mtime" =~ ^[0-9]+$ ]] || mtime=0
        entries+="${mtime}|${df}|${d_name:-${d_id:-$(t "(unnamed)")}}|${d_targets:-$(t "(no targets)")}|${d_saved:-$(t "unknown")}"$'\n'
    done
    [[ -z "$entries" ]] && return 0
    printf '%s' "$entries" | sort -t'|' -k1,1nr | cut -d'|' -f2-
}

_chk_wizard_load_profile_draft() {
    local df="$1"
    [[ ! -f "$df" ]] && return 1
    _chk_wizard_reset_profile_fields
    WIZ_P_DRAFT_FILE="$df"

    local key val body=""
    while IFS='=' read -r key val || [[ -n "$key" ]]; do
        [[ -z "$key" || "$key" == \#* ]] && continue
        key="${key%$'\r'}"; val="${val%$'\r'}"
        case "$key" in
            KIND|SAVED_AT) ;;
            P_ID) WIZ_P_ID="$val" ;;
            P_NAME) WIZ_P_NAME="$val" ;;
            P_DESC) WIZ_P_DESC="$val" ;;
            P_ON_FAILURE) [[ -n "$val" ]] && WIZ_P_ON_FAILURE="$val" ;;
            P_TARGETS) WIZ_P_TARGETS="$val" ;;
            P_HAS_PRIMARY) [[ -n "$val" ]] && WIZ_P_HAS_PRIMARY="$val" ;;
            TARGET_*) body+="${key}=${val}"$'\n' ;;
        esac
    done < "$df"
    WIZ_P_BODY="$body"
    return 0
}

_chk_wizard_delete_draft() {
    local df="$1"
    [[ -n "$df" && -f "$df" ]] && rm -f "$df"
}

WIZ_EXIT_ACTION=""
export WIZ_EXIT_ACTION

_chk_wizard_confirm_exit() {
    local kind="${1:-backend}"
    local has_progress="${2:-false}"
    local current_draft="${3:-}"
    WIZ_EXIT_ACTION="discard"

    if [[ "$has_progress" != true ]]; then
        return 0
    fi

    echo ""
    ui_warn "$(t "You have unsaved setup progress.")"
    echo -e "  [${C_GREEN}C${C_RESET}] $(t "Continue editing (default)")"
    echo -e "  [${C_CYAN}S${C_RESET}] $(t "Save partial draft and exit (resume later)")"
    echo -e "  [${C_RED}D${C_RESET}] $(t "Discard changes and exit")"
    echo -n -e "${C_BOLD}$(t "Choice [C/s/d]:") ${C_RESET}"

    local choice=""
    if ! read -r -n 1 choice; then
        echo ""
        WIZ_EXIT_ACTION="discard"
        return 0
    fi
    echo ""

    case "$choice" in
        [Ss])
            local saved_path=""
            if [[ "$kind" == "profile" ]]; then
                saved_path=$(_chk_wizard_save_profile_draft "$current_draft")
                WIZ_P_DRAFT_FILE="$saved_path"
            else
                saved_path=$(_chk_wizard_save_backend_draft "$current_draft")
                WIZ_B_DRAFT_FILE="$saved_path"
            fi
            ui_ok "$(tf "Partial draft saved to %s." "$(tilde_path "$saved_path")")"
            ui_info "$(t "Re-open this wizard anytime to resume from your draft.")"
            WIZ_EXIT_ACTION="saved"
            ;;
        [Dd])
            ui_info "$(t "Wizard changes discarded.")"
            WIZ_EXIT_ACTION="discard"
            ;;
        *)
            WIZ_EXIT_ACTION="continue"
            ;;
    esac
    return 0
}

# --- Zero-Hardcoding Automatic Backend Inference ---

_chk_wizard_unique_backend_id() {
    local base="$1"
    local slug="${base,,}"
    slug="${slug//[^a-z0-9_-]/-}"
    slug="${slug#-}"
    slug="${slug%-}"
    [[ -z "$slug" ]] && slug="custom-backend"

    local user_dir="${BACKENDS_USER_DIR:-$CHECKPOINT_CONFIG_DIR/backends.d}"
    local cat_dir=""
    cat_dir=$(get_backends_catalog_dir)

    local candidate="$slug"
    local suffix=1
    while [[ -f "$user_dir/${candidate}.conf" || ( -n "$cat_dir" && -f "$cat_dir/${candidate}.conf" ) ]]; do
        if [[ $suffix -eq 1 ]]; then
            candidate="${slug}-custom"
        else
            candidate="${slug}-custom-${suffix}"
        fi
        ((suffix++))
    done
    printf '%s\n' "$candidate"
}

_chk_wizard_find_backend_catalog_match() {
    local bin="$1"
    [[ -z "$bin" ]] && return 1
    local cat_dir=""
    cat_dir=$(get_backends_catalog_dir)
    [[ -z "$cat_dir" || ! -d "$cat_dir" ]] && return 1

    local conf req key val
    for conf in "$cat_dir"/*.conf; do
        [[ -f "$conf" ]] || continue
        req=""
        while IFS='=' read -r key val || [[ -n "$key" ]]; do
            key="${key%$'\r'}"; val="${val%$'\r'}"
            if [[ "$key" == "REQUIRES_CMD" ]]; then
                req=$(_chk_wizard_strip_quotes "$val")
                break
            fi
        done < "$conf"
        if [[ "$req" == "$bin" ]]; then
            printf '%s\n' "$conf"
            return 0
        fi
    done
    return 1
}

_chk_wizard_infer_backend_from_cmd() {
    local raw_cmd="$1"
    _chk_wizard_reset_backend_fields
    WIZ_B_CREATE=$(trim "$raw_cmd")

    local auto_bin=""
    auto_bin=$(_infer_required_binary "$WIZ_B_CREATE")
    WIZ_B_REQUIRES="$auto_bin"

    local notes=""
    if [[ -n "$auto_bin" ]]; then
        if command -v "$auto_bin" >/dev/null 2>&1; then
            notes="$(tf "Detected binary '%s' (found in PATH)" "$auto_bin")"
        else
            notes="$(tf "Detected binary '%s' (not currently in PATH)" "$auto_bin")"
        fi
        WIZ_B_PROBE="command -v $auto_bin >/dev/null 2>&1"
    fi

    # Dynamic catalog lookup (zero hardcoded driver names or flags)
    local cat_match=""
    if [[ -n "$auto_bin" ]] && cat_match=$(_chk_wizard_find_backend_catalog_match "$auto_bin"); then
        local key val
        while IFS='=' read -r key val || [[ -n "$key" ]]; do
            [[ -z "$key" || "$key" == \#* ]] && continue
            key="${key#"${key%%[![:space:]]*}"}"; key="${key%"${key##*[![:space:]]}"}"
            val="${val#"${val%%[![:space:]]*}"}"; val="${val%"${val##*[![:space:]]}"}"
            key="${key%$'\r'}"; val="${val%$'\r'}"
            val=$(_chk_wizard_strip_quotes "$val")
            case "$key" in
                EMOJI) [[ -n "$val" ]] && WIZ_B_EMOJI="$val" ;;
                STORAGE_FORMAT) [[ -n "$val" ]] && WIZ_B_STORAGE="$val" ;;
                CAP_BOOTABLE_SUBVOL) [[ -n "$val" ]] && WIZ_B_BOOTABLE="$val" ;;
                CAP_PAIRED_PRE_POST) [[ -n "$val" ]] && WIZ_B_PAIRED="$val" ;;
                PROBE_ACTIVE_CMD) [[ -n "$val" ]] && WIZ_B_PROBE="$val" ;;
                LIST_CMD) WIZ_B_LIST="$val" ;;
                DELETE_CMD) WIZ_B_DELETE="$val" ;;
                LIST_PARSER) WIZ_B_PARSER="$val" ;;
                PRE_CREATE_CMD) WIZ_B_PRE_CREATE="$val" ;;
                EXTRACT_ID_REGEX) WIZ_B_EXTRACT_REGEX="$val" ;;
                SUBVOL_PATH_TEMPLATE) WIZ_B_SUBVOL_TEMPLATE="$val" ;;
                RESTORE_CMD) WIZ_B_RESTORE="$val" ;;
                INSTANCE_VARS) WIZ_B_INSTANCE_VARS="$val" ;;
            esac
        done < "$cat_match"
        notes+="${notes:+$'\n'}$(tf "Loaded list/delete/restore defaults from catalog recipe (%s)" "$(basename "$cat_match")")"
    fi

    local raw_label="$auto_bin"
    if [[ -z "$raw_label" ]]; then
        local -a words=()
        read -r -a words <<< "$WIZ_B_CREATE"
        raw_label="${words[0]:-custom-backend}"
        raw_label="${raw_label##*/}"
    fi
    WIZ_B_ID=$(_chk_wizard_unique_backend_id "$raw_label")
    WIZ_B_NAME="$(tf "%s (Custom)" "${raw_label^}")"
    WIZ_B_INFER_NOTES="$notes"
    return 0
}
