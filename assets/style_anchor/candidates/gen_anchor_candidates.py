# -*- coding: utf-8 -*-
"""羊羊自走棋 · 风格锚候选图生产（青角羊 YZ-QL-CHG-001，玄学赛博修订版）

管线：本机 ComfyUI 0.45.2 API (127.0.0.1:8188)
  Qwen-Image 2.1 Turbo int8 convrot · 官方 8 步 ManualSigmas + SamplerCustomAdvanced
  + CFGGuider(cfg=1) + euler（R05 §2.2 / §6.2 已验证最快 t2i 路径）
接线复刻自 D:\\mydev\\games\\Vampire-Hunter-Roguelite\\tools\\gen_vhr_assets.py 的
qwen_t2i backend（2026-11-14 按官方模板重建并实跑验证）。

提示词 = R04 §7.4 青角羊圣经描述 + §7.3 CORE_STYLE（追加末尾）；
NEGATIVE = §7.3 全文（接入 TextEncodeQwenImage21.negative_prompt；
注意官方硬规则：cfg=1 时 negative 不生效，合规排除已以正面描述写入正文）。

硬规则（R05 §2.2/§8）：8GB 显存 → 逐张串行；提交前确认 /queue 为空；
EmptyLatentImage（勿用 LayeredLatent，5D latent 会崩）；
SaveImage 子目录写在 filename_prefix 路径里（0.45.2 无 subfolder 输入）。

用法：
  python gen_anchor_candidates.py            # 全部 5 张
  python gen_anchor_candidates.py --only 3   # 补跑第 3 张（原 seed）
  python gen_anchor_candidates.py --only 3 --seed 6006  # 补跑换 seed
只写本目录（candidates/）与 ComfyUI output/sheep2027/（生成产出，非配置）。
"""
import argparse
import json
import struct
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

HOST = "http://127.0.0.1:8188"
HERE = Path(__file__).resolve().parent
COMFY_OUTPUT = Path(r"E:\AI\ComfyUI\output")
SAVE_SUBFOLDER = "sheep2027"
WIDTH = HEIGHT = 1024
SEEDS = {1: 1001, 2: 2002, 3: 3003, 4: 4004, 5: 5005}
PER_IMAGE_TIMEOUT = 900  # 冷启动加载 16GB 模型可能较慢

# 官方 Qwen-Image 2.1 turbo 8 步 sigma 串（固定，勿改）
TURBO_SIGMAS = "1.0, 0.978453, 0.95418, 0.926626, 0.89508, 0.845148, 0.704534, 0.414568, 0"

# ---- R04 §7.4 青角羊圣经描述（逐字，去掉 ID 表头与 base_seed 元数据行）----
CHARACTER_BIBLE = """a mystical chibi spirit sheep with jade neon-cyan wool (wood faction neon ramp:
#06301F dark, #0A7A4A mid, #00E08A main, #6FFFC4 bright, #D6FFF0 emissive core),
two neon energy-conducting horns glowing cyan, self-emissive cyan eyes,
circuit-glyph scarf accessory (emissive red-gold data-sigil #FF3B30 / #FFC94D,
original abstract glowing circuit patterns, NOT taoist paper talisman),
faint holographic star-map cloak projection, mecha-beast shoulder plates,
brave forward-leaning posture, wood-element leaf-circuit motif,
charger class, cost 1, title "角宿" (Jiao mansion, Azure Dragon neon star-map),
dark ink-blue ambient (#141B2E), neon rim, wet-ground reflection,"""

# 风格锚取景补充（全身单角色居中，与模板3取景语一致；5 张完全相同）
FRAMING = "full body visible, single character, centered composition,"

# ---- 第二遍强化（--emphasis）----
# 第一遍 5 张系统性跑偏：毛色被模型"羊=白毛"先验覆盖成白/奶白（圣经要求木属霓虹青绿），
# 且机位偏正面三四分而非正交俯视45°。R05 §2.2：cfg=1 否定式无效，须正面改构图/正面强调。
# 本块只做正面强调，不改动圣经/CORE_STYLE/NEGATIVE 逐字正文；5 张共用同一强化块。
EMPHASIS = """IMPORTANT COLOR AND CAMERA DIRECTIVES:
the sheep's entire fleece wool is saturated jade neon-GREEN, green-dominant body:
dominant wool colors are main green #00E08A and mid green #0A7A4A with deep green #06301F shadows,
bright green #6FFFC4 highlights, and near-white #D6FFF0 reserved ONLY for tiny emissive tips,
the wool must read clearly cyan-green at a glance (wood faction), green fleece not white fleece;
camera is a high orthographic top-down overhead angle of 45 degrees looking DOWN onto the sheep,
showing the top of the head, the back and the ground plane below, orthographic projection;
neon glow drawn as two flat hard-edged discrete color bands (bright core band + saturated darker halo band),
no soft falloff,"""

# ---- R04 §7.3 CORE_STYLE（逐字，追加到 prompt 末尾）----
CORE_STYLE = """16-bit SNES-era pixel art, orthographic top-down 45-degree view,
cyber-occult Chinese neon aesthetic, dark ink-blue background (#141B2E),
limited 16-color palette, flat cel shading, 2-step hue-shifted neon ramps,
emissive circuit-talisman patterns (original glowing circuit glyphs, abstract data-sigil,
holographic geometric patterns, NOT taoist paper talisman),
holographic bagua array and neon star-map data projection,
neon glow as bright near-white low-saturation core + saturated dark halo
(two discrete dithered bands, NO soft gradient, NO blur, NO bloom),
1px ink-black outline (#050508) with 1px faction neon rim,
mystical chibi spirit sheep, 2.5-head proportion, rounded wool body with mecha-beast accents,
neon energy-conducting horns, self-emissive eyes and circuit markings,
holographic star-map cloak / circuit-glyph scarf accessory,
dark occult ambient, neon reflection on wet ground,
crisp hard pixel edges, no anti-aliasing, PNG transparency, clean silhouette"""

# ---- R04 §7.3 NEGATIVE（逐字，固定共用）----
NEGATIVE = """blurry, anti-aliasing, smooth gradient, soft shading, 3d render, photorealistic,
photograph, painterly, jpeg artifacts, watermark, text, signature, frame, border,
multiple characters, cropped, partial body, isometric perspective, vanishing point,
depth of field, bloom, lens flare, realistic fur texture, smooth interpolation,
cute pastel farm, bright daylight meadow, cream white background, cozy pastoral,
children cartoon, childish, kawaii baby,
taoist paper talisman, cinnabar yellow paper charm, ritual ceremony, incense worship,
prayer beads, ghost summoning, skull, ghost fire, divination compass, fortune telling,
religious ritual, monk chanting, temple worship"""

BASE_PROMPT = CHARACTER_BIBLE + "\n" + FRAMING + "\n" + CORE_STYLE
PROMPT = BASE_PROMPT  # main() 在 --emphasis 时前置 EMPHASIS 块


def build_workflow(seed, name):
    wf = {}
    wf["1"] = {"class_type": "UNETLoader", "inputs": {
        "unet_name": "qwen_image_2.1_turbo_int8_convrot.safetensors", "weight_dtype": "default"}}
    wf["2"] = {"class_type": "CLIPLoader", "inputs": {
        "clip_name": "qwen3vl_8b_int8_convrot.safetensors", "type": "qwen_image", "device": "default"}}
    wf["3"] = {"class_type": "VAELoader", "inputs": {
        "vae_name": "qwen_image_2.1_vae_bf16.safetensors"}}
    wf["4"] = {"class_type": "TextEncodeQwenImage21", "inputs": {
        "clip": ["2", 0], "prompt": PROMPT, "negative_prompt": NEGATIVE,
        "resolution": 1024, "vae": ["3", 0]}}
    wf["5"] = {"class_type": "EmptyLatentImage", "inputs": {
        "width": WIDTH, "height": HEIGHT, "batch_size": 1}}
    wf["6"] = {"class_type": "ManualSigmas", "inputs": {"sigmas": TURBO_SIGMAS}}
    wf["7"] = {"class_type": "KSamplerSelect", "inputs": {"sampler_name": "euler"}}
    wf["8"] = {"class_type": "RandomNoise", "inputs": {"noise_seed": seed}}
    wf["9"] = {"class_type": "CFGGuider", "inputs": {
        "model": ["1", 0], "positive": ["4", 0], "negative": ["4", 1], "cfg": 1.0}}
    wf["10"] = {"class_type": "SamplerCustomAdvanced", "inputs": {
        "noise": ["8", 0], "guider": ["9", 0], "sampler": ["7", 0],
        "sigmas": ["6", 0], "latent_image": ["5", 0]}}
    wf["11"] = {"class_type": "VAEDecode", "inputs": {"samples": ["10", 0], "vae": ["3", 0]}}
    wf["12"] = {"class_type": "SaveImage", "inputs": {
        "images": ["11", 0], "filename_prefix": "%s/%s" % (SAVE_SUBFOLDER, name)}}
    return wf


def get_json(path):
    with urllib.request.urlopen(HOST + path, timeout=60) as r:
        return json.loads(r.read().decode("utf-8"))


def post_json(path, payload):
    data = json.dumps(payload).encode("utf-8")
    req = urllib.request.Request(HOST + path, data=data,
                                 headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            return json.loads(r.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", "replace")
        raise RuntimeError("HTTP %s: %s" % (e.code, body[:2000]))


def preflight():
    """R05 风险#10：内核已 0.45.2，提交前按当前 object_info 预检节点与输入名。"""
    needed = {
        "UNETLoader": ["unet_name", "weight_dtype"],
        "CLIPLoader": ["clip_name", "type", "device"],
        "VAELoader": ["vae_name"],
        "TextEncodeQwenImage21": ["clip", "prompt", "negative_prompt", "resolution", "vae"],
        "EmptyLatentImage": ["width", "height", "batch_size"],
        "ManualSigmas": ["sigmas"],
        "KSamplerSelect": ["sampler_name"],
        "RandomNoise": ["noise_seed"],
        "CFGGuider": ["model", "positive", "negative", "cfg"],
        "SamplerCustomAdvanced": ["noise", "guider", "sampler", "sigmas", "latent_image"],
        "VAEDecode": ["samples", "vae"],
        "SaveImage": ["images", "filename_prefix"],
    }
    for cls, inputs in needed.items():
        info = get_json("/object_info/" + cls)
        if cls not in info:
            raise RuntimeError("preflight: node class missing: " + cls)
        have = set(info[cls].get("input", {}).get("required", {})) | \
               set(info[cls].get("input", {}).get("optional", {}))
        missing = [k for k in inputs if k not in have]
        if missing:
            raise RuntimeError("preflight: %s missing inputs %s (have %s)" % (cls, missing, sorted(have)))
    print("preflight OK: all 12 node classes + inputs match current object_info", flush=True)


def wait_queue_empty():
    """8GB 串行硬规则：确认没有别的任务在跑/排队。"""
    deadline = time.time() + 600
    while time.time() < deadline:
        q = get_json("/queue")
        if not q.get("queue_running") and not q.get("queue_pending"):
            return
        print("queue busy, waiting...", flush=True)
        time.sleep(5)
    raise RuntimeError("queue still busy after 600s")


def png_size(data):
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    w, h = struct.unpack(">II", data[16:24])
    return w, h


def gen_one(idx, seed):
    name = "anchor_%02d_s%d" % (idx, seed)
    dest = HERE / ("anchor_%02d.png" % idx)
    wf = build_workflow(seed, name)
    wait_queue_empty()
    t0 = time.time()
    resp = post_json("/prompt", {"prompt": wf, "client_id": "yangyang_anchor"})
    pid = resp["prompt_id"]
    print("[%s] submitted prompt_id=%s seed=%d" % (name, pid, seed), flush=True)
    deadline = t0 + PER_IMAGE_TIMEOUT
    while time.time() < deadline:
        time.sleep(4)
        try:
            h = get_json("/history/" + pid)
        except Exception as e:
            print("poll error: %s" % e, flush=True)
            continue
        if pid not in h:
            continue
        entry = h[pid]
        status = entry.get("status", {})
        if status.get("completed") is False or status.get("status_str") == "error":
            raise RuntimeError("comfy error: " + json.dumps(status, ensure_ascii=False)[:1500])
        outs = entry.get("outputs") or {}
        for node_out in outs.values():
            for img in node_out.get("images", []):
                q = urllib.parse.urlencode({
                    "filename": img["filename"],
                    "subfolder": img.get("subfolder", ""),
                    "type": img.get("type", "output")})
                with urllib.request.urlopen(HOST + "/view?" + q, timeout=120) as r:
                    data = r.read()
                size = png_size(data)
                if size != (WIDTH, HEIGHT):
                    raise RuntimeError("unexpected output size %s (want %dx%d)" % (size, WIDTH, HEIGHT))
                dest.write_bytes(data)
                raw = COMFY_OUTPUT / img.get("subfolder", "") / img["filename"]
                dt = time.time() - t0
                print("[%s] SAVED %s (%.1fs, %d bytes) raw=%s" % (
                    name, dest, dt, len(data), raw), flush=True)
                return {
                    "file": dest.name,
                    "seed": seed,
                    "model": "qwen_image_2.1_turbo_int8_convrot.safetensors",
                    "text_encoder": "qwen3vl_8b_int8_convrot.safetensors (type=qwen_image)",
                    "vae": "qwen_image_2.1_vae_bf16.safetensors",
                    "pipeline": "Qwen-Image 2.1 Turbo 8-step: ManualSigmas + KSamplerSelect(euler) + RandomNoise + CFGGuider(cfg=1.0) + SamplerCustomAdvanced",
                    "sigmas": TURBO_SIGMAS,
                    "workflow_source": r"D:\mydev\games\Vampire-Hunter-Roguelite\tools\gen_vhr_assets.py (qwen_t2i backend, verified wiring)",
                    "script": str(Path(__file__).resolve()),
                    "size": "%dx%d" % (WIDTH, HEIGHT),
                    "prompt": PROMPT,
                    "negative": NEGATIVE,
                    "prompt_id": pid,
                    "duration_s": round(dt, 1),
                    "comfy_raw_path": str(raw),
                    "status": "ok",
                }
    raise RuntimeError("TIMEOUT after %ss (prompt_id=%s)" % (PER_IMAGE_TIMEOUT, pid))


def load_manifest():
    p = HERE / "manifest.json"
    if p.exists():
        return json.loads(p.read_text(encoding="utf-8"))
    return {
        "task": "羊羊自走棋 风格锚候选（青角羊 YZ-QL-CHG-001，玄学赛博修订版 R04 §7.3/§7.4）",
        "prompt_recipe": "R04 §7.4 圣经描述（逐字，去 ID 表头/base_seed 元数据行）+ 全身单角色居中取景语 + §7.3 CORE_STYLE（逐字追加末尾）；NEGATIVE=§7.3 全文",
        "negative_note": "官方硬规则：cfg=1 时 negative_prompt 不生效（Qwen-Image-2.1-参数与实测.md §二）。NEGATIVE 仍按规格接入并留档；合规排除词已以正面描述写入正文（original abstract glowing circuit patterns, NOT taoist paper talisman）。",
        "comfyui": "0.45.2 @ 127.0.0.1:8188, launched via E:\\AI\\ComfyUI\\start-E-lowram.bat (--lowvram --enable-manager --preview-method taesd --disable-pinned-memory)",
        "serial_rule": "RTX 3070 8GB：逐张串行，提交前确认 /queue 为空",
        "candidates": [],
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", type=int, default=0, help="只补跑第 N 张(1-5)")
    ap.add_argument("--seed", type=int, default=0, help="补跑时替换 seed（需配合 --only）")
    ap.add_argument("--emphasis", action="store_true",
                    help="第二遍：前置正面强调块（毛色青绿+正交俯视45°+离散发光），修第一遍系统性跑偏")
    a = ap.parse_args()
    global PROMPT
    if a.emphasis:
        PROMPT = EMPHASIS + "\n" + BASE_PROMPT
    preflight()
    man = load_manifest()
    man["emphasis_pass"] = bool(a.emphasis)
    if a.emphasis:
        man["prompt_recipe"] = ("第二遍强化：EMPHASIS 正面强调块（毛色青绿/正交俯视45°/两级离散发光）"
                                "+ R04 §7.4 圣经逐字 + 取景语 + §7.3 CORE_STYLE 逐字；NEGATIVE=§7.3 全文。"
                                "第一遍白毛/正面机位跑偏，按 R05 §2.2 正面改构图补跑。")
    targets = [a.only] if a.only else sorted(SEEDS)
    for idx in targets:
        seed = a.seed if (a.only and a.seed) else SEEDS[idx]
        try:
            rec = gen_one(idx, seed)
        except Exception as e:
            print("[anchor_%02d] FAILED: %s" % (idx, e), flush=True)
            rec = {"file": "anchor_%02d.png" % idx, "seed": seed, "status": "failed",
                   "error": str(e)[:1500], "prompt": PROMPT, "negative": NEGATIVE,
                   "script": str(Path(__file__).resolve())}
        rec["emphasis"] = bool(a.emphasis)
        old = [c for c in man["candidates"] if c.get("file") == rec["file"]]
        if old:
            man.setdefault("superseded", []).extend(old)
        man["candidates"] = [c for c in man["candidates"] if c.get("file") != rec["file"]]
        man["candidates"].append(rec)
        man["candidates"].sort(key=lambda c: c["file"])
        man["updated_at"] = time.strftime("%Y-%m-%d %H:%M:%S")
        (HERE / "manifest.json").write_text(
            json.dumps(man, ensure_ascii=False, indent=2), encoding="utf-8")
    ok = sum(1 for c in man["candidates"] if c.get("status") == "ok")
    print("DONE: %d/%d ok" % (ok, len(targets)), flush=True)
    sys.exit(0 if ok == len(targets) else 2)


if __name__ == "__main__":
    main()