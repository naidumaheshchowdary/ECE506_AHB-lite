// ahb_scoreboard: the reference model and the checks. It sees completed items from the monitor.
// Rules come from the design spec: legal = word access inside the 16-byte window; anything else gets the
// two-cycle ERROR and changes nothing; IDLE, BUSY and HSEL low give a zero-wait OKAY; reset clears the registers.
class ahb_scoreboard extends uvm_subscriber #(ahb_item);
  `uvm_component_utils(ahb_scoreboard)
  bit [31:0] regs [4];                              // the reference model, all zero after reset
  int unsigned n_wr, n_rd, n_err_resp, n_ign, n_rst, n_bad;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void fail(string id, string msg);
    n_bad++;
    `uvm_error(id, msg)
  endfunction

  function void write(ahb_item t);                  // argument must be called 't' in uvm-1.1d
    bit exp_err;

    if (t.is_reset) begin                           // reset clears the model
      foreach (regs[i]) regs[i] = 0;
      n_rst++;
      return;
    end

    if (t.is_ignored) begin                         // IDLE, BUSY or HSEL low: zero-wait OKAY, nothing changes
      n_ign++;
      if ((t.hsel && t.wait_cycles != 0) || t.hresp_cycles != 0)   // HSEL low: the waits belong to another slave
        fail("IGN", $sformatf("ignored cycle (trans=%0b hsel=%0b) got %0d wait cycles and %0d HRESP cycles",
                              t.trans, t.hsel, t.wait_cycles, t.hresp_cycles));
      return;
    end

    exp_err = !is_legal(t.haddr, t.hsize);
    if (t.error !== exp_err)
      fail("RESP", $sformatf("addr %08h size %0d: expected %s, got %s", t.haddr, t.hsize,
                             exp_err ? "ERROR" : "OKAY", t.error ? "ERROR" : "OKAY"));

    if (exp_err) begin                              // ERROR = two cycles: HREADY low + HRESP, then HREADY high + HRESP
      n_err_resp++;
      if (t.error && (t.wait_cycles != 1 || t.hresp_cycles != 2))
        fail("ERRSEQ", $sformatf("ERROR response shape: %0d wait cycles (want 1), HRESP high %0d cycles (want 2)",
                                 t.wait_cycles, t.hresp_cycles));
      return;                                       // an ERROR transfer does not change the registers
    end
    if (t.error) return;                            // unexpected ERROR, already reported above

    if (t.wait_cycles != t.cfg_wait)
      fail("WAIT", $sformatf("cfg_wait %0d but %0d wait cycles", t.cfg_wait, t.wait_cycles));

    if (t.hwrite) begin
      regs[t.haddr[3:2]] = t.hwdata;
      n_wr++;
    end else begin
      n_rd++;
      if (t.hrdata !== regs[t.haddr[3:2]])
        fail("RDATA", $sformatf("read %08h at %08h, model has %08h", t.hrdata, t.haddr, regs[t.haddr[3:2]]));
    end
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("SB", $sformatf("writes %0d, reads checked %0d, ERROR responses %0d, ignored cycles %0d, resets %0d, mismatches %0d",
                              n_wr, n_rd, n_err_resp, n_ign, n_rst, n_bad), UVM_LOW)
  endfunction
endclass
