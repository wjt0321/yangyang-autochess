# -*- coding: utf-8 -*-
"""mmx 批量探针：quota 扣量曲线 + mmx 系锚候选。
总量护栏：本会话 mmx 成功出图 <= 15（此前已 1 张，本批最多 10 张）。
每张出图后立刻 quota show 快照，记录计数/百分比变化以核算单张扣量。"""
import json
import shutil
import subprocess
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
NODE = shutil.which("node")
MMX = Path(shutil.which("mmx")).parent / "node_modules" / "mmx-cli" / "dist" / "mmx.mjs"
CAP_TOTAL = 15
PRIOR_SUCCESS = 1

STYLE_HEAD = ("16-bit SNES pixel art, orthographic top-down 45-degree view, cyber-occult Chinese neon aesthetic, "
              "dark ink-blue background #141B2E, limited 16-color palette, flat cel shading, crisp hard pixel edges, "
              "no anti-aliasing, no blur, no bloom, no soft gradient.\nSingle full-body character centered: ")
STYLE_TAIL = ("\nNeon glow = two discrete hard-edged bands: near-white core + saturated halo. "
              "1px ink-black outline + 1px {rim} neon rim. Neon reflection on wet ground.\n"
              "Avoid: quadruped feral animal, full human, 3d render, photorealistic, painterly, pastel farm, daylight, "
              "cute baby cartoon, taoist paper talisman, ritual, incense, skull, ghost fire, compass, {extra}watermark, text, frame.")

QL_BODY = ("anthropomorphic upright bipedal sheep-folk (kemono), sheep head with jade neon-green wool "
           "(#00E08A main, #0A7A4A mid, #06301F shadow, #6FFFC4 highlight), sheep ears, two LONG TALL straight upward "
           "glowing cyan energy-conducting horns (horn length >= head height, circuit traces), self-emissive cyan eyes; "
           "lean slim youth humanoid body, forward-leaning charging posture, energy-conducting fist gauntlets, mecha "
           "shoulder plates, one cyan holographic star-map pauldron, circuit-glyph scarf with emissive red-gold abstract "
           "data-sigil (#FF3B30/#FFC94D, original circuit patterns NOT paper talisman), faint holographic star-map cloak, "
           "wood leaf-circuit motif.")
XW_BODY = ("anthropomorphic upright bipedal sheep-folk (kemono), sheep head with deep neon-blue wool "
           "(#3D6BFF main, #1E3A8F mid, #0A143D shadow, #7AA8FF highlight), sheep ears, two curled ram horns glowing "
           "deep-blue, self-emissive blue eyes; tall bulky heavy guardian humanoid body, calm steady standing pose, "
           "holding a large holographic great-shield with neon bagua array in front, ice-crack circuit shoulder guards, "
           "circuit-glyph scarf with emissive red-gold abstract data-sigil (#FF3B30/#FFC94D, original circuit patterns "
           "NOT paper talisman), water faction motif.")
QH_BODY = ("anthropomorphic upright bipedal sheep-folk (kemono), sheep head with neon crimson-pink wool "
           "(#FF2D55 main, #A81D4A mid, #3D0A1E shadow, #FF7AA8 highlight), sheep ears, two small curled glowing horns, "
           "self-emissive pink-red eyes; small childlike short humanoid body, hunched shoulder-peering cautious posture, "
           "holding a neon short-bow, star-mansion circuit headband with circuit forehead ornament (no bell), "
           "circuit-glyph scarf with emissive red-gold abstract data-sigil (#FF3B30/#FFC94D, original circuit patterns "
           "NOT paper talisman), fire faction motif, no ghost fire, no skull.")

PROMPTS = {
    "ql": STYLE_HEAD + QL_BODY + STYLE_TAIL.format(rim="green", extra=""),
    "xw": STYLE_HEAD + XW_BODY + STYLE_TAIL.format(rim="blue", extra=""),
    "qh": STYLE_HEAD + QH_BODY + STYLE_TAIL.format(rim="pink", extra="bell, "),
}
for k, v in PROMPTS.items():
    assert len(v) < 1500, (k, len(v))

JOBS = [
    ("ql", 1001), ("ql", 2002), ("ql", 3003), ("ql", 5005), ("ql", 8008), ("ql", 9009),
    ("xw", 6006), ("xw", 11011),
    ("qh", 7007), ("qh", 12012),
]


def run_mmx(args, timeout=280):
    return subprocess.run([NODE, str(MMX)] + args, capture_output=True, text=True,
                          timeout=timeout, encoding="utf-8", errors="replace")


def quota():
    q = run_mmx(["quota", "show"], timeout=60)
    try:
        rows = json.loads(q.stdout).get("model_remains", [])
        r = rows[0] if rows else {}
        return {k: r.get(k) for k in ("current_interval_usage_count", "current_weekly_usage_count",
                                      "current_interval_remaining_percent", "current_weekly_remaining_percent")}
    except Exception as e:
        return {"parse_error": str(e)}


def main():
    baseline = quota()
    records = [{"phase": "baseline", "quota": baseline}]
    successes = PRIOR_SUCCESS
    consec_fail = 0
    for char, seed in JOBS:
        if successes >= CAP_TOTAL:
            records.append({"phase": "cap_reached", "successes": successes})
            break
        out = HERE / f"mmx_{char}_{seed}.png"
        t0 = time.time()
        p = run_mmx(["image", "generate", "--prompt", PROMPTS[char],
                     "--width", "1024", "--height", "1024", "--seed", str(seed),
                     "--out", str(out), "--output", "json"])
        dur = round(time.time() - t0, 1)
        ok = p.returncode == 0 and out.exists()
        rec = {"char": char, "seed": seed, "file": out.name, "duration_s": dur, "ok": ok}
        if not ok:
            rec["error"] = (p.stderr or p.stdout or "")[-500:]
            consec_fail += 1
        else:
            consec_fail = 0
            successes += 1
        rec["quota_after"] = quota()
        rec["successes_total"] = successes
        records.append(rec)
        (HERE / "batch_manifest.json").write_text(
            json.dumps({"cap_total": CAP_TOTAL, "prior_success": PRIOR_SUCCESS,
                        "prompt_chars": {k: len(v) for k, v in PROMPTS.items()},
                        "records": records}, ensure_ascii=False, indent=2), encoding="utf-8")
        print(f"[{char} {seed}] ok={ok} dur={dur}s total={successes} quota={rec['quota_after']}", flush=True)
        if consec_fail >= 2:
            records.append({"phase": "abort_consecutive_failures"})
            break
    print("DONE successes_total=", successes, flush=True)


if __name__ == "__main__":
    main()