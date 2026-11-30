class ahb_monitor extends uvm_monitor;
  `uvm_component_utils(ahb_monitor)

  virtual ahb_if vif;
  uvm_analysis_port #(ahb_item) ap;             // broadcast channel

  function new(string name, uvm_component parent);
    super.new(name, parent);
    ap = new("ap", this);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual ahb_if)::get(this, "", "vif", vif)) `uvm_fatal("NOVIF", "no interface")
  endfunction

  // A transfer has two phases: the address is seen first, the data one or more cycles later.
  // So the item is held in `pending` and only sent when the data phase ends (HREADY high).
  task run_phase(uvm_phase phase);
    ahb_item pending;
    pending = null;
    forever begin
      @(vif.mon_cb);
      if (vif.mon_cb.HRESETn !== 1'b1) begin
        pending = null;                         // reset: drop the unfinished transfer (reset tests come later)
        continue;
      end
      if (pending != null && vif.mon_cb.HREADY === 1'b1) begin   // data phase ends on this edge
        pending.hwdata = vif.mon_cb.HWDATA;
        pending.hrdata = vif.mon_cb.HRDATA;
        pending.error  = vif.mon_cb.HRESP;
        ap.write(pending);                      // send to everyone who listens
        pending = null;
      end
      if (vif.mon_cb.HREADY === 1'b1 && vif.mon_cb.HSEL === 1'b1 && vif.mon_cb.HTRANS[1] === 1'b1) begin
        pending = ahb_item::type_id::create("item");   // address phase accepted on this edge
        pending.trans  = vif.mon_cb.HTRANS;
        pending.haddr  = vif.mon_cb.HADDR;
        pending.hwrite = vif.mon_cb.HWRITE;
        pending.hsize  = vif.mon_cb.HSIZE;
      end
    end
  endtask
endclass
