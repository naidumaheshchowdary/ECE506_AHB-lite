#!/bin/bash
# Sim/run_smoke.sh : compile and run the plain SystemVerilog smoke test in Questa Sim.
# Everything the run produces (library, log, waveform, coverage) goes to ../Results/smoke/
#
# Usage (from anywhere):  ./run_smoke.sh
#   NOSVA=1 ./run_smoke.sh     leave the assertions (A1..A5) out
#   GUI=1   ./run_smoke.sh     open the waveform window instead of batch mode
# View the waveform later:  vsim -view ../Results/smoke/smoke.wlf
#
# ECE 506 project, Mahesh Naidu.
# NOT YET RUN IN QUESTA: written from the usual vlog/vsim form. The same smoke test passed in
# Icarus Verilog and Verilator. A good run ends with "PASS" and "SMOKE TEST: PASS".
set -e
SIM_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(dirname "$SIM_DIR")"
OUT="$ROOT/Results/smoke"
rm -rf "$OUT"; mkdir -p "$OUT"
cd "$OUT"                                   # vlib/vsim write their files into the current folder

vlib work
vmap work work > /dev/null

FILES="$ROOT/RTL/AHB_lite_slave.sv $ROOT/Smoke_Test/Smoke_TB.sv"
if [ "${NOSVA:-0}" != "1" ]; then
  # the bind at the end of the SVA file attaches the assertions to the slave
  FILES="$ROOT/RTL/AHB_lite_slave.sv $ROOT/RTL/Assertion_sva.sv $ROOT/Smoke_Test/Smoke_TB.sv"
fi

vlog -sv -mfcu -cuname ahb_cu -timescale 1ns/1ps -l compile.log $FILES

if [ "${GUI:-0}" = "1" ]; then
  vsim work.tb_smoke -voptargs=+acc -wlf smoke.wlf -do "log -r /*; add wave -r /tb_smoke/*; run -all"
  exit 0
fi

vsim -c work.tb_smoke -voptargs=+acc -assertdebug -coverage -wlf smoke.wlf -l smoke_run.log \
     -do "log -r /*; run -all; coverage save -onexit smoke.ucdb; quit -f"

echo "-----------------------------------------------"
grep -E "PASS|FAIL|TIMEOUT|checks," smoke_run.log || true
ERR=$(grep -cE "\*\* Error|Assertion.*failed" smoke_run.log || true)
echo "Questa errors / assertion failures in the log: $ERR"
echo "Files are in: $OUT"
ls -1 "$OUT" | grep -vE "^work$" | sed 's/^/   /'
if grep -qE "^(# )?PASS" smoke_run.log && [ "$ERR" = "0" ]; then
  echo "SMOKE TEST: PASS"
else
  echo "SMOKE TEST: CHECK THE LOG ($OUT/smoke_run.log)"; exit 1
fi

