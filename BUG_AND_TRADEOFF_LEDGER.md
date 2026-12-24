# Bugs and trade-offs

## Problems hit
1. **cocotb tests never started.** The 2 ms test timeout could not be represented because Icarus defaulted to a 1 s
   time precision. Fixed by passing an explicit `1ns/1ps` timescale to the build.
2. **Induction said `UNKNOWN` for three injected bugs.** At depth 4 the proof fails its induction step but has no real
   trace to show. `UNKNOWN` is not a caught bug, so a depth-20 BMC task was added, and all three now give counterexamples.

The four blocks passed lint, proof and simulation as first written. Because that looked too easy, the injected bugs
were used to check that the proofs are not vacuous.

## Trade-offs
- **Skid buffer cost.** Two payload registers instead of one, in exchange for a registered `ready` and full throughput.
- **Induction depth.** Strong invariants let the async FIFO prove at depth 4 in seconds. Depth-20 BMC takes about 40 s
  and proves less.
- **Registered full/empty.** Both flags are pessimistic by the synchronizer delay: space or data shows up late, never early.
- **Fall-through read.** `rdata` is combinational from memory, which suits flip-flop storage but not a block RAM.
