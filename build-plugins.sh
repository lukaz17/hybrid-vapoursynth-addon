#!/bin/bash
# -----------------------------------------------------------------------------
# Scriptname: build-plugins.sh
# Datum: $(date "+%Y-%m-%d")
# Uhrzeit: $(date "+%H:%M:%S")
# Beschreibung: Dieses Skript installiert die erforderlichen Pakete und
#               baut die Vapoursynth-Plugins. Es ist für Ubuntu 24.04 LTS oder
#               neuer konzipiert und überprüft die Abhängigkeiten, bevor
#               es mit dem Build-Prozess fortfährt.
#
# Description: This script installs the required packages and builds the
#              Vapoursynth plugins. It is designed for Ubuntu 24.04 LTS or
#              newer and checks for dependencies before proceeding with the
#              build process.
# -----------------------------------------------------------------------------

set -euo pipefail

s_begin=$(date "+%s")

. ./config.txt
. ./automake-nothreads.sh
. ./plugins-lock.sh
export CFLAGS="-pipe -O3 -fno-strict-aliasing -Wno-deprecated-declarations"
export CXXFLAGS="$CFLAGS"

export PLUGINS_LOCK_FILE="$PWD/plugins.lock"
export PLUGINS_LOCK_MODE="locked"

LOG_DIR="$PWD/logs"

# Funktion zur Ausgabe von Meldungen in der richtigen Sprache
print_message() {
  case "$LANG" in
    de_* )
      printf "%b\n" "$1"
      ;;
    * )
      printf "%b\n" "$2"
      ;;
  esac
}

# Funktion zur Fehlerbehandlung
handle_error() {
  print_message "$1" "$2"
  exit 1
}

# Funktion zur Aufräumarbeit
cleanup() {
  print_message "Aufräumarbeiten werden durchgeführt..." "Clean-up work is carried out..."
  if [ -d build ]; then
    rm -rf build
  fi
}

trap 'cleanup; exit' EXIT
trap 'cleanup; handle_error "Das Skript wurde mit einem Fehler beendet." "The script exited with an error."' ERR

# Funktion zur Überprüfung der erforderlichen Pakete
check_dependencies() {
  if [ ! -e "$my_pkg_config_path/vapoursynth.pc" ] && [ ! -e "$my_pkg_config_path/libavcodec.pc" ]; then
    handle_error "Fehler: Fehlende lokale Installation der FFmpeg-Bibliotheken und Vapoursynth in \`$VSPREFIX'" \
                 "error: missing a local installation of FFmpeg libraries and Vapoursynth in \`$VSPREFIX'"
    print_message "Haben Sie vergessen, \`build-vapoursynth.sh' vorher auszuführen?" \
                  "Have you forgotten to run \`build-vapoursynth.sh' before?"
  fi
}

# Funktion zur Installation der Systempakete
install_system_packages() {
  sudo apt update
  sudo apt upgrade -y

  # Sicherstellen, dass opencv zuerst installiert ist
  sudo apt-get install -y libopencv-dev

  # Installation der benötigten Pakete
  sudo apt install --no-install-recommends -y \
      build-essential cmake yasm git wget mercurial unzip meson p7zip-full \
      python3-pip zlib1g-dev libfftw3-dev libopencv-dev ocl-icd-opencl-dev \
      opencl-headers libboost-dev libboost-filesystem-dev libboost-system-dev \
      libbluray-dev libpng-dev libjansson-dev python3-testresources libxxhash-dev \
      libturbojpeg0-dev python3-setuptools python3-wheel python-is-python3 \
      libxxhash-dev vulkan-validationlayers libvulkan1 g++-11 llvm-14 \
      dos2unix \
      llvm-dev libgsl-dev libheif-dev \
      llvm-20-dev clang-20 libclang-20-dev lld-20 liblld-20 liblld-20-dev #zig Dependencies
}

# Funktion zum Erstellen des Build-Verzeichnisses
create_build_directory() {
  if [ -d build ]; then
    rm -rf build
  fi
  mkdir -p build "$LOG_DIR" || handle_error "Fehler beim Erstellen des Build-Verzeichnisses." "Error creating build directory."
  if [ -z "$specific_plugin" ]; then
    rm -f "$LOG_DIR"/plugin-*.log
  fi
  cd build || handle_error "Fehler beim Wechseln in das Build-Verzeichnis." "Error changing to build directory."
}

# Funktion zum Installieren von NASM
install_nasm() {
# ------------------------------------------------
# NASM - The Netwide Assembler https://www.nasm.us
# ------------------------------------------------
  if [ ! -x "$VSPREFIX/bin/nasm" ]; then
    wget -c "https://www.nasm.us/pub/nasm/releasebuilds/${NASM_VERSION}/nasm-${NASM_VERSION}.tar.xz" || handle_error "Fehler beim Herunterladen von NASM." "Error downloading NASM."
    tar xf "nasm-${NASM_VERSION}.tar.xz"
    cd "nasm-${NASM_VERSION}" || handle_error "Fehler beim Wechseln in das NASM-Verzeichnis." "Error changing to NASM directory."
    ./configure --prefix="$VSPREFIX"
    make -j"${JOBS}"
    make install
    cd .. || handle_error "Fehler beim Zurückwechseln in das vorherige Verzeichnis." "Error changing back to the previous directory."
    rm -rf "nasm-${NASM_VERSION}" "nasm-${NASM_VERSION}.tar.xz"
  fi
}

# Funktion zum Installieren von ZIG
install_zig() {
# ------------------------------------
# ZIG https://codeberg.org/ziglang/zig
# ------------------------------------
  if [ ! -x "$VSPREFIX/bin/zig" ]; then
    git clone --branch "${ZIG_VERSION}" --depth 1 https://codeberg.org/ziglang/zig.git "zig-${ZIG_VERSION}" || handle_error "Fehler beim Klonen des ZIG-Repos." "Error cloning ZIG-Repo."
    cd "zig-${ZIG_VERSION}" || handle_error "Fehler beim Wechseln in das ZIG-Verzeichnis." "Error changing to ZIG directory."
    mkdir build
    cd build
    cmake .. -DCMAKE_INSTALL_PREFIX="$VSPREFIX" \
     -DCMAKE_PREFIX_PATH="$VSPREFIX" \
     -DCMAKE_BUILD_TYPE=Release \
     -DZIG_VERSION="${ZIG_VERSION}"
    cmake --build . --parallel "$(nproc)" --target install
    strip "$VSPREFIX/bin/zig" || true
    cd .. || handle_error "Fehler beim Zurückwechseln in das vorherige Verzeichnis." "Error changing back to the previous directory."
    rm -rf build
    cd ../
    rm -rf build
  fi
}

# Globale Variable für spezifisches Plugin
specific_plugin=""

# Funktion zum Bauen der Plugins
build_plugins() {
  readarray -t plugins < <(find ../build-plugins -name 'plugin-*.sh' -exec basename {} .sh \; | sort)
  local count=${#plugins[@]}
  local n=0
  local failed_plugins=()
  local resolved

  if [ -n "$specific_plugin" ]; then
    print_message "\nDas Plugin '$specific_plugin' wird gebaut:\n" "\nBuilding the plugin '$specific_plugin':\n"
  else
    print_message "\nPlugins werden gebaut:\n" "\nBuilding plugins:\n"
  fi

  export vsprefix="$VSPREFIX"

  if [ -n "$specific_plugin" ]; then
    if [[ "$specific_plugin" != plugin-* ]]; then
      specific_plugin="plugin-$specific_plugin"
    fi
  fi

  for p in "${plugins[@]}"; do
    if [ -n "$specific_plugin" ] && [ "$p" != "$specific_plugin" ]; then
      continue
    fi

    n=$((n + 1))
    if [ -n "$specific_plugin" ]; then
      printf " %s (1/1) ... " "$p"
    else
      printf " %s (%d/%d) ... " "$p" "$n" "$count"
    fi

    cat "../build-plugins/header.sh" "../build-plugins/${p}.sh" > build.sh
    resolved="$PWD/${p}.resolved"
    : > "$resolved"
    if PLUGINS_LOCK_RESOLVED="$resolved" bash ./build.sh > "$LOG_DIR/${p}.log" 2>&1; then
      print_message "fertig" "done"
      lock_merge "$resolved" "$p"
    else
      print_message "fehlgeschlagen bei $p (siehe logs/${p}.log)" "failed for $p (see logs/${p}.log)"
      failed_plugins+=("$p")
    fi

    rm -rf build build.sh "$resolved"
  done

  unset vsprefix

  if [ -n "$specific_plugin" ] && [ "$n" -eq 0 ]; then
    handle_error "Unbekanntes Plugin '$specific_plugin' (kein build-plugins/${specific_plugin}.sh)." \
                 "Unknown plugin '$specific_plugin' (no build-plugins/${specific_plugin}.sh)."
  fi

  if [ ${#failed_plugins[@]} -eq 0 ]; then
    if [ -n "$specific_plugin" ]; then
      print_message "\nDas Plugin '$specific_plugin' wurde erfolgreich erstellt." "The plugin '$specific_plugin' was built successfully."
    else
      print_message "\nAlle Plugins wurden erfolgreich erstellt." "All plugins were built successfully."
    fi
  else
    print_message "\n${#failed_plugins[@]} Plugin(s) konnten nicht erstellt werden: ${failed_plugins[*]}" \
                  "\n${#failed_plugins[@]} plugin(s) failed to build: ${failed_plugins[*]}"
    print_message "Die Logs liegen in $LOG_DIR" "The logs are in $LOG_DIR"
  fi
}

usage() {
  print_message \
"Aufruf: $0 [--update] [PLUGIN]

  PLUGIN     nur dieses Plugin bauen, z. B. mvtools oder plugin-mvtools
  --update   die Pins in plugins.lock ignorieren, vom aktuellen Upstream-Stand
             bauen und die neuen Stände der erfolgreich gebauten Plugins in
             plugins.lock eintragen" \
"Usage: $0 [--update] [PLUGIN]

  PLUGIN     build only this plugin, e.g. mvtools or plugin-mvtools
  --update   ignore the pins in plugins.lock, build from the current upstream
             state and write the new state of every plugin that builds into
             plugins.lock"
}

while [ $# -gt 0 ]; do
  case "$1" in
    -u|--update) PLUGINS_LOCK_MODE="update" ;;
    -h|--help) usage; trap - EXIT; exit 0 ;;
    -*) usage; trap - EXIT; exit 2 ;;
    *) specific_plugin="$1" ;;
  esac
  shift
done

main() {
  check_dependencies
  install_system_packages
  setup_automake_nothreads
  create_build_directory
  install_nasm
  install_zig
  build_plugins

  if cd ..; then
    if [ -d build ]; then
      rm -rf build
    fi
  else
    handle_error "Fehler beim Zurückwechseln in das vorherige Verzeichnis." "Error changing back to the previous directory."
  fi

  s_end=$(date "+%s")
  s=$((s_end - s_begin))
  print_message "Fertig nach $((s / 60)) min $((s % 60)) sec" "Finished after $((s / 60)) min $((s % 60)) sec"
  exit 0
}

main
