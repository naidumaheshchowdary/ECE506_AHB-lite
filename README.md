# AHB-Lite Slave: Coverage-Driven UVM Verification

ECE 506 final-term project, Portland State University
Student: Mahesh Naidu (M.S. ECE) | Supervisor: Dr. Xiaoyu Song | Tools: Questa Sim 2024.2

## Goal
Reach at least 90% functional coverage on a small AMBA AHB-Lite slave.
Method: measure a baseline with a fixed list of directed UVM tests, then add constrained-random sequences with the same DUT, tools and coverage model, and report the trade-off (simulation time, number of tests/seeds, effort of constraints and scoreboard).

## Design under test
Four 32-bit registers at offsets 0x0, 0x4, 0x8, 0xC in a 16-byte window. Only word accesses (HSIZE = 3'b010) inside the window are legal. A selected NONSEQ/SEQ access that is not legal gets a two-cycle ERROR response and changes nothing. IDLE, BUSY and HSEL low get a zero-wait OKAY. Wait states (0 to 3) are set by the test input `cfg_wait`. Reset is asynchronous, active low, and clears the registers. Protocol reference: Arm AMBA 3 AHB-Lite, IHI 0033A.

## Folder map
| Folder | Contents |
|---|---|
| `RTL/` | `AHB_lite_slave.sv` (design), `Assertion_sva.sv` (assertions A1 to A5, attached with `bind`) |
| `RTL/bug_check/` | `AHB_lite_bug_code.sv`: the slave with 10 seeded bugs, chosen with `+MUT=<n>` (testing only, not the design) |
| `Smoke_Test/` | `Smoke_TB.sv`: plain SystemVerilog smoke testbench |
| `UVM_Verification/` | UVM testbench: `agent/` (item, driver, monitor, sequencer), `env/` (scoreboard, coverage, reset controller), `seq/` (sequences), `tests/`, `ahb_if.sv`, `ahb_pkg.sv`, `ahb_types.sv`, `tb_top.sv` |
| `Sim/` | run scripts: `run_smoke.sh`, `run_uvm.sh`, `run_all.sh` |
| `Results/` | logs and outputs of every run, one sub-folder per run (waveforms and libraries are not committed) |

## How to run (Questa Sim)
```
cd Sim
bash run_smoke.sh                        # smoke test + assertions   -> Results/smoke/
bash run_uvm.sh ahb_directed_test        # UVM baseline              -> Results/uvm_<test>_seed<n>/
bash run_uvm.sh ahb_full_test            # directed + constrained-random
SEED=7 ROUNDS=20 bash run_uvm.sh ahb_rand_reset_test
```
Compile all files in one compilation unit (`vlog -sv -mfcu -cuname ahb_cu ...`); without it Questa does not elaborate the `bind` and the assertions silently do not run (warning `vlog-2650`).
View a waveform: `vsim -view Results/smoke/smoke.wlf`

## UVM tests
| Test | Purpose |
|---|---|
| `ahb_directed_test` | BASELINE: fixed directed sequences, no randomization |
| `ahb_random_test` | constrained-random single transfers and bursts |
| `ahb_full_test` | IMPROVEMENT RUN: the directed list, then constrained-random |
| `ahb_reset_test` | reset at the address phase, data phase, each wait cycle, both ERROR cycles, mid-burst |
| `ahb_rand_reset_test` | random traffic with resets injected at random points |
| `ahb_misalign_test` | documents behaviour for misaligned addresses (outside the AHB rules) |
| `ahb_base_test` | start-up only; ends with an `EMPTY` error on purpose (it checks nothing) |

## Verification results so far
Run in Questa Sim 2024.2 (smoke test, assertions):
- Real design: `tb_smoke: 659 checks, 0 errors`, `PASS`, no assertion messages.
- Seeded bugs (10), smoke test + assertions. Every bug fails the smoke test and fires at least one assertion:

| Bug | Seeded fault | Smoke test errors | Assertion that fired |
|---|---|---|---|
| 1 | window decode ignores address bit 4 | 52 | `g_reg` |
| 2 | HSIZE not checked | 38 | `g_reg` |
| 3 | HSEL ignored | 21 | `a2_idle_okay`, `g_reg` |
| 4 | one wait state too few | 89 | `g_wait` |
| 5 | ERROR lasts one cycle | 40 | `a1_second_has_first` |
| 6 | reset misses register 3 | 3 | `a5_reset_zero` |
| 7 | HRESP only in the first ERROR cycle | 40 | `a1_first_then_second` |
| 8 | BUSY treated as a transfer | 21 | `a2_idle_okay`, `g_reg` |
| 9 | write index bits swapped | 51 | `g_reg` |
| 10 | a write that gets ERROR still writes | 38 | `g_reg` |

Run in a Verilator + Accellera UVM 1800.2-2020.3.1 sandbox (not Questa):
- All UVM tests pass on the real design with 0 UVM errors and 0 assertion failures (checked transfers: directed 976, random 1602, full 2612, reset 360, random-reset 1435).
- 20 seeds each of `ahb_full_test` and `ahb_rand_reset_test`: 20 of 20 pass.
- All 10 seeded bugs are caught by the scoreboard; the reset-related bug (6) only by the reset tests.

## Scenario map (what applies to this design)
| Scenario | Handling |
|---|---|
| Single read/write, word | tested, full 32 bits |
| Byte / halfword | not supported by this slave (design choice): tested as expected ERROR, register must not change |
| Byte lanes, endianness, HPROT | not applicable: the design has none |
| Back-to-back transfers, NONSEQ/SEQ/BUSY/IDLE | tested |
| INCR4/8/16, WRAP4/8/16, undefined-length INCR, wrap addresses, 1KB rule | tested; bursts leaving the 16-byte window get ERROR beats |
| Wait states and stability of address/control/HWDATA | tested (cfg_wait 0 to 3) |
| Multi-slave contention | modelled with `hsel = 0` transfers that hold HREADY low; there is one real slave |
| Two-cycle ERROR, burst abort on ERROR | tested; burst cancelled with IDLE and burst continued after ERROR |
| Unselected slave and IDLE do not change registers | tested |
| Misaligned addresses | outside the AHB rules; one documenting test only |
| Reset mid-transfer | `ahb_reset_test`, `ahb_rand_reset_test` |

## Not done yet / limits
- The UVM testbench has not been compiled or run in Questa yet. UVM library access and the covergroup syntax may need small fixes on the first run.
- Functional and code coverage have not been measured (the sandbox simulator ignores covergroups), so whether the 90% goal is reached is unknown.
- The assertion set has no rule saying "an out-of-window or non-word access must get ERROR"; bugs 1 and 2 are caught only through the register-change assertion plus the smoke test and scoreboard.
- Not checked: HPROT, HMASTLOCK (the design has no such ports) and the AHB-Lite clock/reset chapter of the specification.

