class ahb_driver extends uvm_driver #(ahb_item);
  `uvm_component_utils(ahb_driver)

  virtual ahb_if vif;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual ahb_if)::get(this, "", "vif", vif))
      `uvm_fatal("NOVIF", "no interface")
  endfunction

  task run_phase(uvm_phase phase);
    #2;                                         // let the interface's initial block finish
    wait (vif.HRESETn === 1'b1);                // do nothing until the first reset is released
    forever begin
      seq_item_port.get_next_item(req);         // ask the sequencer for an item
      drive_one(req);
      seq_item_port.item_done();                // tell the sequence it is finished
    end
  endtask

  // one transfer, one at a time: address phase, then data phase until HREADY is high
  task drive_one(ahb_item t);
    @(vif.drv_cb);                              // address phase: pins change 1 ns after this edge
    vif.drv_cb.HSEL      <= t.hsel;
    vif.drv_cb.HADDR     <= t.haddr;
    vif.drv_cb.HTRANS    <= t.trans;
    vif.drv_cb.HWRITE    <= t.hwrite;
    vif.drv_cb.HSIZE     <= t.hsize;
    vif.drv_cb.HBURST    <= 3'b000;
    vif.drv_cb.cfg_wait  <= t.cfg_wait;
    @(vif.drv_cb);                              // the DUT takes the address on this edge
    vif.drv_cb.HSEL      <= 1'b0;               // data phase: bus goes idle, write data is driven
    vif.drv_cb.HTRANS    <= 2'b00;
    vif.drv_cb.HWDATA    <= t.hwdata;
    do begin
      @(vif.drv_cb);
    end while (vif.drv_cb.HREADY !== 1'b1);     // wait states: HREADY stays low
    t.hrdata = vif.drv_cb.HRDATA;
    t.error  = vif.drv_cb.HRESP;
  endtask
endclass
