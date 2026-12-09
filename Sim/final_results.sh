#!/bin/bash
command -v vsim >/dev/null || { echo "Questa is not on PATH: load it first"; exit 1; }
command -v vsim >/dev/null || { echo "Questa is not on PATH: load it first"; exit 1; }
# regenerates every number for the report from scratch -> Results/uvm_v2/summary.txt
ROOT=~/ECE506_AHB-lite; U=$ROOT/UVM_Verification; R=$ROOT/Results/uvm_v2
mkdir -p $R; cd $R || exit 1
rm -rf work *.ucdb *.log summary.txt cov_vs_effort.csv
vlib work >/dev/null; vmap work work >/dev/null
vlog -sv -mfcu -cuname ahb_cu -timescale 1ns/1ps -L mtiUvm +incdir+$U \
  $U/ahb_if.sv $U/ahb_pkg.sv $ROOT/RTL/bug_check/AHB_lite_bug_code.sv $U/tb_top.sv > compile.log 2>&1
grep -E "Errors:" compile.log

run2 () {   # test seed nitems mut tag
  vsim -c work.tb_top -coverage -voptargs="+acc" -L mtiUvm +UVM_TESTNAME=$1 +UVM_NO_RELNOTES +NITEMS=$3 +MUT=$4 -sv_seed $2 \
       -do "coverage save -onexit $5.ucdb; run -all; quit -f" > $5.log 2>&1
  echo "== $5 ($1, seed $2, $3 items)"
  grep -E "UVM_INFO.*\[(DRV|MON|SB|COV)\]" $5.log | sed 's/^.*\] //'
  grep -E "^# UVM_(ERROR|FATAL) :" $5.log
}

{
  echo "### single runs, real design (MUT=0)"
  run2 ahb_directed_test       1   0 0 dir
  run2 ahb_reset_test          1   0 0 rst
  run2 ahb_random_test         1 200 0 rnd1
  run2 ahb_reset_traffic_test  1 200 0 rtr1
  run2 ahb_random_test         2 200 0 rnd2
  run2 ahb_reset_traffic_test  2 200 0 rtr2
  vcover merge -out base.ucdb dir.ucdb rst.ucdb >/dev/null 2>&1
  vcover merge -out imp.ucdb  dir.ucdb rst.ucdb rnd1.ucdb rnd2.ucdb rtr1.ucdb rtr2.ucdb >/dev/null 2>&1
  echo; echo "### merged functional coverage"
  for f in base imp; do
    echo "$f: $(vcover report -cvg $f.ucdb | grep -E 'TOTAL COVERGROUP|Covergroup Bins' | tr -s ' ' | tr '\n' ' ')"
  done
  echo; echo "### seeded-bug matrix (seed 1, 200 items)"
  bash $ROOT/Sim/bug_matrix.sh
  echo; echo "### coverage vs effort (random + reset), cumulative over seeds 1..5"
  bash $ROOT/Sim/cov_vs_effort.sh
  echo; echo "### simulated end time per run length (seed 1)"
  for N in 25 50 100 200 400; do echo "N=$N  $(grep -h 'Time:' r_${N}_1.log | tail -1 | grep -o 'Time: [0-9]* ns')"; done
} 2>&1 | tee summary.txt
