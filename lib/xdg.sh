#!/usr/bin/env bash
# ==============================================================================
# Checkpoint Module: XDG Base Directory resolution
# ==============================================================================

# XDG Base Directory defaults (https://specifications.freedesktop.org/basedir-spec/)
: "${XDG_CONFIG_HOME:=$HOME/.config}"
: "${XDG_DATA_HOME:=$HOME/.local/share}"
: "${XDG_STATE_HOME:=$HOME/.local/state}"
: "${XDG_CACHE_HOME:=$HOME/.cache}"
export XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME

# Checkpoint-specific directories. Each location can be overridden independently
# with CHECKPOINT_CONFIG_DIR, CHECKPOINT_DATA_DIR, CHECKPOINT_CACHE_DIR, or
# CHECKPOINT_CATALOG_DIR. Explicit overrides opt out of automatic migration.
_migrate_config=true
_migrate_data=true
_migrate_cache=true
_migrate_state=true
_EXPLICIT_CHECKPOINT_CATALOG_DIR=false
if [[ -n "${CHECKPOINT_CONFIG_DIR:-}" ]]; then _migrate_config=false; fi
if [[ -n "${CHECKPOINT_DATA_DIR:-}" ]]; then _migrate_data=false; fi
if [[ -n "${CHECKPOINT_CACHE_DIR:-}" ]]; then _migrate_cache=false; fi
if [[ -n "${CHECKPOINT_STATE_DIR:-}" ]]; then _migrate_state=false; fi
if [[ -n "${CHECKPOINT_CATALOG_DIR:-}" ]]; then _EXPLICIT_CHECKPOINT_CATALOG_DIR=true; fi

CHECKPOINT_CONFIG_DIR="${CHECKPOINT_CONFIG_DIR:-$XDG_CONFIG_HOME/checkpoint}"
CHECKPOINT_DATA_DIR="${CHECKPOINT_DATA_DIR:-$XDG_DATA_HOME/checkpoint}"
CHECKPOINT_CACHE_DIR="${CHECKPOINT_CACHE_DIR:-$XDG_CACHE_HOME/checkpoint}"
CHECKPOINT_STATE_DIR="${CHECKPOINT_STATE_DIR:-$XDG_STATE_HOME/checkpoint}"
CHECKPOINT_CATALOG_DIR="${CHECKPOINT_CATALOG_DIR:-$CHECKPOINT_DATA_DIR/catalog}"
export CHECKPOINT_CONFIG_DIR CHECKPOINT_DATA_DIR CHECKPOINT_CACHE_DIR CHECKPOINT_STATE_DIR CHECKPOINT_CATALOG_DIR _EXPLICIT_CHECKPOINT_CATALOG_DIR

# Move the old hardcoded locations once. Never overwrite an existing
# destination, and let explicit CHECKPOINT_* overrides opt out.
_migrate_legacy_dir() {
    local legacy="$1" new="$2" label="$3"
    if [[ "$legacy" == "$new" || -e "$new" || ! -e "$legacy" ]]; then
        return 0
    fi
    mkdir -p "$(dirname "$new")" 2>/dev/null || return 0
    if mv "$legacy" "$new" 2>/dev/null; then
        printf 'checkpoint: migrated %s from %s to %s\n' "$label" "$legacy" "$new" >&2
    fi
}

if [[ "$_migrate_config" == true ]]; then
    _migrate_legacy_dir "$HOME/.config/checkpoint" "$CHECKPOINT_CONFIG_DIR" "configuration"
fi
if [[ "$_migrate_data" == true ]]; then
    _migrate_legacy_dir "$HOME/.local/share/checkpoint" "$CHECKPOINT_DATA_DIR" "data"
    _migrate_legacy_dir "$HOME/.local/lib/checkpoint" "$CHECKPOINT_DATA_DIR/lib" "libraries"
fi
if [[ "$_migrate_cache" == true ]]; then
    _migrate_legacy_dir "$HOME/.cache/checkpoint" "$CHECKPOINT_CACHE_DIR" "cache"
fi
if [[ "$_migrate_state" == true ]]; then
    _migrate_legacy_dir "$HOME/.local/state/checkpoint" "$CHECKPOINT_STATE_DIR" "state"
fi
unset _migrate_config _migrate_data _migrate_cache _migrate_state

# If the entrypoint started from the legacy library directory, follow it to
# the new location after migration.
if [[ "${LIB_DIR:-}" == "$HOME/.local/lib/checkpoint" && -d "$CHECKPOINT_DATA_DIR/lib" ]]; then
    LIB_DIR="$CHECKPOINT_DATA_DIR/lib"
fi

CONFIG_FILE="$CHECKPOINT_CONFIG_DIR/config"
BACKENDS_USER_DIR="$CHECKPOINT_CONFIG_DIR/backends.d"
PROFILES_USER_DIR="$CHECKPOINT_CONFIG_DIR/profiles.d"
MANIFESTS_DIR="$CHECKPOINT_STATE_DIR/manifests"
export CONFIG_FILE BACKENDS_USER_DIR PROFILES_USER_DIR MANIFESTS_DIR

# Print a path with $HOME shortened to ~ for user-facing messages.
tilde_path() {
    local p="$1"
    printf '%s\n' "${p/#$HOME/~}"
}
