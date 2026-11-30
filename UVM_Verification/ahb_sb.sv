class ahb_scoreboard extends uvm_subscriber #(ahb_item);
  `uvm_component_utils(ahb_scoreboard)
  bit [31:0] regs [4];                              // the reference model, all zero after reset
  int unsigned n_wr, n_rd, n_err_resp, n_bad;       // counters, printed at the end

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void write(ahb_item t);                  // argument must be called 't' in uvm-1.1d
    if (t.error) begin n_err_resp++; return; end    // an ERROR transfer does not change the registers
    if (t.hwrite) begin
      regs[t.haddr[3:2]] = t.hwdata;
      n_wr++;
    end else begin
      n_rd++;
      if (t.hrdata !== regs[t.haddr[3:2]]) begin
        n_bad++;
        `uvm_error("RDATA", $sformatf("read %08h, model has %08h", t.hrdata, regs[t.haddr[3:2]]))
      end
    end
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("SB", $sformatf("writes %0d, reads checked %0d, ERROR responses %0d, mismatches %0d",
                              n_wr, n_rd, n_err_resp, n_bad), UVM_LOW)
  endfunction
endclass
