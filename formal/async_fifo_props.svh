// Both clocks are free: every edge order and frequency ratio is explored.
(* gclk *) reg f_gclk;
reg f_past = 1'b0;
always @(posedge f_gclk) f_past <= 1'b1;
always @(*) if (!f_past) assume (!wrst_n && !rrst_n);
always @(posedge f_gclk) if (f_past) begin       // each reset releases once, independently
  if ($past(wrst_n)) assume (wrst_n);
  if ($past(rrst_n)) assume (rrst_n);
end
always @(posedge f_gclk) if (f_past) begin       // synchronous inputs
  if (!$rose(wclk)) assume ($stable({winc, wdata}));
  if (!$rose(rclk)) assume ($stable(rinc));
end

function automatic [AW:0] g2b(input [AW:0] g);
  integer k;
  begin
    g2b[AW] = g[AW];
    for (k = AW - 1; k >= 0; k = k - 1) g2b[k] = g2b[k+1] ^ g[k];
  end
endfunction

wire [AW:0] f_r1 = g2b(w1_rgray), f_r2 = g2b(w2_rgray);
wire [AW:0] f_w1 = g2b(r1_wgray), f_w2 = g2b(r2_wgray);
wire [AW:0] f_level = wbin - rbin;
localparam [AW:0] F_DEPTH = (1 << AW);

(* anyconst *) reg [AW:0] f_ptr;
reg [W-1:0] f_word;
wire [AW:0] f_dist = f_ptr - rbin;
always @(posedge wclk) if (winc && !wfull && wbin == f_ptr) f_word <= wdata;

always @(posedge f_gclk) if (f_past) begin
  a_wgray: assert (wgray == (wbin ^ (wbin >> 1)));
  a_rgray: assert (rgray == (rbin ^ (rbin >> 1)));
  // what may cross domains changes by at most one bit at a time
  a_wgray_1bit: assert ($onehot0(wgray ^ $past(wgray)));
  a_rgray_1bit: assert ($onehot0(rgray ^ $past(rgray)));
  // stale pointers lag, they never lead: r2 <= r1 <= rbin <= w2 <= w1 <= wbin <= r2 + depth
  a_level:  assert (f_level <= F_DEPTH);
  a_rlag:   assert (f_level <= wbin - f_r1 && wbin - f_r1 <= wbin - f_r2 && wbin - f_r2 <= F_DEPTH);
  a_wlag:   assert (f_w2 - rbin <= f_w1 - rbin && f_w1 - rbin <= f_level);
  a_nfull:  assert (wfull  || !wrst_n || wbin - f_r2 < F_DEPTH);
  a_nempty: assert (rempty || f_w2 != rbin);
  if (f_dist < f_level)          a_mem:  assert (mem[f_ptr[AW-1:0]] == f_word);
  if (!rempty && rbin == f_ptr)  a_data: assert (rdata == f_word);
  c_full:  cover (wfull);
  c_drain: cover (rempty && rbin == 3);
end
