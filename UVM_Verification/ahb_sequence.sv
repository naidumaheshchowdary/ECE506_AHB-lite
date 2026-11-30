class write_read_seq extends uvm_sequence #(ahb_item);
  `uvm_object_utils(write_read_seq)

  function new(string name = "write_read_seq");
    super.new(name);
  endfunction

  task body();
    ahb_item item;
    for (int i = 0; i < 4; i++) begin             // write register i, then read it back
      item = ahb_item::type_id::create("wr");
      start_item(item);                           // get the sequencer's attention
      item.trans = 2'b10;  item.hsize = 3'b010;  item.hwrite = 1;
      item.haddr = 32'h0 + 4*i;
      item.hwdata = 32'hA5A5_0000 + i;
      item.cfg_wait = i;                          // 0..3 wait states
      finish_item(item);                          // hand it to the driver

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
