##################################################################################
#                                                                                #
#                                Plugin-DotKill R2                               #
#                                                                                #
#                                                                                #
#                          https://github.com/myrsloik/DotKill                   #
##################################################################################

ghdl myrsloik/DotKill
g++ -std=c++17 $CXXFLAGS $LDFLAGS -shared src/dotkill1.cpp -o libdotkill.so
finish libdotkill.so
