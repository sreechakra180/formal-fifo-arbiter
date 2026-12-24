// Occupancy never exceeds 2, a stalled output holds still, and order and content are preserved.
reg f_past = 1'b0;
always @(posedge clk) f_past <= 1'b1;
always @(*) if (!f_past) assume (!rst_n);

// AXI-Stream source rule, assumed on the input: a stalled beat must not change.
always @(posedge clk)
  if (f_past && rst_n && $past(rst_n) && $past(s_valid && !s_ready))
    assume (s_valid && $stable({s_last, s_data}));

// Follow one arbitrary beat, number f_n, through the buffer.
(* anyconst *) reg [3:0] f_n;
reg [3:0] f_in, f_out;
reg [W:0] f_beat;
wire [3:0] f_held = f_in - f_out;
wire [3:0] f_pos  = f_n - f_out;     // position of the tracked beat: 0 = output, 1 = skid
always @(posedge clk or negedge rst_n)
  if (!rst_n) begin f_in <= 0; f_out <= 0; end
  else begin
    if (s_valid && s_ready) f_in  <= f_in + 1'b1;
    if (m_valid && m_ready) f_out <= f_out + 1'b1;
  end
always @(posedge clk) if (s_valid && s_ready && f_in == f_n) f_beat <= {s_last, s_data};

always @(posedge clk) if (f_past && rst_n) begin
  a_count: assert (f_held == {3'b0, m_valid} + {3'b0, skid_full});
  a_order: assert (!(skid_full && !m_valid));
  if (f_pos == 0 && m_valid)   a_out:  assert (out  == f_beat);
  if (f_pos == 1 && skid_full) a_skid: assert (skid == f_beat);
  if ($past(rst_n) && $past(m_valid && !m_ready))
    a_stable: assert (m_valid && $stable({m_last, m_data}));
  // bounded liveness: a beat offered to an empty buffer shows up on the next cycle
  if ($past(rst_n) && $past(s_valid && s_ready)) a_latency: assert (m_valid);
  c_full:  cover (skid_full);
  c_burst: cover (f_out == 4'd4 && $past(m_valid && m_ready, 1) && $past(m_valid && m_ready, 2));
end
