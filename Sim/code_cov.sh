#!/bin/bash
command -v vsim >/dev/null || { echo "Questa is not on PATH: load it first"; exit 1; }
command -v vsim >/dev/null || { echo "Questa is not on PATH: load it first"; exit 1; }
# code coverage of the real DUT: baseline (directed) vs improved (directed + random). Output in Results/uvm_cov/
ROOT=~/ECE506_AHB-lite; U=$ROOT/UVM_Verification; R=$ROOT/Results/uvm_cov
mkdir -p $R; cd $R || exit 1
rm -rf work *.ucdb *.log code_*.txt
vlib work >/dev/null; vmap work work >/dev/null
vlog -sv -mfcu -cuname ahb_cu -timescale 1ns/1ps -L mtiUvm +incdir+$U +cover=bcesfx \
  $U/ahb_if.sv $U/ahb_pkg.sv $ROOT/RTL/AHB_lite_slave.sv $U/tb_top.sv > compile.log 2>&1
grep -E "Errors:" compile.log
run () {   # test seed nitems tag
  vsim -c work.tb_top -coverage -voptargs="+acc" -L mtiUvm +UVM_TESTNAME=$1 +UVM_NO_RELNOTES +NITEMS=$3 -sv_seed $2 \
       -do "coverage save -onexit $4.ucdb; run -all; quit -f" > $4.log 2>&1
  echo "$4: $(grep -h 'UVM_INFO.*\[SB\]' $4.log | sed 's/^.*\] //')"
}
run ahb_directed_test       1   0 dir
run ahb_reset_test          1   0 rst
run ahb_random_test         1 200 rnd1
run ahb_random_test         2 200 rnd2
run ahb_reset_traffic_test  1 200 rtr1
run ahb_reset_traffic_test  2 200 rtr2
vcover merge -out base.ucdb dir.ucdb rst.ucdb >/dev/null 2>&1
vcover merge -out imp.ucdb  dir.ucdb rst.ucdb rnd1.ucdb rnd2.ucdb rtr1.ucdb rtr2.ucdb >/dev/null 2>&1
for f in base imp; do
  vcover report -codeAll         $f.ucdb > code_${f}_summary.txt 2>&1
  vcover report -codeAll -details $f.ucdb > code_${f}_details.txt 2>&1
done
echo; echo "=== DUT instance, improved set"
awk '/Instance: \/tb_top\/dut/{f=1} f' code_imp_summary.txt | head -40
echo; echo "=== DUT instance, baseline"
awk '/Instance: \/tb_top\/dut/{f=1} f' code_base_summary.txt | head -40
