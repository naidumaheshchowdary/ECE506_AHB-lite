#!/bin/bash
command -v vsim >/dev/null || { echo "Questa is not on PATH: load it first"; exit 1; }
command -v vsim >/dev/null || { echo "Questa is not on PATH: load it first"; exit 1; }
# like bug_matrix.sh, but with the SVA file compiled in. Each cell = scoreboard errors / assertion errors.
ROOT=~/ECE506_AHB-lite; U=$ROOT/UVM_Verification; R=$ROOT/Results/uvm_sva
mkdir -p $R; cd $R || exit 1
rm -rf work; vlib work >/dev/null; vmap work work >/dev/null
vlog -sv -mfcu -cuname ahb_cu -timescale 1ns/1ps -L mtiUvm +incdir+$U \
  $U/ahb_if.sv $U/ahb_pkg.sv $ROOT/RTL/bug_check/AHB_lite_bug_code.sv $ROOT/RTL/Assertion_sva.sv $U/tb_top.sv > compile.log 2>&1
grep -E "Errors:|vlog-2650" compile.log
cell () {   # test mut nitems
  vsim -c work.tb_top -L mtiUvm +UVM_TESTNAME=$1 +UVM_NO_RELNOTES +MUT=$2 +NITEMS=$3 -sv_seed 1 \
       -do "run -all; quit -f" > m.log 2>&1
  sb=$(grep -m1 'UVM_ERROR :' m.log | awk '{print $NF}')
  sva=$(grep -c "Assertion error" m.log)
  printf "  %5s/%-5s" "$sb" "$sva"
}
echo "bug     directed       reset          random         reset_traffic    (scoreboard / assertion errors)"
for m in 0 1 2 3 4 5 6 7 8 9 10; do
  echo -n "MUT=$m "
  cell ahb_directed_test      $m 0
  cell ahb_reset_test         $m 0
  cell ahb_random_test        $m 200
  cell ahb_reset_traffic_test $m 200
  echo
done
