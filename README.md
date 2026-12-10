# AHB-Lite Slave: Coverage-Driven UVM Verification

ECE 506 final project, Portland State University  
Student: Mahesh Naidu (M.S. ECE) | Supervisor: Dr. Xiaoyu Song | Tools: Questa Sim 2024.2 (built-in UVM 1.1d)

## Demo video

Screen recording of the full flow (smoke test, directed baseline, constrained-random runs, coverage merge, code coverage waivers, seeded bugs, trade-offs): [Watch the demo video](https://drive.google.com/drive/folders/1zHD_wsl_qZ3-QljyrUpew-F-fTxyVmMW?usp=drive_link)

## Goal

Reach at least 90% functional coverage and 100% code coverage on a small AMBA AHB-Lite slave. Method: measure a baseline with fixed directed UVM tests, then add constrained-random sequences with the same DUT, tools, scoreboard and coverage model, and report the trade-offs (simulation time, number of tests and seeds, effort of constraints and scoreboard).

Scope note: my proposal of November 6 described a formal verification with 18 properties. The work in this repository is a coverage-driven UVM verification instead. Dr. Song gave the coverage targets above and said he would review only the final project, so the change from formal to UVM is not confirmed by him in writing.

## Design under test

Four 32-bit registers at offsets 0x0, 0x4, 0x8 and 0xC in a 16-byte window. Only word accesses inside the window are legal. A selected NONSEQ or SEQ access that is not legal gets a two-cycle ERROR response and changes nothing. IDLE, BUSY and HSEL low get a zero-wait OKAY. Wait states (0 to 3) are set by the input `cfg_wait`. Reset is asynchronous, active low, and clears the registers. `HADDR[1:0]` and `HBURST` are not used. Protocol reference: Arm AMBA 3 AHB-Lite, IHI 0033A (`AHB_Lite_Spec.pdf`).

## Folder map

| Folder or file | Contents |
| --- | --- |
| `RTL/` | `AHB_lite_slave.sv` (design), `Assertion_sva.sv` (assertions A1 to A6, attached with `bind`) |
| `RTL/bug_check/` | `AHB_lite_bug_code.sv`: the slave with 10 seeded bugs, chosen with `+MUT=<n>` (testing only; `MUT=0` is the real behaviour) |
| `Smoke_Test/` | `Smoke_TB.sv`: plain SystemVerilog smoke testbench |
| `UVM_Verification/` | UVM testbench: `ahb_if.sv`, `ahb_pkg.sv`, `ahb_types.sv`, `ahb_item.sv`, `ahb_Sequencer.sv`, `ahb_driver.sv`, `ahb_mon.sv`, `ahb_agent.sv`, `ahb_sequence.sv`, `ahb_sb.sv`, `ahb_Cov.sv`, `ahb_Environment.sv`, `ahb_test.sv`, `tb_top.sv` |
| `Sim/` | Run scripts (see below) and `exclusions.do` (code coverage waivers) |
| `Report/` | Saved result summaries (`results_summary.txt`, `code_coverage_summary.txt`, `big_run_summary.txt`) and the final report |
| `Results/` | Output of every run. Git-ignored; only `.gitkeep` is stored |

## How to run (Questa Sim)

Clone the repository to your home folder (`~/ECE506_AHB-lite`), because the scripts use that path. Load Questa first. On the PSU hosts that is `addpkg`, and the scripts stop with a message if `vsim` is not found.

```bash
cd ~/ECE506_AHB-lite/Sim
bash run_smoke.sh          # smoke test with the assertions
bash final_results.sh      # compiles and runs all UVM tests, bug matrix, coverage merge, effort sweep -> Results/uvm_v2/summary.txt
bash code_cov.sh           # code coverage on the real RTL (branch, condition, expression, statement, FSM, toggle)
bash apply_exclusions.sh   # code coverage raw and after the 3 documented waivers
bash bug_matrix_sva.sh     # scoreboard versus assertions for each seeded bug
bash cov_vs_effort.sh      # coverage versus number of items and seeds (run final_results.sh first)
```

All files are compiled in one compilation unit (`vlog -sv -mfcu -cuname ahb_cu ... -L mtiUvm`). Without it Questa does not elaborate the `bind` and the assertions silently do not run (warning vlog-2650).

To run one test by hand, from `Results/uvm_v2` after `final_results.sh` has built the `work` library:

```bash
vsim -c work.tb_top -coverage -L mtiUvm +UVM_NO_RELNOTES +UVM_TESTNAME=ahb_random_test +NITEMS=200 -sv_seed 1 \
     -do "coverage save -onexit my_run.ucdb; run -all; quit -f"
```

## UVM tests

| Test | Purpose |
| --- | --- |
| `ahb_directed_test` | BASELINE: fixed directed sequences (`write_read_seq`, `illegal_seq`, `ignore_seq`), 22 items |
| `ahb_reset_test` | BASELINE: reset directed test, 8 items and 2 resets |
| `ahb_random_test` | IMPROVEMENT: constrained-random single transfers (`+NITEMS`, default 200) |
| `ahb_reset_traffic_test` | IMPROVEMENT: random traffic with resets (`+NITEMS`, `+NRESETS`, default 8), each reset followed by a recovery read of every register |

`ahb_test` is the base class and checks nothing by itself.

## Results

Functional coverage, 7 covergroups and 134 bins (UVM, Questa Sim 2024.2):

| | Baseline (directed + reset test, 2 runs) | Improved (all four tests, 6 runs) |
| --- | --- | --- |
| Average functional coverage | 66.50% | 100.00% |
| Bins hit | 82 of 134 (61.19%) | 134 of 134 |
| Scoreboard mismatches, UVM errors | 0, 0 | 0, 0 in every run |
| Seeded bugs caught (of 10) | 10 | 10 |

- Code coverage on the real RTL is 100% on every metric after 3 documented waivers (`Sim/exclusions.do`). The raw and adjusted numbers are in `Report/code_coverage_summary.txt`.
- A single run of 10,000 items with 100 resets reaches 100% on all seven covergroups with 0 mismatches. Key log lines for seeds 1 to 3 are in `Report/big_run_summary.txt`.
- All 10 seeded bugs are caught by the scoreboard. Bug 6 (a reset that does not clear a register) is only seen by the reset tests. The assertions (A1 to A6) catch it at the first reset in every test. The full table of scoreboard errors per bug and test is in the report.
- The full numbers and the trade-off discussion are in the report (`ECE_506_Final_Report.pdf`).

Smoke test (plain SystemVerilog, Questa Sim 2024.2): on the real design, `tb_smoke` reports 659 checks, 0 errors, PASS, and no assertion messages.

## Limitations

- Only single transfers are driven. There are no bursts and no SEQ beats.
- The coverage model and the 10 seeded bugs were written for this project.
- Misaligned addresses, wide sizes and other-slave stalls are robustness stimulus for the slave's own rules.
- Three code coverage items are waived with reasons (a constant-0 lint helper, the unused `HBURST` input, and one defensive guard at line 81 of the RTL).
