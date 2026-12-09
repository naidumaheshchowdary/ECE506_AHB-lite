#!/bin/bash
command -v vsim >/dev/null || { echo "Questa is not on PATH: load it first"; exit 1; }
command -v vsim >/dev/null || { echo "Questa is not on PATH: load it first"; exit 1; }
# applies Sim/exclusions.do to the merged code coverage databases and prints the DUT rows before and after
ROOT=~/ECE506_AHB-lite; cd $ROOT/Results/uvm_cov || exit 1
SRC=$ROOT/RTL/AHB_lite_slave.sv
dut () { vcover report -codeAll $1 | awk '/Instance: \/tb_top\/dut/{f=1} f' | grep -E "Branches|Conditions|Expressions|Statements|Toggles" | head -5; }
for f in base imp; do
  echo "=== $f, raw";  dut $f.ucdb
  vsim -c -viewcov $f.ucdb -do "set SRC $SRC; do $ROOT/Sim/exclusions.do; coverage save ${f}_excl.ucdb; quit -f" > excl_$f.log 2>&1
  grep -E "vish-4036|rror" excl_$f.log | head -3
  echo "=== $f, after the 3 justified exclusions"; dut ${f}_excl.ucdb
done
