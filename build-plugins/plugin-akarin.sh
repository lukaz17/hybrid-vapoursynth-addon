
#############################################################################
##     vsakarin Plugin (Jaded-Encoding-Thaumaturgy fork)                   ##
## https://github.com/Jaded-Encoding-Thaumaturgy/akarin-vapoursynth-plugin ##
##     Version: siehe/see plugins.lock     LLVM 10-21                      ##
#############################################################################

# find_llvm_config: print the newest llvm-config for LLVM 10-21; fails if none.
find_llvm_config() {
  local cfg ver
  for cfg in llvm-config-{21..10} llvm-config; do
    cfg=$(command -v "$cfg") || continue
    ver=$("$cfg" --version) || continue
    ver=${ver%%.*}
    if [ "$ver" -ge 10 ] && [ "$ver" -le 21 ]; then
      printf '%s\n' "$cfg"
      return 0
    fi
  done
  return 1
}

llvm_config=$(find_llvm_config) ||
  handle_error "Kein LLVM 10-21 gefunden (llvm-config-N). Installieren Sie z. B. llvm-20-dev." \
               "No LLVM 10-21 found (llvm-config-N). Install e.g. llvm-20-dev."
print_message "Verwende $llvm_config (LLVM $("$llvm_config" --version))" \
              "Using $llvm_config (LLVM $("$llvm_config" --version))"

ghdl Jaded-Encoding-Thaumaturgy/akarin-vapoursynth-plugin
# meson does not look for llvm-config-18 and later on its own.
printf "[binaries]\nllvm-config = '%s'\n" "$llvm_config" > llvm-native.ini
meson setup build --native-file llvm-native.ini
ninja -C build -j"$JOBS"
finish build/libakarin.so
