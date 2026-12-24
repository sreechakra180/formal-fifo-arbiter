// AXI-Stream register slice with registered valid, data AND ready: full throughput, no
// combinational path from m_ready to s_ready. One output register plus one skid register.
module axis_skid_buffer #(
  parameter int W = 8
) (
  input  logic         clk,
  input  logic         rst_n,
  input  logic         s_valid,
  output logic         s_ready,
  input  logic [W-1:0] s_data,
  input  logic         s_last,
  output logic         m_valid,
  input  logic         m_ready,
  output logic [W-1:0] m_data,
  output logic         m_last
);
  logic [W:0] skid, out;
  logic       skid_full;

  assign s_ready          = !skid_full;
  assign {m_last, m_data} = out;

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      m_valid   <= 1'b0;
      skid_full <= 1'b0;
    end else if (m_ready || !m_valid) begin
      m_valid   <= skid_full || s_valid;
      skid_full <= 1'b0;
    end else if (s_valid && s_ready) begin
      skid_full <= 1'b1;
    end

  always_ff @(posedge clk) begin
    if (m_ready || !m_valid) out  <= skid_full ? skid : {s_last, s_data};
    if (s_ready)             skid <= {s_last, s_data};
  end

`ifdef FORMAL
  `include "skid_props.svh"
`endif
endmodule
