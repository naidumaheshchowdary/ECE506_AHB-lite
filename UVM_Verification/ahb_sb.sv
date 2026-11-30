class ahb_scoreboard extends uvm_subscriber #(ahb_item);
  `uvm_component_utils(ahb_scoreboard)
  bit [31:0] regs [4];                              // the reference model, all zero after reset
  int unsigned n_wr, n_rd, n_err_resp, n_rst, n_bad;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void write(ahb_item t);                  // argument must be called 't' in uvm-1.1d
    bit exp_err;
    if (t.is_reset) begin                           // reset clears the model
      foreach (regs[i]) regs[i] = 0;
      n_rst++;
      return;
    end

    // rules from the design spec: legal = word access inside the 16-byte window, anything else gets ERROR
    exp_err = !is_legal(t.haddr, t.hsize);
    if (t.error !== exp_err) begin
      n_bad++;
      `uvm_error("RESP", $sformatf("addr %08h size %0d: expected %s, got %s", t.haddr, t.hsize,
                                   exp_err ? "ERROR" : "OKAY", t.error ? "ERROR" : "OKAY"))
    end

    if (exp_err) begin                              // ERROR = two cycles: HREADY low + HRESP, then HREADY high + HRESP
      n_err_resp++;
      if (t.error && (t.wait_cycles != 1 || t.hresp_cycles != 2)) begin
        n_bad++;
        `uvm_error("ERRSEQ", $sformatf("ERROR response shape: %0d wait cycles (want 1), HRESP high %0d cycles (want 2)",
                                       t.wait_cycles, t.hresp_cycles))
      end
      return;                                       // an ERROR transfer does not change the registers
    end
    if (t.error) return;                            // unexpected ERROR, already reported above

    if (t.wait_cycles != t.cfg_wait) begin
      n_bad++;
      `uvm_error("WAIT", $sformatf("cfg_wait %0d but %0d wait cycles", t.cfg_wait, t.wait_cycles))
    end

    if (t.hwrite) begin
      regs[t.haddr[3:2]] = t.hwdata;
      n_wr++;
    end else begin
      n_rd++;
      if (t.hrdata !== regs[t.haddr[3:2]]) begin
        n_bad++;
        `uvm_error("RDATA", $sformatf("read %08h at %08h, model has %08h", t.hrdata, t.haddr, regs[t.haddr[3:2]]))
      end
    end
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("SB", $sformatf("writes %0d, reads checked %0d, ERROR responses %0d, resets %0d, mismatches %0d",
                              n_wr, n_rd, n_err_resp, n_rst, n_bad), UVM_LOW)
  endfunction
endclass
