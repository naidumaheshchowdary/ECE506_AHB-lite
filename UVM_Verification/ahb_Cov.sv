class ahb_coverage extends uvm_subscriber #(ahb_item);
  `uvm_component_utils(ahb_coverage)
  ahb_item item;
  covergroup cg;
    cp_dir : coverpoint item.hwrite;
    cp_reg : coverpoint item.haddr[3:2];
    x      : cross cp_dir, cp_reg;
  endgroup

  function new(string name, uvm_component parent);
    super.new(name, parent);
    cg = new();
  endfunction

  function void write(ahb_item t);                  // argument must be called 't' in uvm-1.1d
    if (t.is_reset) return;
    item = t;
    cg.sample();
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("COV", $sformatf("functional coverage of cg: %0.2f %%", cg.get_inst_coverage()), UVM_LOW)
  endfunction
endclass
