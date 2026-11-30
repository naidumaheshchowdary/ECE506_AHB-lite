`timescale 1ns/1ps

interface ahb_if (input logic HCLK);
  logic        HRESETn, HSEL, HWRITE;
  logic [31:0] HADDR, HWDATA, HRDATA;
  logic [1:0]  HTRANS, cfg_wait;
  logic [2:0]  HSIZE, HBURST;
  logic        HREADYOUT, HRESP;

  // single slave: the bus multiplexor just feeds HREADYOUT back as HREADY
  logic        HREADY;
  logic        ext_ready;   // 0 = another slave is stretching its own data phase
  assign HREADY = HREADYOUT & ext_ready;

  // known values from time zero. Reset starts high and falls 1 ns later, so the DUT sees a real falling edge.
  initial begin
    HSEL = 0; HADDR = 0; HTRANS = 0; HWRITE = 0; HSIZE = 0; HBURST = 0; HWDATA = 0; cfg_wait = 0; ext_ready = 1;
    HRESETn = 1'b1;
    #1 HRESETn = 1'b0;
  end

  // the driver changes pins 1 ns after the clock edge
  clocking drv_cb @(posedge HCLK);
    default input #1step output #1;
    output HSEL, HADDR, HTRANS, HWRITE, HSIZE, HBURST, HWDATA, cfg_wait, ext_ready;
    input  HRDATA, HREADY, HRESP, HRESETn;
  endclocking

  // the monitor only reads
  clocking mon_cb @(posedge HCLK);
    default input #1step;
    input HSEL, HADDR, HTRANS, HWRITE, HSIZE, HBURST, HWDATA, HRDATA, HREADY, HRESP, HRESETn, cfg_wait;
  endclocking
endinterface
