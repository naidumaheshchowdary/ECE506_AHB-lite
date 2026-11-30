// ahb_monitor: watches the bus and rebuilds transfers. It never drives anything.
// A transfer has two phases, so the item is held in `pending` from its address phase until its data phase
// ends (HREADY high). While it waits, wait cycles and HRESP cycles are counted.
// Published items: real transfers, ignored cycles (IDLE/BUSY with HSEL, or HSEL low) and one reset marker per reset.
class ahb_monitor extends uvm_monitor;
  `uvm_component_utils(ahb_monitor)

  virtual ahb_if vif;
  uvm_analysis_port #(ahb_item) ap;
  int unsigned n_xfer, n_ign, n_rst;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual ahb_if)::get(this, "", "vif", vif)) `uvm_fatal("NOVIF", "no interface")
  endfunction

  task run_phase(uvm_phase phase);
    ahb_item pending, it;
    bit in_rst, had_dp;
    pending = null;
    in_rst  = 1'b0;
    forever begin
      @(vif.mon_cb);

      // ---- reset: drop the unfinished transfer, tell the others once per reset
      if (vif.mon_cb.HRESETn !== 1'b1) begin
        if (!in_rst) begin
          it = ahb_item::type_id::create("rst");
          it.is_reset = 1'b1;
          if (pending != null && !pending.is_ignored) begin
            it.rst_in_dp = 1'b1;
            it.rst_wr    = pending.hwrite;
          end
          ap.write(it);
          n_rst++;
          in_rst = 1'b1;
        end
        pending = null;
        continue;
      end
      in_rst = 1'b0;

      if ($isunknown({vif.mon_cb.HREADY, vif.mon_cb.HRESP}))
        `uvm_error("XCHK", "HREADY or HRESP is X or Z outside reset")

      // ---- this edge ends one cycle of the data phase of `pending`
      had_dp = (pending != null) && !pending.is_ignored;
      if (pending != null) begin
        if (vif.mon_cb.HRESP === 1'b1) pending.hresp_cycles++;
        if (vif.mon_cb.HREADY === 1'b1) begin         // last cycle of the data phase
          pending.hwdata = vif.mon_cb.HWDATA;
          pending.hrdata = vif.mon_cb.HRDATA;
          pending.error  = (vif.mon_cb.HRESP === 1'b1);
          ap.write(pending);
          if (pending.is_ignored) n_ign++; else n_xfer++;
          pending = null;
        end else begin
          pending.wait_cycles++;
        end
      end

      // ---- the address on the bus is accepted on this edge (HREADY high): start a new item
      if (vif.mon_cb.HREADY === 1'b1) begin
        if (vif.mon_cb.HSEL === 1'b1 && vif.mon_cb.HTRANS[1] === 1'b1) begin        // a real transfer
          pending = ahb_item::type_id::create("item");
          pending.b2b = had_dp;
        end else if (vif.mon_cb.HTRANS !== 2'b00 || vif.mon_cb.HSEL === 1'b1) begin // a cycle the slave must ignore
          pending = ahb_item::type_id::create("ign");
          pending.is_ignored = 1'b1;
        end
        if (pending != null) begin                                                   // fill the item from the address phase
          pending.trans    = vif.mon_cb.HTRANS;
          pending.hsel     = vif.mon_cb.HSEL;
          pending.haddr    = vif.mon_cb.HADDR;
          pending.hwrite   = vif.mon_cb.HWRITE;
          pending.hsize    = vif.mon_cb.HSIZE;
          pending.cfg_wait = vif.mon_cb.cfg_wait;
        end
      end
    end
  endtask

  function void report_phase(uvm_phase phase);
    `uvm_info("MON", $sformatf("transfers %0d, ignored cycles %0d, resets %0d", n_xfer, n_ign, n_rst), UVM_LOW)
  endfunction
endclass
