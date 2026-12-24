reg f_past = 1'b0;
always @(posedge clk) f_past <= 1'b1;
always @(*) if (!f_past) assume (!rst_n);

// Follow the word written at an arbitrary pointer value.
(* anyconst *) reg [AW:0] f_ptr;
reg [W-1:0] f_word;
wire [AW:0] f_dist = f_ptr - rptr;
wire        f_inside = f_dist < level;
always @(posedge clk) if (wr_valid && wr_ready && wptr == f_ptr) f_word <= wr_data;

always @(posedge clk) if (f_past && rst_n) begin
  a_no_overflow: assert (level <= (1 << AW));
  a_full:        assert (wr_ready == (level != (1 << AW)));
  a_empty:       assert (rd_valid == (level != 0));
  if (f_inside)                  a_mem:  assert (mem[f_ptr[AW-1:0]] == f_word);
  if (rd_valid && rptr == f_ptr) a_data: assert (rd_data == f_word);
  if ($past(rst_n) && $past(rd_valid && !rd_ready)) a_stable: assert (rd_valid && $stable(rd_data));
  c_full:  cover (!wr_ready);
  c_drain: cover (level == 0 && wptr == (1 << AW));
end
