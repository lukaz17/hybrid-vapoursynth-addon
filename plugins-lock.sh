#!/bin/bash
# -----------------------------------------------------------------------------
# Scriptname: plugins-lock.sh
# Description: Helpers for plugins.lock, which pins every source the plugin
#              scripts download (format: see plugins.lock).
#
# PLUGINS_LOCK_FILE      path of plugins.lock
# PLUGINS_LOCK_MODE      "locked" (default) uses the pins; "update" ignores them
# PLUGINS_LOCK_RESOLVED  file lock_record appends to; unset: nothing is recorded
# -----------------------------------------------------------------------------

# lock_normalize_url URL: print URL without a trailing "/" or ".git".
lock_normalize_url() {
  local url="${1%/}"
  printf '%s\n' "${url%.git}"
}

# lock_get SOURCE: print the pin of SOURCE; fail if it has none.
lock_get() {
  local src
  src=$(lock_normalize_url "$1")
  [ -f "${PLUGINS_LOCK_FILE:-}" ] || return 1
  awk -v src="$src" '
    { sub(/(^|[ \t])#.*/, "") }
    NF >= 2 && $1 == src { print $2; found = 1; exit }
    END { exit !found }
  ' "$PLUGINS_LOCK_FILE"
}

# lock_wanted SOURCE: like lock_get, but finds nothing in update mode.
lock_wanted() {
  [ "${PLUGINS_LOCK_MODE:-locked}" != "update" ] && lock_get "$1"
}

# lock_record SOURCE PIN: note the pin SOURCE resolved to in this build.
lock_record() {
  [ -n "${PLUGINS_LOCK_RESOLVED:-}" ] || return 0
  printf '%s %s\n' "$(lock_normalize_url "$1")" "$2" >> "$PLUGINS_LOCK_RESOLVED"
}

# lock_merge RESOLVED PLUGIN: add the pins in RESOLVED to plugins.lock, labelled
# PLUGIN; an existing pin is only replaced in update mode.
lock_merge() {
  local resolved="$1" plugin="$2" src pin old today tmp
  [ -s "$resolved" ] || return 0
  today=$(date "+%Y-%m-%d")
  while read -r src pin; do
    [ -n "$src" ] && [ -n "$pin" ] || continue
    src=$(lock_normalize_url "$src")
    if old=$(lock_get "$src"); then
      [ "${PLUGINS_LOCK_MODE:-locked}" = "update" ] && [ "$old" != "$pin" ] || continue
      tmp="$PLUGINS_LOCK_FILE.tmp"
      awk -v src="$src" -v line="$src  $pin  # $plugin, updated $today (was $old)" '
        { rest = $0; sub(/(^|[ \t])#.*/, "", rest); split(rest, f, /[ \t]+/) }
        !done && (f[1] == src || (f[1] == "" && f[2] == src)) { print line; done = 1; next }
        { print }
      ' "$PLUGINS_LOCK_FILE" > "$tmp" && mv "$tmp" "$PLUGINS_LOCK_FILE"
      printf '  plugins.lock: %s %s -> %s\n' "$src" "$old" "$pin"
    else
      printf '%s  %s  # %s, added %s\n' "$src" "$pin" "$plugin" "$today" >> "$PLUGINS_LOCK_FILE"
      printf '  plugins.lock: + %s %s\n' "$src" "$pin"
    fi
  done < "$resolved"
}
