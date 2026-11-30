class ahb_item extends uvm_sequence_item;
  `uvm_object_utils(ahb_item)
  rand bit [1:0]  trans;      // (IDLE, BUSY, NONSEQ, SEQ)
  rand bit [31:0] haddr;
  rand bit        hwrite;
  rand bit [2:0]  hsize;
  rand bit [31:0] hwdata;
  rand bit [1:0]  cfg_wait;

  bit             hsel = 1'b1;   // driven by the sequence: 0 = transfer is meant for another slave
  bit [31:0]      hrdata;        // filled in by the monitor
  bit             error;
  int unsigned    wait_cycles;   // data-phase cycles with HREADY low (monitor)
  int unsigned    hresp_cycles;  // data-phase cycles with HRESP high (monitor)
  bit             is_reset;      // marker item: the monitor saw reset asserted

  constraint c_align { haddr[1:0] == 0; hsize inside {[0:2]}; }

  function new(string name = "ahb_item");
    super.new(name);
  endfunction

endclass
