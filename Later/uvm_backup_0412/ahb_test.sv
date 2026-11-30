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

// the directed (baseline) set: normal traffic, illegal accesses, cycles that are not transfers
class ahb_directed_test extends ahb_test;
  `uvm_component_utils(ahb_directed_test)
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
  task run_phase(uvm_phase phase);
    write_read_seq s1 = write_read_seq::type_id::create("s1");
    illegal_seq    s2 = illegal_seq   ::type_id::create("s2");
    ignore_seq     s3 = ignore_seq    ::type_id::create("s3");
    phase.raise_objection(this);
    s1.start(env.agent.sqr);
    s2.start(env.agent.sqr);
    s3.start(env.agent.sqr);
    #100;
    phase.drop_objection(this);
  endtask
endclass

// reset between two sequences: the registers must read 0 afterwards
class ahb_reset_test extends ahb_test;
  `uvm_component_utils(ahb_reset_test)
  virtual ahb_if vif;
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual ahb_if)::get(this, "", "vif", vif)) `uvm_fatal("NOVIF", "no interface")
  endfunction
  task run_phase(uvm_phase phase);
    pre_rst_seq  s1 = pre_rst_seq ::type_id::create("s1");
    post_rst_seq s2 = post_rst_seq::type_id::create("s2");
    phase.raise_objection(this);
    s1.start(env.agent.sqr);
    repeat (4) @(posedge vif.HCLK);                 // the driver is pipelined: let the last data phase end
    @(posedge vif.HCLK);  #2 vif.HRESETn = 1'b0;    // reset 2 ns after a clock edge, low for 2 edges
    repeat (2) @(posedge vif.HCLK);
    #2 vif.HRESETn = 1'b1;
    s2.start(env.agent.sqr);
    #100;
    phase.drop_objection(this);
  endtask
endclass

// constrained-random test: same environment, only the stimulus changes
class ahb_random_test extends ahb_test;
  `uvm_component_utils(ahb_random_test)
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
  task run_phase(uvm_phase phase);
    ahb_random_seq s = ahb_random_seq::type_id::create("s");
    int unsigned n;
    if ($value$plusargs("NITEMS=%d", n)) s.n_items = n;
    phase.raise_objection(this);
    s.start(env.agent.sqr);
    #100;
    phase.drop_objection(this);
  endtask
endclass

// random traffic with reset pulses at random points of the traffic (also in the middle of a clock cycle)
class ahb_reset_traffic_test extends ahb_test;
  `uvm_component_utils(ahb_reset_traffic_test)
  virtual ahb_if vif;
  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction
  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    if (!uvm_config_db#(virtual ahb_if)::get(this, "", "vif", vif)) `uvm_fatal("NOVIF", "no interface")
  endfunction
  task run_phase(uvm_phase phase);
    ahb_random_seq s = ahb_random_seq::type_id::create("s");
    int unsigned n, n_resets;
    n_resets = 8;
    if ($value$plusargs("NITEMS=%d", n)) s.n_items = n;
    if ($value$plusargs("NRESETS=%d", n)) n_resets = n;
    phase.raise_objection(this);
    fork
      s.start(env.agent.sqr);
      begin
        repeat (n_resets) begin
          post_rst_seq p;
          repeat ($urandom_range(5, 40)) @(posedge vif.HCLK);
          #($urandom_range(1, 8));                  // anywhere inside the clock cycle
          vif.HRESETn = 1'b0;
          repeat ($urandom_range(1, 3)) @(posedge vif.HCLK);
          #2 vif.HRESETn = 1'b1;
          p = post_rst_seq::type_id::create("p");
          p.start(env.agent.sqr);          // recovery check: read every register back after each reset
        end
      end
    join
    #100;
    phase.drop_objection(this);
  endtask
endclass
