# -*- coding: utf-8 -*-
"""mmx (MiniMax image-01) 纯提示词风格锚对照探针。
与 ComfyUI v2_04 同 prompt 同 seed(4004)，仅换引擎 + 角长强调 + 无 negative 通道的排除 prose。
记录 quota 前后快照以核算单次出图扣量。"""
import json
import shutil
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
NODE = shutil.which("node")
MMX = Path(shutil.which("mmx")).parent / "node_modules" / "mmx-cli" / "dist" / "mmx.mjs"
OUT = HERE / "anchor_mmx_01.png"

QUOTA_BEFORE = {
    "model_name": "general",
    "current_interval_usage_count": 0,
    "current_weekly_usage_count": 0,
    "current_interval_remaining_percent": 98,
    "current_weekly_remaining_percent": 87,
    "snapshot_at": "2026-12-02 出图前手动 mmx quota show",
}

PROMPT = """16-bit SNES pixel art, orthographic top-down 45-degree view, cyber-occult Chinese neon aesthetic, dark ink-blue background #141B2E, limited 16-color palette, flat cel shading, crisp hard pixel edges, no anti-aliasing, no blur, no bloom, no soft gradient.
Single full-body character centered: anthropomorphic upright bipedal sheep-folk (kemono), sheep head with jade neon-green wool (#00E08A main, #0A7A4A mid, #06301F shadow, #6FFFC4 highlight), sheep ears, two LONG TALL straight upward glowing cyan energy-conducting horns (horn length >= head height, circuit traces), self-emissive cyan eyes; lean slim youth humanoid body, forward-leaning charging posture, energy-conducting fist gauntlets, mecha shoulder plates, one cyan holographic star-map pauldron, circuit-glyph scarf with emissive red-gold abstract data-sigil (#FF3B30/#FFC94D, original circuit patterns NOT paper talisman), faint holographic star-map cloak, wood leaf-circuit motif.
Neon glow = two discrete hard-edged bands: near-white core + saturated halo. 1px ink-black outline + 1px green neon rim. Neon reflection on wet ground.
Avoid: quadruped feral animal, full human, 3d render, photorealistic, painterly, pastel farm, daylight, cute baby cartoon, taoist paper talisman, ritual, incense, skull, ghost fire, compass, watermark, text, frame."""
assert len(PROMPT) < 1500, len(PROMPT)


def run_mmx(args, timeout=280):
    cmd = [NODE, str(MMX)] + args
    p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, encoding="utf-8", errors="replace")
    return p


def main():
    (HERE / "prompt.txt").write_text(PROMPT, encoding="utf-8")
    t0 = time.time()
    p = run_mmx([
        "image", "generate",
        "--prompt", PROMPT,
        "--width", "1024", "--height", "1024",
        "--seed", "4004",
        "--out", str(OUT),
        "--output", "json",
    ])
    dur = round(time.time() - t0, 1)
    (HERE / "response.json").write_text(p.stdout or "", encoding="utf-8")
    if p.returncode != 0:
        print("GENERATE FAILED rc=", p.returncode)
        print((p.stderr or "")[-2000:])
        sys.exit(1)
    q = run_mmx(["quota", "show"], timeout=60)
    (HERE / "quota_after.json").write_text(q.stdout or "", encoding="utf-8")
    after = {}
    try:
        rows = json.loads(q.stdout).get("model_remains", [])
        after = rows[0] if rows else {}
    except Exception as e:
        after = {"parse_error": str(e)}
    manifest = {
        "task": "mmx MiniMax image-01 纯提示词风格锚对照（无图片参考）",
        "model": "image-01 (mmx default)",
        "cli": "mmx-cli via node mmx.mjs",
        "seed": 4004,
        "size": "1024x1024",
        "prompt_file": "prompt.txt",
        "prompt_delta_vs_comfy_v2_04": "image-01 硬限制 prompt<1500 字符：压缩版保留全部锚要素(拟人直立/长角/木ramp/离散两级发光/电路围巾/冲锋拳甲/湿地反射/合规排除)；角长强调(horn>=head height)；无 negative 通道故排除词走 prose",
        "prompt_chars": len(PROMPT),
        "duration_s": dur,
        "out": OUT.name,
        "quota_before": QUOTA_BEFORE,
        "quota_after": {k: after.get(k) for k in (
            "model_name", "current_interval_usage_count", "current_weekly_usage_count",
            "current_interval_remaining_percent", "current_weekly_remaining_percent")},
        "status": "ok",
        "failed_attempt": "首跑 rc=1 invalid params: prompt length must be less than 1500（未出图）；压缩后二跑",
    }
    (HERE / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print("duration_s:", dur)
    print("quota_before:", QUOTA_BEFORE["current_interval_usage_count"], QUOTA_BEFORE["current_weekly_usage_count"],
          QUOTA_BEFORE["current_interval_remaining_percent"], QUOTA_BEFORE["current_weekly_remaining_percent"])
    print("quota_after :", manifest["quota_after"])
    print("out_exists:", OUT.exists(), OUT.stat().st_size if OUT.exists() else 0)


if __name__ == "__main__":
    main()