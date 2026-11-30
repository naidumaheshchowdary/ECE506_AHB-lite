// tb_smoke.sv
// Plain SystemVerilog smoke testbench (not UVM). It drives AHB-Lite transfers with
// the address phase overlapping the previous data phase, models the registers, and
// checks every response. Use it to check the RTL before the UVM environment exists.
`timescale 1ns/1ps
module tb_smoke;
  localparam int MAXT = 64;

  logic        HCLK = 1'b0;
  logic        HRESETn;
  logic        HSEL;
  logic [31:0] HADDR;
  logic [1:0]  HTRANS;
  logic        HWRITE;
  logic [2:0]  HSIZE, HBURST;
  logic [31:0] HWDATA;
  logic        ext_ready;        // 0 models another slave holding the bus
  logic [1:0]  cfg_wait;
  wire  [31:0] HRDATA;
  wire         HREADYOUT, HRESP;
  wire         HREADY = HREADYOUT & ext_ready;

  ahb_lite_slave dut (
    .HCLK(HCLK), .HRESETn(HRESETn), .HSEL(HSEL), .HADDR(HADDR), .HTRANS(HTRANS),
    .HWRITE(HWRITE), .HSIZE(HSIZE), .HBURST(HBURST), .HWDATA(HWDATA), .HREADY(HREADY),
    .cfg_wait(cfg_wait), .HRDATA(HRDATA), .HREADYOUT(HREADYOUT), .HRESP(HRESP)
  );

  always #5 HCLK = ~HCLK;

  // transfer list
  logic [1:0]  t_trans [MAXT];
  logic [31:0] t_addr  [MAXT];
  logic        t_wr    [MAXT];
  logic [2:0]  t_size  [MAXT];
  logic [2:0]  t_burst [MAXT];
  logic [31:0] t_wdata [MAXT];
  logic        t_sel   [MAXT];
  integer      nt;

  // reference model
  logic [31:0] m_reg [4];
  integer errors = 0;
  integer checks = 0;

  localparam [1:0] IDLE = 2'b00, BUSY = 2'b01, NONSEQ = 2'b10, SEQ = 2'b11;
  localparam [2:0] BYTE = 3'b000, HALF = 3'b001, WORD = 3'b010;

  task automatic fail(input string msg);
    begin
      errors = errors + 1;
      $display("[%0t] FAIL: %s", $time, msg);
    end
  endtask

  task automatic check(input bit cond, input string msg);
    begin
      checks = checks + 1;
      if (!cond) fail(msg);
    end
  endtask

  task automatic add(input [1:0] tr, input [31:0] a, input wr, input [2:0] sz,
                     input [31:0] wd, input sel = 1'b1, input [2:0] bst = 3'b000);
    begin
      t_trans[nt] = tr;  t_addr[nt] = a;  t_wr[nt] = wr;  t_size[nt] = sz;
      t_wdata[nt] = wd;  t_sel[nt] = sel; t_burst[nt] = bst;
      nt = nt + 1;
    end
  endtask

  function automatic bit is_legal(input integer k);
    return t_sel[k] && t_trans[k][1] && (t_size[k] == WORD) && (t_addr[k][31:4] == 28'h0);
  endfunction
  function automatic bit is_err(input integer k);
    return t_sel[k] && t_trans[k][1] && !is_legal(k);
  endfunction

  // run the transfer list once with the given wait-state setting
  task automatic run(input [1:0] w);
    integer a, d, cyc;
    logic [31:0] exp_rd;
    begin
      cfg_wait = w;
      a = 0; d = -1; cyc = 0;
      while (a < nt || d >= 0) begin
        // address phase of transfer a, data phase of transfer d
        if (a < nt) begin
          HSEL = t_sel[a]; HTRANS = t_trans[a]; HADDR = t_addr[a];
          HWRITE = t_wr[a]; HSIZE = t_size[a]; HBURST = t_burst[a];
        end else begin
          HSEL = 1'b0; HTRANS = IDLE; HADDR = 32'h0; HWRITE = 1'b0; HSIZE = WORD; HBURST = 3'b000;
        end
        HWDATA = (d >= 0 && t_wr[d]) ? t_wdata[d] : 32'hDEAD_BEEF;

        @(posedge HCLK);
        if (d >= 0) begin
          cyc = cyc + 1;
          if (HREADY) begin
            // data phase completes
            if (is_legal(d)) begin
              check(!HRESP, "legal transfer returned ERROR");
              check(cyc == w + 1, $sformatf("legal transfer took %0d cycles, expected %0d", cyc, w + 1));
              if (t_wr[d]) m_reg[t_addr[d][3:2]] = t_wdata[d];
              else begin
                exp_rd = m_reg[t_addr[d][3:2]];
                check(HRDATA === exp_rd, $sformatf("read of 0x%0h returned 0x%0h, expected 0x%0h",
                                                   t_addr[d], HRDATA, exp_rd));
              end
            end else if (is_err(d)) begin
              check(HRESP, "illegal transfer did not return ERROR");
              check(cyc == 2, $sformatf("ERROR lasted %0d cycles, expected 2", cyc));
            end else begin
              check(!HRESP, "IDLE/BUSY/unselected returned ERROR");
              check(cyc == 1, "IDLE/BUSY/unselected inserted a wait state");
            end
          end else begin
            // data phase continues
            if (is_legal(d)) check(!HRESP, "HRESP high during a wait state");
            else if (is_err(d)) check(HRESP && cyc == 1, "first ERROR cycle wrong");
            else fail("IDLE/BUSY/unselected stalled the bus");
          end
        end else begin
          check(HREADYOUT && !HRESP, "idle slave stalled or returned ERROR");
        end
        if (HREADY) begin
          if (a < nt) begin d = a; a = a + 1; end else d = -1;
          cyc = 0;
        end
        #1;
      end
    end
  endtask

  task automatic compare_regs(input string tag);
    integer i;
    begin
      for (i = 0; i < 4; i++)
        check(dut.regs[i] === m_reg[i], $sformatf("%s: register %0d is 0x%0h, model 0x%0h", tag, i, dut.regs[i], m_reg[i]));
    end
  endtask

  // the scenario list, run once for each wait-state setting
  task automatic build_list;
    begin
      nt = 0;
      // reset values
      add(NONSEQ, 32'h0, 0, WORD, 0); add(NONSEQ, 32'h4, 0, WORD, 0);
      add(NONSEQ, 32'h8, 0, WORD, 0); add(NONSEQ, 32'hC, 0, WORD, 0);
      // writes then reads, back to back
      add(NONSEQ, 32'h0, 1, WORD, 32'h1111_1111); add(NONSEQ, 32'h4, 1, WORD, 32'h2222_2222);
      add(NONSEQ, 32'h8, 1, WORD, 32'h3333_3333); add(NONSEQ, 32'hC, 1, WORD, 32'h4444_4444);
      add(NONSEQ, 32'h0, 0, WORD, 0); add(NONSEQ, 32'h4, 0, WORD, 0);
      add(NONSEQ, 32'h8, 0, WORD, 0); add(NONSEQ, 32'hC, 0, WORD, 0);
      // read right after write to the same register
      add(NONSEQ, 32'h4, 1, WORD, 32'hA5A5_5A5A); add(NONSEQ, 32'h4, 0, WORD, 0);
      // INCR4 from 0x0, write then read
      add(NONSEQ, 32'h0, 1, WORD, 32'h0000_0A00, 1, 3'b011); add(SEQ, 32'h4, 1, WORD, 32'h0000_0A01, 1, 3'b011);
      add(SEQ, 32'h8, 1, WORD, 32'h0000_0A02, 1, 3'b011);     add(SEQ, 32'hC, 1, WORD, 32'h0000_0A03, 1, 3'b011);
      add(NONSEQ, 32'h0, 0, WORD, 0, 1, 3'b011); add(SEQ, 32'h4, 0, WORD, 0, 1, 3'b011);
      add(SEQ, 32'h8, 0, WORD, 0, 1, 3'b011);     add(SEQ, 32'hC, 0, WORD, 0, 1, 3'b011);
      // INCR4 from 0x8: two beats inside, two outside the window
      add(NONSEQ, 32'h8, 1, WORD, 32'h0000_0B08, 1, 3'b011); add(SEQ, 32'hC, 1, WORD, 32'h0000_0B0C, 1, 3'b011);
      add(SEQ, 32'h10, 1, WORD, 32'h0000_0B10, 1, 3'b011);   add(SEQ, 32'h14, 1, WORD, 32'h0000_0B14, 1, 3'b011);
      // illegal address, then a legal transfer right after the ERROR
      add(NONSEQ, 32'h40, 1, WORD, 32'hBAD0_0001); add(NONSEQ, 32'h40, 0, WORD, 0);
      add(NONSEQ, 32'h8, 0, WORD, 0);
      // addresses that differ from the window only in higher bits
      add(NONSEQ, 32'h0000_0100, 1, WORD, 32'hBAD0_0007); add(NONSEQ, 32'h0000_1000, 1, WORD, 32'hBAD0_0008);
      add(NONSEQ, 32'h8000_0000, 1, WORD, 32'hBAD0_0009); add(NONSEQ, 32'h8000_0004, 0, WORD, 0);
      add(NONSEQ, 32'h4, 0, WORD, 0);
      // non-word sizes
      add(NONSEQ, 32'h8, 1, HALF, 32'hBAD0_0002); add(NONSEQ, 32'h8, 0, BYTE, 0);
      add(NONSEQ, 32'h8, 0, WORD, 0);
      // IDLE and BUSY carrying a write to the window
      add(IDLE, 32'hC, 1, WORD, 32'hBAD0_0003); add(BUSY, 32'hC, 1, WORD, 32'hBAD0_0004);
      add(NONSEQ, 32'hC, 0, WORD, 0);
      // HSEL low
      add(NONSEQ, 32'h0, 1, WORD, 32'hBAD0_0005, 1'b0); add(NONSEQ, 32'h0, 0, WORD, 0);
    end
  endtask

  // HREADY held low by another slave while this slave sees an address phase
  task automatic stall_test;
    begin
      cfg_wait = 2'd0;
      ext_ready = 1'b0;
      HSEL = 1; HTRANS = NONSEQ; HADDR = 32'h4; HWRITE = 1; HSIZE = WORD; HBURST = 3'b000; HWDATA = 32'hBAD0_0006;
      repeat (3) begin
        @(posedge HCLK);
        check(dut.regs[1] === m_reg[1], "register changed while HREADY was low");
        #1;
      end
      ext_ready = 1'b1;                 // address phase is accepted at the next edge
      @(posedge HCLK); #1;
      HSEL = 0; HTRANS = IDLE; HWDATA = 32'hC0FF_EE01;   // data phase of the write
      @(posedge HCLK); #1;              // write completes here
      m_reg[1] = 32'hC0FF_EE01;
      compare_regs("after stall test");
    end
  endtask

  integer w;
  initial begin
    HRESETn = 1'b0; ext_ready = 1'b1; cfg_wait = 2'd0;
    HSEL = 0; HADDR = 0; HTRANS = IDLE; HWRITE = 0; HSIZE = WORD; HBURST = 0; HWDATA = 0;
    repeat (3) @(posedge HCLK);
    #1 HRESETn = 1'b1;
    @(posedge HCLK); #1;
    for (int i = 0; i < 4; i++) m_reg[i] = 32'h0;
    build_list();
    for (w = 0; w < 4; w++) begin
      run(w[1:0]);
      compare_regs($sformatf("end of run, %0d wait states", w));
    end
    stall_test();
    // reset in the middle: registers return to zero
    HRESETn = 1'b0; #2; check(dut.regs === '0, "registers not zero in reset"); #3;
    @(posedge HCLK); #1 HRESETn = 1'b1;
    for (int i = 0; i < 4; i++) m_reg[i] = 32'h0;
    @(posedge HCLK); #1;
    nt = 0; add(NONSEQ, 32'h0, 0, WORD, 0); add(NONSEQ, 32'hC, 0, WORD, 0);
    run(2'd1);
    $display("tb_smoke: %0d checks, %0d errors", checks, errors);
    if (errors == 0) $display("PASS"); else $display("FAIL");
    $finish;
  end

  initial begin
    #2000000;
    $display("TIMEOUT");
    $finish;
  end
endmodule

