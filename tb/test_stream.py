"""Constrained-random cocotb tests. Each scoreboard is a plain Python queue or a behavioural model."""
import os, random
from collections import deque
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import FallingEdge, ReadOnly, RisingEdge, Timer

N = int(os.environ.get("ITEMS", "2000"))
TOP = os.environ["TOP"]
only = lambda name: cocotb.test(skip=TOP != name, timeout_time=2, timeout_unit="ms")


async def reset(clk, *rst):
    for r in rst:
        r.value = 0
    for _ in range(3):
        await FallingEdge(clk)
    for r in rst:
        r.value = 1


async def source(clk, valid, ready, drive, items, p):
    """Valid/ready driver: once valid is up, the beat holds until it is taken."""
    for it in items:
        while random.random() > p():
            valid.value = 0
            await RisingEdge(clk)
        valid.value = 1
        drive(it)
        while True:
            await ReadOnly()
            taken = int(ready.value)
            await RisingEdge(clk)
            if taken:
                break
    valid.value = 0


async def sink(clk, valid, ready, sample, want, p, cov, stop=None):
    """Checks order, content and stability while stalled; stops after len(want) transfers."""
    want, held = deque(want), None
    while want:
        ready.value = int(random.random() < p())
        await ReadOnly()
        if int(valid.value):
            now = sample()
            assert held is None or now == held, "output changed while stalled"
            if int(ready.value):
                exp = want.popleft()
                assert now == exp, f"got {now}, expected {exp}"
                held = None
                cov["xfer"] = cov.get("xfer", 0) + 1
            else:
                held = now
                cov["stall"] = cov.get("stall", 0) + 1
        else:
            assert held is None, "valid dropped before ready"
        await RisingEdge(clk)


def bursty():
    """Probability that drifts between idle, half-rate and full speed, so full and empty both happen."""
    st = {"p": 0.5, "n": 0}
    def p():
        if st["n"] == 0:
            st["p"], st["n"] = random.choice([0.05, 0.5, 1.0]), random.randint(20, 80)
        st["n"] -= 1
        return st["p"]
    return p


@only("axis_skid_buffer")
async def skid_random(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    dut.s_valid.value = 0; dut.m_ready.value = 0
    await reset(dut.clk, dut.rst_n)
    await RisingEdge(dut.clk)
    items = [(random.getrandbits(8), random.getrandbits(1)) for _ in range(N)]
    def drive(it): dut.s_data.value, dut.s_last.value = it
    cov = {}
    cocotb.start_soon(source(dut.clk, dut.s_valid, dut.s_ready, drive, items, bursty()))
    await sink(dut.clk, dut.m_valid, dut.m_ready, lambda: (int(dut.m_data.value), int(dut.m_last.value)),
               items, bursty(), cov)
    assert cov["xfer"] == N and cov["stall"] > N // 20, cov


@only("sync_fifo")
async def sync_fifo_random(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    dut.wr_valid.value = 0; dut.rd_ready.value = 0
    await reset(dut.clk, dut.rst_n)
    await RisingEdge(dut.clk)
    items, cov, seen = [random.getrandbits(8) for _ in range(N)], {}, set()
    async def watch():
        while True:
            await FallingEdge(dut.clk)
            seen.add(int(dut.level.value))
    cocotb.start_soon(watch())
    def drive(it): dut.wr_data.value = it
    cocotb.start_soon(source(dut.clk, dut.wr_valid, dut.wr_ready, drive, items, bursty()))
    await sink(dut.clk, dut.rd_valid, dut.rd_ready, lambda: int(dut.rd_data.value), items, bursty(), cov)
    assert seen == set(range(9)), f"levels reached: {sorted(seen)}"


@only("async_fifo")
@cocotb.parametrize(ratio=[(10, 7), (10, 23), (10, 10), (31, 10)])
async def async_fifo_random(dut, ratio):
    dut.winc.value = 0; dut.rinc.value = 0; dut.wdata.value = 0
    cocotb.start_soon(Clock(dut.wclk, ratio[0], unit="ns", period_high=ratio[0] // 2).start())
    await Timer(3, "ns")                       # phase offset, so equal periods never align
    cocotb.start_soon(Clock(dut.rclk, ratio[1], unit="ns", period_high=ratio[1] // 2).start())
    await reset(dut.wclk, dut.wrst_n, dut.rrst_n)
    await RisingEdge(dut.wclk)
    items = [random.getrandbits(8) for _ in range(N // 2)]
    want, got, cov = deque(), 0, {"full": 0, "empty": 0}

    async def writer():
        p = bursty()
        for it in items:
            while random.random() > p():
                dut.winc.value = 0
                await RisingEdge(dut.wclk)
            dut.winc.value = 1; dut.wdata.value = it   # keeps pushing against full on purpose
            while True:
                await ReadOnly()
                full = int(dut.wfull.value)
                if not full:
                    want.append(it)
                cov["full"] += full
                await RisingEdge(dut.wclk)
                if not full:
                    break
        dut.winc.value = 0
    cocotb.start_soon(writer())
    p = bursty()
    await RisingEdge(dut.rclk)
    while got < len(items):
        dut.rinc.value = int(random.random() < p())
        await ReadOnly()
        if int(dut.rinc.value):
            if int(dut.rempty.value):
                cov["empty"] += 1              # popping an empty FIFO must be harmless
            else:
                assert want, "read a word that was never written"
                exp = want.popleft(); now = int(dut.rdata.value)
                assert now == exp, f"got {now}, expected {exp}"
                got += 1
        await RisingEdge(dut.rclk)
    assert cov["full"] and cov["empty"], cov


@only("rr_arbiter")
async def arbiter_model(dut):
    n = len(dut.req)
    dut.req.value = 0; dut.accept.value = 0
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset(dut.clk, dut.rst_n)
    ptr, passed = 0, [0] * n
    await FallingEdge(dut.clk)
    for _ in range(N):
        req, acc = random.getrandbits(n) | (random.getrandbits(n) & random.getrandbits(n)), random.random() < 0.7
        dut.req.value, dut.accept.value = req, int(acc)
        await Timer(1, "ns")
        order = [(ptr + k) % n for k in range(n)]
        win = next((i for i in order if req >> i & 1), None)
        assert int(dut.grant.value) == (0 if win is None else 1 << win)
        for i in range(n):
            passed[i] = 0 if not req >> i & 1 or i == win else passed[i] + acc
            assert passed[i] < n, "starvation"
        if acc and win is not None:
            ptr = (win + 1) % n
        await FallingEdge(dut.clk)
