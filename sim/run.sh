#!/bin/sh
# 시뮬레이션 실행 (Icarus Verilog). 사용: sh sim/run.sh  (TermProject 폴더에서)
cd "$(dirname "$0")/.." || exit 1
mkdir -p sim/out
iverilog -g2005 -I rtl -o sim/out/units.vvp sim/tb_units.v rtl/*.v || exit 1
vvp -n sim/out/units.vvp | tee sim/out/units.log
iverilog -g2005 -I rtl -o sim/out/washer.vvp sim/tb_washer.v rtl/*.v || exit 1
vvp -n sim/out/washer.vvp | tee sim/out/washer.log
iverilog -g2005 -I rtl -o sim/out/board.vvp sim/tb_board.v rtl/*.v || exit 1
vvp -n sim/out/board.vvp | tee sim/out/board.log
python3 -I sim/lcd_width_check.py rtl/lcd_fmt.v
