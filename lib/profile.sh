#!/usr/bin/env bash
# ==============================================================================
# Checkpoint Module: Declarative Multi-Target Snapshot Profiles & Manifests
# ==============================================================================

# --- Profile Discovery & State ---

get_profiles_catalog_dir() {
    if [[ "${_EXPLICIT_CHECKPOINT_CATALOG_DIR:-false}" == true && -n "${CHECKPOINT_CATALOG_DIR:-}" && -d "$CHECKPOINT_CATALOG_DIR/profiles" ]]; then
        echo "$CHECKPOINT_CATALOG_DIR/profiles"
    elif [[ -n "${SOURCE_DIR:-}" && -d "$SOURCE_DIR/catalog/profiles" ]]; then
        echo "$SOURCE_DIR/catalog/profiles"
    elif [[ -n "${CHECKPOINT_CATALOG_DIR:-}" && -d "$CHECKPOINT_CATALOG_DIR/profiles" ]]; then
        echo "$CHECKPOINT_CATALOG_DIR/profiles"
    elif [[ -d "${CHECKPOINT_DATA_DIR:-$HOME/.local/share/checkpoint}/catalog/profiles" ]]; then
        echo "${CHECKPOINT_DATA_DIR:-$HOME/.local/share/checkpoint}/catalog/profiles"
    elif [[ -d "/usr/share/checkpoint/catalog/profiles" ]]; then
        echo "/usr/share/checkpoint/catalog/profiles"
    else
        echo ""
    fi
}

profile_is_active() {
    local p="${SNAPSHOT_PROFILE:-}"
    [[ -n "$p" && "$p" != "none" && "$p" != "single" && "$p" != "off" ]]
}

resolve_profile_file() {
    local profile_id="$1"
    [[ -z "$profile_id" ]] && return 1
    if [[ -f "$profile_id" ]]; then
        echo "$profile_id"
        return 0
    fi
    local user_dir="${PROFILES_USER_DIR:-$CHECKPOINT_CONFIG_DIR/profiles.d}"
    if [[ -f "$user_dir/${profile_id}.conf" ]]; then
        echo "$user_dir/${profile_id}.conf"
        return 0
    fi
    local cat_dir
    cat_dir=$(get_profiles_catalog_dir)
    if [[ -n "$cat_dir" && -f "$cat_dir/${profile_id}.conf" ]]; then
        echo "$cat_dir/${profile_id}.conf"
        return 0
    fi
    return 1
}

list_available_profiles() {
    local user_dir="${PROFILES_USER_DIR:-$CHECKPOINT_CONFIG_DIR/profiles.d}"
    local cat_dir
    cat_dir=$(get_profiles_catalog_dir)
    local -A seen=()
    local pconf pid psource pname ptargets key val

    local -a search_pairs=()
    if [[ -d "$user_dir" ]]; then
        for pconf in "$user_dir"/*.conf; do
            [[ -f "$pconf" ]] && search_pairs+=("user|$pconf")
        done
    fi
    if [[ -n "$cat_dir" && -d "$cat_dir" ]]; then
        for pconf in "$cat_dir"/*.conf; do
            [[ -f "$pconf" ]] && search_pairs+=("catalog|$pconf")
        done
    fi

    local entry
    for entry in "${search_pairs[@]}"; do
        psource="${entry%%|*}"
        pconf="${entry#*|}"
        pid=$(basename "$pconf" .conf)
        [[ -n "${seen[$pid]:-}" ]] && continue
        seen["$pid"]=1
        pname="$pid"
        ptargets=""
        while IFS='=' read -r key val || [[ -n "$key" ]]; do
            [[ -z "$key" || "$key" == \#* ]] && continue
            key="${key#"${key%%[![:space:]]*}"}"; key="${key%"${key##*[![:space:]]}"}"
            val="${val#"${val%%[![:space:]]*}"}"; val="${val%"${val##*[![:space:]]}"}"
            key="${key%$'\r'}"; val="${val%$'\r'}"
            if [[ "$val" == \"*\" && "$val" =~ ^\".*\"$ ]]; then
                val="${val#\"}"; val="${val%\"}"
            elif [[ "$val" == \'*\' && "$val" =~ ^\'.*\'$ ]]; then
                val="${val#\'}"; val="${val%\'}"
            fi
            case "$key" in
                NAME) pname="$val" ;;
                TARGETS) ptargets="$val" ;;
            esac
        done < "$pconf"
        printf '%s|%s|%s|%s|%s\n' "$pid" "$psource" "$pname" "$ptargets" "$pconf"
    done
}

# Loaded profile state
PROF_FILE=""
PROF_ID=""
PROF_NAME=""
PROF_DESCRIPTION=""
PROF_ON_FAILURE="stop"
PROF_PRE_HOOK=""
PROF_POST_HOOK=""
PROF_PRIMARY_TARGET=""
PROF_TARGETS=()

declare -gA PROF_T_NAME=()
declare -gA PROF_T_BACKEND=()
declare -gA PROF_T_ROLE=()
declare -gA PROF_T_PRIMARY=()
declare -gA PROF_T_ENABLED=()
declare -gA PROF_T_VARS=()
declare -gA PROF_T_MOUNT=()
declare -gA PROF_T_ON_FAILURE=()
declare -gA PROF_T_KEEP_LIMIT=()
declare -gA PROF_T_PRE_HOOK=()
declare -gA PROF_T_POST_HOOK=()

_reset_profile_state() {
    PROF_FILE=""
    PROF_ID=""
    PROF_NAME=""
    PROF_DESCRIPTION=""
    PROF_ON_FAILURE="stop"
    PROF_PRE_HOOK=""
    PROF_POST_HOOK=""
    PROF_PRIMARY_TARGET=""
    PROF_TARGETS=()
    PROF_T_NAME=()
    PROF_T_BACKEND=()
    PROF_T_ROLE=()
    PROF_T_PRIMARY=()
    PROF_T_ENABLED=()
    PROF_T_VARS=()
    PROF_T_MOUNT=()
    PROF_T_ON_FAILURE=()
    PROF_T_KEEP_LIMIT=()
    PROF_T_PRE_HOOK=()
    PROF_T_POST_HOOK=()
}

_strip_conf_quotes() {
    local val="$1"
    if [[ "$val" == \"*\" && "$val" =~ ^\".*\"$ ]]; then
        val="${val#\"}"; val="${val%\"}"
    elif [[ "$val" == \'*\' && "$val" =~ ^\'.*\'$ ]]; then
        val="${val#\'}"; val="${val%\'}"
    fi
    printf '%s' "$val"
}

load_profile() {
    local profile_id="$1"
    _reset_profile_state

    local pfile
    pfile=$(resolve_profile_file "$profile_id") || return 1
    PROF_FILE="$pfile"
    PROF_ID="${pfile##*/}"
    PROF_ID="${PROF_ID%.conf}"
    PROF_NAME="$PROF_ID"

    local targets_raw=""
    local key val tid field
    while IFS='=' read -r key val || [[ -n "$key" ]]; do
        [[ -z "$key" || "$key" == \#* ]] && continue
        key="${key#"${key%%[![:space:]]*}"}"; key="${key%"${key##*[![:space:]]}"}"
        val="${val#"${val%%[![:space:]]*}"}"; val="${val%"${val##*[![:space:]]}"}"
        key="${key%$'\r'}"; val="${val%$'\r'}"
        # Strip outer quotes inline (avoids subshell per line)
        if [[ "$val" == \"*\" && "$val" =~ ^\".*\"$ ]]; then
            val="${val#\"}"; val="${val%\"}"
        elif [[ "$val" == \'*\' && "$val" =~ ^\'.*\'$ ]]; then
            val="${val#\'}"; val="${val%\'}"
        fi

        case "$key" in
            PROFILE_ID) [[ -n "$val" ]] && PROF_ID="$val" ;;
            NAME) PROF_NAME="$val" ;;
            DESCRIPTION) PROF_DESCRIPTION="$val" ;;
            TARGETS) targets_raw="$val" ;;
            ON_FAILURE)
                if [[ "$val" == "stop" || "$val" == "continue" ]]; then
                    PROF_ON_FAILURE="$val"
                fi ;;
            PRE_HOOK) PROF_PRE_HOOK="$val" ;;
            POST_HOOK) PROF_POST_HOOK="$val" ;;
            TARGET_*)
                local rest="${key#TARGET_}"
                for field in NAME BACKEND ROLE PRIMARY ENABLED VARS MOUNT ON_FAILURE KEEP_LIMIT PRE_HOOK POST_HOOK; do
                    if [[ "$rest" == *"_${field}" ]]; then
                        tid="${rest%_"${field}"}"
                        case "$field" in
                            NAME) PROF_T_NAME["$tid"]="$val" ;;
                            BACKEND) PROF_T_BACKEND["$tid"]="$val" ;;
                            ROLE) PROF_T_ROLE["$tid"]="$val" ;;
                            PRIMARY) PROF_T_PRIMARY["$tid"]="$val" ;;
                            ENABLED) PROF_T_ENABLED["$tid"]="$val" ;;
                            VARS) PROF_T_VARS["$tid"]="$val" ;;
                            MOUNT) PROF_T_MOUNT["$tid"]="$val" ;;
                            ON_FAILURE) PROF_T_ON_FAILURE["$tid"]="$val" ;;
                            KEEP_LIMIT) PROF_T_KEEP_LIMIT["$tid"]="$val" ;;
                            PRE_HOOK) PROF_T_PRE_HOOK["$tid"]="$val" ;;
                            POST_HOOK) PROF_T_POST_HOOK["$tid"]="$val" ;;
                        esac
                        break
                    fi
                done ;;
        esac
    done < "$pfile"

    if [[ -z "$targets_raw" ]]; then
        ui_error "$(tf "Profile '%s' defines no TARGETS." "$PROF_ID")"
        return 1
    fi

    local -a raw_arr=()
    local -A seen_t=()
    local t
    IFS=',' read -r -a raw_arr <<< "$targets_raw"
    for t in "${raw_arr[@]}"; do
        t="${t#"${t%%[![:space:]]*}"}"; t="${t%"${t##*[![:space:]]}"}"
        [[ -z "$t" ]] && continue
        if [[ ! "$t" =~ ^[A-Za-z0-9_-]+$ ]]; then
            ui_error "$(tf "Invalid target ID '%s' in profile '%s' (allowed: letters, digits, _, -)." "$t" "$PROF_ID")"
            return 1
        fi
        if [[ -n "${seen_t[$t]:-}" ]]; then
            ui_error "$(tf "Duplicate target ID '%s' in profile '%s'." "$t" "$PROF_ID")"
            return 1
        fi
        seen_t["$t"]=1
        PROF_TARGETS+=("$t")
        [[ -z "${PROF_T_ENABLED[$t]:-}" ]] && PROF_T_ENABLED["$t"]="true"
        [[ -z "${PROF_T_ROLE[$t]:-}" ]] && PROF_T_ROLE["$t"]="system"
        [[ -z "${PROF_T_NAME[$t]:-}" ]] && PROF_T_NAME["$t"]="$t"
    done

    if [[ ${#PROF_TARGETS[@]} -eq 0 ]]; then
        ui_error "$(tf "Profile '%s' contains no valid targets." "$PROF_ID")"
        return 1
    fi

    # Determine primary target (explicit PRIMARY=true among enabled, else first enabled)
    for t in "${PROF_TARGETS[@]}"; do
        if [[ "${PROF_T_ENABLED[$t]}" == true && "${PROF_T_PRIMARY[$t]:-false}" == true ]]; then
            PROF_PRIMARY_TARGET="$t"
            break
        fi
    done
    if [[ -z "$PROF_PRIMARY_TARGET" ]]; then
        for t in "${PROF_TARGETS[@]}"; do
            if [[ "${PROF_T_ENABLED[$t]}" == true ]]; then
                PROF_PRIMARY_TARGET="$t"
                break
            fi
        done
    fi
    if [[ -z "$PROF_PRIMARY_TARGET" ]]; then
        PROF_PRIMARY_TARGET="${PROF_TARGETS[0]}"
    fi
    return 0
}

_profile_target_selected() {
    local tid="$1"
    local filter_csv="$2"
    [[ -z "$filter_csv" ]] && return 0
    [[ ",$filter_csv," == *",$tid,"* ]]
}

_profile_validate_filter_targets() {
    local filter_csv="$1"
    [[ -z "$filter_csv" ]] && return 0
    local -a req_arr=()
    local req found t
    IFS=',' read -r -a req_arr <<< "$filter_csv"
    for req in "${req_arr[@]}"; do
        req=$(trim "$req")
        [[ -z "$req" ]] && continue
        found=false
        for t in "${PROF_TARGETS[@]}"; do
            if [[ "$t" == "$req" ]]; then
                found=true
                break
            fi
        done
        if [[ "$found" != true ]]; then
            ui_error "$(tf "Unknown target '%s' in profile '%s' (available: %s)." "$req" "$PROF_ID" "${PROF_TARGETS[*]}")"
            return 1
        fi
    done
    return 0
}

_profile_effective_on_failure() {
    local tid="$1"
    local tf="${PROF_T_ON_FAILURE[$tid]:-}"
    if [[ "$tf" == "stop" || "$tf" == "continue" ]]; then
        echo "$tf"
    else
        echo "${PROF_ON_FAILURE:-stop}"
    fi
}

# --- Scoped Target Environment & Hooks ---

_profile_subst_var() {
    local text="$1"
    local var_name="$2"
    local var_val="$3"
    local prefix=""

    # 1. Replace ${VAR:-default}
    while [[ "$text" =~ \$\{${var_name}:-([^}]*)\} ]]; do
        local full_match="${BASH_REMATCH[0]}"
        local def_val="${BASH_REMATCH[1]}"
        local rep="$var_val"
        [[ -z "$rep" ]] && rep="$def_val"
        prefix+="${text%%"$full_match"*}${rep}"
        text="${text#*"$full_match"}"
    done
    text="${prefix}${text}"

    # 2. Replace ${VAR}
    text="${text//\$\{${var_name}\}/${var_val}}"

    # 3. Replace bare $VAR (bounded by non-identifier char or end-of-string)
    prefix=""
    while [[ "$text" =~ \$${var_name}([^A-Za-z0-9_]|$) ]]; do
        local full_match="${BASH_REMATCH[0]}"
        local suffix_char="${BASH_REMATCH[1]}"
        prefix+="${text%%"$full_match"*}${var_val}${suffix_char}"
        text="${text#*"$full_match"}"
    done
    printf '%s' "${prefix}${text}"
}

_profile_render_template() {
    local template="${1:-}"
    local vars_str="${2:-}"
    local mount_point="${3:-}"
    [[ -z "$template" ]] && { printf '%s' ""; return 0; }

    local rendered="$template"
    local -A handled=()
    local -a vnames=()
    local raw_item k

    # Collect variable names from BACKEND_INSTANCE_VARS and vars_str
    if [[ -n "${BACKEND_INSTANCE_VARS:-}" ]]; then
        local iv_norm="${BACKEND_INSTANCE_VARS//,/ }"
        for raw_item in $iv_norm; do
            raw_item=$(trim "$raw_item")
            [[ "$raw_item" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && -z "${handled[$raw_item]:-}" ]] || continue
            handled["$raw_item"]=1
            vnames+=("$raw_item")
        done
    fi
    if [[ -n "$vars_str" ]]; then
        local -a pairs=()
        IFS=';' read -r -a pairs <<< "$vars_str"
        for raw_item in "${pairs[@]}"; do
            raw_item=$(trim "$raw_item")
            [[ "$raw_item" != *=* ]] && continue
            k=$(trim "${raw_item%%=*}")
            [[ "$k" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && -z "${handled[$k]:-}" ]] || continue
            handled["$k"]=1
            vnames+=("$k")
        done
    fi

    for k in "${vnames[@]}"; do
        rendered=$(_profile_subst_var "$rendered" "$k" "${!k:-}")
    done
    rendered=$(_profile_subst_var "$rendered" "TARGET_MOUNT" "$mount_point")
    printf '%s' "$rendered"
}

PROF_PROBE_ERR=""
PROF_PROBE_HINT=""

_profile_probe_current_backend() {
    local vars_str="${1:-}"
    local mount_point="${2:-}"
    PROF_PROBE_ERR=""
    PROF_PROBE_HINT=""

    if [[ -n "${BACKEND_REQUIRES_CMD:-}" ]] && ! command -v "$BACKEND_REQUIRES_CMD" >/dev/null 2>&1; then
        PROF_PROBE_ERR="$(tf "required command '%s' missing" "$BACKEND_REQUIRES_CMD")"
        PROF_PROBE_HINT=$(_profile_render_template "${BACKEND_PROBE_FAIL_HINT:-}" "$vars_str" "$mount_point")
        return 1
    fi
    if [[ -n "${BACKEND_PROBE_ACTIVE_CMD:-}" ]] && ! eval "$BACKEND_PROBE_ACTIVE_CMD" >/dev/null 2>&1; then
        PROF_PROBE_ERR="$(t "backend probe failed")"
        PROF_PROBE_HINT=$(_profile_render_template "${BACKEND_PROBE_FAIL_HINT:-}" "$vars_str" "$mount_point")
        return 1
    fi
    return 0
}

_profile_can_run_sudo_cmd() {
    local cmd_str="${1:-}"
    local allow_prompt="${2:-true}"
    if [[ "$cmd_str" != sudo\ * && "$cmd_str" != *" sudo "* ]]; then
        return 0
    fi
    if sudo -n true 2>/dev/null; then
        return 0
    fi
    if [[ "$allow_prompt" == true && -t 0 ]]; then
        ensure_sudo
        return $?
    fi
    return 1
}

declare -a _PROF_SAVED_KEYS=()
declare -a _PROF_SAVED_WAS_SET=()
declare -a _PROF_SAVED_VALS=()

_profile_push_target_vars() {
    local vars_str="$1"
    _PROF_SAVED_KEYS=()
    _PROF_SAVED_WAS_SET=()
    _PROF_SAVED_VALS=()
    [[ -z "$vars_str" ]] && return 0

    local -a pairs=()
    local kv k v
    IFS=';' read -r -a pairs <<< "$vars_str"
    for kv in "${pairs[@]}"; do
        kv=$(trim "$kv")
        [[ -z "$kv" || "$kv" != *=* ]] && continue
        k="${kv%%=*}"
        v="${kv#*=}"
        k=$(trim "$k")
        v=$(trim "$v")
        v=$(_strip_conf_quotes "$v")
        [[ ! "$k" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] && continue

        _PROF_SAVED_KEYS+=("$k")
        if [[ -n "${!k+x}" ]]; then
            _PROF_SAVED_WAS_SET+=("1")
            _PROF_SAVED_VALS+=("${!k}")
        else
            _PROF_SAVED_WAS_SET+=("0")
            _PROF_SAVED_VALS+=("")
        fi
        printf -v "$k" '%s' "$v"
        export "${k?}"
    done
}

_profile_pop_target_vars() {
    local idx
    for ((idx=${#_PROF_SAVED_KEYS[@]}-1; idx>=0; idx--)); do
        local k="${_PROF_SAVED_KEYS[$idx]}"
        if [[ "${_PROF_SAVED_WAS_SET[$idx]}" == "1" ]]; then
            printf -v "$k" '%s' "${_PROF_SAVED_VALS[$idx]}"
            export "${k?}"
        else
            unset "$k"
        fi
    done
    _PROF_SAVED_KEYS=()
    _PROF_SAVED_WAS_SET=()
    _PROF_SAVED_VALS=()
}

_profile_run_hook() {
    local hook_cmd="$1"
    local stage="$2"
    local target_id="$3"
    local snap_id="${4:-}"
    local group_id="${5:-}"
    local snap_type="${6:-single}"
    local comment="${7:-}"
    local pre_id="${8:-}"
    [[ -z "$hook_cmd" ]] && return 0

    local target_mount=""
    [[ -n "$target_id" ]] && target_mount="${PROF_T_MOUNT[$target_id]:-}"

    (
        export CHECKPOINT_PROFILE="$PROF_ID"
        export CHECKPOINT_GROUP_ID="$group_id"
        export CHECKPOINT_HOOK_STAGE="$stage"
        export CHECKPOINT_SNAP_TYPE="$snap_type"
        export CHECKPOINT_TARGET_ID="$target_id"
        export CHECKPOINT_TARGET_MOUNT="$target_mount"
        export CHECKPOINT_COMMENT="$comment"
        export CHECKPOINT_PRE_ID="$pre_id"
        export CHECKPOINT_SNAPSHOT_ID="$snap_id"
        eval "$hook_cmd"
    )
}

# --- Group Manifests ($CHECKPOINT_STATE_DIR/manifests/) ---

profile_generate_group_id() {
    local ts
    ts=$(date +%Y%m%d-%H%M%S)
    printf 'grp-%s-%s-%04d\n' "$ts" "$$" "$((RANDOM % 10000))"
}

_profile_manifest_path() {
    local group_id="$1"
    local mdir="${MANIFESTS_DIR:-${CHECKPOINT_STATE_DIR:-$HOME/.local/state/checkpoint}/manifests}"
    printf '%s/%s.manifest\n' "$mdir" "$group_id"
}

MAN_GROUP_ID=""
MAN_PROFILE=""
MAN_TIMESTAMP=""
MAN_EPOCH=""
MAN_SNAP_TYPE=""
MAN_PRE_GROUP_ID=""
MAN_COMMENT=""
MAN_PROTECTED="false"
MAN_STATUS=""
MAN_PRIMARY_TARGET=""
MAN_PRIMARY_SNAPSHOT_ID=""
MAN_TARGETS=()

declare -gA MAN_T_BACKEND=()
declare -gA MAN_T_ROLE=()
declare -gA MAN_T_MOUNT=()
declare -gA MAN_T_VARS=()
declare -gA MAN_T_STATUS=()
declare -gA MAN_T_SNAPSHOT_ID=()
declare -gA MAN_T_PRE_ID=()

_reset_manifest_state() {
    MAN_GROUP_ID=""
    MAN_PROFILE=""
    MAN_TIMESTAMP=""
    MAN_EPOCH=""
    MAN_SNAP_TYPE=""
    MAN_PRE_GROUP_ID=""
    MAN_COMMENT=""
    MAN_PROTECTED="false"
    MAN_STATUS=""
    MAN_PRIMARY_TARGET=""
    MAN_PRIMARY_SNAPSHOT_ID=""
    MAN_TARGETS=()
    MAN_T_BACKEND=()
    MAN_T_ROLE=()
    MAN_T_MOUNT=()
    MAN_T_VARS=()
    MAN_T_STATUS=()
    MAN_T_SNAPSHOT_ID=()
    MAN_T_PRE_ID=()
}

profile_write_manifest() {
    local mfile="$1"
    local mdir
    mdir=$(dirname "$mfile")
    mkdir -p "$mdir"

    local clean_comment="${MAN_COMMENT//$'\n'/ }"
    local targets_csv=""
    local t
    for t in "${MAN_TARGETS[@]}"; do
        [[ -z "$t" ]] && continue
        if [[ -z "$targets_csv" ]]; then
            targets_csv="$t"
        else
            targets_csv+=",$t"
        fi
    done

    local tmp_file="${mfile}.tmp.$$"
    {
        echo "SCHEMA_VERSION=1"
        echo "GROUP_ID=$MAN_GROUP_ID"
        echo "PROFILE=$MAN_PROFILE"
        echo "TIMESTAMP=$MAN_TIMESTAMP"
        echo "EPOCH=$MAN_EPOCH"
        echo "SNAP_TYPE=$MAN_SNAP_TYPE"
        echo "PRE_GROUP_ID=$MAN_PRE_GROUP_ID"
        echo "COMMENT=$clean_comment"
        echo "PROTECTED=$MAN_PROTECTED"
        echo "STATUS=$MAN_STATUS"
        echo "PRIMARY_TARGET=$MAN_PRIMARY_TARGET"
        echo "PRIMARY_SNAPSHOT_ID=$MAN_PRIMARY_SNAPSHOT_ID"
        echo "TARGETS=$targets_csv"
        for t in "${MAN_TARGETS[@]}"; do
            [[ -z "$t" ]] && continue
            echo "TARGET_${t}_BACKEND=${MAN_T_BACKEND[$t]:-}"
            echo "TARGET_${t}_ROLE=${MAN_T_ROLE[$t]:-}"
            echo "TARGET_${t}_MOUNT=${MAN_T_MOUNT[$t]:-}"
            echo "TARGET_${t}_VARS=${MAN_T_VARS[$t]:-}"
            echo "TARGET_${t}_STATUS=${MAN_T_STATUS[$t]:-}"
            echo "TARGET_${t}_SNAPSHOT_ID=${MAN_T_SNAPSHOT_ID[$t]:-}"
            echo "TARGET_${t}_PRE_ID=${MAN_T_PRE_ID[$t]:-}"
        done
    } > "$tmp_file" && mv -f "$tmp_file" "$mfile"
}

profile_load_manifest() {
    local mfile="$1"
    _reset_manifest_state
    [[ ! -f "$mfile" ]] && return 1

    local targets_raw=""
    local key val tid field
    while IFS='=' read -r key val || [[ -n "$key" ]]; do
        [[ -z "$key" || "$key" == \#* ]] && continue
        key="${key#"${key%%[![:space:]]*}"}"; key="${key%"${key##*[![:space:]]}"}"
        val="${val#"${val%%[![:space:]]*}"}"; val="${val%"${val##*[![:space:]]}"}"
        key="${key%$'\r'}"; val="${val%$'\r'}"
        case "$key" in
            GROUP_ID) MAN_GROUP_ID="$val" ;;
            PROFILE) MAN_PROFILE="$val" ;;
            TIMESTAMP) MAN_TIMESTAMP="$val" ;;
            EPOCH) MAN_EPOCH="$val" ;;
            SNAP_TYPE) MAN_SNAP_TYPE="$val" ;;
            PRE_GROUP_ID) MAN_PRE_GROUP_ID="$val" ;;
            COMMENT) MAN_COMMENT="$val" ;;
            PROTECTED) MAN_PROTECTED="$val" ;;
            STATUS) MAN_STATUS="$val" ;;
            PRIMARY_TARGET) MAN_PRIMARY_TARGET="$val" ;;
            PRIMARY_SNAPSHOT_ID) MAN_PRIMARY_SNAPSHOT_ID="$val" ;;
            TARGETS) targets_raw="$val" ;;
            TARGET_*)
                local rest="${key#TARGET_}"
                for field in BACKEND ROLE MOUNT VARS STATUS SNAPSHOT_ID PRE_ID; do
                    if [[ "$rest" == *"_${field}" ]]; then
                        tid="${rest%_"${field}"}"
                        case "$field" in
                            BACKEND) MAN_T_BACKEND["$tid"]="$val" ;;
                            ROLE) MAN_T_ROLE["$tid"]="$val" ;;
                            MOUNT) MAN_T_MOUNT["$tid"]="$val" ;;
                            VARS) MAN_T_VARS["$tid"]="$val" ;;
                            STATUS) MAN_T_STATUS["$tid"]="$val" ;;
                            SNAPSHOT_ID) MAN_T_SNAPSHOT_ID["$tid"]="$val" ;;
                            PRE_ID) MAN_T_PRE_ID["$tid"]="$val" ;;
                        esac
                        break
                    fi
                done ;;
        esac
    done < "$mfile"

    if [[ -n "$targets_raw" ]]; then
        local -a raw_arr=()
        local t
        IFS=',' read -r -a raw_arr <<< "$targets_raw"
        for t in "${raw_arr[@]}"; do
            t="${t#"${t%%[![:space:]]*}"}"; t="${t%"${t##*[![:space:]]}"}"
            [[ -n "$t" ]] && MAN_TARGETS+=("$t")
        done
    fi
    return 0
}

profile_list_manifest_files() {
    local profile_filter="${1:-}"
    local mdir="${MANIFESTS_DIR:-${CHECKPOINT_STATE_DIR:-$HOME/.local/state/checkpoint}/manifests}"
    [[ ! -d "$mdir" ]] && return 0

    local entries=""
    local mf epoch prof
    for mf in "$mdir"/*.manifest; do
        [[ -f "$mf" ]] || continue
        epoch=$(grep '^EPOCH=' "$mf" 2>/dev/null | head -n 1 | cut -d'=' -f2 | tr -d '\r')
        prof=$(grep '^PROFILE=' "$mf" 2>/dev/null | head -n 1 | cut -d'=' -f2 | tr -d '\r')
        if [[ -n "$profile_filter" && "$prof" != "$profile_filter" ]]; then
            continue
        fi
        [[ "$epoch" =~ ^[0-9]+$ ]] || epoch=0
        entries+="${epoch}|$(basename "$mf")|${mf}"$'\n'
    done
    [[ -z "$entries" ]] && return 0
    printf '%s' "$entries" | sort -t'|' -k1,1nr -k2,2r | cut -d'|' -f3-
}

profile_find_pre_manifest() {
    local ref="$1"
    local profile_filter="$2"
    [[ -z "$ref" ]] && return 1

    local mf
    while IFS= read -r mf; do
        [[ -z "$mf" ]] && continue
        profile_load_manifest "$mf" || continue
        [[ "$MAN_SNAP_TYPE" != "pre" ]] && continue
        if [[ "$MAN_GROUP_ID" == "$ref" || "$MAN_PRIMARY_SNAPSHOT_ID" == "$ref" ]]; then
            echo "$mf"
            return 0
        fi
        local t
        for t in "${MAN_TARGETS[@]}"; do
            if [[ "${MAN_T_SNAPSHOT_ID[$t]:-}" == "$ref" ]]; then
                echo "$mf"
                return 0
            fi
        done
    done < <(profile_list_manifest_files "$profile_filter")
    return 1
}

profile_find_manifest_by_query() {
    local query="$1"
    local profile_filter="${2:-}"
    [[ -z "$query" ]] && return 1

    local -a files=()
    local mf
    while IFS= read -r mf; do
        [[ -n "$mf" ]] && files+=("$mf")
    done < <(profile_list_manifest_files "$profile_filter")

    # 1. Exact GROUP_ID or PRIMARY_SNAPSHOT_ID or target SNAPSHOT_ID match
    for mf in "${files[@]}"; do
        profile_load_manifest "$mf" || continue
        if [[ "$MAN_GROUP_ID" == "$query" || "$MAN_PRIMARY_SNAPSHOT_ID" == "$query" ]]; then
            echo "$mf"
            return 0
        fi
        local t
        for t in "${MAN_TARGETS[@]}"; do
            if [[ "${MAN_T_SNAPSHOT_ID[$t]:-}" == "$query" ]]; then
                echo "$mf"
                return 0
            fi
        done
    done

    # 2. Case-insensitive COMMENT substring match (newest first)
    local q_low="${query,,}"
    for mf in "${files[@]}"; do
        profile_load_manifest "$mf" || continue
        if [[ "${MAN_COMMENT,,}" == *"$q_low"* ]]; then
            echo "$mf"
            return 0
        fi
    done
    return 1
}

_profile_is_protected_manifest() {
    [[ "$MAN_PROTECTED" == true || "$MAN_COMMENT" == *"[KEEP]"* ]]
}

# --- Preflight Validation & Dry-Run ---

profile_validate_targets() {
    local profile_id="${1:-$SNAPSHOT_PROFILE}"
    local is_porcelain="${2:-false}"
    local filter_csv="${3:-}"

    if ! load_profile "$profile_id"; then
        if [[ "$is_porcelain" == true ]]; then
            _reset_backend_state
            backend_porcelain_output "error" "" "Snapshot profile '$profile_id' could not be loaded." "$profile_id"
        fi
        return 1
    fi
    if ! _profile_validate_filter_targets "$filter_csv"; then
        if [[ "$is_porcelain" == true ]]; then
            _reset_backend_state
            backend_porcelain_output "error" "" "Invalid target filter '$filter_csv' for profile '$PROF_ID'." "$PROF_ID"
        fi
        return 1
    fi

    local ready_count=0
    local failed_count=0
    local stop_failed=false
    local summary_parts=""
    local primary_status="ok"
    local primary_err=""
    local t

    if [[ "$is_porcelain" != true ]]; then
        ui_info "$(tf "Validating profile: %s (%s)" "$PROF_NAME" "$PROF_ID")"
    fi

    for t in "${PROF_TARGETS[@]}"; do
        [[ "${PROF_T_ENABLED[$t]}" != true ]] && continue
        _profile_target_selected "$t" "$filter_csv" || continue

        local bid="${PROF_T_BACKEND[$t]:-}"
        local policy
        policy=$(_profile_effective_on_failure "$t")
        local bconf="" t_status="ok" t_msg="ready" t_hint=""

        if [[ -z "$bid" ]]; then
            t_status="error"; t_msg="$(t "missing BACKEND")"
        elif ! bconf=$(resolve_backend_conf_by_id "$bid"); then
            t_status="error"; t_msg="$(tf "backend '%s' not found" "$bid")"
        else
            load_backend_conf "$bconf" || true
            _profile_push_target_vars "${PROF_T_VARS[$t]:-}"
            if ! _profile_probe_current_backend "${PROF_T_VARS[$t]:-}" "${PROF_T_MOUNT[$t]:-}"; then
                t_status="error"
                t_msg="$PROF_PROBE_ERR"
                t_hint="$PROF_PROBE_HINT"
            fi
            _profile_pop_target_vars
        fi

        if [[ "$t_status" == "ok" ]]; then
            ((ready_count++))
            if [[ "$is_porcelain" != true ]]; then
                ui_ok "  $(tf "[%s] backend=%s role=%s policy=%s — ready" "$t" "$bid" "${PROF_T_ROLE[$t]}" "$policy")"
            fi
        else
            ((failed_count++))
            [[ "$policy" == "stop" ]] && stop_failed=true
            [[ "$t" == "$PROF_PRIMARY_TARGET" ]] && { primary_status="error"; primary_err="$t: $t_msg"; }
            if [[ "$is_porcelain" != true ]]; then
                if [[ "$policy" == "stop" ]]; then
                    ui_error "  $(tf "[%s] backend=%s role=%s policy=%s — %s" "$t" "${bid:-unset}" "${PROF_T_ROLE[$t]}" "$policy" "$t_msg")"
                else
                    ui_warn "  $(tf "[%s] backend=%s role=%s policy=%s — %s" "$t" "${bid:-unset}" "${PROF_T_ROLE[$t]}" "$policy" "$t_msg")"
                fi
                [[ -n "$t_hint" ]] && echo "     $(tf "Hint: %s" "$t_hint")"
            fi
        fi

        if [[ -z "$summary_parts" ]]; then
            summary_parts="$t:$t_status"
        else
            summary_parts+=",$t:$t_status"
        fi
    done

    local overall_rc=0
    local overall_status="ok"
    if [[ $ready_count -eq 0 || "$stop_failed" == true ]]; then
        overall_rc=1
        overall_status="error"
        [[ -z "$primary_err" ]] && primary_err="One or more required targets in profile '$PROF_ID' are not ready."
    elif [[ $failed_count -gt 0 ]]; then
        overall_status="partial"
    fi

    if [[ "$is_porcelain" == true ]]; then
        load_backend_by_id "${PROF_T_BACKEND[$PROF_PRIMARY_TARGET]:-}" || _reset_backend_state
        local out_status="$overall_status"
        [[ "$out_status" == "partial" ]] && out_status="ok"
        [[ "$primary_status" == "error" ]] && out_status="error"
        backend_porcelain_output "$out_status" "" "$primary_err" "$PROF_ID" "" "$overall_status" "$summary_parts"
    fi

    return $overall_rc
}

profile_print_dry_run() {
    local action="$1"
    local profile_id="$2"
    local snap_type="${3:-single}"
    local comment="${4:-Manual snapshot}"
    local pre_ref="${5:-}"
    local filter_csv="${6:-}"

    load_profile "$profile_id" || return 1
    _profile_validate_filter_targets "$filter_csv" || return 1

    echo -e "\n$(e 🔍)${C_CYAN}${C_BOLD}[$(tf "Dry Run: %s — Profile '%s' (%s)" "$action" "$PROF_NAME" "$PROF_ID")]${C_RESET}"
    echo "  $(tf "Default failure policy: %s" "$PROF_ON_FAILURE")"
    [[ -n "$PROF_PRE_HOOK" ]] && echo "  $(tf "Profile PRE_HOOK:  %s" "$PROF_PRE_HOOK")"
    [[ -n "$PROF_POST_HOOK" ]] && echo "  $(tf "Profile POST_HOOK: %s" "$PROF_POST_HOOK")"
    echo "  $(t "Note: Cross-target operations run sequentially; partial success does not imply cross-target atomicity.")"
    echo ""

    local -A pre_ids=()
    if [[ "$action" == "create" && "$snap_type" == "post" && -n "$pre_ref" ]]; then
        local pre_mf=""
        if pre_mf=$(profile_find_pre_manifest "$pre_ref" "$PROF_ID"); then
            profile_load_manifest "$pre_mf" || true
            local pt
            for pt in "${MAN_TARGETS[@]}"; do
                pre_ids["$pt"]="${MAN_T_SNAPSHOT_ID[$pt]:-}"
            done
        fi
    fi

    local step=0 unready_count=0 stop_unready=false t
    for t in "${PROF_TARGETS[@]}"; do
        [[ "${PROF_T_ENABLED[$t]}" != true ]] && continue
        _profile_target_selected "$t" "$filter_csv" || continue
        ((step++))
        local bid="${PROF_T_BACKEND[$t]:-}"
        local policy
        policy=$(_profile_effective_on_failure "$t")
        local prim_tag=""
        [[ "$t" == "$PROF_PRIMARY_TARGET" ]] && prim_tag=" [$(t "PRIMARY")]"
        echo "  $(tf "%d. Target '%s'%s (backend=%s, role=%s, mount=%s, on_failure=%s)" "$step" "$t" "$prim_tag" "$bid" "${PROF_T_ROLE[$t]}" "${PROF_T_MOUNT[$t]:--}" "$policy")"
        [[ -n "${PROF_T_VARS[$t]:-}" ]] && echo "     $(tf "Vars: %s" "${PROF_T_VARS[$t]}")"
        if [[ "$action" == "create" && "$snap_type" == "post" ]]; then
            echo "     $(tf "Linked pre-ID: %s" "${pre_ids[$t]:-$(t "(none; will fall back to single)")}")"
        fi
        if load_backend_by_id "$bid"; then
            _profile_push_target_vars "${PROF_T_VARS[$t]:-}"
            local preview_cmd=""
            case "$action" in
                create) preview_cmd="$BACKEND_CREATE_CMD" ;;
                cleanup|list) preview_cmd="$BACKEND_LIST_CMD" ;;
                restore) preview_cmd="$BACKEND_RESTORE_CMD" ;;
            esac
            if [[ -n "$preview_cmd" ]]; then
                preview_cmd=$(_profile_render_template "$preview_cmd" "${PROF_T_VARS[$t]:-}" "${PROF_T_MOUNT[$t]:-}")
                echo "     $(tf "Command: %s" "$preview_cmd")"
            fi
            if _profile_probe_current_backend "${PROF_T_VARS[$t]:-}" "${PROF_T_MOUNT[$t]:-}"; then
                echo "     $(t "Status: ready")"
            else
                ((unready_count++))
                [[ "$policy" == "stop" ]] && stop_unready=true
                echo "     $(tf "Status: NOT READY — %s" "$PROF_PROBE_ERR")"
                [[ -n "$PROF_PROBE_HINT" ]] && echo "     $(tf "Hint: %s" "$PROF_PROBE_HINT")"
            fi
            _profile_pop_target_vars
        else
            ((unready_count++))
            [[ "$policy" == "stop" ]] && stop_unready=true
            echo "     $(tf "Status: NOT READY — backend '%s' not found" "$bid")"
        fi
    done
    if [[ $unready_count -gt 0 ]]; then
        echo ""
        if [[ "$stop_unready" == true ]]; then
            ui_warn "$(tnf "Dry-run note: %d target not ready (with on_failure=stop); real run would abort." "Dry-run note: %d targets not ready (with on_failure=stop); real run would abort." "$unready_count" "$unready_count")"
        else
            ui_warn "$(tnf "Dry-run note: %d target not ready (with on_failure=continue); real run would skip them and create a partial group." "Dry-run note: %d targets not ready (with on_failure=continue); real run would skip them and create a partial group." "$unready_count" "$unready_count")"
        fi
    fi
    echo ""
    return 0
}

# --- Coordinated Lifecycle Workflows ---

profile_create_snapshots() {
    local profile_id="${1:-$SNAPSHOT_PROFILE}"
    local snap_type="${2:-single}"
    local comment="${3:-Manual snapshot}"
    local pre_ref="${4:-}"
    local protect="${5:-false}"
    local is_porcelain="${6:-false}"
    local dry_run="${7:-false}"
    local filter_csv="${8:-}"

    if ! load_profile "$profile_id"; then
        if [[ "$is_porcelain" == true ]]; then
            _reset_backend_state
            backend_porcelain_output "error" "" "Snapshot profile '$profile_id' could not be loaded." "$profile_id"
        fi
        return 1
    fi
    if ! _profile_validate_filter_targets "$filter_csv"; then
        if [[ "$is_porcelain" == true ]]; then
            _reset_backend_state
            backend_porcelain_output "error" "" "Invalid target filter '$filter_csv'." "$PROF_ID"
        fi
        return 1
    fi

    if [[ "$dry_run" == true ]]; then
        profile_print_dry_run "create" "$profile_id" "$snap_type" "$comment" "$pre_ref" "$filter_csv"
        return $?
    fi

    local group_id
    group_id=$(profile_generate_group_id)
    local pre_group_id=""
    local -A pre_ids=()

    if [[ "$snap_type" == "post" && -n "$pre_ref" ]]; then
        local pre_mf=""
        if pre_mf=$(profile_find_pre_manifest "$pre_ref" "$PROF_ID"); then
            profile_load_manifest "$pre_mf" || true
            pre_group_id="$MAN_GROUP_ID"
            local pt
            for pt in "${MAN_TARGETS[@]}"; do
                pre_ids["$pt"]="${MAN_T_SNAPSHOT_ID[$pt]:-}"
            done
        elif [[ "$is_porcelain" != true ]]; then
            ui_warn "$(tf "No matching pre-snapshot manifest found for reference '%s'." "$pre_ref")"
        fi
    fi

    if [[ -n "$PROF_PRE_HOOK" ]]; then
        if [[ "$is_porcelain" != true ]]; then
            ui_info "$(t "Running profile pre-hook...")"
        fi
        if ! _profile_run_hook "$PROF_PRE_HOOK" "profile-pre" "" "" "$group_id" "$snap_type" "$comment" "$pre_ref"; then
            ui_error "$(t "Profile PRE_HOOK failed; aborting snapshot workflow.")"
            if [[ "$is_porcelain" == true ]]; then
                _reset_backend_state
                backend_porcelain_output "error" "" "Profile PRE_HOOK failed" "$PROF_ID" "$group_id" "failed"
            fi
            return 1
        fi
    fi

    local -a executed_targets=()
    local -A res_backend=() res_role=() res_mount=() res_vars=() res_status=() res_snap_id=() res_pre_id=()
    local succeeded=0 failed=0 skipped=0 stop_triggered=false
    local first_err=""
    local t

    for t in "${PROF_TARGETS[@]}"; do
        [[ "${PROF_T_ENABLED[$t]}" != true ]] && continue
        _profile_target_selected "$t" "$filter_csv" || continue

        executed_targets+=("$t")
        local bid="${PROF_T_BACKEND[$t]:-}"
        local policy
        policy=$(_profile_effective_on_failure "$t")
        res_backend["$t"]="$bid"
        res_role["$t"]="${PROF_T_ROLE[$t]:-system}"
        res_mount["$t"]="${PROF_T_MOUNT[$t]:-}"
        res_vars["$t"]="${PROF_T_VARS[$t]:-}"

        if [[ "$stop_triggered" == true ]]; then
            res_status["$t"]="skipped"
            res_snap_id["$t"]=""
            res_pre_id["$t"]=""
            ((skipped++))
            continue
        fi

        if ! load_backend_by_id "$bid"; then
            res_status["$t"]="failed"
            res_pre_id["$t"]="${pre_ids[$t]:-}"
            ((failed++))
            [[ -z "$first_err" ]] && first_err="Target '$t': backend '$bid' not found."
            if [[ "$is_porcelain" != true ]]; then
                echo -e "\n$(e 📸)${C_CYAN}${C_BOLD}[$(tf "Target: %s (%s) — %s" "$t" "$bid" "${PROF_T_MOUNT[$t]:-$(t "no mount")}")]${C_RESET}"
                ui_error "$(tf "Target '%s': backend '%s' not found." "$t" "$bid")"
            fi
            [[ "$policy" == "stop" ]] && stop_triggered=true
            continue
        fi

        _profile_push_target_vars "${PROF_T_VARS[$t]:-}"

        if [[ "$is_porcelain" != true ]]; then
            echo -e "\n$(e 📸)${C_CYAN}${C_BOLD}[$(tf "Target: %s (%s) — %s" "$t" "$bid" "${PROF_T_MOUNT[$t]:-$(t "no mount")}")]${C_RESET}"
        fi

        local t_ok=true
        if ! _profile_probe_current_backend "${PROF_T_VARS[$t]:-}" "${PROF_T_MOUNT[$t]:-}"; then
            t_ok=false
            [[ -z "$first_err" ]] && first_err="Target '$t': $PROF_PROBE_ERR."
            if [[ "$is_porcelain" != true ]]; then
                if [[ "$policy" == "stop" ]]; then
                    ui_error "$(tf "Target '%s' (%s): %s." "$t" "$bid" "$PROF_PROBE_ERR")"
                else
                    ui_warn "$(tf "Target '%s' (%s): %s." "$t" "$bid" "$PROF_PROBE_ERR")"
                fi
                [[ -n "$PROF_PROBE_HINT" ]] && echo "  $(tf "Hint: %s" "$PROF_PROBE_HINT")"
                [[ "$policy" != "stop" ]] && ui_info "$(tf "Target '%s' skipped (on_failure=continue); continuing remaining targets." "$t")"
            fi
        fi

        local t_snap_type="$snap_type"
        local t_pre_id="${pre_ids[$t]:-}"
        if [[ "$t_ok" == true && "$snap_type" == "post" && -z "$t_pre_id" ]]; then
            if [[ "$t" == "$PROF_PRIMARY_TARGET" && -n "$pre_ref" && -z "$pre_group_id" ]]; then
                t_pre_id="$pre_ref"
            else
                if [[ "$is_porcelain" != true ]]; then
                    ui_warn "$(tf "Target '%s' has no paired pre-snapshot ID; creating standalone snapshot instead of post." "$t")"
                fi
                t_snap_type="single"
            fi
        fi
        res_pre_id["$t"]="$t_pre_id"

        if [[ "$t_ok" == true && -n "${PROF_T_PRE_HOOK[$t]:-}" ]]; then
            if ! _profile_run_hook "${PROF_T_PRE_HOOK[$t]}" "target-pre" "$t" "" "$group_id" "$t_snap_type" "$comment" "$t_pre_id"; then
                t_ok=false
                [[ -z "$first_err" ]] && first_err="Target '$t': pre-hook failed."
                ui_error "$(tf "Target '%s' PRE_HOOK failed." "$t")"
            fi
        fi

        if [[ "$t_ok" == true ]]; then
            if [[ "$is_porcelain" == true ]]; then
                if backend_create_snapshot "$t_snap_type" "$comment" "$t_pre_id" >/dev/null; then
                    res_status["$t"]="ok"
                    res_snap_id["$t"]="$CREATED_SNAP_ID"
                    ((succeeded++))
                else
                    t_ok=false
                fi
            else
                if backend_create_snapshot "$t_snap_type" "$comment" "$t_pre_id"; then
                    res_status["$t"]="ok"
                    res_snap_id["$t"]="$CREATED_SNAP_ID"
                    ((succeeded++))
                    ui_ok "$(tf "Target '%s' snapshot created: %s" "$t" "${CREATED_SNAP_ID:-$(t "done")}")"
                else
                    t_ok=false
                fi
            fi
        fi

        if [[ "$t_ok" == true && -n "${PROF_T_POST_HOOK[$t]:-}" ]]; then
            if ! _profile_run_hook "${PROF_T_POST_HOOK[$t]}" "target-post" "$t" "${res_snap_id[$t]}" "$group_id" "$t_snap_type" "$comment" "$t_pre_id"; then
                ui_warn "$(tf "Target '%s' POST_HOOK exited non-zero." "$t")"
            fi
        fi

        _profile_pop_target_vars

        if [[ "$t_ok" != true ]]; then
            res_status["$t"]="failed"
            ((failed++))
            [[ -z "$first_err" ]] && first_err="Target '$t' ($bid) snapshot creation failed."
            if [[ "$policy" == "stop" ]]; then
                stop_triggered=true
            fi
        fi
    done

    local group_status="failed"
    if [[ $succeeded -gt 0 && $failed -eq 0 && $skipped -eq 0 ]]; then
        group_status="ok"
    elif [[ $succeeded -gt 0 ]]; then
        group_status="partial"
    fi

    local primary_snap_id="${res_snap_id[$PROF_PRIMARY_TARGET]:-}"
    if [[ -z "$primary_snap_id" ]]; then
        for t in "${executed_targets[@]}"; do
            if [[ -n "${res_snap_id[$t]:-}" ]]; then
                primary_snap_id="${res_snap_id[$t]}"
                break
            fi
        done
    fi

    # Persist manifest when at least one snapshot was created (enables cleanup/recovery)
    local mfile=""
    if [[ $succeeded -gt 0 ]]; then
        _reset_manifest_state
        MAN_GROUP_ID="$group_id"
        MAN_PROFILE="$PROF_ID"
        MAN_TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')
        MAN_EPOCH=$(date +%s)
        MAN_SNAP_TYPE="$snap_type"
        MAN_PRE_GROUP_ID="$pre_group_id"
        MAN_COMMENT="$comment"
        MAN_PROTECTED="$protect"
        MAN_STATUS="$group_status"
        MAN_PRIMARY_TARGET="$PROF_PRIMARY_TARGET"
        MAN_PRIMARY_SNAPSHOT_ID="$primary_snap_id"
        MAN_TARGETS=("${executed_targets[@]}")
        for t in "${executed_targets[@]}"; do
            MAN_T_BACKEND["$t"]="${res_backend[$t]:-}"
            MAN_T_ROLE["$t"]="${res_role[$t]:-}"
            MAN_T_MOUNT["$t"]="${res_mount[$t]:-}"
            MAN_T_VARS["$t"]="${res_vars[$t]:-}"
            MAN_T_STATUS["$t"]="${res_status[$t]:-}"
            MAN_T_SNAPSHOT_ID["$t"]="${res_snap_id[$t]:-}"
            MAN_T_PRE_ID["$t"]="${res_pre_id[$t]:-}"
        done
        mfile=$(_profile_manifest_path "$group_id")
        profile_write_manifest "$mfile"
    fi

    if [[ $succeeded -gt 0 && -n "$PROF_POST_HOOK" ]]; then
        if [[ "$is_porcelain" != true ]]; then
            ui_info "$(t "Running profile post-hook...")"
        fi
        _profile_run_hook "$PROF_POST_HOOK" "profile-post" "" "$primary_snap_id" "$group_id" "$snap_type" "$comment" "$pre_ref" || \
            ui_warn "$(t "Profile POST_HOOK exited non-zero.")"
    fi

    local targets_summary=""
    for t in "${executed_targets[@]}"; do
        local item="${t}:${res_snap_id[$t]:--}:${res_status[$t]}"
        if [[ -z "$targets_summary" ]]; then
            targets_summary="$item"
        else
            targets_summary+=",$item"
        fi
    done

    local final_rc=0
    if [[ $succeeded -eq 0 || "$stop_triggered" == true ]]; then
        final_rc=1
    fi

    if [[ "$is_porcelain" == true ]]; then
        local pt_id="$PROF_PRIMARY_TARGET"
        if [[ -z "${res_snap_id[$pt_id]:-}" ]]; then
            for t in "${executed_targets[@]}"; do
                if [[ -n "${res_snap_id[$t]:-}" ]]; then
                    pt_id="$t"
                    break
                fi
            done
        fi
        load_backend_by_id "${PROF_T_BACKEND[$pt_id]:-}" || _reset_backend_state
        _profile_push_target_vars "${PROF_T_VARS[$pt_id]:-}"
        local p_status="ok"
        [[ $final_rc -ne 0 ]] && p_status="error"
        backend_porcelain_output "$p_status" "$primary_snap_id" "$first_err" "$PROF_ID" "$group_id" "$group_status" "$targets_summary"
        _profile_pop_target_vars
    else
        echo ""
        echo -e "${C_BOLD}[$(tf "Profile Group Summary: %s (%s)" "$group_id" "$PROF_ID")]${C_RESET}"
        for t in "${executed_targets[@]}"; do
            printf "  - %-12s status=%-8s id=%s\n" "$t" "${res_status[$t]}" "${res_snap_id[$t]:--}"
        done
        if [[ "$group_status" == "partial" ]]; then
            ui_warn "$(tf "Partial success (%d succeeded, %d failed, %d skipped). Cross-target operations are not atomic — some targets succeeded while others did not; inspect with 'checkpoint -pr %s -l' or 'checkpoint -pr %s -rc'." "$succeeded" "$failed" "$skipped" "$PROF_ID" "$PROF_ID")"
        elif [[ "$group_status" == "ok" ]]; then
            ui_ok "$(tnf "All %d target snapshot completed (Group ID: %s)." "All %d target snapshots completed (Group ID: %s)." "$succeeded" "$succeeded" "$group_id")"
        else
            ui_error "$(tf "All targets failed (%d failed, %d skipped)." "$failed" "$skipped")"
        fi
    fi

    return $final_rc
}

_profile_target_live_ids_map() {
    local tid="$1"
    local -n _out_map_ref="$2"
    local allow_sudo_prompt="${3:-true}"
    _out_map_ref=()

    local bid="${PROF_T_BACKEND[$tid]:-}"
    [[ -z "$bid" ]] && return 1
    load_backend_by_id "$bid" || return 1
    _profile_push_target_vars "${PROF_T_VARS[$tid]:-}"
    if ! _profile_probe_current_backend "${PROF_T_VARS[$tid]:-}" "${PROF_T_MOUNT[$tid]:-}"; then
        _profile_pop_target_vars
        return 2
    fi
    if ! _profile_can_run_sudo_cmd "${BACKEND_LIST_CMD:-}" "$allow_sudo_prompt"; then
        PROF_PROBE_ERR="$(t "sudo authentication required in non-interactive mode")"
        PROF_PROBE_HINT=""
        _profile_pop_target_vars
        return 3
    fi
    local raw=""
    raw=$(backend_list_snapshots)
    _profile_pop_target_vars

    local s_id s_desc
    while IFS='|' read -r s_id s_desc; do
        s_id=$(trim "$s_id")
        s_desc=$(trim "$s_desc")
        [[ -z "$s_id" ]] && continue
        _out_map_ref["$s_id"]="$s_desc"
    done <<< "$raw"
    return 0
}

profile_list_snapshots() {
    local profile_id="${1:-$SNAPSHOT_PROFILE}"
    local is_porcelain="${2:-false}"
    local filter_csv="${3:-}"
    local dry_run="${4:-false}"

    load_profile "$profile_id" || return 1
    _profile_validate_filter_targets "$filter_csv" || return 1

    # Preserve single-target porcelain IPC for Advance (primary target snapshot table)
    if [[ "$is_porcelain" == true ]]; then
        local pt="$PROF_PRIMARY_TARGET"
        load_backend_by_id "${PROF_T_BACKEND[$pt]:-}" || return 1
        _profile_push_target_vars "${PROF_T_VARS[$pt]:-}"
        if ! _profile_probe_current_backend "${PROF_T_VARS[$pt]:-}" "${PROF_T_MOUNT[$pt]:-}" || \
           ! _profile_can_run_sudo_cmd "${BACKEND_LIST_CMD:-}" false; then
            _profile_pop_target_vars
            return 1
        fi
        local snaps=""
        snaps=$(backend_list_snapshots)
        _profile_pop_target_vars
        [[ -n "$snaps" ]] && printf '%s\n' "$snaps"
        return 0
    fi

    echo -e "\n$(e 📋)${C_CYAN}${C_BOLD}[$(tf "Profile Snapshot Groups: %s (%s)" "$PROF_NAME" "$PROF_ID")]${C_RESET}"
    local -a mfiles=()
    local mf
    while IFS= read -r mf; do
        [[ -n "$mf" ]] && mfiles+=("$mf")
    done < <(profile_list_manifest_files "$PROF_ID")

    if [[ ${#mfiles[@]} -eq 0 ]]; then
        ui_info "$(tf "No group manifests recorded yet for profile '%s'." "$PROF_ID")"
    else
        for mf in "${mfiles[@]}"; do
            profile_load_manifest "$mf" || continue
            local lock_badge=""
            _profile_is_protected_manifest && lock_badge=" ${C_PURP}[KEEP]${C_RESET}"
            local target_bits="" t
            for t in "${MAN_TARGETS[@]}"; do
                _profile_target_selected "$t" "$filter_csv" || continue
                local sid="${MAN_T_SNAPSHOT_ID[$t]:--}"
                local tst="${MAN_T_STATUS[$t]:-unknown}"
                if [[ -z "$target_bits" ]]; then
                    target_bits="$t=$sid($tst)"
                else
                    target_bits+=", $t=$sid($tst)"
                fi
            done
            printf "  ${C_YELLOW}%-28s${C_RESET} [${MAN_SNAP_TYPE:-single}/${MAN_STATUS:-?}]%b  %s\n" \
                "$MAN_GROUP_ID" "$lock_badge" "${MAN_COMMENT:-$(t "(no comment)")}"
            printf "    %s\n" "$(tf "Targets: %s" "${target_bits:-$(t "(none)")}")"
        done
    fi

    echo -e "\n$(e 🗂️)${C_CYAN}${C_BOLD}[$(t "Per-Target Native Snapshots")]${C_RESET}"
    local t
    for t in "${PROF_TARGETS[@]}"; do
        [[ "${PROF_T_ENABLED[$t]}" != true ]] && continue
        _profile_target_selected "$t" "$filter_csv" || continue
        local bid="${PROF_T_BACKEND[$t]:-}"
        echo -e "  ${C_BOLD}$(tf "Target: %s" "$t")${C_RESET} $(tf "(backend: %s, role: %s, mount: %s)" "$bid" "${PROF_T_ROLE[$t]}" "${PROF_T_MOUNT[$t]:--}")"
        if ! load_backend_by_id "$bid"; then
            ui_warn "    $(tf "Backend '%s' not found." "$bid")"
            continue
        fi
        _profile_push_target_vars "${PROF_T_VARS[$t]:-}"
        if ! _profile_probe_current_backend "${PROF_T_VARS[$t]:-}" "${PROF_T_MOUNT[$t]:-}"; then
            ui_warn "    $(tf "Skipped: %s" "$PROF_PROBE_ERR")"
            [[ -n "$PROF_PROBE_HINT" ]] && echo "    $(tf "Hint: %s" "$PROF_PROBE_HINT")"
            _profile_pop_target_vars
            continue
        fi
        local list_prompt=true
        [[ "$dry_run" == true && ! -t 0 ]] && list_prompt=false
        if ! _profile_can_run_sudo_cmd "${BACKEND_LIST_CMD:-}" "$list_prompt"; then
            ui_warn "    $(t "Skipped: sudo authentication required to list snapshots in non-interactive mode.")"
            _profile_pop_target_vars
            continue
        fi
        local snaps=""
        snaps=$(backend_list_snapshots)
        _profile_pop_target_vars
        if [[ -z "$snaps" ]]; then
            echo "    $(t "(no snapshots)")"
        else
            local s_id s_desc
            while IFS='|' read -r s_id s_desc; do
                s_id=$(trim "$s_id")
                s_desc=$(trim "$s_desc")
                [[ -z "$s_id" ]] && continue
                printf "    %-20s | %s\n" "$s_id" "$s_desc"
            done <<< "$snaps"
        fi
    done
    echo ""
    return 0
}

profile_cleanup_snapshots() {
    local profile_id="${1:-$SNAPSHOT_PROFILE}"
    local temp_limit="${2:-${DEFAULT_KEEP_LIMIT:-6}}"
    local force_delete="${3:-false}"
    local is_porcelain="${4:-false}"
    local dry_run="${5:-false}"
    local filter_csv="${6:-}"

    load_profile "$profile_id" || return 1
    _profile_validate_filter_targets "$filter_csv" || return 1

    if [[ "$is_porcelain" != true ]]; then
        echo -e "\n$(e 🧹)${C_CYAN}${C_BOLD}[$(tf "Phase: Profile Cleanup (%s)" "$PROF_NAME")]${C_RESET}"
        ui_info "$(tf "Cleaning up groups & historical snapshots (Limit: %d normal)..." "$temp_limit")"
    fi

    local -a mfiles=()
    local mf
    while IFS= read -r mf; do
        [[ -n "$mf" ]] && mfiles+=("$mf")
    done < <(profile_list_manifest_files "$PROF_ID")

    local -A retained_native=()
    local group_count=0 del_groups=0 skipped_groups=0
    local t

    for mf in "${mfiles[@]}"; do
        profile_load_manifest "$mf" || continue
        if _profile_is_protected_manifest && [[ "$force_delete" != true ]]; then
            ((skipped_groups++))
            for t in "${MAN_TARGETS[@]}"; do
                if [[ "${MAN_T_STATUS[$t]:-}" == "ok" && -n "${MAN_T_SNAPSHOT_ID[$t]:-}" ]]; then
                    retained_native["$t:${MAN_T_SNAPSHOT_ID[$t]}"]=1
                fi
            done
            continue
        fi

        ((group_count++))
        if [[ $group_count -le $temp_limit ]]; then
            for t in "${MAN_TARGETS[@]}"; do
                if [[ "${MAN_T_STATUS[$t]:-}" == "ok" && -n "${MAN_T_SNAPSHOT_ID[$t]:-}" ]]; then
                    retained_native["$t:${MAN_T_SNAPSHOT_ID[$t]}"]=1
                fi
            done
            continue
        fi

        # Group exceeds retention limit: delete member snapshots
        local remaining_ok=0
        for t in "${MAN_TARGETS[@]}"; do
            local sid="${MAN_T_SNAPSHOT_ID[$t]:-}"
            [[ "${MAN_T_STATUS[$t]:-}" != "ok" || -z "$sid" ]] && continue
            if ! _profile_target_selected "$t" "$filter_csv"; then
                retained_native["$t:$sid"]=1
                ((remaining_ok++))
                continue
            fi
            if [[ "$dry_run" == true ]]; then
                [[ "$is_porcelain" != true ]] && echo "  $(tf "[dry-run] Would delete %s snapshot '%s' from group '%s'" "$t" "$sid" "$MAN_GROUP_ID")"
                continue
            fi
            local bid="${MAN_T_BACKEND[$t]:-${PROF_T_BACKEND[$t]:-}}"
            if load_backend_by_id "$bid"; then
                _profile_push_target_vars "${MAN_T_VARS[$t]:-${PROF_T_VARS[$t]:-}}"
                if backend_delete_snapshot "$sid"; then
                    MAN_T_STATUS["$t"]="deleted"
                    MAN_T_SNAPSHOT_ID["$t"]=""
                else
                    retained_native["$t:$sid"]=1
                    ((remaining_ok++))
                fi
                _profile_pop_target_vars
            else
                retained_native["$t:$sid"]=1
                ((remaining_ok++))
            fi
        done

        if [[ "$dry_run" == true ]]; then
            continue
        fi
        if [[ $remaining_ok -eq 0 ]]; then
            rm -f "$mf"
            ((del_groups++))
        else
            MAN_STATUS="partial"
            profile_write_manifest "$mf"
            ui_warn "$(tnf "Group '%s' partially cleaned; manifest retained for %d remaining target." "Group '%s' partially cleaned; manifest retained for %d remaining targets." "$remaining_ok" "$MAN_GROUP_ID" "$remaining_ok")"
        fi
    done

    # Also prune historical / unmanaged native snapshots per enabled target
    local del_native=0
    for t in "${PROF_TARGETS[@]}"; do
        [[ "${PROF_T_ENABLED[$t]}" != true ]] && continue
        _profile_target_selected "$t" "$filter_csv" || continue
        local bid="${PROF_T_BACKEND[$t]:-}"
        load_backend_by_id "$bid" || continue
        _profile_push_target_vars "${PROF_T_VARS[$t]:-}"
        if ! _profile_probe_current_backend "${PROF_T_VARS[$t]:-}" "${PROF_T_MOUNT[$t]:-}"; then
            if [[ "$is_porcelain" != true ]]; then
                ui_warn "$(tf "Skipping historical cleanup for target '%s' (%s): %s." "$t" "$bid" "$PROF_PROBE_ERR")"
                [[ -n "$PROF_PROBE_HINT" ]] && echo "  $(tf "Hint: %s" "$PROF_PROBE_HINT")"
            fi
            _profile_pop_target_vars
            continue
        fi
        local allow_prompt=true
        [[ "$dry_run" == true && ! -t 0 ]] && allow_prompt=false
        if ! _profile_can_run_sudo_cmd "${BACKEND_LIST_CMD:-}" "$allow_prompt"; then
            if [[ "$is_porcelain" != true ]]; then
                ui_warn "$(tf "Skipping live snapshot cleanup inspection for target '%s' (sudo required in non-interactive mode)." "$t")"
            fi
            _profile_pop_target_vars
            continue
        fi

        local t_limit="${PROF_T_KEEP_LIMIT[$t]:-$temp_limit}"
        [[ ! "$t_limit" =~ ^[0-9]+$ ]] && t_limit="$temp_limit"

        local raw=""
        raw=$(backend_list_snapshots)
        local n_count=0
        local s_id s_desc
        while IFS='|' read -r s_id s_desc; do
            s_id=$(trim "$s_id")
            s_desc=$(trim "$s_desc")
            [[ -z "$s_id" ]] && continue
            if [[ -n "${retained_native["$t:$s_id"]:-}" ]]; then
                continue
            fi
            if [[ "$s_desc" == *"[KEEP]"* && "$force_delete" != true ]]; then
                continue
            fi
            ((n_count++))
            if [[ $n_count -gt $t_limit ]]; then
                if [[ "$dry_run" == true ]]; then
                    [[ "$is_porcelain" != true ]] && echo "  $(tf "[dry-run] Would delete historical/unmanaged %s snapshot '%s'" "$t" "$s_id")"
                else
                    [[ "$is_porcelain" != true ]] && echo -e "$(e 🗑️)${C_RED}$(tf "Deleting (%s):" "$t")${C_RESET} ${C_YELLOW}$s_id${C_RESET}"
                    backend_delete_snapshot "$s_id" && ((del_native++))
                fi
            fi
        done <<< "$raw"
        _profile_pop_target_vars
    done

    if [[ "$is_porcelain" != true && "$dry_run" != true ]]; then
        [[ $skipped_groups -gt 0 ]] && ui_info "$(tnf "Skipped %d protected [KEEP] group." "Skipped %d protected [KEEP] groups." "$skipped_groups" "$skipped_groups")"
        ui_ok "$(tf "Profile cleanup finished: %d group(s) removed, %d historical snapshot(s) pruned." "$del_groups" "$del_native")"
    fi
    return 0
}

profile_delete_snapshot() {
    local profile_id="${1:-$SNAPSHOT_PROFILE}"
    local query="${2:-}"
    local force_delete="${3:-false}"
    local dry_run="${4:-false}"
    local filter_csv="${5:-}"

    load_profile "$profile_id" || return 1
    _profile_validate_filter_targets "$filter_csv" || return 1

    local mf=""
    if [[ -n "$query" ]]; then
        mf=$(profile_find_manifest_by_query "$query" "$PROF_ID") || {
            ui_info "$(tf "No group manifest matched '%s' for profile '%s'." "$query" "$PROF_ID")"
            return 0
        }
    else
        local -a mfiles=()
        local cand
        while IFS= read -r cand; do
            [[ -n "$cand" ]] && mfiles+=("$cand")
        done < <(profile_list_manifest_files "$PROF_ID")
        if [[ ${#mfiles[@]} -eq 0 ]]; then
            ui_info "$(tf "No snapshot groups found for profile '%s'." "$PROF_ID")"
            return 0
        fi
        if ! ensure_fzf || [[ ! -t 0 ]]; then
            ui_error "$(tf "Interactive group deletion requires fzf and a terminal. Provide a query: checkpoint -pr %s -d <query>" "$PROF_ID")"
            return 1
        fi
        local menu_lines=""
        for cand in "${mfiles[@]}"; do
            profile_load_manifest "$cand" || continue
            menu_lines+="${MAN_GROUP_ID} | ${MAN_SNAP_TYPE} | ${MAN_COMMENT:-$(t "(no comment)")}"$'\t'"${cand}"$'\n'
        done
        local picked
        picked=$(printf '%s' "$menu_lines" | fzf --delimiter=$'\t' --with-nth=1 --height 45% --reverse --header "$(t "Select snapshot group to delete (ESC to cancel)")")
        [[ -z "$picked" ]] && { ui_info "$(t "Cancelled.")"; return 0; }
        mf="${picked#*$'\t'}"
    fi

    profile_load_manifest "$mf" || return 1
    if _profile_is_protected_manifest && [[ "$force_delete" != true ]]; then
        ui_error "$(tf "Snapshot group '%s' is protected ([KEEP]). Use -f/--force-delete to override." "$MAN_GROUP_ID")"
        return 1
    fi

    local -a targets_to_del=()
    local t
    for t in "${MAN_TARGETS[@]}"; do
        [[ "${MAN_T_STATUS[$t]:-}" != "ok" || -z "${MAN_T_SNAPSHOT_ID[$t]:-}" ]] && continue
        _profile_target_selected "$t" "$filter_csv" || continue
        targets_to_del+=("$t")
    done

    if [[ ${#targets_to_del[@]} -eq 0 ]]; then
        ui_info "$(tf "No matching active target snapshots to delete in group '%s'." "$MAN_GROUP_ID")"
        return 0
    fi

    echo -e "\n${C_BOLD}$(tf "Targeted Group Deletion (%s)" "$PROF_ID")${C_RESET}\n$(ui_rule 50)"
    echo "  $(tf "Group ID: %s" "$MAN_GROUP_ID")"
    echo "  $(tf "Comment:  %s" "${MAN_COMMENT:-$(t "(none)")}")"
    for t in "${targets_to_del[@]}"; do
        echo "  • $t (${MAN_T_BACKEND[$t]:-}): ${MAN_T_SNAPSHOT_ID[$t]}"
    done
    ui_rule 50

    if [[ "$dry_run" == true ]]; then
        ui_info "$(t "[dry-run] No snapshots deleted.")"
        return 0
    fi

    local confirm=""
    echo -n -e "${C_BOLD}${C_RED}$(t "Permanently delete these snapshot(s)? [y/N]") ${C_RESET}"
    read -r confirm
    if ! i18n_is_yes "$confirm"; then
        ui_info "$(t "Deletion aborted.")"
        return 0
    fi

    local del_fail=false
    for t in "${targets_to_del[@]}"; do
        local bid="${MAN_T_BACKEND[$t]:-${PROF_T_BACKEND[$t]:-}}"
        local sid="${MAN_T_SNAPSHOT_ID[$t]}"
        if load_backend_by_id "$bid"; then
            _profile_push_target_vars "${MAN_T_VARS[$t]:-${PROF_T_VARS[$t]:-}}"
            if backend_delete_snapshot "$sid"; then
                MAN_T_STATUS["$t"]="deleted"
                MAN_T_SNAPSHOT_ID["$t"]=""
                ui_ok "$(tf "Deleted %s snapshot '%s'." "$t" "$sid")"
            else
                del_fail=true
                ui_error "$(tf "Failed to delete %s snapshot '%s'." "$t" "$sid")"
            fi
            _profile_pop_target_vars
        else
            del_fail=true
        fi
    done

    local remaining=0
    for t in "${MAN_TARGETS[@]}"; do
        [[ "${MAN_T_STATUS[$t]:-}" == "ok" && -n "${MAN_T_SNAPSHOT_ID[$t]:-}" ]] && ((remaining++))
    done

    if [[ $remaining -eq 0 ]]; then
        rm -f "$mf"
        ui_ok "$(tf "Group manifest '%s' removed." "$MAN_GROUP_ID")"
    else
        MAN_STATUS="partial"
        profile_write_manifest "$mf"
        ui_info "$(tnf "Updated group manifest '%s' (%d target still present)." "Updated group manifest '%s' (%d targets still present)." "$remaining" "$MAN_GROUP_ID" "$remaining")"
    fi

    [[ "$del_fail" == true ]] && return 1
    return 0
}

profile_reconcile() {
    local profile_id="${1:-$SNAPSHOT_PROFILE}"
    local prune_manifests="${2:-false}"
    local dry_run="${3:-false}"

    load_profile "$profile_id" || return 1

    echo -e "\n$(e 🔍)${C_CYAN}${C_BOLD}[$(tf "Profile Reconcile: %s (%s)" "$PROF_NAME" "$PROF_ID")]${C_RESET}"

    # Cache live native snapshot IDs per target
    declare -A live_ids=()
    declare -A managed_ids=()
    local t
    local allow_prompt=true
    [[ "$dry_run" == true && ! -t 0 ]] && allow_prompt=false
    for t in "${PROF_TARGETS[@]}"; do
        [[ "${PROF_T_ENABLED[$t]}" != true ]] && continue
        declare -A t_map=()
        local live_rc=0
        _profile_target_live_ids_map "$t" t_map "$allow_prompt" || live_rc=$?
        if [[ $live_rc -eq 0 ]]; then
            local sid
            for sid in "${!t_map[@]}"; do
                live_ids["$t:$sid"]=1
            done
        elif [[ $live_rc -eq 2 ]]; then
            ui_warn "$(tf "Target '%s' skipped during live check: %s." "$t" "$PROF_PROBE_ERR")"
            [[ -n "$PROF_PROBE_HINT" ]] && echo "  $(tf "Hint: %s" "$PROF_PROBE_HINT")"
        elif [[ $live_rc -eq 3 ]]; then
            ui_warn "$(tf "Target '%s' live listing skipped: %s." "$t" "$PROF_PROBE_ERR")"
        fi
    done

    local -a mfiles=()
    local mf
    while IFS= read -r mf; do
        [[ -n "$mf" ]] && mfiles+=("$mf")
    done < <(profile_list_manifest_files "$PROF_ID")

    local pruned=0 stale_count=0 partial_count=0 ok_count=0
    for mf in "${mfiles[@]}"; do
        profile_load_manifest "$mf" || continue
        local present=0 missing=0
        for t in "${MAN_TARGETS[@]}"; do
            local sid="${MAN_T_SNAPSHOT_ID[$t]:-}"
            [[ -z "$sid" || "${MAN_T_STATUS[$t]:-}" == "deleted" ]] && continue
            if [[ -n "${live_ids["$t:$sid"]:-}" ]]; then
                managed_ids["$t:$sid"]=1
                ((present++))
            else
                ((missing++))
            fi
        done

        if [[ $present -eq 0 ]]; then
            ((stale_count++))
            if [[ "$prune_manifests" == true && "$dry_run" != true ]]; then
                rm -f "$mf"
                ((pruned++))
                ui_ok "  $(tf "Pruned stale manifest: %s (all native snapshots missing)" "$MAN_GROUP_ID")"
            elif [[ "$prune_manifests" == true ]]; then
                ui_info "  $(tf "[dry-run] Stale manifest would be pruned: %s" "$MAN_GROUP_ID")"
            else
                ui_warn "  $(tf "Stale manifest: %s (all native snapshots missing; pass -pm/--prune-manifests to remove)" "$MAN_GROUP_ID")"
            fi
        elif [[ $missing -gt 0 || "$MAN_STATUS" == "partial" ]]; then
            ((partial_count++))
            ui_warn "  $(tf "Partial manifest: %s (%d present, %d missing)" "$MAN_GROUP_ID" "$present" "$missing")"
        else
            ((ok_count++))
            ui_ok "  $(tnf "Healthy manifest: %s (%d target snapshot present)" "Healthy manifest: %s (%d target snapshots present)" "$present" "$MAN_GROUP_ID" "$present")"
        fi
    done

    local orphan_count=0
    local key
    for key in "${!live_ids[@]}"; do
        if [[ -z "${managed_ids[$key]:-}" ]]; then
            ((orphan_count++))
            local ot="${key%%:*}" osid="${key#*:}"
            echo "  $(tf "Unmanaged/historical native snapshot: target=%s id=%s" "$ot" "$osid")"
        fi
    done

    ui_info "$(tf "Summary: %d healthy, %d partial, %d stale (%d pruned), %d unmanaged native snapshot(s)." "$ok_count" "$partial_count" "$stale_count" "$pruned" "$orphan_count")"
    return 0
}

profile_restore_snapshot() {
    local profile_id="${1:-$SNAPSHOT_PROFILE}"
    local query="${2:-}"
    local dry_run="${3:-false}"
    local filter_csv="${4:-}"
    local force_confirm="${5:-false}"

    load_profile "$profile_id" || return 1
    _profile_validate_filter_targets "$filter_csv" || return 1

    local mf=""
    if [[ -n "$query" ]]; then
        mf=$(profile_find_manifest_by_query "$query" "$PROF_ID") || {
            ui_error "$(tf "No snapshot group matched '%s' for profile '%s'." "$query" "$PROF_ID")"
            return 1
        }
    else
        local -a mfiles=()
        local cand
        while IFS= read -r cand; do
            [[ -n "$cand" ]] && mfiles+=("$cand")
        done < <(profile_list_manifest_files "$PROF_ID")
        if [[ ${#mfiles[@]} -eq 0 ]]; then
            ui_error "$(tf "No snapshot groups recorded for profile '%s'." "$PROF_ID")"
            return 1
        fi
        if ! ensure_fzf || [[ ! -t 0 ]]; then
            ui_error "$(tf "Restore requires a snapshot group query/ID in non-interactive mode (e.g. checkpoint -pr %s restore <id> -tg <target>)." "$PROF_ID")"
            return 1
        fi
        local menu_lines=""
        for cand in "${mfiles[@]}"; do
            profile_load_manifest "$cand" || continue
            menu_lines+="${MAN_GROUP_ID} | ${MAN_SNAP_TYPE} | ${MAN_COMMENT:-$(t "(no comment)")}"$'\t'"${cand}"$'\n'
        done
        local picked
        picked=$(printf '%s' "$menu_lines" | fzf --delimiter=$'\t' --with-nth=1 --height 45% --reverse --header "$(t "Select snapshot group to inspect for restore (ESC to cancel)")")
        [[ -z "$picked" ]] && { ui_info "$(t "Cancelled.")"; return 0; }
        mf="${picked#*$'\t'}"
    fi

    profile_load_manifest "$mf" || return 1

    local -a selected_targets=()
    local t
    if [[ -n "$filter_csv" ]]; then
        # Validate every requested target has an active snapshot in this manifest
        local -a req_arr=()
        local req
        IFS=',' read -r -a req_arr <<< "$filter_csv"
        for req in "${req_arr[@]}"; do
            req=$(trim "$req")
            [[ -z "$req" ]] && continue
            if [[ "${MAN_T_STATUS[$req]:-}" != "ok" || -z "${MAN_T_SNAPSHOT_ID[$req]:-}" ]]; then
                ui_error "$(tf "Target '%s' has no restorable snapshot in group '%s'." "$req" "$MAN_GROUP_ID")"
                return 1
            fi
            selected_targets+=("$req")
        done
    else
        if [[ ! -t 0 ]]; then
            ui_error "$(t "Safe restore guard: in non-interactive mode, select restore target(s) explicitly with -tg/--target <id> so personal/data targets are never silently rolled back.")"
            return 1
        fi
        echo -e "\n${C_BOLD}$(tf "Interactive Per-Target Restore Selection (%s)" "$MAN_GROUP_ID")${C_RESET}"
        printf '%s\n' "$(t "Each target must be confirmed independently.")"
        for t in "${MAN_TARGETS[@]}"; do
            [[ "${MAN_T_STATUS[$t]:-}" != "ok" || -z "${MAN_T_SNAPSHOT_ID[$t]:-}" ]] && continue
            local role="${MAN_T_ROLE[$t]:-system}"
            local mount="${MAN_T_MOUNT[$t]:--}"
            local bid="${MAN_T_BACKEND[$t]:-}"
            local sid="${MAN_T_SNAPSHOT_ID[$t]}"
            echo ""
            echo "  $(tf "Target: %s (backend=%s, role=%s, mount=%s, snapshot=%s)" "$t" "$bid" "$role" "$mount" "$sid")"
            if [[ "$role" == "data" ]]; then
                ui_warn "  $(tf "Personal data target (%s) — skipped unless explicitly confirmed!" "$mount")"
            fi
            local ans=""
            echo -n "  $(tf "Restore target '%s'? [y/N]: " "$t")"
            read -r ans
            i18n_is_yes "$ans" && selected_targets+=("$t")
        done
        if [[ ${#selected_targets[@]} -eq 0 ]]; then
            ui_info "$(t "No targets selected for restoration.")"
            return 0
        fi
    fi

    if [[ "$dry_run" == true ]]; then
        echo -e "\n$(e 🔍)${C_CYAN}${C_BOLD}[$(tf "Dry Run: Restore — Group '%s' (%s)" "$MAN_GROUP_ID" "$PROF_ID")]${C_RESET}"
        for t in "${selected_targets[@]}"; do
            local bid="${MAN_T_BACKEND[$t]:-${PROF_T_BACKEND[$t]:-}}"
            local sid="${MAN_T_SNAPSHOT_ID[$t]}"
            echo "  - $(tf "Target '%s' (role=%s, mount=%s, snapshot=%s)" "$t" "${MAN_T_ROLE[$t]:-}" "${MAN_T_MOUNT[$t]:--}" "$sid")"
            if load_backend_by_id "$bid"; then
                _profile_push_target_vars "${MAN_T_VARS[$t]:-${PROF_T_VARS[$t]:-}}"
                local cmd="${BACKEND_RESTORE_CMD//\$SNAPSHOT/$sid}"
                echo "    $(tf "Command: %s" "${cmd:-$(tf "(RESTORE_CMD not defined for backend %s)" "$bid")}")"
                _profile_pop_target_vars
            fi
        done
        return 0
    fi

    if [[ -n "$filter_csv" && "$force_confirm" != true ]]; then
        echo -e "\n${C_BOLD}$(tf "Targeted Restore Confirmation (%s)" "$MAN_GROUP_ID")${C_RESET}"
        for t in "${selected_targets[@]}"; do
            echo "  - $t (role=${MAN_T_ROLE[$t]:-}, mount=${MAN_T_MOUNT[$t]:--}, snapshot=${MAN_T_SNAPSHOT_ID[$t]})"
        done
        local confirm=""
        echo -n -e "${C_BOLD}${C_RED}$(t "Proceed with restoring ONLY the target(s) listed above? [y/N]") ${C_RESET}"
        read -r confirm
        if ! i18n_is_yes "$confirm"; then
            ui_info "$(t "Restore cancelled.")"
            return 0
        fi
    fi

    local restore_fail=false
    for t in "${selected_targets[@]}"; do
        local bid="${MAN_T_BACKEND[$t]:-${PROF_T_BACKEND[$t]:-}}"
        local sid="${MAN_T_SNAPSHOT_ID[$t]}"
        if ! load_backend_by_id "$bid"; then
            ui_error "$(tf "Target '%s': backend '%s' not found." "$t" "$bid")"
            restore_fail=true
            continue
        fi
        if [[ -z "$BACKEND_RESTORE_CMD" ]]; then
            ui_error "$(tf "Target '%s' (%s): RESTORE_CMD is not defined in backend recipe; restore manually." "$t" "$bid")"
            restore_fail=true
            continue
        fi
        _profile_push_target_vars "${MAN_T_VARS[$t]:-${PROF_T_VARS[$t]:-}}"
        if backend_restore_snapshot "$sid"; then
            ui_ok "$(tf "Restored target '%s' to snapshot '%s'." "$t" "$sid")"
        else
            ui_error "$(tf "Restore failed for target '%s' (snapshot '%s')." "$t" "$sid")"
            restore_fail=true
        fi
        _profile_pop_target_vars
    done

    [[ "$restore_fail" == true ]] && return 1
    return 0
}

# --- Profile Copy / Delete Helpers ---

profile_copy() {
    local src_id="$1"
    local new_id="$2"
    local new_name="${3:-}"

    if [[ -z "$src_id" || -z "$new_id" ]]; then
        ui_error "$(t "Usage: checkpoint profile copy <source_id> <new_id> [display_name]")"
        return 1
    fi
    if [[ ! "$new_id" =~ ^[A-Za-z0-9_-]+$ ]]; then
        ui_error "$(tf "Invalid profile ID '%s' (allowed: letters, digits, _, -)." "$new_id")"
        return 1
    fi

    local src_file
    src_file=$(resolve_profile_file "$src_id") || {
        ui_error "$(tf "Source profile '%s' not found." "$src_id")"
        return 1
    }

    local user_dir="${PROFILES_USER_DIR:-$CHECKPOINT_CONFIG_DIR/profiles.d}"
    local dest_file="$user_dir/${new_id}.conf"
    if [[ -e "$dest_file" ]]; then
        ui_error "$(tf "Profile '%s' already exists at %s." "$new_id" "$(tilde_path "$dest_file")")"
        return 1
    fi

    mkdir -p "$user_dir"
    local tmp_file="${dest_file}.tmp.$$"
    local wrote_id=false wrote_name=false line
    {
        while IFS= read -r line || [[ -n "$line" ]]; do
            line="${line%$'\r'}"
            if [[ "$line" == PROFILE_ID=* ]]; then
                printf 'PROFILE_ID=%s\n' "$new_id"
                wrote_id=true
            elif [[ -n "$new_name" && "$line" == NAME=* ]]; then
                printf 'NAME="%s"\n' "$new_name"
                wrote_name=true
            else
                printf '%s\n' "$line"
            fi
        done < "$src_file"
        [[ "$wrote_id" != true ]] && printf 'PROFILE_ID=%s\n' "$new_id"
        if [[ -n "$new_name" && "$wrote_name" != true ]]; then
            printf 'NAME="%s"\n' "$new_name"
        fi
    } > "$tmp_file" && mv -f "$tmp_file" "$dest_file"

    ui_ok "$(tf "Copied profile '%s' to '%s' (%s)." "$src_id" "$new_id" "$(tilde_path "$dest_file")")"
    return 0
}

profile_delete() {
    local profile_id="$1"
    local force="${2:-false}"

    if [[ -z "$profile_id" ]]; then
        ui_error "$(t "Usage: checkpoint profile delete <name> [-f|--force-delete]")"
        return 1
    fi

    local user_dir="${PROFILES_USER_DIR:-$CHECKPOINT_CONFIG_DIR/profiles.d}"
    local target_file="$user_dir/${profile_id}.conf"
    if [[ ! -f "$target_file" ]]; then
        local cat_dir
        cat_dir=$(get_profiles_catalog_dir)
        if [[ -n "$cat_dir" && -f "$cat_dir/${profile_id}.conf" ]]; then
            ui_error "$(tf "Cannot delete built-in catalog profile '%s'. Only custom profiles in %s can be deleted." "$profile_id" "$(tilde_path "$user_dir")")"
        else
            ui_error "$(tf "Custom profile '%s' not found in %s." "$profile_id" "$(tilde_path "$user_dir")")"
        fi
        return 1
    fi

    if [[ "$force" != true ]]; then
        local confirm=""
        echo -n -e "${C_BOLD}${C_RED}$(tf "Delete custom profile '%s' (%s)? [y/N]" "$profile_id" "$(tilde_path "$target_file")") ${C_RESET}"
        read -r confirm
        if ! i18n_is_yes "$confirm"; then
            ui_info "$(t "Profile deletion cancelled.")"
            return 0
        fi
    fi

    rm -f "$target_file"
    if [[ "${SNAPSHOT_PROFILE:-}" == "$profile_id" ]]; then
        SNAPSHOT_PROFILE=""
        save_config
        ui_info "$(t "Reverted active profile to single-backend default.")"
    fi
    ui_ok "$(tf "Deleted custom profile '%s'." "$profile_id")"
    return 0
}

_profile_cli_help() {
    echo -e "${C_YELLOW}${C_BOLD}$(t "checkpoint profile — Multi-Target Snapshot Profiles")${C_RESET}"
    printf '%s\n' "$(t "Coordinate snapshots across multiple locations or tools (for example, / and /home)")"
    printf '%s\n' "$(t "from one profile instead of manually running separate snapshot commands.")"
    echo ""
    echo -e "${C_BOLD}$(t "Usage:")${C_RESET}"
    echo "  $(t "checkpoint profile                  Open the interactive profile manager (requires fzf)")"
    echo "  $(t "checkpoint profile <subcommand>     Run a profile management command directly")"
    echo ""
    echo -e "${C_BOLD}$(t "Subcommands:")${C_RESET}"
    print_help_entry "📋" "$C_CYAN" "list" "$(t "List all available profiles (user and built-in catalog).")"
    print_help_entry "🔎" "$C_CYAN" "show [name]" "$(t "Inspect a profile's targets, backends, mounts, and policies.")"
    print_help_entry "🔍" "$C_CYAN" "check [name] [-tg <id>] [-p]" "$(t "Verify all targets in a profile are installed and ready.")"
    print_help_entry "⚡" "$C_CYAN" "use <name|none>" "$(t "Set the active profile persistently (or 'none' for single-backend).")"
    print_help_entry "📄" "$C_CYAN" "copy <src> <new> [title]" "$(t "Copy a profile into ~/.config/checkpoint/profiles.d/ to customize it.")"
    print_help_entry "🗑️" "$C_CYAN" "delete <name> [-f]" "$(t "Remove a custom profile from ~/.config/checkpoint/profiles.d/.")"
    print_help_entry "🧹" "$C_CYAN" "reconcile [name] [-pm] [-n]" "$(t "Check manifests against live snapshots (-pm prunes stale records).")"
    print_help_entry "❓" "$C_CYAN" "-h, --help" "$(t "Show this profile help screen.")"
}

# --- Profile Subcommand Router ---

profile_cli() {
    local sub="${1:-}"
    if [[ -z "$sub" ]]; then
        if [[ -t 0 ]] && ensure_fzf; then
            ensure_menu_loaded
            manage_profiles_menu
            return $?
        fi
        sub="list"
    fi
    [[ $# -gt 0 ]] && shift

    case "$sub" in
        -h|--help|help)
            _profile_cli_help
            return 0 ;;
        list)
            echo -e "${C_BOLD}$(t "Available Snapshot Profiles:")${C_RESET}"
            local pid psource pname ptargets
            local any=false
            while IFS='|' read -r pid psource pname ptargets _; do
                [[ -z "$pid" ]] && continue
                any=true
                local active_tag=""
                [[ "${SNAPSHOT_PROFILE:-}" == "$pid" ]] && active_tag=" ${C_GREEN}[$(t "ACTIVE")]${C_RESET}"
                printf "  %-18s (%s) — %s [targets: %s]%b\n" "$pid" "$psource" "$pname" "$ptargets" "$active_tag"
            done < <(list_available_profiles)
            [[ "$any" != true ]] && ui_info "$(t "No snapshot profiles found.")"
            return 0 ;;
        show)
            local pid="${1:-$SNAPSHOT_PROFILE}"
            [[ -z "$pid" ]] && { ui_error "$(t "Usage: checkpoint profile show <name>")"; return 1; }
            load_profile "$pid" || return 1
            echo -e "${C_BOLD}$(tf "Profile: %s (%s)" "$PROF_NAME" "$PROF_ID")${C_RESET}"
            [[ -n "$PROF_DESCRIPTION" ]] && echo "  $(tf "Desc:       %s" "$PROF_DESCRIPTION")"
            echo "  $(tf "File:       %s" "$PROF_FILE")"
            echo "  $(tf "On Failure: %s" "$PROF_ON_FAILURE")"
            echo "  $(tf "Primary:    %s" "$PROF_PRIMARY_TARGET")"
            local t
            for t in "${PROF_TARGETS[@]}"; do
                echo "  - $t: backend=${PROF_T_BACKEND[$t]:-}, role=${PROF_T_ROLE[$t]}, mount=${PROF_T_MOUNT[$t]:--}, enabled=${PROF_T_ENABLED[$t]}, vars=${PROF_T_VARS[$t]:--}"
            done
            return 0 ;;
        check)
            local pid="${SNAPSHOT_PROFILE:-}" is_p=false filter=""
            while [[ $# -gt 0 ]]; do
                case "$1" in
                    -p|--porcelain) is_p=true; shift ;;
                    -tg|--target) filter="${filter:+$filter,}$2"; shift 2 ;;
                    *) pid="$1"; shift ;;
                esac
            done
            [[ -z "$pid" ]] && { ui_error "$(t "Usage: checkpoint profile check <name>")"; return 1; }
            profile_validate_targets "$pid" "$is_p" "$filter"
            return $? ;;
        use)
            local pid="${1:-}"
            [[ -z "$pid" ]] && { ui_error "$(t "Usage: checkpoint profile use <name|none>")"; return 1; }
            if [[ "$pid" == "none" || "$pid" == "single" || "$pid" == "off" ]]; then
                SNAPSHOT_PROFILE=""
                save_config
                ui_ok "$(t "Reverted to single-backend default mode.")"
                return 0
            fi
            resolve_profile_file "$pid" >/dev/null || { ui_error "$(tf "Profile '%s' not found." "$pid")"; return 1; }
            SNAPSHOT_PROFILE="$pid"
            save_config
            ui_ok "$(tf "Active snapshot profile set to '%s'." "$pid")"
            profile_validate_targets "$pid" false || true
            return 0 ;;
        copy)
            profile_copy "${1:-}" "${2:-}" "${3:-}"
            return $? ;;
        delete)
            local pid="" force=false
            while [[ $# -gt 0 ]]; do
                case "$1" in
                    -f|--force-delete) force=true; shift ;;
                    *) pid="$1"; shift ;;
                esac
            done
            profile_delete "$pid" "$force"
            return $? ;;
        reconcile)
            local pid="${SNAPSHOT_PROFILE:-}" prune=false dry=false
            while [[ $# -gt 0 ]]; do
                case "$1" in
                    -pr|--profile) pid="$2"; shift 2 ;;
                    -pm|--prune-manifests) prune=true; shift ;;
                    -n|--dry-run) dry=true; shift ;;
                    *) pid="$1"; shift ;;
                esac
            done
            [[ -z "$pid" ]] && { ui_error "$(t "Usage: checkpoint profile reconcile [name] [-pm|--prune-manifests] [-n|--dry-run]")"; return 1; }
            profile_reconcile "$pid" "$prune" "$dry"
            return $? ;;
        *)
            ui_error "$(tf "Unknown profile subcommand: %s" "$sub")"
            ui_info "$(t "Run 'checkpoint profile --help' for available subcommands.")"
            return 1 ;;
    esac
}
