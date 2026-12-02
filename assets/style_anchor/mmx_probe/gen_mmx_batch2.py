# -*- coding: utf-8 -*-
"""mmx 修正轮：角长回滚自然比例 + 已知漂移约束（双角/毛色/站姿/去伪字/去电弧）。
护栏：累计成功 <= 15（此前 11，本轮 4）。逐张 quota 快照续记扣量曲线。"""
import json
import shutil
import subprocess
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
NODE = shutil.which("node")
MMX = Path(shutil.which("mmx")).parent / "node_modules" / "mmx-cli" / "dist" / "mmx.mjs"
CAP_TOTAL = 15
PRIOR_SUCCESS = 11

PROMPT = ("16-bit SNES pixel art, orthographic top-down 45-degree view, cyber-occult Chinese neon aesthetic, "
          "dark ink-blue background #141B2E, limited 16-color palette, flat cel shading, crisp hard pixel edges, "
          "no anti-aliasing, no blur, no bloom, no soft gradient.\n"
          "Single full-body character centered: anthropomorphic upright bipedal sheep-folk (kemono), sheep head with "
          "saturated jade neon-green wool (#00E08A main, #0A7A4A mid, #06301F shadow, #6FFFC4 highlight, "
          "green-dominant not white), sheep ears, exactly two proportionate natural-length glowing cyan "
          "energy-conducting horns (moderate sheep-horn size, neither stubby nor exaggerated, no extra horns), "
          "self-emissive cyan eyes; lean slim youth humanoid body, forward-leaning charging stance standing on two "
          "legs, energy-conducting fist gauntlets, mecha shoulder plates, one cyan holographic star-map pauldron, "
          "circuit-glyph scarf with emissive red-gold abstract data-sigil (#FF3B30/#FFC94D, original circuit patterns "
          "NOT paper talisman, no fringe), faint holographic star-map cloak, wood leaf-circuit motif.\n"
          "Neon glow = two discrete hard-edged bands: near-white core + saturated halo. 1px ink-black outline + 1px "
          "green neon rim. Neon reflection on wet ground.\n"
          "Avoid: quadruped feral animal, full human, 3d render, photorealistic, painterly, pastel farm, daylight, "
          "cute baby cartoon, taoist paper talisman, ritual, incense, skull, ghost fire, compass, lightning, "
          "floating props, fringe, extra horns, long exaggerated horns, watermark, text, frame.")
assert len(PROMPT) < 1500, len(PROMPT)

JOBS = [("ql", 8008), ("ql", 4004), ("ql", 1001), ("ql", 5005)]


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
    records = [{"phase": "baseline", "quota": quota()}]
    successes = PRIOR_SUCCESS
    consec_fail = 0
    for char, seed in JOBS:
        if successes >= CAP_TOTAL:
            records.append({"phase": "cap_reached", "successes": successes})
            break
        out = HERE / f"mmx2_{char}_{seed}.png"
        t0 = time.time()
        p = run_mmx(["image", "generate", "--prompt", PROMPT,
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
        (HERE / "batch2_manifest.json").write_text(
            json.dumps({"cap_total": CAP_TOTAL, "prior_success": PRIOR_SUCCESS,
                        "prompt_chars": len(PROMPT),
                        "fixes": ["horn length rollback to natural proportion", "exactly two horns",
                                  "green-dominant wool", "standing charging stance", "no fringe",
                                  "no lightning/floating props", "no watermark/text"],
                        "records": records}, ensure_ascii=False, indent=2), encoding="utf-8")
        print(f"[{char} {seed}] ok={ok} dur={dur}s total={successes} quota={rec['quota_after']}", flush=True)
        if consec_fail >= 2:
            records.append({"phase": "abort_consecutive_failures"})
            break
    print("DONE successes_total=", successes, flush=True)


if __name__ == "__main__":
    main()