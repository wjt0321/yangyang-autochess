# -*- coding: utf-8 -*-
"""mmx 跨角色轮：9 只其他羊各 1 张(base_seed) + 霜牙羊盾面修正 1 张 = 10 张。
护栏上调：主人 2026-12-02 指令 +10 → 累计 <= 25（此前 15）。
角型按各角色圣经（麟甲羊独角为设计内单角）；自然比例；逐张 quota 快照。"""
import json
import shutil
import subprocess
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
NODE = shutil.which("node")
MMX = Path(shutil.which("mmx")).parent / "node_modules" / "mmx-cli" / "dist" / "mmx.mjs"
CAP_TOTAL = 25
PRIOR_SUCCESS = 15

HEAD = ("16-bit SNES pixel art, orthographic top-down 45-degree view, cyber-occult Chinese neon aesthetic, "
        "dark ink-blue background #141B2E, limited 16-color palette, flat cel shading, crisp hard pixel edges, "
        "no anti-aliasing, no blur, no bloom, no soft gradient.\nSingle full-body character centered: ")
TAIL = ("\nNeon glow = two discrete hard-edged bands: near-white core + saturated halo. 1px ink-black outline + 1px "
        "{rim} neon rim. Neon reflection on wet ground.\nAvoid: quadruped feral animal, full human, 3d render, "
        "photorealistic, painterly, pastel farm, daylight, cute baby cartoon, taoist paper talisman, ritual, incense, "
        "skull, ghost fire, compass, {extra}watermark, text, frame.")
SCARF = ("circuit-glyph scarf with emissive red-gold abstract data-sigil (#FF3B30/#FFC94D, original circuit patterns "
         "NOT paper talisman, no scarf fringe), ")

BODIES = {
    "linju": ("anthropomorphic upright bipedal sheep-folk (kemono), sheep head with jade neon-green wool "
              "(#00E08A main, #0A7A4A mid, #06301F shadow), sheep ears, exactly two thin curved small glowing cyan "
              "horns (natural proportion), self-emissive cyan eyes; agile tall slim humanoid body, side-ready stance "
              "on toe tips, holding twin circuit blades, ankle circuit bells, wind-pattern circuit motif, " + SCARF + "scout class."),
    "chiwei": ("anthropomorphic upright bipedal sheep-folk (kemono), sheep head with jade neon-green wool with crimson "
               "tail-flame accents (#00E08A main, #0A7A4A mid, #06301F shadow), sheep ears, exactly two short cone "
               "glowing cyan horns (natural proportion), self-emissive pink-white eyes; light small quick humanoid "
               "body, side-turned bow-drawing stance, holding neon bow, crimson tail-flame tassel ornament at tail "
               "only, tail-fire circuit motif, " + SCARF + "archer class."),
    "zhuyu": ("anthropomorphic upright bipedal sheep-folk (kemono), sheep head with crimson-pink fire wool "
              "(#FF2D55 main, #A81D4A mid, #3D0A1E shadow), sheep ears, exactly two swept-back feather-crown glowing "
              "horns (natural proportion), self-emissive pink eyes; flamboyant performer humanoid body, arms-spread "
              "casting pose, holding holographic book scroll, magenta feather-flame holographic cape, feather-flame "
              "circuit motif, " + SCARF + "mage class."),
    "guijin": ("anthropomorphic upright bipedal sheep-folk (kemono), sheep head with neon crimson-pink wool "
               "(#FF2D55 main, #A81D4A mid, #3D0A1E shadow, green-dominant not white), sheep ears, exactly two small "
               "curled glowing horns (natural proportion), self-emissive pink-red eyes; small childlike short humanoid "
               "body, hunched shoulder-peering cautious STANDING pose, holding neon short-bow, star-mansion circuit "
               "headband with circuit forehead ornament (no bell), " + SCARF + "archer class, no ghost fire, no skull."),
    "shuangya": ("anthropomorphic upright bipedal sheep-folk (kemono), sheep head with deep neon-blue wool "
                 "(#3D6BFF main, #1E3A8F mid, #0A143D shadow), sheep ears, exactly two curled ram horns glowing "
                 "deep-blue (natural proportion), self-emissive blue eyes; tall bulky heavy guardian humanoid body, "
                 "calm steady standing pose, holding large holographic great-shield with abstract neon bagua geometry "
                 "and turtle-shell data pattern (no letter-like glyphs, no hanzi), ice-crack circuit shoulder guards, "
                 + SCARF + "guardian class."),
    "xingmu": ("anthropomorphic upright bipedal sheep-folk (kemono), sheep head with deep neon-blue wool "
               "(#3D6BFF main, #1E3A8F mid, #0A143D shadow), sheep ears, exactly two thin long back-curved glowing "
               "blue horns (natural proportion), self-emissive blue eyes, third-eye circuit mark on forehead; lean "
               "scholar humanoid body, calm standing holding star-map scroll and holographic book, star-map data "
               "projection motif, " + SCARF + "mage class."),
    "jinwei": ("anthropomorphic upright bipedal sheep-folk (kemono), sheep head with silver-white cold wool "
               "(#C9D6E8 main, #6E8296 mid, #2A3440 shadow, #E8F4FF highlight), sheep ears, exactly two blade-edge "
               "straight cold-silver glowing horns (natural proportion), self-emissive white eyes; burly warrior "
               "humanoid body, arms-crossed intimidating stance with mecha claws, white-brow tiger-stripe face mask, "
               "blade-flash circuit motif, " + SCARF + "assassin class."),
    "guimu": ("anthropomorphic upright bipedal sheep-folk (kemono), sheep head with amber fluffy wool "
              "(#FFB000 main, #A8741A mid, #3D2A06 shadow, #FFD466 highlight), sheep ears, exactly two rounded short "
              "glowing amber horns (natural proportion), self-emissive warm-white eyes; gentle elder humanoid body, "
              "slightly bent staff-stroking pose, holding data staff with rice-ear light strands, harvest data-pattern "
              "motif (abstract circuit rice-ear glyphs, no ritual objects), " + SCARF + "herder class."),
    "linjia": ("anthropomorphic upright bipedal sheep-folk (kemono), sheep head with jade-white amber-tinted wool "
               "(#FFB000 main, #A8741A mid, #3D2A06 shadow), sheep ears, ONE deer-antler-shaped single glowing horn "
               "with gold circuit traces (single horn by design, no second horn), self-emissive warm-white eyes; broad "
               "benevolent heavy humanoid body, both-hands guarding pose, scale-pattern holographic armor, "
               "auspicious-cloud holographic ribbon projection, benevolent-beast scale circuit motif, " + SCARF + "guardian class."),
}
RIM = {"linju": "green", "chiwei": "green", "zhuyu": "pink", "guijin": "pink", "shuangya": "blue",
       "xingmu": "blue", "jinwei": "silver", "guimu": "amber", "linjia": "amber"}
EXTRA = {k: "lightning, floating props, scarf fringe, long exaggerated horns, " for k in BODIES}
EXTRA["linjia"] = "lightning, floating props, scarf fringe, second horn, long exaggerated horns, "
EXTRA["shuangya"] = "lightning, floating props, scarf fringe, letter-like glyphs, hanzi characters, long exaggerated horns, "
EXTRA["guijin"] = "lightning, floating props, scarf fringe, sitting pose, bell, long exaggerated horns, "

PROMPTS = {k: HEAD + v + TAIL.format(rim=RIM[k], extra=EXTRA[k]) for k, v in BODIES.items()}
for k, v in PROMPTS.items():
    assert len(v) < 1500, (k, len(v))

JOBS = [("linju", 1002), ("chiwei", 1004), ("zhuyu", 1003), ("guijin", 1010), ("shuangya", 1005),
        ("xingmu", 1009), ("jinwei", 1008), ("guimu", 1006), ("linjia", 1007), ("shuangya", 6006)]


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
        out = HERE / f"mmx3_{char}_{seed}.png"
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
        (HERE / "batch3_manifest.json").write_text(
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