#!/bin/bash
# for each seeded bug: in how many of 5 seeds does the random test catch it (N items per run)?
cd ~/ECE506_AHB-lite/Results/uvm_mut
for N in 50 200; do
  for m in 1 2 3 4 5 7 8 9 10; do          # bug 6 needs a reset, so it is not in this loop
    caught=0
    for s in 1 2 3 4 5; do
      vsim -c work.tb_top -voptargs="+acc" -L mtiUvm +UVM_TESTNAME=ahb_random_test +UVM_NO_RELNOTES \
           +MUT=$m +NITEMS=$N -sv_seed $s -do "run -all; quit -f" > sw.log 2>&1
      e=$(grep -m1 'UVM_ERROR :' sw.log | awk '{print $NF}')
      [ "$e" -gt 0 ] && caught=$((caught+1))
    done
    echo "N=$N MUT=$m caught by $caught of 5 seeds"
  done
done
