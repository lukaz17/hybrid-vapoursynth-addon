##################################################################################
#                                                                                #
#               Plugin-vs-L-SMASH-Works 20240408 1194.0.0.0                      #
#                                                                                #
#                                                                                #
#        https://github.com/HomeOfAviSynthPlusEvolution/L-SMASH-Works            #
##################################################################################

ghdl HomeOfAviSynthPlusEvolution/L-SMASH-Works
lsmash_dir="$PWD/l-smash"
obuparse_dir="$PWD/obuparse"

# l-smash/l-smash wiped its history; build the l-smash and obuparse submodules.
make -C "$obuparse_dir" -j$JOBS libobuparse.a

cd "$lsmash_dir"
./configure --prefix="$VSPREFIX" --extra-cflags="$CFLAGS -I$obuparse_dir" --extra-ldflags="-L$obuparse_dir" || cat config.log
make -j$JOBS lib

cd ../VapourSynth

mv meson.build meson.build.ORIGINAL
sed < meson.build.ORIGINAL > meson.build \
-e "/vapoursynth_dep *=/i\
liblsmash_dep = declare_dependency(compile_args : ['-I$lsmash_dir'], link_args : ['-L$lsmash_dir', '-llsmash', '-L$obuparse_dir', '-lobuparse'])\n" \
-e "s/dependency('liblsmash')/liblsmash_dep/g"

CFLAGS="$CFLAGS -Wno-deprecated-declarations" meson setup build --prefix="$VSPREFIX"
ninja -C build -j $JOBS

cp build/libvslsmashsource.so ../libvslsmashsource.so
cd ..
finish libvslsmashsource.so
