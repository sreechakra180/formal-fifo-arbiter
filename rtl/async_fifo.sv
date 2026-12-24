// Dual-clock FIFO: Gray-coded pointers, two-flop synchronizers, registered full and empty
// (the synchronized-pointer style described by Cummings, SNUG 2002).
module async_fifo #(
  parameter int W  = 8,
  parameter int AW = 3
) (
  input  logic         wclk,
  input  logic         wrst_n,
  input  logic         winc,
  input  logic [W-1:0] wdata,
  output logic         wfull,
  input  logic         rclk,
  input  logic         rrst_n,
  input  logic         rinc,
  output logic [W-1:0] rdata,
  output logic         rempty
);
  logic [W-1:0] mem [0:(1<<AW)-1];
  logic [AW:0]  wbin, wgray, wbin_n, wgray_n;
  logic [AW:0]  rbin, rgray, rbin_n, rgray_n;
  (* ASYNC_REG = "TRUE" *) logic [AW:0] w1_rgray, w2_rgray;   // read pointer seen by the write side
  (* ASYNC_REG = "TRUE" *) logic [AW:0] r1_wgray, r2_wgray;   // write pointer seen by the read side

  // write domain
  assign wbin_n  = wbin + {{AW{1'b0}}, winc && !wfull};
  assign wgray_n = wbin_n ^ (wbin_n >> 1);
  always_ff @(posedge wclk or negedge wrst_n)
    if (!wrst_n) begin
      {wbin, wgray, w1_rgray, w2_rgray} <= '0;
      wfull <= 1'b0;
    end else begin
      wbin     <= wbin_n;
      wgray    <= wgray_n;
      w1_rgray <= rgray;
      w2_rgray <= w1_rgray;
      // full: the pointers are exactly 2^AW apart, i.e. the top two Gray bits differ, the rest match
      wfull    <= (wgray_n == {~w2_rgray[AW:AW-1], w2_rgray[AW-2:0]});
    end
  always_ff @(posedge wclk)
    if (winc && !wfull) mem[wbin[AW-1:0]] <= wdata;

  // read domain
  assign rbin_n  = rbin + {{AW{1'b0}}, rinc && !rempty};
  assign rgray_n = rbin_n ^ (rbin_n >> 1);
  assign rdata   = mem[rbin[AW-1:0]];
  always_ff @(posedge rclk or negedge rrst_n)
    if (!rrst_n) begin
      {rbin, rgray, r1_wgray, r2_wgray} <= '0;
      rempty <= 1'b1;
    end else begin
      rbin     <= rbin_n;
      rgray    <= rgray_n;
      r1_wgray <= wgray;
      r2_wgray <= r1_wgray;
      rempty   <= (rgray_n == r2_wgray);
    end

`ifdef FORMAL
  `include "async_fifo_props.svh"
`endif
endmodule
