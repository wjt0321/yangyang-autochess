# -*- coding: utf-8 -*-
"""羊羊自走棋 · 风格锚 v2（拟人化羊族）候选 + 差异化验证图。

主人二次纠正：v1 霓虹赛博玄学风格被认可，但角色必须拟人化（upright 羊头人身灵兽），
不要四足动物形态（四足羊换色无法表达个性/职业）。个性靠剪影（体型+姿态+武器服饰），
颜色只做阵营标识。v1 被认可部分全保留：neon ramp / 墨蓝暗底 / 16-bit 像素 / 正交俯视 /
亮芯+暗晕离散发光 / 红金电路符箓 accent / 全息星图 / 合规 NEGATIVE。

管线同 v1：ComfyUI 0.45.2 API + Qwen-Image 2.1 Turbo int8 官方8步
ManualSigmas + SamplerCustomAdvanced + CFGGuider(cfg=1) + euler（接线复刻 gen_vhr_assets.py qwen_t2i）。
本脚本独立于 v1（v1 目录不动），只写本目录 candidates_v2/ 与 ComfyUI output/sheep2027_v2/。

用法：
  python gen_anchor_v2.py                 # 全部 7 张（5 青角羊 + 2 验证）
  python gen_anchor_v2.py --only probe_xw_grd.png   # 补跑单张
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
SAVE_SUBFOLDER = "sheep2027_v2"
WIDTH = HEIGHT = 1024
PER_IMAGE_TIMEOUT = 900
TURBO_SIGMAS = "1.0, 0.978453, 0.95418, 0.926626, 0.89508, 0.845148, 0.704534, 0.414568, 0"

# ---- CORE_STYLE v2：保留 §7.3 全部被认可要素，仅把"四足圆毛羊体"行换成拟人直立本体 ----
CORE_STYLE_V2 = """16-bit SNES-era pixel art, orthographic top-down 45-degree view,
cyber-occult Chinese neon aesthetic, dark ink-blue background (#141B2E),
limited 16-color palette, flat cel shading, 2-step hue-shifted neon ramps,
emissive circuit-talisman patterns (original glowing circuit glyphs, abstract data-sigil,
holographic geometric patterns, NOT taoist paper talisman),
holographic bagua array and neon star-map data projection,
neon glow as bright near-white low-saturation core + saturated dark halo
(two discrete dithered bands, NO soft gradient, NO blur, NO bloom),
1px ink-black outline (#050508) with 1px faction neon rim,
anthropomorphic upright bipedal sheep-folk (kemono style), sheep head with wool and
glowing energy-conducting horns and sheep ears on a humanoid body wearing class gear,
standing on two legs, self-emissive eyes and circuit markings,
holographic star-map cloak / circuit-glyph scarf accessory,
dark occult ambient, neon reflection on wet ground,
crisp hard pixel edges, no anti-aliasing, PNG transparency, clean silhouette"""

# ---- NEGATIVE v2 = §7.3 全文 + 拟人化排除（主人指定）----
NEGATIVE_V2 = """blurry, anti-aliasing, smooth gradient, soft shading, 3d render, photorealistic,
photograph, painterly, jpeg artifacts, watermark, text, signature, frame, border,
multiple characters, cropped, partial body, isometric perspective, vanishing point,
depth of field, bloom, lens flare, realistic fur texture, smooth interpolation,
cute pastel farm, bright daylight meadow, cream white background, cozy pastoral,
children cartoon, childish, kawaii baby,
taoist paper talisman, cinnabar yellow paper charm, ritual ceremony, incense worship,
prayer beads, ghost summoning, skull, ghost fire, divination compass, fortune telling,
religious ritual, monk chanting, temple worship,
feral quadruped, four-legged animal, centaur, full human without sheep traits"""

FRAMING = "full body visible, single character, centered composition, standing upright on two legs,"

# ---- 共享正面强调（v1 纠偏经验：cfg=1 否定无效，正面改构图）：直立双足 + 俯视45 + 离散发光 ----
EMPHASIS_BODY = """IMPORTANT FORM AND CAMERA DIRECTIVES:
the character MUST be an upright anthropomorphic bipedal humanoid standing on two legs,
a sheep head (with wool, glowing horns, sheep ears) attached to a humanoid torso, two arms and two legs,
wearing class armor and holding a weapon, NOT a four-legged feral animal and NOT a plain human;
camera is a high orthographic top-down overhead angle of 45 degrees looking DOWN onto the character,
showing the top of the head, the shoulders and the ground plane below, orthographic projection;
neon glow drawn as two flat hard-edged discrete color bands (bright core band + saturated darker halo band),
no soft falloff,"""

# ---- 三角色圣经（拟人化重写；阵营 ramp + 剪影体型/姿态/武器）----
CHARACTERS = {
    "ql": {
        "color_emphasis": """the head wool and fleece accents are saturated jade neon-GREEN (wood faction):
dominant #00E08A and #0A7A4A with #06301F shadows, #6FFFC4 highlights, #D6FFF0 only tiny emissive tips,
green-dominant wool, not white,""",
        "body": """[YZ-QL-CHG-001 青角羊, charger]
anthropomorphic upright sheep-folk kemono bipedal character, sheep head with jade neon-cyan wool
and two glowing cyan energy-conducting horns and sheep ears, self-emissive cyan eyes,
lean athletic teenage-boy body type (slim youth), forward-leaning charging posture,
wearing charger gear: circuit-glyph scarf (emissive red-gold data-sigil #FF3B30 / #FFC94D,
original abstract glowing circuit patterns, NOT taoist paper talisman),
mecha-beast shoulder plates, faint holographic star-map cloak projection,
energy-conducting fist gauntlets and charging horn-armor (charger class melee),
wood-element leaf-circuit motif, wood faction neon ramp
#06301F dark, #0A7A4A mid, #00E08A main, #6FFFC4 bright, #D6FFF0 emissive core,""",
    },
    "xw": {
        "color_emphasis": """the head wool is saturated deep neon-BLUE (water faction):
dominant #3D6BFF and #1E3A8F with #0A143D shadows, #7AA8FF highlights, #D6E8FF only tiny emissive tips,
blue-dominant wool, not white,""",
        "body": """[YZ-XW-GRD-001 霜牙羊, guardian]
anthropomorphic upright sheep-folk kemono bipedal character, sheep head with deep-blue water wool
and curled ram horns glowing deep-blue and sheep ears, self-emissive blue eyes,
tall bulky heavy guardian body type (big broad heavy build), calm steady standing pose,
holding a large holographic great-shield in front, ice-crack circuit shoulder guards,
circuit-glyph scarf accent (red-gold #FF3B30 / #FFC94D abstract circuit),
water faction neon ramp #0A143D dark, #1E3A8F mid, #3D6BFF main, #7AA8FF bright, #D6E8FF emissive core,""",
    },
    "qh": {
        "color_emphasis": """the head wool is saturated neon crimson-PINK (fire faction):
dominant #FF2D55 and #A81D4A with #3D0A1E shadows, #FF7AA8 highlights, #FFE3EE only tiny emissive tips,
red-pink-dominant wool, not white,""",
        "body": """[YZ-QH-ARC-002 鬼金羊, archer]
anthropomorphic upright sheep-folk kemono bipedal character, sheep head with crimson-pink fire wool
and small glowing horns and sheep ears, self-emissive pink-red eyes,
small childlike short body type, hunched shoulder-peering cautious posture,
holding a neon short-bow, star-mansion pattern headband plus a small gold bell,
circuit-glyph scarf accent (red-gold #FF3B30 / #FFC94D abstract circuit),
fire faction neon ramp #3D0A1E dark, #A81D4A mid, #FF2D55 main, #FF7AA8 bright, #FFE3EE emissive core,
compliant abstract star-mansion circuit motif, no ghost fire, no skull,""",
    },
}

JOBS = [
    ("anchor_v2_01.png", 1001, "ql"),
    ("anchor_v2_02.png", 2002, "ql"),
    ("anchor_v2_03.png", 3003, "ql"),
    ("anchor_v2_04.png", 4004, "ql"),
    ("anchor_v2_05.png", 5005, "ql"),
    ("probe_xw_grd.png", 6006, "xw"),
    ("probe_qh_arc002.png", 7007, "qh"),
]


def build_prompt(key):
    c = CHARACTERS[key]
    return EMPHASIS_BODY + "\n" + c["color_emphasis"] + "\n" + c["body"] + "\n" + FRAMING + "\n" + CORE_STYLE_V2


def build_workflow(seed, name, prompt):
    wf = {}
    wf["1"] = {"class_type": "UNETLoader", "inputs": {
        "unet_name": "qwen_image_2.1_turbo_int8_convrot.safetensors", "weight_dtype": "default"}}
    wf["2"] = {"class_type": "CLIPLoader", "inputs": {
        "clip_name": "qwen3vl_8b_int8_convrot.safetensors", "type": "qwen_image", "device": "default"}}
    wf["3"] = {"class_type": "VAELoader", "inputs": {"vae_name": "qwen_image_2.1_vae_bf16.safetensors"}}
    wf["4"] = {"class_type": "TextEncodeQwenImage21", "inputs": {
        "clip": ["2", 0], "prompt": prompt, "negative_prompt": NEGATIVE_V2,
        "resolution": 1024, "vae": ["3", 0]}}
    wf["5"] = {"class_type": "EmptyLatentImage", "inputs": {"width": WIDTH, "height": HEIGHT, "batch_size": 1}}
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
    req = urllib.request.Request(HOST + path, data=data, headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            return json.loads(r.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        raise RuntimeError("HTTP %s: %s" % (e.code, e.read().decode("utf-8", "replace")[:2000]))


def preflight():
    needed = ["UNETLoader", "CLIPLoader", "VAELoader", "TextEncodeQwenImage21", "EmptyLatentImage",
              "ManualSigmas", "KSamplerSelect", "RandomNoise", "CFGGuider", "SamplerCustomAdvanced",
              "VAEDecode", "SaveImage"]
    for cls in needed:
        info = get_json("/object_info/" + cls)
        if cls not in info:
            raise RuntimeError("preflight missing node " + cls)
    print("preflight OK", flush=True)


def wait_queue_empty():
    deadline = time.time() + 600
    while time.time() < deadline:
        q = get_json("/queue")
        if not q.get("queue_running") and not q.get("queue_pending"):
            return
        print("queue busy, waiting...", flush=True)
        time.sleep(5)
    raise RuntimeError("queue busy 600s")


def png_size(data):
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    return struct.unpack(">II", data[16:24])


def gen_one(filename, seed, key):
    prompt = build_prompt(key)
    name = Path(filename).stem + "_s%d" % seed
    dest = HERE / filename
    wf = build_workflow(seed, name, prompt)
    wait_queue_empty()
    t0 = time.time()
    pid = post_json("/prompt", {"prompt": wf, "client_id": "yangyang_anchor_v2"})["prompt_id"]
    print("[%s] submitted seed=%d pid=%s" % (filename, seed, pid), flush=True)
    deadline = t0 + PER_IMAGE_TIMEOUT
    while time.time() < deadline:
        time.sleep(4)
        try:
            h = get_json("/history/" + pid)
        except Exception as e:
            print("poll error %s" % e, flush=True)
            continue
        if pid not in h:
            continue
        entry = h[pid]
        st = entry.get("status", {})
        if st.get("completed") is False or st.get("status_str") == "error":
            raise RuntimeError("comfy error " + json.dumps(st, ensure_ascii=False)[:1200])
        for node_out in (entry.get("outputs") or {}).values():
            for img in node_out.get("images", []):
                q = urllib.parse.urlencode({"filename": img["filename"],
                                            "subfolder": img.get("subfolder", ""),
                                            "type": img.get("type", "output")})
                with urllib.request.urlopen(HOST + "/view?" + q, timeout=120) as r:
                    data = r.read()
                if png_size(data) != (WIDTH, HEIGHT):
                    raise RuntimeError("bad size %s" % (png_size(data),))
                dest.write_bytes(data)
                raw = COMFY_OUTPUT / img.get("subfolder", "") / img["filename"]
                dt = time.time() - t0
                print("[%s] SAVED %.1fs raw=%s" % (filename, dt, raw), flush=True)
                return {"file": filename, "seed": seed, "character": key,
                        "model": "qwen_image_2.1_turbo_int8_convrot.safetensors",
                        "text_encoder": "qwen3vl_8b_int8_convrot.safetensors (type=qwen_image)",
                        "vae": "qwen_image_2.1_vae_bf16.safetensors",
                        "pipeline": "Qwen-Image 2.1 Turbo 8-step ManualSigmas+SamplerCustomAdvanced+CFGGuider(cfg=1)+euler",
                        "sigmas": TURBO_SIGMAS,
                        "workflow_source": r"D:\mydev\games\Vampire-Hunter-Roguelite\tools\gen_vhr_assets.py (qwen_t2i)",
                        "script": str(Path(__file__).resolve()),
                        "size": "%dx%d" % (WIDTH, HEIGHT),
                        "prompt": prompt, "negative": NEGATIVE_V2,
                        "prompt_id": pid, "duration_s": round(dt, 1),
                        "comfy_raw_path": str(raw), "status": "ok"}
    raise RuntimeError("TIMEOUT pid=%s" % pid)


def load_manifest():
    p = HERE / "manifest_v2.json"
    if p.exists():
        return json.loads(p.read_text(encoding="utf-8"))
    return {
        "task": "羊羊自走棋 风格锚 v2（拟人化羊族）：5 青角羊候选 + 霜牙羊/鬼金羊差异化验证",
        "direction": "主人二次纠正：保留 v1 霓虹赛博玄学风格，但角色拟人化 upright 羊头人身；个性靠剪影(体型+姿态+武器)，颜色仅阵营标识",
        "prompt_recipe": "EMPHASIS(直立双足+俯视45+离散发光) + 阵营色正面强调 + 角色圣经(拟人化) + 取景 + CORE_STYLE_v2(§7.3 换拟人本体行)；NEGATIVE=§7.3+feral quadruped/four-legged/centaur/full human",
        "negative_note": "cfg=1 时 negative 不生效（官方硬规则）；拟人化与合规靠正面强调+正文 NOT 子句；NEGATIVE 全文留档",
        "comfyui": "0.45.2 @127.0.0.1:8188 (start-E-lowram.bat)",
        "serial_rule": "RTX 3070 8GB 逐张串行，提交前 /queue 空",
        "candidates": [],
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="", help="补跑单张文件名")
    a = ap.parse_args()
    preflight()
    man = load_manifest()
    jobs = [j for j in JOBS if j[0] == a.only] if a.only else JOBS
    for filename, seed, key in jobs:
        try:
            rec = gen_one(filename, seed, key)
        except Exception as e:
            print("[%s] FAILED %s" % (filename, e), flush=True)
            rec = {"file": filename, "seed": seed, "character": key, "status": "failed",
                   "error": str(e)[:1200], "prompt": build_prompt(key), "negative": NEGATIVE_V2,
                   "script": str(Path(__file__).resolve())}
        old = [c for c in man["candidates"] if c.get("file") == rec["file"]]
        if old:
            man.setdefault("superseded", []).extend(old)
        man["candidates"] = [c for c in man["candidates"] if c.get("file") != rec["file"]]
        man["candidates"].append(rec)
        man["candidates"].sort(key=lambda c: c["file"])
        man["updated_at"] = time.strftime("%Y-%m-%d %H:%M:%S")
        (HERE / "manifest_v2.json").write_text(json.dumps(man, ensure_ascii=False, indent=2), encoding="utf-8")
    ok = sum(1 for c in man["candidates"] if c.get("status") == "ok")
    print("DONE %d/%d ok" % (ok, len(jobs)), flush=True)
    sys.exit(0 if ok == len(jobs) else 2)


if __name__ == "__main__":
    main()