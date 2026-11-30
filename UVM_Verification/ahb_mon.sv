class ahb_monitor extends uvm_monitor;
  `uvm_component_utils(ahb_monitor)

  virtual ahb_if vif;
  uvm_analysis_port #(ahb_item) ap;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual ahb_if)::get(this, "", "vif", vif)) `uvm_fatal("NOVIF", "no interface")
  endfunction

  // The address is seen first, the data phase one or more cycles later, so the item is held in `pending`
  // and sent when the data phase ends (HREADY high). On the way it counts wait cycles and HRESP cycles.
  task run_phase(uvm_phase phase);
    ahb_item pending, rst;
    bit in_rst;
    pending = null;
    in_rst  = 0;
    forever begin
      @(vif.mon_cb);
      if (vif.mon_cb.HRESETn !== 1'b1) begin
        pending = null;                          // reset drops the unfinished transfer
        if (!in_rst) begin                       // tell the scoreboard once per reset
          rst = ahb_item::type_id::create("rst");
          rst.is_reset = 1'b1;
          ap.write(rst);
          in_rst = 1'b1;
        end
        continue;
      end
      in_rst = 1'b0;
      if (pending != null) begin                 // this edge ends one cycle of the data phase
        if (vif.mon_cb.HRESP === 1'b1) pending.hresp_cycles++;
        if (vif.mon_cb.HREADY === 1'b1) begin    // last cycle of the data phase
          pending.hwdata = vif.mon_cb.HWDATA;
          pending.hrdata = vif.mon_cb.HRDATA;
          pending.error  = (vif.mon_cb.HRESP === 1'b1);
          ap.write(pending);
          pending = null;
        end else begin
          pending.wait_cycles++;
        end
      end
      if (vif.mon_cb.HREADY === 1'b1 && vif.mon_cb.HSEL === 1'b1 && vif.mon_cb.HTRANS[1] === 1'b1) begin
        pending = ahb_item::type_id::create("item");     // address phase accepted on this edge
        pending.trans    = vif.mon_cb.HTRANS;
        pending.haddr    = vif.mon_cb.HADDR;
        pending.hwrite   = vif.mon_cb.HWRITE;
        pending.hsize    = vif.mon_cb.HSIZE;
        pending.cfg_wait = vif.mon_cb.cfg_wait;
      end
    end
  endtask
endclass
