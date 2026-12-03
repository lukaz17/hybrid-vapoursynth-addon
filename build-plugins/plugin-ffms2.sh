##################################################################################
#                                                                                #
#                                Plugin-ffms                                     #
#                                                                                #
#                                                                                #
#                          https://codeberg.org/StvG/ffms2                       #
##################################################################################
retry_git_clone https://codeberg.org/StvG/ffms2 build
cd build

# Only the Windows build defines FFMS_REV; take it from the commit's rNNNN tag.
ffms_rev=$(git ls-remote --tags origin 'r[0-9]*' | awk -v c="$(git rev-parse HEAD)" '
  $1 == c { sub(/^refs\/tags\/r/, "", $2); sub(/\^\{\}$/, "", $2); print $2; exit }')
export CPPFLAGS="${CPPFLAGS:-} -DFFMS_REV=${ffms_rev:-0}"

./autogen.sh || cat config.log
make -j$JOBS
finish src/core/.libs/libffms2.so
rm -rf build
