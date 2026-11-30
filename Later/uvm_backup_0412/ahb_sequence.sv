// the original sequence: write each register, read it back, with 0..3 wait states
class write_read_seq extends uvm_sequence #(ahb_item);
  `uvm_object_utils(write_read_seq)
  function new(string name = "write_read_seq");
    super.new(name);
  endfunction
  task body();
    ahb_item item;
    for (int i = 0; i < 4; i++) begin
      item = ahb_item::type_id::create("wr");
      start_item(item);
      item.trans = 2'b10;  item.hsize = 3'b010;  item.hwrite = 1;
      item.haddr = 32'h0 + 4*i;
      item.hwdata = 32'hA5A5_0000 + i;
      item.cfg_wait = i;
      finish_item(item);
      item = ahb_item::type_id::create("rd");
      start_item(item);
      item.trans = 2'b10;  item.hsize = 3'b010;  item.hwrite = 0;
      item.haddr = 32'h0 + 4*i;
      item.hwdata = 0;
      item.cfg_wait = i;
      finish_item(item);
    end
  endtask
endclass

// base class with one helper that sends one transfer, so the sequences below stay short
class ahb_base_seq extends uvm_sequence #(ahb_item);
  `uvm_object_utils(ahb_base_seq)
  function new(string name = "ahb_base_seq");
    super.new(name);
  endfunction

  task xfer(bit [1:0] trans, bit sel, bit [31:0] addr, bit is_wr, bit [2:0] size, bit [31:0] data, bit [1:0] cfgw = 0);
    ahb_item it;
    it = ahb_item::type_id::create("it");
    start_item(it);
    it.trans = trans;  it.hsel = sel;  it.haddr = addr;  it.hwrite = is_wr;
    it.hsize = size;   it.hwdata = data;  it.cfg_wait = cfgw;
    finish_item(it);
  endtask

  task wr_w(bit [31:0] addr, bit [31:0] data, bit [1:0] cfgw = 0);   // legal word write
    xfer(2'b10, 1'b1, addr, 1'b1, 3'b010, data, cfgw);
  endtask
  task rd_w(bit [31:0] addr, bit [1:0] cfgw = 0);                    // legal word read
    xfer(2'b10, 1'b1, addr, 1'b0, 3'b010, 32'h0, cfgw);
  endtask
endclass

// accesses that must get ERROR and must not change anything (bugs 1, 2, 10)
class illegal_seq extends ahb_base_seq;
  `uvm_object_utils(illegal_seq)
  function new(string name = "illegal_seq");
    super.new(name);
  endfunction
  task body();
    wr_w(32'h0, 32'h1111_1111);
    wr_w(32'h4, 32'h2222_2222);
    xfer(2'b10, 1'b1, 32'h10, 1'b0, 3'b010, 32'h0);                // read just outside the window
    xfer(2'b10, 1'b1, 32'h10, 1'b1, 3'b010, 32'hDEAD_0010);        // write just outside the window
    xfer(2'b10, 1'b1, 32'h0,  1'b0, 3'b000, 32'h0);                // byte read inside the window
    xfer(2'b10, 1'b1, 32'h0,  1'b1, 3'b001, 32'hBAD0_BAD0);        // halfword write to register 0
    xfer(2'b10, 1'b1, 32'h4000_0000, 1'b1, 3'b010, 32'hBAD1_BAD1); // far away address
    rd_w(32'h0);                                                   // must still be 1111_1111
    rd_w(32'h4);                                                   // must still be 2222_2222
  endtask
endclass

// cycles that are NOT transfers for this slave and must not change anything (bugs 3, 8)
class ignore_seq extends ahb_base_seq;
  `uvm_object_utils(ignore_seq)
  function new(string name = "ignore_seq");
    super.new(name);
  endfunction
  task body();
    wr_w(32'h0, 32'hAAAA_0000);
    xfer(2'b10, 1'b0, 32'h0, 1'b1, 3'b010, 32'h0BAD_0001);         // HSEL low: the transfer is for another slave
    xfer(2'b01, 1'b1, 32'h0, 1'b1, 3'b010, 32'h0BAD_0002);         // BUSY
    xfer(2'b00, 1'b1, 32'h0, 1'b1, 3'b010, 32'h0BAD_0003);         // IDLE
    rd_w(32'h0);                                                   // must still be AAAA_0000
  endtask
endclass

// reset test, part 1 and part 2 (bug 6)
class pre_rst_seq extends ahb_base_seq;
  `uvm_object_utils(pre_rst_seq)
  function new(string name = "pre_rst_seq");
    super.new(name);
  endfunction
  task body();
    for (int i = 0; i < 4; i++) wr_w(32'h0 + 4*i, 32'hC0DE_0000 + i);
  endtask
endclass

class post_rst_seq extends ahb_base_seq;
  `uvm_object_utils(post_rst_seq)
  function new(string name = "post_rst_seq");
    super.new(name);
  endfunction
  task body();
    for (int i = 0; i < 4; i++) rd_w(32'h0 + 4*i);                 // every register must read 0 after reset
  endtask
endclass

// constrained-random traffic: every item is randomized under the constraints in ahb_item
class ahb_random_seq extends ahb_base_seq;
  `uvm_object_utils(ahb_random_seq)
  int unsigned n_items = 200;                       // how many transfers; the test can change it
  function new(string name = "ahb_random_seq");
    super.new(name);
  endfunction
  task body();
    ahb_item it;
    repeat (n_items) begin
      it = ahb_item::type_id::create("it");
      start_item(it);
      if (!it.randomize()) `uvm_fatal("RAND", "randomize() failed: the constraints cannot be solved")
      finish_item(it);
    end
  endtask
endclass
