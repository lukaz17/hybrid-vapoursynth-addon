##################################################################################
#                                                                                #
#                          Plugin-AssRender v0.38.2                              #
#                                                                                #
#                 https://github.com/AmusementClub/assrender                     #
##################################################################################

retry_git_clone https://github.com/AmusementClub/assrender assrender
cd assrender
# The entry point has no export attribute, so symbols must not be hidden.
CFLAGS="${CFLAGS//-fvisibility=hidden/}" CXXFLAGS="${CXXFLAGS//-fvisibility=hidden/}" cmake -B build -S .
cmake --build build --clean-first
cd build/src
strip_copy libassrender.so
cd ../../..
rm -rf assrender
