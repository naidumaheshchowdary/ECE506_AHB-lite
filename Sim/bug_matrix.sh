#!/bin/bash
command -v vsim >/dev/null || { echo "Questa is not on PATH: load it first"; exit 1; }
command -v vsim >/dev/null || { echo "Questa is not on PATH: load it first"; exit 1; }
# which test catches which seeded bug? (needs Results/uvm_v2 compiled with the bug file)
cd ~/ECE506_AHB-lite/Results/uvm_v2
catch () {   # test mut nitems
  vsim -c work.tb_top -L mtiUvm +UVM_TESTNAME=$1 +UVM_NO_RELNOTES +MUT=$2 +NITEMS=$3 -sv_seed 1 \
       -do "run -all; quit -f" > bm.log 2>&1
  e=$(grep -m1 'UVM_ERROR :' bm.log | awk '{print $NF}')
  [ "$e" -gt 0 ] && echo -n "  caught($e)" || echo -n "  --"
}
echo "bug   directed      reset         random        reset_traffic"
for m in 0 1 2 3 4 5 6 7 8 9 10; do
  echo -n "MUT=$m"
  catch ahb_directed_test      $m 0
  catch ahb_reset_test         $m 0
  catch ahb_random_test        $m 200
  catch ahb_reset_traffic_test $m 200
  echo
done
