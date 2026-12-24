# Formally verified stream building blocks: research and plan

## Problem
FIFOs, skid buffers and arbiters sit on almost every on-chip path. Their bugs are corner cases (full and empty at
once, stall on the last beat) that random simulation can miss and that are very expensive to find in silicon.

## Background
- Clifford Cummings, "Simulation and Synthesis Techniques for Asynchronous FIFO Design", SNUG 2002: Gray-coded
  pointers with one extra bit, two-flop synchronizers, registered full and empty.
- AXI-Stream handshake rule: once `valid` is high, `valid` and the payload hold until `ready`.
- k-induction: if a property holds for k steps from reset, and k good steps always lead to one more, it holds forever.
  It needs *inductive invariants*, which here relate the stale pointers to the real ones.

## Key relations
- Gray code: `g = b ^ (b >> 1)`; successive values differ in one bit, so a mistimed sample is old or new, never garbage.
- Pointer order used as the invariant: `r2 <= r1 <= rbin <= w2 <= w1 <= wbin <= r2 + DEPTH` (modulo 2^(AW+1)).
- Round-robin bound: `passed_over + distance(pointer, requester) <= N - 1`.

## Blocks
```
s_* --> [skid reg] --> [output reg] --> m_*          rr_arbiter: req --> mask(ptr) --> lowest set bit --> grant
wclk: wbin/wgray --2FF--> rclk        rclk: rbin/rgray --2FF--> wclk        shared memory, 2^AW words
```

## Failure modes
Overflow or underflow, payload changing during a stall, starvation, multi-bit pointer crossings, and metastability,
which none of these tools model.

## Pass/fail criteria
1. Verilator `-Wall` with warnings fatal.
2. SymbiYosys: k-induction proof for all four blocks, BMC to depth 20 on the dual-clock FIFO, all cover points reached.
3. cocotb scoreboards with bursty traffic; the dual-clock FIFO at four clock ratios.
4. Every injected bug that is visible at RTL gets a formal counterexample.
