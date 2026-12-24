reg f_past = 1'b0;
always @(posedge clk) f_past <= 1'b1;
always @(*) if (!f_past) assume (!rst_n);

// Fairness for an arbitrary requester: it is passed over at most N-1 times while it keeps asking.
(* anyconst *) reg [PW-1:0] f_id;
always @(*) assume (f_id < N);
reg  [PW:0] f_passed;
wire [PW:0] f_dist = (f_id >= ptr) ? f_id - ptr : N + f_id - ptr;   // steps from pointer to f_id
always @(posedge clk or negedge rst_n)
  if (!rst_n)                             f_passed <= 0;
  else if (!req[f_id] || grant[f_id])     f_passed <= (req[f_id] && !accept) ? f_passed : 0;
  else if (accept)                        f_passed <= f_passed + 1'b1;

always @(posedge clk) if (f_past && rst_n) begin
  a_onehot:     assert ($onehot0(grant));
  a_only_req:   assert ((grant & ~req) == 0);
  a_work:       assert ((|req) == (|grant));
  a_ptr:        assert (ptr < N);
  a_progress:   assert (f_passed == 0 || f_passed + f_dist <= N - 1);
  a_fair:       assert (f_passed <= N - 1);
  c_worst_wait: cover (f_passed == N - 1);
end
