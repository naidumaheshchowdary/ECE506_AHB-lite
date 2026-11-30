// ahb_item: one AHB-Lite transfer (or one bus cycle the slave must ignore).
// Stimulus fields (rand) are filled by a sequence. Result fields are filled by the monitor.
class ahb_item extends uvm_sequence_item;
  `uvm_object_utils(ahb_item)

  // ---- stimulus ----
  rand bit [1:0]  trans;        // 00 IDLE, 01 BUSY, 10 NONSEQ (SEQ is not used: single transfers only)
  rand bit        hsel;         // 0 = the transfer is meant for another slave
  rand bit [31:0] haddr;
  rand bit        hwrite;
  rand bit [2:0]  hsize;        // 000 byte, 001 halfword, 010 word
  rand bit [31:0] hwdata;
  rand bit [1:0]  cfg_wait;     // wait states the DUT inserts for a legal transfer (test input, not an AHB signal)
  rand bit [1:0]  ext_wait;     // wait states another slave adds when this transfer is for it (hsel = 0)

  // knobs that only steer the address constraint (not sent on the bus)
  rand bit        in_win;       // 1 = address inside the 16-byte register window
  rand bit        near;         // when outside: 1 = same 1KB block as the window, 0 = far away

  // ---- results, filled by the monitor ----
  bit [31:0]      hrdata;
  bit             error;
  int unsigned    wait_cycles;  // data-phase cycles with HREADY low
  int unsigned    hresp_cycles; // data-phase cycles with HRESP high
  bit             b2b;          // address was accepted while the previous transfer was still in its data phase
  bit             is_ignored;   // a bus cycle the slave must ignore (IDLE or BUSY with HSEL, or HSEL low)
  bit             is_reset;     // marker item: the monitor saw reset asserted
  bit             rst_in_dp;    // (reset marker) a transfer was in its data phase when reset hit
  bit             rst_wr;       // (reset marker) ... and it was a write

  // ---- constraints (used when a sequence calls randomize(); directed sequences set fields by hand) ----
  constraint c_trans { trans dist { 2'b10 := 85, 2'b00 := 8, 2'b01 := 7 }; }
  constraint c_hsel  { hsel  dist { 1'b1  := 90, 1'b0  := 10 }; }
  constraint c_ext   { if (hsel == 1'b0) ext_wait dist { 2'd0 := 40, 2'd1 := 20, 2'd2 := 20, 2'd3 := 20 };
                       else ext_wait == 2'd0; }
  constraint c_size  { hsize dist { 3'b010 := 70, 3'b001 := 12, 3'b000 := 12, [3'b011:3'b111] :/ 6 }; }
  constraint c_region { in_win dist { 1'b1 := 75, 1'b0 := 25 };
                        near   dist { 1'b1 := 60, 1'b0 := 40 }; }
  constraint c_addr {
    haddr[1:0] dist { 2'b00 := 90, [2'b01:2'b11] :/ 10 };   // the DUT ignores bits [1:0]
    if (in_win) {
      haddr[31:4] == BASE_ADDR[31:4];
    } else {
      haddr[31:4] != BASE_ADDR[31:4];
      if (near) haddr[31:10] == BASE_ADDR[31:10];
      else      haddr[31:10] != BASE_ADDR[31:10];
    }
  }

  function new(string name = "ahb_item");
    super.new(name);
    hsel = 1'b1;
  endfunction

  function string convert2string();
    return $sformatf("trans=%0b hsel=%0b %s addr=%08h size=%0d wdata=%08h cfg_wait=%0d | rdata=%08h err=%0b waits=%0d hresp_cycles=%0d b2b=%0b",
                     trans, hsel, hwrite ? "WR" : "RD", haddr, hsize, hwdata, cfg_wait, hrdata, error, wait_cycles, hresp_cycles, b2b);
  endfunction
endclass
