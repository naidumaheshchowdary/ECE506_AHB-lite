import uvm_pkg::*;
import ahb_pkg::*;
`include "uvm_macros.svh"
module tb_top;

  localparam int unsigned CLK_PERIOD_NS = 10;     // 100 MHz

  logic clk = 1'b0;
  always #(CLK_PERIOD_NS/2) clk = ~clk;

  ahb_if ahb (.HCLK(clk));

  ahb_lite_slave #(.BASE_ADDR(ahb_pkg::BASE_ADDR)) dut (
    .HCLK      (clk),
    .HRESETn   (ahb.HRESETn),
    .HSEL      (ahb.HSEL),
    .HADDR     (ahb.HADDR),
    .HTRANS    (ahb.HTRANS),
    .HWRITE    (ahb.HWRITE),
    .HSIZE     (ahb.HSIZE),
    .HBURST    (ahb.HBURST),
    .HWDATA    (ahb.HWDATA),
    .HREADY    (ahb.HREADY),
    .cfg_wait  (ahb.cfg_wait),
    .HRDATA    (ahb.HRDATA),
    .HREADYOUT (ahb.HREADYOUT),
    .HRESP     (ahb.HRESP)
  );

  // first reset: low from time zero (set in the interface), released 2 ns after the 5th clock edge
  initial begin
    repeat (5) @(posedge clk);
    #2 ahb.HRESETn = 1'b1;
  end

  // hand the virtual interface to the test and everything below it, then run
  initial begin
    uvm_config_db#(virtual ahb_if)::set(null, "uvm_test_top*", "vif", ahb);
    run_test();
  end

  // optional waveform for tools that read VCD: compile with +define+DUMP_VCD
`ifdef DUMP_VCD
  initial begin
    $dumpfile("tb_top.vcd");
    $dumpvars(0, tb_top);
  end
`endif

endmodule

