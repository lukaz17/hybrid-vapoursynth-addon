##################################################################################
#                                                                                #
#                             Plugin-DCTFilter R2.1                              #
#                                                                                #
#                                                                                #
#      https://github.com/HomeOfVapourSynthEvolution/VapourSynth-DCTFilter       #
##################################################################################

ghdl HomeOfVapourSynthEvolution/VapourSynth-DCTFilter
# The pinned commit uses C++17 but its meson.build asks for C++14.
meson setup build -Dcpp_std=c++17
ninja -C build -j"$JOBS"
finish build/libdctfilter.so
