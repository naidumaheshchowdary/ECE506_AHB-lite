// ahb_reset_ctrl.sv
// Reset controller: applies the asynchronous active-low reset at a chosen point of a transfer.
// ECE 506 project, Mahesh Naidu. Developed with AI assistance (Claude); reviewed and run by Mahesh Naidu.
//
// The condition is looked at 2 ns after a clock edge (clock period 10 ns), when the monitor has already
// finished its work for that edge. Reset then goes low `delay_ns` later (still before the next edge),
// stays low for `cycles` clock edges and is released 2 ns after an edge.
class ahb_reset_ctrl extends uvm_component;
  `uvm_component_utils(ahb_reset_ctrl)

  virtual ahb_if vif;
  ahb_monitor    mon;

  int unsigned n_pulses, n_timeouts;
  ahb_base_seq halt_seq;        // optional: this sequence is told to stop the moment reset goes low

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual ahb_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "virtual interface 'vif' was not set for ahb_reset_ctrl")
  endfunction

  // does the bus match the wanted situation right now?
  //   RST_IMMEDIATE   always
  //   RST_ADDR_PHASE  a selected NONSEQ/SEQ address is on the bus (reset hits before it is accepted) and the
  //                   slave is not busy with an earlier transfer, so the address phase stands alone
  //   RST_DATA_FIRST  first data-phase cycle of a legal transfer (wr: 1 write, 0 read, 2 any)
  //   RST_WAIT        data-phase cycle number `arg` of a legal transfer that still waits
  //   RST_ERR1/ERR2   first / second cycle of the ERROR response
  function bit situation_now(rst_when_e when, int unsigned arg, int wr);
    bit dpv;
    dpv = mon.dp_valid && mon.dp != null;
    case (when)
      RST_IMMEDIATE:  return 1'b1;
      RST_ADDR_PHASE: return (vif.HSEL === 1'b1) && (vif.HTRANS[1] === 1'b1) && !(dpv && mon.dp.dut_active());
      RST_DATA_FIRST: return dpv && mon.dp.legal() && mon.dp_cycle == 0 && (wr == 2 || mon.dp.hwrite == wr[0]);
      RST_WAIT:       return dpv && mon.dp.legal() && mon.dp_cycle == arg && arg < mon.dp.cfg_wait && (wr == 2 || mon.dp.hwrite == wr[0]);
      RST_ERR1:       return dpv && mon.dp.dut_active() && !mon.dp.legal() && mon.dp_cycle == 0;
      RST_ERR2:       return dpv && mon.dp.dut_active() && !mon.dp.legal() && mon.dp_cycle == 1;
    endcase
    return 1'b0;
  endfunction

  // wait (at most `timeout` clock cycles) for the situation, then pulse reset
  // returns 1 if the situation occurred and reset was applied
  task pulse(rst_when_e when, int unsigned arg = 0, int wr = 2, int unsigned delay_ns = 2,
             int unsigned cycles = 2, int unsigned timeout = 400, bit must_hit = 1);
    bit hit;
    hit = 1'b0;
    repeat (timeout) begin
      @(posedge vif.HCLK);
      #2;
      if (vif.HRESETn === 1'b1 && situation_now(when, arg, wr)) begin hit = 1'b1; break; end
    end
    if (!hit) begin
      n_timeouts++;
      if (must_hit) `uvm_error("RSTCTRL", $sformatf("situation %s (arg %0d) did not happen within %0d cycles", when.name(), arg, timeout))
      else          `uvm_info("RSTCTRL", $sformatf("situation %s (arg %0d) did not happen within %0d cycles, no reset applied", when.name(), arg, timeout), UVM_MEDIUM)
      return;
    end
    #(delay_ns);
    `uvm_info("RSTCTRL", $sformatf("reset low: %s arg=%0d, %0d ns after the edge; data phase now: %s (cycle %0d)", when.name(), arg, 2 + delay_ns,
              (mon.dp_valid && mon.dp != null) ? mon.dp.convert2string() : "none", mon.dp_cycle), UVM_MEDIUM)
    vif.HRESETn = 1'b0;
    if (halt_seq != null) halt_seq.halt = 1'b1;
    n_pulses++;
    repeat (cycles) @(posedge vif.HCLK);
    #2 vif.HRESETn = 1'b1;
  endtask

  function void report_phase(uvm_phase phase);
    `uvm_info("RSTCTRL", $sformatf("reset pulses applied %0d, situations that never happened %0d", n_pulses, n_timeouts), UVM_LOW)
  endfunction
endclass
