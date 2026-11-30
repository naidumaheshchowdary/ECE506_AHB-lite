#!/bin/bash
ROOT=~/ECE506_AHB-lite; cd $ROOT/Results/uvm_cov || exit 1
SRC=$ROOT/RTL/AHB_lite_slave.sv
show () { vcover report -codeAll $1 | awk '/Instance: \/tb_top\/dut/{f=1} f' | grep -E "Branches|Conditions|Toggles" | head -3 | tr -s ' ' | tr '\n' '|'; echo; }
try () {   # label, tcl commands
  echo "--- $1"
  vsim -c -viewcov imp.ucdb -do "$2; coverage save try.ucdb; quit -f" > try.log 2>&1
  grep -E "vish-4036|Error|rror:|invalid|unknown" try.log | head -2
  show try.ucdb
}
echo "=== help text for coverage exclude"
vsim -c -viewcov imp.ucdb -do "help coverage exclude; quit -f" 2>&1 | head -70
echo; echo "=== no exclusion (reference)"; show imp.ucdb
echo; echo "=== HBURST candidates"
try "plain"     "coverage exclude -du ahb_lite_slave -togglenode {HBURST}"
try "bits"      "coverage exclude -du ahb_lite_slave -togglenode {HBURST[0]}; coverage exclude -du ahb_lite_slave -togglenode {HBURST[1]}; coverage exclude -du ahb_lite_slave -togglenode {HBURST[2]}"
try "wildcard"  "coverage exclude -du ahb_lite_slave -togglenode {HBURST*}"
try "slice"     "coverage exclude -du ahb_lite_slave -togglenode {HBURST[2:0]}"
echo; echo "=== guard (line 81) candidates"
try "srcfile full path, -line"      "coverage exclude -srcfile $SRC -line 81 -code bc"
try "srcfile full path, -linerange" "coverage exclude -srcfile $SRC -linerange 81 -code bc"
try "scope, -line"                  "coverage exclude -scope /tb_top/dut -line 81 -code bc"
try "du, -line"                     "coverage exclude -du ahb_lite_slave -line 81 -code bc"
try "srcfile full path, branch only" "coverage exclude -srcfile $SRC -line 81 -code b"
