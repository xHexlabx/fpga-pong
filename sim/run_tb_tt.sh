#!/bin/sh
set -e
here=$(dirname "$0")
proj=$(cd "$here/.." && pwd)
V=${VERILATOR:-verilator}
SRCS="tt_um_hextex_pong.v pong.v vga_timing.v digit_font.v gamepad_pmod_rx.v"
mkdir -p "$proj/sim/out"
cd "$proj/src"

for f in pong.v vga_timing.v digit_font.v; do
    cmp -s "$f" "$proj/hdl/$f" || { echo "FAIL: src/$f differs from hdl/$f"; exit 1; }
done
echo "ok   src/ and hdl/ game files are identical"

if [ "$1" != "quick" ] && command -v "$V" > /dev/null 2>&1; then
    "$V" --binary --timing -O3 -j 4 --x-assign fast --x-initial unique \
        -MAKEFLAGS "CXX=${CXX:-g++} LINK=${CXX:-g++} AR=${AR:-ar} OPT_FAST=-O2" \
        -Wno-fatal -Wno-EOFNEWLINE -Wno-DECLFILENAME -Wno-WIDTHEXPAND -Wno-WIDTHTRUNC \
        --top-module tb_tt --Mdir "$proj/sim/out/obj" -o tb_tt \
        "$proj/sim/tb_tt.v" $SRCS > "$proj/sim/out/verilator_build.log" 2>&1 \
        || { tail -30 "$proj/sim/out/verilator_build.log"; exit 1; }
    "$proj/sim/out/obj/tb_tt" | tee "$proj/sim/out/tb_tt.log"
else
    iverilog -g2005 -o "$proj/sim/out/tb_tt.vvp" "$proj/sim/tb_tt.v" $SRCS
    vvp "$proj/sim/out/tb_tt.vvp" ${1:+"+$1"} | tee "$proj/sim/out/tb_tt.log"
fi
grep -q '^PASS$' "$proj/sim/out/tb_tt.log" || exit 1
python3 "$proj/sim/frames_to_png.py"
