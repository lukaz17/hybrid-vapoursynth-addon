#!/bin/bash
# -----------------------------------------------------------------------------
# Scriptname: header.sh
# Datum: $(date "+%Y-%m-%d")          # Date: $(date "+%Y-%m-%d")
# Uhrzeit: $(date "+%H:%M:%S")        # Time: $(date "+%H:%M:%S")
# Beschreibung: Dieses Skript tut nichts; Es ist der Kopf aller anderen
#               Build-Plugin-Skripte als Vorlage wie plugin-*.sh
#               Es ist für Ubuntu 24.04 LTS oder neuer konzipiert.
#
# Description: This script does nothing; It's the header of all other
#              build-plugins scripts as a template like plugin-*.sh
#              It is designed for Ubuntu 24.04 LTS or newer.
# -----------------------------------------------------------------------------

set -euo pipefail

. ../config.txt
. ../plugins-lock.sh

: "${PLUGINS_LOCK_FILE:=$(cd .. && pwd)/plugins.lock}"
: "${PLUGINS_LOCK_MODE:=locked}"

export CFLAGS="-pipe -O3 -Wno-attributes -fPIC -fvisibility=hidden -fno-strict-aliasing $(pkg-config --cflags vapoursynth) -I/usr/include/compute"
export CXXFLAGS="$CFLAGS -Wno-reorder"
export LDFLAGS="-L$VSPREFIX/lib"

max_attempts=3

# Funktion zur Ausgabe von Meldungen in der richtigen Sprache
print_message() {
  local message_de="$1"
  local message_en="$2"
  case "$LANG" in
    de_* ) printf "%b\n" "$message_de" ;;
    * ) printf "%b\n" "$message_en" ;;
  esac
}

handle_error() {
  local lang="$1"
  local error_message="$2"
  print_message "$lang" "$error_message"
  exit 1
}

# git_checkout_ref URL DIR REF: replace DIR with a checkout of REF (tag, branch,
# commit or HEAD) of URL, submodules included.
git_checkout_ref() {
  local url="$1" dir="$2" ref="$3"

  case "$dir" in
    "" | . | .. | /) handle_error "Ungültiges Zielverzeichnis '$dir'." "Invalid target directory '$dir'." ;;
  esac
  rm -rf "$dir"
  git init -q "$dir" || return 1
  git -C "$dir" remote add origin "$url.git" || return 1
  # Naming a local ref also fetches the commit's tags, which "git describe" needs.
  if git -C "$dir" fetch -q --depth 1 origin "+$ref:refs/pinned"; then
    git -C "$dir" -c advice.detachedHead=false checkout -q FETCH_HEAD || return 1
  else
    # Some servers refuse to serve a single (or abbreviated) commit id.
    print_message "Flacher Abruf von $ref nicht möglich, lade die ganze Historie..." \
                  "Shallow fetch of $ref failed, fetching the whole history..."
    git -C "$dir" fetch -q --tags origin '+refs/heads/*:refs/remotes/origin/*' || return 1
    git -C "$dir" -c advice.detachedHead=false checkout -q "$ref" || return 1
  fi
  if [ -f "$dir/.gitmodules" ]; then
    git -C "$dir" submodule update -q --init --recursive --depth 1 ||
      git -C "$dir" submodule update -q --init --recursive || return 1
  fi
}

# retry_git_clone URL [DIR]: clone URL into DIR (default: its last path part) at
# its plugins.lock pin; without one (or in update mode), clone HEAD and record it.
retry_git_clone() {
  local repo_url target_dir ref commit pinned=true attempts=0

  repo_url=$(lock_normalize_url "$1")
  target_dir="${2:-$(basename "$repo_url")}"
  if ! ref=$(lock_wanted "$repo_url"); then
    ref=HEAD
    pinned=false
  fi

  print_message "Hole $repo_url @ $ref" "Fetching $repo_url @ $ref"
  until git_checkout_ref "$repo_url" "$target_dir" "$ref"; do
    attempts=$((attempts + 1))
    if [ "$attempts" -ge "$max_attempts" ]; then
      handle_error "Maximale Anzahl an Klonversuchen erreicht. Beende das Skript." "Maximum number of clone attempts reached. Exiting."
    fi
    print_message "Klonversuch $attempts fehlgeschlagen. Erneuter Versuch in 5 Sekunden..." "Clone attempt $attempts failed. Retrying in 5 seconds..."
    sleep 5
  done

  commit=$(git -C "$target_dir" rev-parse HEAD)
  if $pinned; then
    print_message "Gepinnt: $ref ($commit)" "Pinned: $ref ($commit)"
  else
    if [ "$PLUGINS_LOCK_MODE" != "update" ]; then
      print_message "Warnung: $repo_url ist nicht in plugins.lock gepinnt, verwende HEAD $commit" \
                    "Warning: $repo_url is not pinned in plugins.lock, using HEAD $commit"
    fi
    lock_record "$repo_url" "$commit"
  fi
}

# fetch_file FILE URL [MIRROR...]: download URL, else each MIRROR in turn, to
# FILE and check it against URL's sha256 pin; without a pin, record the sum.
fetch_file() {
  local out="$1" key="$2" url pin sum
  shift

  pin=$(lock_wanted "$key") || pin=""
  for url in "$@"; do
    rm -f "$out"
    print_message "Lade $url" "Downloading $url"
    # Some mirrors (e.g. the Wayback Machine) send the file gzip-encoded.
    if ! wget -nv --compression=auto --timeout=30 --tries=3 -O "$out" "$url"; then
      print_message "Download fehlgeschlagen: $url" "Download failed: $url"
      continue
    fi
    sum="sha256:$(sha256sum "$out" | cut -d' ' -f1)"
    if [ -z "$pin" ]; then
      lock_record "$key" "$sum"
      return 0
    elif [ "$sum" = "$pin" ]; then
      return 0
    fi
    print_message "Prüfsumme passt nicht zu plugins.lock: $sum statt $pin" \
                  "Checksum does not match plugins.lock: got $sum, expected $pin"
  done
  rm -f "$out"
  handle_error "Fehler: $key konnte nicht geladen werden." "Error: could not download $key."
}

ghdl() {
  retry_git_clone "https://github.com/$1" build
  cd build
}

strip_copy() {
  chmod a-x "$1"
  strip "$1"
  local symbols
  symbols=$(nm -D --defined-only "$1")
  if ! grep -q ' T VapourSynthPluginInit2\? *$' <<< "$symbols"; then
    handle_error "Fehler: $1 exportiert kein VapourSynthPluginInit/VapourSynthPluginInit2." \
                 "Error: $1 does not export VapourSynthPluginInit/VapourSynthPluginInit2."
  fi
  mkdir -p "$VSPREFIX/vsplugins"
  cp -f "$1" "$VSPREFIX/vsplugins/"
}

finish() {
  strip_copy "$1"
  rm -rf build
}

build() {
  if [ -f meson.build ]; then
    meson setup build
    ninja -C build -j"$JOBS"
  elif [ -f waf ]; then
    python3 ./waf configure
    python3 ./waf build -j"$JOBS"
  else
    if [ ! -e configure ] && [ -f configure.ac ]; then
      autoreconf -if
    fi

    if [ -e configure ]; then
      chmod a+x configure
      if grep -q -- '--extra-cflags' configure && grep -q -- '--extra-cxxflags' configure; then
        ./configure --extra-cflags="$CFLAGS" --extra-cxxflags="$CXXFLAGS" --extra-ldflags="$LDFLAGS" || cat config.log
      elif grep -q -- '--extra-cflags' configure; then
        ./configure --extra-cflags="$CFLAGS" --extra-ldflags="$LDFLAGS" || cat config.log
      elif grep -q -- '--extra-cxxflags' configure; then
        ./configure --extra-cxxflags="$CXXFLAGS" --extra-ldflags="$LDFLAGS" || cat config.log
      else
        ./configure || cat config.log
      fi
    fi
    make -j"$JOBS" X86=1
  fi

  if [ -e .libs/${1}.so ]; then
    finish .libs/${1}.so
  elif [ -e build/${1}.so ]; then
    finish build/${1}.so
  else
    finish ${1}.so
  fi
}

mkgh() {
  ghdl "$1"
  build "$2"
}

mkghv() {
  ghdl "$1"
  cd vapoursynth || handle_error "Fehler beim Wechseln in das Verzeichnis vapoursynth." "Error changing to the vapoursynth directory."
  build "$2"
}
