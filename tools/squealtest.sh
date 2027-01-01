#!/bin/zsh
# Listening test for the high-pitched squeal. Run it with the headphone EQ off and the guitar quiet.
# It plays silence only: the question is whether opening an audio stream brings on the squeal.
cd "${0:A:h}/.."; mkdir -p build/obj
B=build/obj/silentstream
[ -x $B ] || clang -w tools/silentstream.c -framework CoreAudio -framework CoreFoundation -o $B || exit 1
T=${1:-7}
echo "A: no stream";            sleep $T
echo "B: stream, large buffer"; $B 512 $T
echo "C: no stream";            sleep $((T > 4 ? 4 : T))
echo "D: stream, small buffer"; $B 64 $T
echo "Done. In which letters did you hear the squeal?"
