# Formally verified AXI-Stream skid buffer, FIFOs and arbiter

<!-- demo:start -->
[![Watch the demo of Formally Verified FIFOs and Arbiter](https://sreechakra180.github.io/project-videos/formal-fifo-arbiter/thumb.jpg)](https://sreechakra180.github.io/project-videos/formal-fifo-arbiter/)

**[Watch the video](https://sreechakra180.github.io/project-videos/formal-fifo-arbiter/)** (1:00, AI voice) · [Google Drive](https://drive.google.com/file/d/1US8lS8vYvg5d82-3AhiUAxNj2V3PFL7X/view) · **[MP4 file](https://sreechakra180.github.io/project-videos/formal-fifo-arbiter/video.mp4)**
<!-- demo:end -->

Four small SystemVerilog blocks, each proved with SymbiYosys and tested with constrained-random cocotb:
`axis_skid_buffer`, `sync_fifo`, `async_fifo` (Gray pointers, two-flop synchronizers) and `rr_arbiter`.

## Results
| Check | Result |
|---|---|
| Verilator `-Wall` | clean, 4 blocks |
| k-induction (unbounded) | PASS for all 4 blocks |
| BMC to depth 20, dual-clock FIFO | PASS |
| Cover points (FIFO full, drained, worst-case wait, back-to-back) | all reached |
| cocotb scoreboards | 7 tests, 0 failed; dual-clock FIFO at 4 clock ratios |

### What each method catches
Ten bugs were injected one at a time (`scripts/verify.py mutants`, raw data in [results/mutants.json](results/mutants.json)).

| Injected bug | Formal | Random simulation |
|---|---|---|
| Skid register overwritten while full | caught | caught |
| Skid output not held during a stall | caught | caught |
| **Sync FIFO drops a word only for one data value at one pointer** | **caught** | **missed** |
| Sync FIFO reports full one slot early | caught | caught |
| Async FIFO compares the wrong Gray bits for full | caught | caught |
| Async FIFO writes memory when full | caught | caught |
| Async FIFO deasserts empty late | caught | caught |
| **Async FIFO with a one-flop synchronizer** | **missed** | **missed** |
| Arbiter pointer stays on the winner | caught | caught |
| Arbiter pointer moves without accept | caught | caught |

The one-flop synchronizer row is the lesson: a single-flop synchronizer is logically correct, so RTL tools pass it. Only
structural CDC checks and MTBF analysis find it.

## What is proved
- No overflow, underflow, loss, duplication or reordering: one word at an arbitrary position is followed end to end.
- A stalled output does not change.
- Only one bit of each Gray pointer changes at a time, for every relation between the two clocks.
- A requester that keeps asking is passed over at most N-1 times.

## Reproduce
```
docker build -t ece-hdl docker/hdl
python run_all_checks.py
```

## Limits
- Proof sizes: skid W=4; sync FIFO 4 words x 4 bit; async FIFO 4 words x 2 bit; arbiter N=4. Larger sizes are simulated only.
- The synchronizer model has no metastability or per-bit skew. Real designs also need a max-delay constraint on the
  Gray buses, shorter than one source clock period.
- Reset is released once per domain. Resetting one side of a running FIFO is not supported and not proved.
- Liveness is proved as bounded safety properties, not as unbounded `s_eventually`.

Latest run of every check: [VERIFICATION_REPORT.md](VERIFICATION_REPORT.md).
