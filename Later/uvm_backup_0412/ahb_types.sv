// ahb_types.sv
// Types and small helper functions shared by the whole testbench (included inside ahb_pkg).
// ECE 506 project, Mahesh Naidu. Developed with AI assistance (Claude); reviewed and run by Mahesh Naidu.
//
// Rules come from the design spec (sections 4 and 5) and the Arm AHB-Lite spec IHI 0033A
// (burst encoding Table 3-3, wrapping and 1KB rules in Sec. 3.5).

// Base address of the slave window. Must match the DUT parameter (tb_top uses the same value).
// Override from the compile line with +define+AHB_BASE_ADDR=32'h0000_0100
`ifndef AHB_BASE_ADDR
  `define AHB_BASE_ADDR 32'h0000_0000
`endif
parameter logic [31:0] BASE_ADDR = `AHB_BASE_ADDR;

// HTRANS, Table 3-1 of IHI 0033A
typedef enum logic [1:0] {
  HT_IDLE   = 2'b00,
  HT_BUSY   = 2'b01,
  HT_NONSEQ = 2'b10,
  HT_SEQ    = 2'b11
} htrans_e;

// HBURST, Table 3-3 of IHI 0033A
typedef enum logic [2:0] {
  HB_SINGLE = 3'b000,
  HB_INCR   = 3'b001,
  HB_WRAP4  = 3'b010,
  HB_INCR4  = 3'b011,
  HB_WRAP8  = 3'b100,
  HB_INCR8  = 3'b101,
  HB_WRAP16 = 3'b110,
  HB_INCR16 = 3'b111
} hburst_e;

// HSIZE, Table 3-2 of IHI 0033A (only sizes up to the 32-bit bus width are used)
localparam logic [2:0] SZ_BYTE = 3'b000;
localparam logic [2:0] SZ_HALF = 3'b001;
localparam logic [2:0] SZ_WORD = 3'b010;

// where a reset hits the bus (used by the reset controller)
typedef enum { RST_IMMEDIATE, RST_ADDR_PHASE, RST_DATA_FIRST, RST_WAIT, RST_ERR1, RST_ERR2 } rst_when_e;

// what the bus was doing when a reset was seen (reported by the monitor, used for coverage)
typedef enum { RP_IDLE, RP_ADDR, RP_DATA_RD, RP_DATA_WR, RP_WAIT_RD, RP_WAIT_WR, RP_ERR1, RP_ERR2 } rst_phase_e;

// address class of a transfer
typedef enum { R_REG0, R_REG1, R_REG2, R_REG3, R_NEAR, R_FAR } region_e;

// ---------------------------------------------------------------------------------------------
// address and burst helpers
// ---------------------------------------------------------------------------------------------

// Spec rule R4: inside the 16-byte window
function automatic bit in_window(bit [31:0] a);
  return (a[31:4] == BASE_ADDR[31:4]);
endfunction

// Spec rule R4: a legal access is a word access inside the window
function automatic bit is_legal(bit [31:0] a, bit [2:0] sz);
  return in_window(a) && (sz == SZ_WORD);
endfunction

// address class: the four registers, "near" (same 1KB block but outside the window), "far" (other 1KB block)
function automatic region_e region_of(bit [31:0] a);
  if (in_window(a)) begin
    case (a[3:2])
      2'd0:    return R_REG0;
      2'd1:    return R_REG1;
      2'd2:    return R_REG2;
      default: return R_REG3;
    endcase
  end
  if (a[31:10] == BASE_ADDR[31:10]) return R_NEAR;
  return R_FAR;
endfunction

// number of beats of a fixed-length burst (INCR has no fixed length: 0)
function automatic int unsigned burst_beats(hburst_e b);
  case (b)
    HB_SINGLE:             return 1;
    HB_INCR:               return 0;
    HB_WRAP4, HB_INCR4:    return 4;
    HB_WRAP8, HB_INCR8:    return 8;
    default:               return 16;
  endcase
endfunction

function automatic bit is_wrap(hburst_e b);
  return (b == HB_WRAP4) || (b == HB_WRAP8) || (b == HB_WRAP16);
endfunction

// address of the next beat (IHI 0033A Sec. 3.5: wrapping bursts wrap at beats x size bytes)
function automatic bit [31:0] next_beat_addr(bit [31:0] a, hburst_e b, bit [2:0] sz);
  bit [31:0] bytes;
  bit [31:0] span;
  bytes = 32'd1 << sz;
  if (is_wrap(b)) begin
    span = burst_beats(b) * bytes;
    return (a & ~(span - 32'd1)) | ((a + bytes) & (span - 32'd1));
  end
  return a + bytes;
endfunction

// 1KB rule (IHI 0033A Sec. 3.5): an incrementing burst must not cross a 1KB boundary
function automatic bit crosses_1kb(bit [31:0] a, int unsigned beats, bit [2:0] sz);
  int unsigned start_off;
  start_off = a[9:0];
  return ((start_off + beats * (1 << sz)) > 1024);
endfunction
