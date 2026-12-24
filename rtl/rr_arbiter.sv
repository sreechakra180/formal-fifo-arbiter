// Work-conserving round-robin arbiter. grant is combinational and one-hot; the priority pointer
// moves past the winner only when `accept` says the grant was used.
module rr_arbiter #(
  parameter int N  = 4,
  parameter int PW = $clog2(N)
) (
  input  logic         clk,
  input  logic         rst_n,
  input  logic [N-1:0] req,
  input  logic         accept,
  output logic [N-1:0] grant
);
  logic [PW-1:0] ptr, win;
  logic          found;
  logic [N-1:0]  masked;
  integer i;

  assign masked = req & ({N{1'b1}} << ptr);     // requests at or above the pointer go first

  always_comb begin
    win   = '0;
    found = 1'b0;
    for (i = N - 1; i >= 0; i = i - 1) if (req[i])    begin win = PW'(i); found = 1'b1; end
    for (i = N - 1; i >= 0; i = i - 1) if (masked[i]) win = PW'(i);
    grant = found ? (N'(1) << win) : '0;
  end

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)               ptr <= '0;
    else if (found && accept) ptr <= (win == PW'(N - 1)) ? '0 : win + PW'(1);

`ifdef FORMAL
  `include "arbiter_props.svh"
`endif
endmodule
