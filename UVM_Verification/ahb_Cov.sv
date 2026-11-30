// ahb_coverage: functional coverage. Sampled for every item the monitor publishes.
//   cg_xfer     every real transfer: direction, register/region, size, response, back-to-back
//   cg_legal    legal transfers only: wait states x direction x register
//   cg_illegal  illegal transfers only: direction x cause (why it must get ERROR), and the cfg_wait given
//   cg_ignored  bus cycles the slave must ignore: IDLE+HSEL, BUSY+HSEL, BUSY and NONSEQ with HSEL low
//   cg_reset    what the reset interrupted: nothing, a read data phase, a write data phase
typedef enum { CAUSE_SIZE_IN_WIN, CAUSE_WORD_NEAR, CAUSE_WORD_FAR, CAUSE_SIZE_NEAR, CAUSE_SIZE_FAR } cause_e;

class ahb_coverage extends uvm_subscriber #(ahb_item);
  `uvm_component_utils(ahb_coverage)

  covergroup cg_xfer with function sample(bit is_wr, region_e rg, bit [2:0] sz, bit err, bit b2b);
    option.per_instance = 1;
    cp_dir  : coverpoint is_wr { bins read = {0}; bins write = {1}; }
    cp_rg   : coverpoint rg;                                          // reg0..reg3, near, far
    cp_sz   : coverpoint sz { bins sz_byte = {0}; bins sz_half = {1}; bins sz_word = {2}; bins sz_wide = {[3:7]}; }
    cp_resp : coverpoint err { bins okay = {0}; bins error = {1}; }
    cp_b2b  : coverpoint b2b { bins alone = {0}; bins back_to_back = {1}; }
    x_dir_rg : cross cp_dir, cp_rg;
    x_sz_rg  : cross cp_sz,  cp_rg;
    x_b2b_dir: cross cp_b2b, cp_dir;
  endgroup

  covergroup cg_legal with function sample(bit [1:0] cfgw, bit is_wr, bit [1:0] idx);
    option.per_instance = 1;
    cp_wait : coverpoint cfgw  { bins w[4] = {[0:3]}; }
    cp_dir  : coverpoint is_wr { bins read = {0}; bins write = {1}; }
    cp_idx  : coverpoint idx   { bins r[4] = {[0:3]}; }
    x_wait_dir_reg : cross cp_wait, cp_dir, cp_idx;
  endgroup

  covergroup cg_illegal with function sample(bit is_wr, cause_e cause, bit [1:0] cfgw);
    option.per_instance = 1;
    cp_dir   : coverpoint is_wr { bins read = {0}; bins write = {1}; }
    cp_cause : coverpoint cause;
    cp_cfg   : coverpoint cfgw { bins c[4] = {[0:3]}; }
    x_dir_cause : cross cp_dir, cp_cause;
  endgroup

  covergroup cg_ignored with function sample(bit [1:0] tr, bit sel);
    option.per_instance = 1;
    cp_kind : coverpoint {tr, sel} {
      bins idle_sel     = {3'b001};      // IDLE with HSEL high
      bins busy_sel     = {3'b011};      // BUSY with HSEL high
      bins busy_desel   = {3'b010};      // BUSY with HSEL low
      bins nonseq_desel = {3'b100};      // NONSEQ with HSEL low (meant for another slave)
    }
  endgroup

  covergroup cg_reset with function sample(int unsigned what);
    option.per_instance = 1;
    cp_what : coverpoint what { bins idle = {0}; bins in_read = {1}; bins in_write = {2}; }
  endgroup

  // stale data after reset: a register that held non-zero data when reset hit is read before it is rewritten
  covergroup cg_stale with function sample(bit [1:0] idx);
    option.per_instance = 1;
    cp_idx : coverpoint idx { bins r[4] = {[0:3]}; }
  endgroup
  bit nz[4];       // shadow: register idx is non-zero
  bit stale[4];    // register idx held non-zero data at the last reset and has not been touched since

  // wait states added by another slave while this slave is idle
  covergroup cg_other with function sample(bit [1:0] w);
    option.per_instance = 1;
    cp_w : coverpoint w { bins w0 = {0}; bins w1 = {1}; bins w2 = {2}; bins w3 = {3}; }
  endgroup

  function new(string name, uvm_component parent);
    super.new(name, parent);
    cg_xfer    = new();
    cg_legal   = new();
    cg_illegal = new();
    cg_ignored = new();
    cg_reset   = new();
    cg_stale   = new();
    cg_other   = new();
  endfunction

  function void write(ahb_item t);                  // argument must be called 't' in uvm-1.1d
    region_e rg;
    cause_e  cause;
    if (t.is_reset) begin
      cg_reset.sample(!t.rst_in_dp ? 0 : (t.rst_wr ? 2 : 1));
      foreach (nz[i]) begin stale[i] = nz[i]; nz[i] = 1'b0; end
      return;
    end
    if (t.is_ignored) begin
      cg_ignored.sample(t.trans, t.hsel);
      if (!t.hsel && t.trans[1]) cg_other.sample(t.wait_cycles > 3 ? 3 : t.wait_cycles);
      return;
    end
    rg = region_of(t.haddr);
    cg_xfer.sample(t.hwrite, rg, t.hsize, t.error, t.b2b);
    if (is_legal(t.haddr, t.hsize)) begin
      cg_legal.sample(t.cfg_wait, t.hwrite, t.haddr[3:2]);
      if (!t.error) begin
        if (t.hwrite) begin
          nz[t.haddr[3:2]]    = (t.hwdata != 0);
          stale[t.haddr[3:2]] = 1'b0;
        end else if (stale[t.haddr[3:2]]) begin
          cg_stale.sample(t.haddr[3:2]);
          stale[t.haddr[3:2]] = 1'b0;
        end
      end
    end else begin
      if (in_window(t.haddr))      cause = CAUSE_SIZE_IN_WIN;
      else if (rg == R_NEAR)       cause = (t.hsize == SZ_WORD) ? CAUSE_WORD_NEAR : CAUSE_SIZE_NEAR;
      else                         cause = (t.hsize == SZ_WORD) ? CAUSE_WORD_FAR  : CAUSE_SIZE_FAR;
      cg_illegal.sample(t.hwrite, cause, t.cfg_wait);
    end
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("COV", $sformatf("xfer %0.1f%%  legal %0.1f%%  illegal %0.1f%%  ignored %0.1f%%  reset %0.1f%%",
              cg_xfer.get_inst_coverage(), cg_legal.get_inst_coverage(), cg_illegal.get_inst_coverage(),
              cg_ignored.get_inst_coverage(), cg_reset.get_inst_coverage()), UVM_LOW)
    `uvm_info("COV", $sformatf("stale-after-reset %0.1f%%  other-slave-waits %0.1f%%", cg_stale.get_inst_coverage(), cg_other.get_inst_coverage()), UVM_LOW)
  endfunction
endclass
