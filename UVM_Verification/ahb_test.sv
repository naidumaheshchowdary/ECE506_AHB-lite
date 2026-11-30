class ahb_test extends uvm_test;
  `uvm_component_utils(ahb_test)
  ahb_env env;

  function new(string name, uvm_component parent); 
	super.new(name, parent); 
  endfunction

  function void build_phase(uvm_phase phase); 
	env = ahb_env::type_id::create("env", this); 
  endfunction

  task run_phase(uvm_phase phase);
    write_read_seq seq = write_read_seq::type_id::create("seq");
    phase.raise_objection(this);        
    seq.start(env.agent.sqr);
    #100;                                           // let the last transfer finish
    phase.drop_objection(this);                      
  endtask
endclass
