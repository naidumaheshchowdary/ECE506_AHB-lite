#!/bin/bash
command -v vsim >/dev/null || { echo "Questa is not on PATH: load it first"; exit 1; }
command -v vsim >/dev/null || { echo "Questa is not on PATH: load it first"; exit 1; }
# coverage of the random+reset test versus number of items and number of seeds. Output: cov_vs_effort.csv
cd ~/ECE506_AHB-lite/Results/uvm_v2
total () { vcover report -cvg $1 2>/dev/null | grep -o "TOTAL COVERGROUP COVERAGE: [0-9.]*%" | grep -o "[0-9.]*%"; }
bins ()  { vcover report -cvg $1 2>/dev/null | awk '/Covergroup Bins/ {print $4 "/" $3}'; }
echo "items,seeds,covergroup_cov,bins_hit,cumulative_wall_s" > cov_vs_effort.csv
for N in 25 50 100 200 400; do
  rm -f cum.ucdb; wall=0
  for s in 1 2 3 4 5; do
    t0=$(date +%s.%N)
    vsim -c work.tb_top -coverage -L mtiUvm +UVM_TESTNAME=ahb_reset_traffic_test +UVM_NO_RELNOTES +NITEMS=$N -sv_seed $s \
         -do "coverage save -onexit r_${N}_$s.ucdb; run -all; quit -f" > r_${N}_$s.log 2>&1
    t1=$(date +%s.%N)
    wall=$(awk -v w=$wall -v a=$t0 -v b=$t1 'BEGIN{printf "%.1f", w + b - a}')
    if [ -f cum.ucdb ]; then vcover merge -out cum2.ucdb cum.ucdb r_${N}_$s.ucdb >/dev/null 2>&1; mv cum2.ucdb cum.ucdb
    else cp r_${N}_$s.ucdb cum.ucdb; fi
    echo "$N,$s,$(total cum.ucdb),$(bins cum.ucdb),$wall" | tee -a cov_vs_effort.csv
  done
done
