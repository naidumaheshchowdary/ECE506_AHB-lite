// ahb_lite_slave_mut.sv: the slave with 10 seeded bugs, chosen with +MUT=<n> (0 = real design). TEST ONLY.
// ECE 506 project, Mahesh Naidu.
module ahb_lite_slave #(
  parameter logic [31:0] BASE_ADDR = 32'h0000_0000
) (
  input  logic        HCLK,
  input  logic        HRESETn,
  input  logic        HSEL,
  input  logic [31:0] HADDR,
  input  logic [1:0]  HTRANS,
  input  logic        HWRITE,
  input  logic [2:0]  HSIZE,
  input  logic [2:0]  HBURST,
  input  logic [31:0] HWDATA,
  input  logic        HREADY,
  input  logic [1:0]  cfg_wait,
  output logic [31:0] HRDATA,
  output logic        HREADYOUT,
  output logic        HRESP
);

  localparam logic [2:0] SIZE_WORD    = 3'b010;

  int mut;
  initial if (!$value$plusargs("MUT=%d", mut)) mut = 0;

  logic [3:0][31:0] regs;

  logic ap_active;
  logic ap_legal;
  assign ap_active = (mut == 3) ? HTRANS[1] :                       // m3: HSEL ignored
                     (mut == 8) ? (HSEL & (HTRANS != 2'b00)) :       // m8: BUSY treated as a transfer
                                  (HSEL & HTRANS[1]);
  assign ap_legal  = ap_active & ((mut == 2) ? 1'b1 : (HSIZE == SIZE_WORD))                       // m2: size not checked
                             & ((mut == 1) ? (HADDR[31:5] == BASE_ADDR[31:5])                    // m1: window decode ignores bit 4
                                           : (HADDR[31:4] == BASE_ADDR[31:4]));

  logic       dp_active;
  logic       dp_legal;
  logic       dp_write;
  logic [1:0] dp_idx;
  logic [1:0] wait_cnt;
  logic       err_second;

  always_comb begin
    HREADYOUT = 1'b1;
    HRESP     = 1'b0;
    HRDATA    = 32'h0000_0000;
    if (dp_active) begin
      if (dp_legal) begin
        HREADYOUT = (wait_cnt == 2'd0);
        if (!dp_write) HRDATA = regs[dp_idx];
      end else begin
        HRESP     = (mut == 7) ? !err_second : 1'b1;           // m7: HRESP only in the first ERROR cycle
        HREADYOUT = (mut == 5) ? 1'b1 : err_second;             // m5: ERROR lasts one cycle
      end
    end
  end

  always_ff @(posedge HCLK or negedge HRESETn) begin
    if (!HRESETn) begin
      if (mut == 6) regs[2:0] <= '0; else regs <= '0;       // m6: reset does not clear register 3
      dp_active  <= 1'b0;
      dp_legal   <= 1'b0;
      dp_write   <= 1'b0;
      dp_idx     <= 2'd0;
      wait_cnt   <= 2'd0;
      err_second <= 1'b0;
    end else if (HREADY) begin
      if (dp_active && (dp_legal || mut == 10) && dp_write)            // m10: a write that gets ERROR still writes
        regs[(mut == 9) ? {dp_idx[0], dp_idx[1]} : dp_idx] <= HWDATA;  // m9: index bits swapped
      dp_active  <= ap_active;
      dp_legal   <= ap_legal;
      dp_write   <= HWRITE;
      dp_idx     <= HADDR[3:2];
      wait_cnt   <= (mut == 4 && cfg_wait != 2'd0) ? cfg_wait - 2'd1 : cfg_wait;   // m4: one wait state too few
      err_second <= 1'b0;
    end else if (dp_active) begin
      if (dp_legal) begin
        if (wait_cnt != 2'd0) wait_cnt <= wait_cnt - 2'd1;
      end else begin
        err_second <= 1'b1;
      end
    end
  end

  logic unused;
  assign unused = &{1'b0, HBURST, HADDR[1:0], HTRANS[0]};

endmodule
