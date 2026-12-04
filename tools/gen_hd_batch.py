# -*- coding: utf-8 -*-
"""T24 HD 批次出图（mmx image-01 · 1024×1024 · 固定 seed）。

- prompt 来自 tools/gen_hd_batch_prompts.py 生成的 assets/style_anchor/hd_batch/hd_batch_prompts.json
- 每次出图前后记录 quota 快照
- mmx 返回的可能是 JPEG 内容误标 .png —— 落盘后由 tools/asset_intake_hd.py 做魔数校验与重编码
- 额度上限：首发 10 张 + 每角色最多 2 次重跑（由 --rerun 传角色 ID 指定）
"""
from __future__ import annotations

import argparse
import json
import subprocess
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent
OUT_DIR = REPO / "assets" / "style_anchor" / "hd_batch"
PROMPTS = OUT_DIR / "hd_batch_prompts.json"
MMX = Path("C:/Users/wxb/AppData/Roaming/npm/node_modules/mmx-cli/dist/mmx.mjs")
NODE = "node"
CAP_TOTAL = 20


def run_mmx(args, timeout=280):
    return subprocess.run([NODE, str(MMX)] + args, capture_output=True, text=True,
                          timeout=timeout, encoding="utf-8", errors="replace")


def quota():
    q = run_mmx(["quota", "show", "--output", "json"], timeout=90)
    try:
        rows = json.loads(q.stdout).get("model_remains", [])
        r = rows[0] if rows else {}
        return {k: r.get(k) for k in ("current_interval_usage_count", "current_weekly_usage_count",
                                     "current_interval_remaining_percent",
                                     "current_weekly_remaining_percent")}
    except Exception as e:  # noqa: BLE001
        return {"parse_error": str(e), "stdout_head": q.stdout[:200]}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--rerun", nargs="*", default=[], help="需要重跑的角色 ID（默认首发全部 10 张）")
    ap.add_argument("--only", nargs="*", default=[], help="只跑这些角色 ID")
    args = ap.parse_args()

    prompts = json.loads(PROMPTS.read_text(encoding="utf-8"))
    manifest_path = OUT_DIR / "hd_batch_manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8")) if manifest_path.exists() else {
        "cap_total": CAP_TOTAL, "records": []}

    records = manifest["records"]
    done = {r["char_id"] for r in records if r.get("ok")}
    quota_before = quota()
    records.append({"phase": "quota_before", "quota": quota_before})
    print(f"[quota] before = {quota_before}", flush=True)

    targets = args.only or args.rerun or list(prompts.keys())
    for cid in targets:
        if cid in done and not args.rerun:
            print(f"[skip] {cid} already done", flush=True)
            continue
        if manifest.get("success_count", 0) >= CAP_TOTAL:
            print(f"[cap] reached {CAP_TOTAL}, stop", flush=True)
            break
        spec = prompts[cid]
        out = OUT_DIR / f"hd_{cid}_{spec['seed']}.png"
        t0 = time.time()
        p = run_mmx(["image", "generate", "--prompt", spec["prompt"],
                     "--width", "1024", "--height", "1024", "--seed", str(spec["seed"]),
                     "--out", str(out), "--output", "json"])
        dur = round(time.time() - t0, 1)
        ok = p.returncode == 0 and out.exists()
        rec = {"char_id": cid, "name": spec["name"], "seed": spec["seed"],
               "chars": spec["chars"], "file": out.name, "duration_s": dur, "ok": ok}
        if not ok:
            rec["error"] = (p.stderr or p.stdout or "")[-400:]
        else:
            manifest["success_count"] = manifest.get("success_count", 0) + 1
            done.add(cid)
        rec["quota_after"] = quota()
        rec["success_count"] = manifest.get("success_count", 0)
        records.append(rec)
        manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
        print(f"[{cid}] ok={ok} dur={dur}s total={rec['success_count']} "
              f"quota={rec['quota_after']}", flush=True)
        if not ok:
            print(f"   err: {rec['error'][:300]}", flush=True)

    records.append({"phase": "quota_after", "quota": quota()})
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"DONE success_count={manifest.get('success_count')}", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
