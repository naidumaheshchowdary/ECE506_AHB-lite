class ahb_agent extends uvm_agent;
  `uvm_component_utils(ahb_agent)

  ahb_sequencer sqr;  
  ahb_driver drv;  
  ahb_monitor mon;

  function new(string name, uvm_component parent); 
	super.new(name, parent); 
  endfunction

  function void build_phase(uvm_phase phase);
    sqr = ahb_sequencer::type_id::create("sqr", this);
    drv = ahb_driver   ::type_id::create("drv", this);
    mon = ahb_monitor  ::type_id::create("mon", this);
  endfunction

  function void connect_phase(uvm_phase phase);
    drv.seq_item_port.connect(sqr.seq_item_export);   // driver <-> sequencer
  endfunction
endclass
