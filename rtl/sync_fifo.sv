// Single-clock FIFO, power-of-two depth, first-word fall-through.
module sync_fifo #(
  parameter int W  = 8,
  parameter int AW = 3
) (
  input  logic         clk,
  input  logic         rst_n,
  input  logic         wr_valid,
  output logic         wr_ready,
  input  logic [W-1:0] wr_data,
  output logic         rd_valid,
  input  logic         rd_ready,
  output logic [W-1:0] rd_data,
  output logic [AW:0]  level
);
  logic [W-1:0] mem [0:(1<<AW)-1];
  logic [AW:0]  wptr, rptr;           // one extra bit tells full from empty

  assign level    = wptr - rptr;
  assign wr_ready = !level[AW];
  assign rd_valid = (wptr != rptr);
  assign rd_data  = mem[rptr[AW-1:0]];

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      wptr <= '0;
      rptr <= '0;
    end else begin
      if (wr_valid && wr_ready) wptr <= wptr + 1'b1;
      if (rd_valid && rd_ready) rptr <= rptr + 1'b1;
    end

  always_ff @(posedge clk)
    if (wr_valid && wr_ready) mem[wptr[AW-1:0]] <= wr_data;

`ifdef FORMAL
  `include "sync_fifo_props.svh"
`endif
endmodule
