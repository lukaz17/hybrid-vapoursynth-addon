##################################################################################
#                                                                                #
#                          Plugin-BM3D-r9                                        #
#                                                                                #
#                                                                                #
#     https://github.com/HomeOfVapourSynthEvolution/VapourSynth-BM3D             #
##################################################################################

ghdl HomeOfVapourSynthEvolution/VapourSynth-BM3D
# The pinned commit uses C++17 but its meson.build asks for C++14.
meson setup build -Dcpp_std=c++17
ninja -C build -j"$JOBS"
finish build/libbm3d.so
