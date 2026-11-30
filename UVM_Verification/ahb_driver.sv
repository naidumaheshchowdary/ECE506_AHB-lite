// ahb_driver: plays the AHB-Lite master. Pipelined: the address of the next transfer is driven in the
// same cycle in which the data of the current transfer is on the bus.
//
//   ap_item = the item whose ADDRESS is on the bus now      (accepted on the next edge with HREADY high)
//   dp_item = the item whose DATA phase is running now      (ends on the next edge with HREADY high)
//
// Pins change only on edges where HREADY is high. While HREADY is low everything stays put.
// HREADY is low either because this slave inserts wait states, or because the transfer in its data phase
// belongs to another slave (hsel = 0) that stretches it: then ext_ready is driven low for ext_wait cycles.
class ahb_driver extends uvm_driver #(ahb_item);
  `uvm_component_utils(ahb_driver)

  virtual ahb_if vif;
  int unsigned n_driven, n_ext_stalls;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual ahb_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "no interface")
  endfunction

  task run_phase(uvm_phase phase);
    ahb_item ap_item, dp_item, nxt;
    int unsigned ext_left;
    ap_item  = null;
    dp_item  = null;
    ext_left = 0;
    forever begin
      @(vif.drv_cb);
      if (vif.drv_cb.HRESETn !== 1'b1) begin          // in reset: nothing in flight any more, take no new item
        idle_bus();
        vif.drv_cb.ext_ready <= 1'b1;
        ext_left = 0;
        ap_item  = null;
        dp_item  = null;
        continue;
      end
      if (vif.drv_cb.HREADY === 1'b1) begin           // the address on the bus is accepted, the old data phase ends
        dp_item = ap_item;
        if (dp_item != null) vif.drv_cb.HWDATA <= dp_item.hwdata;
        if (dp_item != null && !dp_item.hsel && dp_item.trans[1] && dp_item.ext_wait > 0) begin
          ext_left = dp_item.ext_wait;                // another slave stretches its data phase
          vif.drv_cb.ext_ready <= 1'b0;
          n_ext_stalls++;
        end
        nxt = null;
        seq_item_port.try_next_item(nxt);             // returns null when no sequence has an item ready
        if (nxt != null) begin
          drive_addr(nxt);
          ap_item = nxt;
          n_driven++;
          seq_item_port.item_done();
        end else begin
          idle_bus();
          ap_item = null;
        end
      end else if (ext_left > 0) begin                // HREADY is low because of the other slave
        ext_left--;
        if (ext_left == 0) vif.drv_cb.ext_ready <= 1'b1;
      end
    end
  endtask

  task drive_addr(ahb_item t);
    vif.drv_cb.HSEL     <= t.hsel;
    vif.drv_cb.HADDR    <= t.haddr;
    vif.drv_cb.HTRANS   <= t.trans;
    vif.drv_cb.HWRITE   <= t.hwrite;
    vif.drv_cb.HSIZE    <= t.hsize;
    vif.drv_cb.HBURST   <= 3'b000;
    vif.drv_cb.cfg_wait <= t.cfg_wait;
  endtask

  task idle_bus();
    vif.drv_cb.HSEL   <= 1'b0;
    vif.drv_cb.HTRANS <= 2'b00;
  endtask

  function void report_phase(uvm_phase phase);
    `uvm_info("DRV", $sformatf("items driven %0d, other-slave stalls %0d", n_driven, n_ext_stalls), UVM_LOW)
  endfunction
endclass
