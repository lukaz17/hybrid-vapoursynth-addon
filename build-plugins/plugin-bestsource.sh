##################################################################################
#                                                                                #
#                            Plugin-bestsource R16                               #
#                                                                                #
#                                                                                #
#                   github.com/vapoursynth/bestsource.git                        #
##################################################################################

# Library Type direkt hier setzen (static oder shared) / Set library type directly here (static or shared)
# VapourSynth only loads "shared" (.so); "static" builds a .a archive.
LIBRARY_TYPE="shared"

# Automatische Erkennung von default_library Parameter / Automatic detection of default_library parameter
LIB_TYPE="$LIBRARY_TYPE"
if [ "$LIBRARY_TYPE" = "static" ]; then
    MESON_ARGS="-Ddefault_library=static"
else
    MESON_ARGS="-Ddefault_library=shared"
fi

retry_git_clone https://github.com/vapoursynth/bestsource build
cd build
meson setup build $MESON_ARGS
ninja -C build
cd build
if [ "$LIB_TYPE" = "shared" ]; then
    finish libbestsource.so
else
    finish libbestsource.a
fi
cd ..
rm -rf build
