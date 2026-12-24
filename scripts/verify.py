"""Checks, run inside ece-hdl: python3 scripts/verify.py lint|formal|cocotb|mutants"""
import json, os, pathlib, re, shutil, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

ROOT = pathlib.Path(__file__).resolve().parents[1]
TOPS = ["axis_skid_buffer", "sync_fifo", "async_fifo", "rr_arbiter"]
TASK = dict(zip(TOPS, ["skid", "sync", "async", "arb"]))
sys.path.insert(0, str(ROOT / "tb"))


def save(name, data):
    (ROOT / "results").mkdir(exist_ok=True)
    (ROOT / "results" / f"{name}.json").write_text(json.dumps(data, indent=2) + "\n")
    print(json.dumps(data))


def formal(root, task):
    """Runs one SBY task on the RTL under `root`; returns PASS, FAIL, TIMEOUT or ERROR."""
    d = root / f"build/f_{task}"
    d.parent.mkdir(exist_ok=True)
    try:
        subprocess.run(["sby", "-f", "-d", str(d), "formal/suite.sby", task], cwd=root,
                       capture_output=True, timeout=120)
    except subprocess.TimeoutExpired:
        return "TIMEOUT"
    f = d / "status"
    return f.read_text().split()[0] if f.exists() else "ERROR"


def simulate(root, top, seed=1, items=2000):
    """Returns (tests run, tests failed) from cocotb's own results file."""
    from cocotb_tools.runner import get_runner
    d = root / f"build/sim_{top}"
    shutil.rmtree(d, ignore_errors=True)
    r = get_runner("icarus")
    r.build(sources=[root / f"rtl/{top}.sv"], hdl_toplevel=top, build_dir=d, build_args=["-g2012"], timescale=("1ns", "1ps"),
            always=True, log_file=d.parent / f"{top}_build.log")
    x = r.test(test_module="test_stream", hdl_toplevel=top, build_dir=d, seed=seed,
               extra_env={"TOP": top, "ITEMS": str(items), "PYTHONPATH": str(ROOT / "tb")},
               log_file=d.parent / f"{top}_sim.log")
    xml = pathlib.Path(x).read_text()
    return (xml.count("<testcase") - xml.count("<skipped"), xml.count("<failure") + xml.count("<error"))


MUTANTS = {   # name: (file, old, new, what we expect)
    "skid_overwritten_while_full": ("axis_skid_buffer", "if (s_ready)             skid", "if (s_ready || s_valid)  skid", "caught"),
    "skid_output_not_held": ("axis_skid_buffer", "if (m_ready || !m_valid) out  <=", "if (s_valid || !m_valid) out  <=", "caught"),
    "sync_drops_rare_word": ("sync_fifo", "    if (wr_valid && wr_ready) mem",
                             "    if (wr_valid && wr_ready && !(&wr_data && &wptr && level == 1)) mem", "caught"),
    "sync_full_one_early": ("sync_fifo", "!level[AW]", "(level < (1 << AW) - 1)", "caught"),
    "async_full_wrong_gray_bits": ("async_fifo", "{~w2_rgray[AW:AW-1], w2_rgray[AW-2:0]}",
                                   "{~w2_rgray[AW], w2_rgray[AW-1:0]}", "caught"),
    "async_write_when_full": ("async_fifo", "if (winc && !wfull) mem", "if (winc) mem", "caught"),
    "async_empty_one_late": ("async_fifo", "(rgray_n == r2_wgray)", "(rgray == r2_wgray)", "caught"),
    "async_one_flop_synchronizer": ("async_fifo", "w2_rgray <= w1_rgray", "w2_rgray <= rgray", "invisible"),
    "arb_pointer_stays_on_winner": ("rr_arbiter", "win + PW'(1)", "win", "caught"),
    "arb_moves_without_accept": ("rr_arbiter", "found && accept", "found", "caught"),
}


def mutant(item):
    name, (top, old, new, expect) = item
    root = ROOT / "build" / f"mut_{name}"
    shutil.rmtree(root, ignore_errors=True)
    for sub in ("rtl", "formal"):
        shutil.copytree(ROOT / sub, root / sub, ignore=shutil.ignore_patterns("build"))
    f = root / "rtl" / f"{top}.sv"
    text = f.read_text()
    assert text.count(old) == 1, f"{name}: mutation target is not unique"
    f.write_text(text.replace(old, new))
    verdict = formal(root, TASK[top] + "_prove")
    if verdict == "UNKNOWN":     # induction refused to prove it; look for a concrete trace deeper down
        verdict = formal(root, "async_bmc")
    return name, {"formal": verdict,
                  "simulation": "FAIL" if simulate(root, top)[1] else "PASS", "expected": expect}


def main(step):
    if step == "lint":
        for t in TOPS:
            p = subprocess.run(["verilator", "--lint-only", "-Wall", "--top-module", t, f"rtl/{t}.sv"],
                               cwd=ROOT, capture_output=True, text=True)
            if p.returncode:
                sys.exit(p.stderr)
        print("clean:", ", ".join(TOPS))
    elif step == "formal":
        tasks = ["async_bmc"] + [f"{t}_{m}" for t in TASK.values() for m in ("prove", "cover")]
        with ThreadPoolExecutor(3) as ex:
            res = dict(zip(tasks, ex.map(lambda t: formal(ROOT, t), tasks)))
        save("formal", res)
        sys.exit(set(res.values()) != {"PASS"})
    elif step == "cocotb":
        with ThreadPoolExecutor(3) as ex:
            res = dict(zip(TOPS, ex.map(lambda t: simulate(ROOT, t), TOPS)))
        save("cocotb", {t: {"tests": n, "failed": f} for t, (n, f) in res.items()})
        sys.exit(any(f or not n for n, f in res.values()))
    elif step == "mutants":
        with ThreadPoolExecutor(3) as ex:
            res = dict(ex.map(mutant, MUTANTS.items()))
        save("mutants", res)
        ok = all((r["formal"] == "FAIL") == (r["expected"] == "caught") and r["formal"] in ("PASS", "FAIL")
                 for r in res.values())
        sys.exit(not ok)


if __name__ == "__main__":
    main(sys.argv[1])
