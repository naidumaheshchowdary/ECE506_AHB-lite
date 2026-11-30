// ahb_lite_slave_sva.sv
// Assertions A1 to A5 from the proposal (Table 3), each with a cover directive.
// Attached to the slave with bind (see the end of this file). They run in simulation.
// The checker restates the rules from the specification text and from the design
// choices; it does not copy the slave's internal decode.
module ahb_lite_slave_sva #(
  parameter logic [31:0] BASE_ADDR = 32'h0000_0000
) (
  input logic        HCLK,
  input logic        HRESETn,
  input logic        HSEL,
  input logic [31:0] HADDR,
  input logic [1:0]  HTRANS,
  input logic        HWRITE,
  input logic [2:0]  HSIZE,
  input logic        HREADY,
  input logic [1:0]  cfg_wait,
  input logic        HREADYOUT,
  input logic        HRESP,
  input logic [3:0][31:0] regs
);

  // what the checker sees in the address phase
  logic ap_active, ap_legal;
  assign ap_active = HSEL && HTRANS[1];
  assign ap_legal  = ap_active && (HSIZE == 3'b010) && (HADDR[31:4] == BASE_ADDR[31:4]);

  // what was accepted last: the transfer now in its data phase
  logic       dp_idle;      // IDLE, BUSY or not selected (or nothing yet)
  logic       dp_wr_legal;  // legal write
  logic [1:0] dp_idx;
  always_ff @(posedge HCLK or negedge HRESETn) begin
    if (!HRESETn) begin
      dp_idle     <= 1'b1;
      dp_wr_legal <= 1'b0;
      dp_idx      <= 2'd0;
    end else if (HREADY) begin
      dp_idle     <= !ap_active;
      dp_wr_legal <= ap_legal && HWRITE;
      dp_idx      <= HADDR[3:2];
    end
  end

  default clocking cb @(posedge HCLK); endclocking
  default disable iff (!HRESETn);

  // A1: ERROR is a two-cycle response (AHB-Lite spec, Sec. 5.1.3)
  a1_first_then_second: assert property (HRESP && !HREADYOUT |=> HRESP && HREADYOUT);
  a1_second_has_first:  assert property (HRESP && HREADYOUT |-> $past(HRESP && !HREADYOUT));
  c1: cover property (HRESP && !HREADYOUT ##1 HRESP && HREADYOUT);

  // A2: IDLE, BUSY and unselected transfers get OKAY with no wait state (design choice, like Sec. 4.1.1)
  a2_idle_okay: assert property (dp_idle |-> (HREADYOUT && !HRESP));
  c2: cover property (dp_idle && HREADY ##1 dp_idle);

  // A3: a legal transfer sees exactly cfg_wait wait-state cycles
  for (genvar n = 0; n < 4; n++) begin : g_wait
    if (n == 0) begin : g0
      a3: assert property ((HREADY && ap_legal && cfg_wait == 2'd0) |=> (HREADYOUT && !HRESP));
      c3: cover  property ((HREADY && ap_legal && cfg_wait == 2'd0) |=> HREADYOUT);
    end else begin : gn
      a3: assert property ((HREADY && ap_legal && cfg_wait == n) |=>
                           ((!HREADYOUT && !HRESP) [*n] ##1 (HREADYOUT && !HRESP)));
      c3: cover  property ((HREADY && ap_legal && cfg_wait == n) |=> (!HREADYOUT) [*n] ##1 HREADYOUT);
    end
  end

  // A4: a register changes only when a legal write to it completes (HREADY high)
  for (genvar i = 0; i < 4; i++) begin : g_reg
    a4: assert property ((regs[i] != $past(regs[i])) |->
                         $past(HREADY && dp_wr_legal && dp_idx == i));
    c4: cover  property (regs[i] != $past(regs[i]));
  end

  // A5: registers are zero in reset. This check must stay enabled in reset, so it
  // overrides the default disable iff.
  a5_reset_zero: assert property (disable iff (1'b0) !HRESETn |-> (regs == '0));
  c5: cover property (disable iff (1'b0) !HRESETn ##1 HRESETn);

  // A6: a selected NONSEQ/SEQ transfer that is not a word access inside the window must get ERROR
  // (first ERROR cycle: HRESP high, HREADYOUT low, right after the address is accepted)
  a6_illegal_gets_error: assert property ((HREADY && ap_active && !ap_legal) |=> (HRESP && !HREADYOUT));
  c6: cover property ((HREADY && ap_active && !ap_legal) ##1 (HRESP && !HREADYOUT));

endmodule

// bind into every instance of the slave; the register file is visible by name
bind ahb_lite_slave ahb_lite_slave_sva #(.BASE_ADDR(BASE_ADDR)) u_sva (
  .HCLK(HCLK), .HRESETn(HRESETn), .HSEL(HSEL), .HADDR(HADDR), .HTRANS(HTRANS),
  .HWRITE(HWRITE), .HSIZE(HSIZE), .HREADY(HREADY), .cfg_wait(cfg_wait),
  .HREADYOUT(HREADYOUT), .HRESP(HRESP), .regs(regs)
);

