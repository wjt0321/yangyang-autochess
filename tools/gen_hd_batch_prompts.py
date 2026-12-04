# -*- coding: utf-8 -*-
# -*- coding: utf-8 -*-
"""T24 HD 批次 prompt 生成器（10 只羊 · 复用拍板锚图 A_cel 的 prompt 原文）。

纪律（来自 assets/style_anchor/anchor_decision.md「2026-12-04 高清插画风主锚裁决」）：
- 复用 D:/mydev/games/_wt/hd-anchor/hd_anchor_manifest.json 里 A_cel 的 prompt 原文，
  **只替换角色专属部分**（羊毛 ramp 四档 HEX / 角型 / 体型 / 姿态 / 武器 / 母题 / 围巾配色 /
   眼色与轮廓光色——这两项随角色调色板，一并按角色专属处理）。
  其余一字不改：渲染语言句、背景句、姿态约束句、合规 Avoid 段。
- Avoid 段**逐字保留锚图原文**：只含合规三判据与文字类排除词（不写物体名，避免诱发）。
- prompt < 1500 字符（脚本断言）。
- 出图尺寸固定 1024×1024（512 禁用：四足回退 + 白毛）。
- 固定 seed 并记录（青角羊复用锚图 seed 2101，其余 2201..2209）。

第二轮（QC 首轮 5 张不合格）：**只改一处**，其余逐字不动（收敛铁律）。
不合格原因与改动见 ROUND2_OVERRIDES 的 reason 字段。
"""
from __future__ import annotations

import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent
OUT_DIR = REPO / "assets" / "style_anchor" / "hd_batch"
CHAR_DIR = REPO / "core" / "data" / "characters"

HERE = Path(__file__).resolve().parent
REPO = HERE.parent
OUT_DIR = REPO / "assets" / "style_anchor" / "hd_batch"
CHAR_DIR = REPO / "core" / "data" / "characters"

# --- 锚图 A_cel 原文的固定段（逐字，不改） ---
HEAD = (
    "High-resolution digital illustration, Chinese occult cyberpunk aesthetic, "
    "plain dark ink-blue background, soft neon glow. Single full-body character centered: "
    "anthropomorphic upright sheep-folk, standing on two legs, vertical torso, two arms, "
    "both feet on the ground; sheep head with "
)
RENDER = (
    " Clean cel-shaded anime illustration, crisp ink line art, flat color blocks with "
    "soft gradient shading, sharp edges, high detail. "
)
CORNER = "Clean empty corners. "
AVOID = (
    "Avoid: divination compass, fortune telling, taoist paper talisman, cinnabar yellow paper charm, "
    "ritual ceremony, incense worship, prayer beads, religious ritual, ghost summoning, skull, "
    "ghost fire, hanzi, characters, writing, watermark, text, frame."
)

# --- 角色专属段：羊毛 / 角 / 眼 / 体型 / 姿态 / 武器 / 围巾 / 披挂 / 母题 / 轮廓光 ---
# 顺序与锚图一致：角 -> 眼 -> 体型+姿态+武器 -> 围巾 -> 披挂投影 -> 母题 -> 轮廓光 -> 地面
CHARS: dict[str, dict[str, object]] = {
    "YZ-QL-CHG-001": {
        "seed": 2101,
        "verbatim_anchor": True,
        "desc": None,  # 直接用锚图原文
    },
    "YZ-QL-SCT-001": {
        "seed": 2201,
        "wool": "BRIGHT JADE GREEN",
        "wool_hex": ("#00E08A", "#6FFFC4", "#0A7A4A", "#06301F"),
        "wool_word": "green",
        "horn": "exactly two thin slightly-curved small glowing cyan energy-conducting horns "
                "(natural proportion, not stubby, not exaggerated, no extra horns)",
        "eye": "cyan",
        "body": "agile tall slim youth body",
        "posture": "side-ready crouched stance on toe tips",
        "weapon": "twin circuit blades and ankle circuit bells",
        "scarf": "red scarf with #FFC94D abstract circuit lines (original circuit patterns, not paper talisman)",
        "drape": "faint holographic wind-ripple cloak projection",
        "motif": "wind-ripple circuit motif",
        "accent": "Neon wind-ripple projection accents.",
        "rim": "neon green",
    },
    "YZ-QL-ARC-001": {
        "seed": 2202,
        "wool": "BRIGHT JADE GREEN",
        "wool_hex": ("#00E08A", "#6FFFC4", "#0A7A4A", "#06301F"),
        "wool_word": "green",
        "horn": "exactly two short cone-shaped glowing cyan energy-conducting horns "
                "(natural proportion, not stubby, not exaggerated, no extra horns)",
        "eye": "pink-white",
        "body": "light small quick youth body",
        "posture": "side-turned bow-drawing stance",
        "weapon": "neon bow and crimson tail-flame tassel at the tail",
        "scarf": "red scarf with #FFC94D abstract circuit lines (original circuit patterns, not paper talisman)",
        "drape": "faint holographic tail-flame cloak projection",
        "motif": "tail-flame circuit motif",
        "accent": "Neon tail-flame projection accents.",
        "rim": "neon green",
    },
    "YZ-QH-MGE-001": {
        "seed": 2203,
        "wool": "BRIGHT CRIMSON PINK",
        "wool_hex": ("#FF2D55", "#FF7AA8", "#A81D4A", "#3D0A1E"),
        "wool_word": "crimson",
        "horn": "exactly two swept-back feather-crown glowing pink energy-conducting horns "
                "(natural proportion, not stubby, not exaggerated, no extra horns)",
        "eye": "pink",
        "body": "flamboyant slender performer youth body",
        "posture": "arms-spread casting pose",
        "weapon": "holographic book scroll and magenta feather-flame holographic cape",
        "scarf": "crimson scarf with #FFC94D abstract circuit lines (original circuit patterns, not paper talisman)",
        "drape": "faint holographic feather-flame cloak projection",
        "motif": "feather-flame circuit motif",
        "accent": "Neon feather-flame projection accents.",
        "rim": "neon pink",
    },
    "YZ-QH-ARC-002": {
        "seed": 2204,
        "wool": "BRIGHT CRIMSON PINK",
        "wool_hex": ("#FF2D55", "#FF7AA8", "#A81D4A", "#3D0A1E"),
        "wool_word": "crimson",
        "horn": "exactly two small curled glowing pink energy-conducting horns "
                "(natural proportion, not stubby, not exaggerated, no extra horns)",
        "eye": "pink-red",
        "body": "small childlike short youth body",
        "posture": "hunched shoulder-peering cautious standing pose",
        "weapon": "neon short bow and star-mansion circuit headband with circuit forehead ornament",
        "scarf": "crimson scarf with #FFC94D abstract circuit lines (original circuit patterns, not paper talisman)",
        "drape": "faint holographic star-mansion cloak projection",
        "motif": "star-mansion circuit motif",
        "accent": "Neon star-mansion projection accents.",
        "rim": "neon pink",
    },
    "YZ-XW-GRD-001": {
        "seed": 2205,
        "wool": "DEEP NEON BLUE",
        "wool_hex": ("#3D6BFF", "#7AA8FF", "#1E3A8F", "#0A143D"),
        "wool_word": "blue",
        "horn": "exactly two curled ram horns glowing deep blue "
                "(natural proportion, not stubby, not exaggerated, no extra horns)",
        "eye": "blue",
        "body": "tall bulky heavy guardian youth body",
        "posture": "calm steady standing pose",
        "weapon": "large holographic great-shield with abstract neon bagua geometry and "
                  "turtle-shell data pattern, ice-crack circuit shoulder guards",
        "scarf": "indigo scarf with #7AA8FF abstract circuit lines (original circuit patterns, not paper talisman)",
        "drape": "faint holographic turtle-shell cloak projection",
        "motif": "turtle-shell data circuit motif",
        "accent": "Neon turtle-shell projection accents.",
        "rim": "neon blue",
    },
    "YZ-XW-MGE-001": {
        "seed": 2206,
        "wool": "DEEP NEON BLUE",
        "wool_hex": ("#3D6BFF", "#7AA8FF", "#1E3A8F", "#0A143D"),
        "wool_word": "blue",
        "horn": "exactly two thin long back-curved glowing blue energy-conducting horns "
                "(natural proportion, not stubby, not exaggerated, no extra horns)",
        "eye": "blue",
        "body": "lean scholar youth body",
        "posture": "calm standing pose holding a scroll",
        "weapon": "star-map scroll and holographic book, third-eye circuit mark on the forehead",
        "scarf": "indigo scarf with #7AA8FF abstract circuit lines (original circuit patterns, not paper talisman)",
        "drape": "faint holographic star-map cloak projection",
        "motif": "star-map data circuit motif",
        "accent": "Neon star-map projection accents.",
        "rim": "neon blue",
    },
    "YZ-BH-ASA-001": {
        "seed": 2207,
        "wool": "SILVER-WHITE COLD",
        "wool_hex": ("#C9D6E8", "#E8F4FF", "#6E8296", "#2A3440"),
        "wool_word": "silver-white",
        "horn": "exactly two blade-edge straight cold-silver glowing horns "
                "(natural proportion, not stubby, not exaggerated, no extra horns)",
        "eye": "white",
        "body": "burly warrior youth body",
        "posture": "arms-crossed intimidating stance",
        "weapon": "mecha claws and white-brow tiger-stripe face mask",
        "scarf": "silver scarf with #E8F4FF abstract circuit lines (original circuit patterns, not paper talisman)",
        "drape": "faint holographic blade-flash cloak projection",
        "motif": "blade-flash circuit motif",
        "accent": "Neon blade-flash projection accents.",
        "rim": "neon silver",
    },
    "YZ-MT-HRD-001": {
        "seed": 2208,
        "wool": "WARM AMBER",
        "wool_hex": ("#FFB000", "#FFD466", "#A8741A", "#3D2A06"),
        "wool_word": "amber",
        "horn": "exactly two rounded short glowing amber energy-conducting horns "
                "(natural proportion, not stubby, not exaggerated, no extra horns)",
        "eye": "warm-white",
        "body": "gentle elder youth body",
        "posture": "slightly bent staff-stroking pose",
        "weapon": "data staff with rice-ear light strands",
        "scarf": "amber scarf with #FFD466 abstract circuit lines (original circuit patterns, not paper talisman)",
        "drape": "faint holographic rice-ear cloak projection",
        "motif": "harvest rice-ear data circuit motif",
        "accent": "Neon rice-ear projection accents.",
        "rim": "neon amber",
    },
    "YZ-MT-GRD-001": {
        "seed": 2209,
        "wool": "JADE-WHITE AMBER-TINTED",
        "wool_hex": ("#FFB000", "#FFD466", "#A8741A", "#3D2A06"),
        "wool_word": "amber",
        "horn": "exactly one deer-antler-shaped single glowing amber energy-conducting horn "
                "(natural proportion, not exaggerated, no second horn)",
        "eye": "warm-white",
        "body": "broad benevolent heavy youth body",
        "posture": "both-hands guarding pose",
        "weapon": "scale-pattern holographic armor and auspicious-cloud holographic ribbon projection",
        "scarf": "amber scarf with #FFD466 abstract circuit lines (original circuit patterns, not paper talisman)",
        "drape": "faint holographic auspicious-cloud ribbon projection",
        "motif": "benevolent-beast scale circuit motif",
        "accent": "Neon scale-pattern projection accents.",
        "rim": "neon amber",
    },
}

# ======================================================================================
# 第二轮重跑覆盖（QC 首轮 5 张不合格）
#
# 收敛铁律（anchor_decision.md「2026-12-04 高清插画风主锚裁决」教训）：
#   **保持已通过 prompt 的原文，一次只加一处改动** —— 多处同时改会整体漂移。
#   所以每张只改**一处**（下面 reason 写明改的是哪一处），其余逐字不动。
#   另：Avoid 段里写物体名会诱发该物体（prompts_v2f.py 头注实证），
#   故新增的排除描述**只落在角色专属段**（武器/披挂/母题），不碰合规 Avoid 段。
# ======================================================================================
ROUND2_OVERRIDES: dict[str, dict[str, object]] = {
    # 失败：全息书卷上出现成行伪文字（放大可见字形笔画）。
    # 改一处：武器段 —— 「书卷」是纸面载体，模型必给它写字。
    #          改为「全息数据板」等**非纸面**载体，正向描述（不写物体名进 Avoid）。
    "YZ-QH-MGE-001": {
        "seed": 2301,
        "weapon": "holographic star-map data tablet with glowing constellation grid lines "
                  "and magenta feather-flame holographic cape",
    },
    # 失败：盾面八卦纹外围出现类字形符号（似字纹）。
    # 改一处：武器段 —— 去掉「bagua」（八卦纹样本身就是符号堆叠源），
    #          换成纯几何的「circuit arc lattice」。
    "YZ-XW-GRD-001": {
        "seed": 2302,
        "weapon": "large holographic great-shield with plain neon circuit arc lattice and "
                  "turtle-shell data pattern, ice-crack circuit shoulder guards",
    },
    # 失败：星图卷/书页面上有成行伪文字。
    # 改一处：武器段 —— 「书」字去掉，改为非纸面的星图投影板。
    "YZ-XW-MGE-001": {
        "seed": 2303,
        "weapon": "holographic star-map projection panel with glowing constellation grid lines, "
                  "third-eye circuit mark on the forehead",
    },
    # 失败：腰间挂橙符牌且上有类汉字笔画 + 纸符。
    # 改一处：披挂段 —— 「faint holographic rice-ear cloak projection」里
    #          「rice-ear」（稻穗）被画成实物符牌；改为纯光纹投影，不给实体挂件。
    "YZ-MT-HRD-001": {
        "seed": 2304,
        "drape": "faint holographic amber light-weave projection, no hanging objects",
    },
    # 失败：设计为单鹿角，实际出双盘羊角（违反角色设定角数）。
    # 改一处：角型段 —— 强化「单角」并加「从额头正中长出」的方位正向描述。
    "YZ-MT-GRD-001": {
        "seed": 2305,
        "horn": "exactly ONE single deer-antler-shaped amber energy-conducting horn "
                "growing from the centre of the forehead "
                "(one horn only, natural proportion, not exaggerated, no second horn)",
    },
}

# ======================================================================================
# 第三轮重跑覆盖（QC 第二轮 3 张不合格）
#
# 同样遵守收敛铁律：**每张只改一处**，其余逐字不动。
# 第三轮的改动理由（都是「换表达方式」而不是「加排除词」——
#   排除词写在 Avoid 段会诱发该物体，prompts_v2f.py 头注实证）：
#   - 林驹羊：改体型段 —— 「身上长满羊毛」被画成「羊身」，
#     连带画出羊体后腿（四足）。改为「羊毛只在上身、露人类四肢」的**正向**描述。
#   - 星目羊：改武器段 —— 「面板」这类实体表面会被模型当画布写字。
#     改为「星图直接投影在空气中」，去掉可写字的实体载体。
#   - 麟甲羊：改角型段 —— 前两轮「exactly ONE ... no second horn」无效
#     （模型默认给两只羊角）。改为描述**鹿角分叉形状**的**正向**视觉描述，
#     并把「单」放在分叉描述之后（避免与「two」类默认语义冲突）。
# ======================================================================================
ROUND3_OVERRIDES: dict[str, dict[str, object]] = {
    "YZ-QL-SCT-001": {
        "seed": 2306,
        "body": "agile tall slim youth body, cropped sleeveless fleece vest only on the chest "
                "and shoulders, bare slender human arms and bare slender human legs",
    },
    "YZ-XW-MGE-001": {
        "seed": 2307,
        "weapon": "constellation lines projected directly into the air in front of the chest "
                  "as floating light arcs and star points, third-eye circuit mark on the forehead",
    },
    "YZ-MT-GRD-001": {
        "seed": 2308,
        "horn": "a single branching stag antler with forked tines rising from the top of the head, "
                "one antler only, no second horn, no curled ram horns",
    },
}

# ======================================================================================
# 第四轮重跑覆盖（QC 第三轮仅剩 1 张不合格）
#
# 星目羊第 3 轮同时出了两个红线：**手里纸卷上的伪文字** + **胸前骷髅徽**。
# 教训（写进 H6 收敛铁律的补充）：把「实体载体」从 prompt 里去掉之后，
# 模型会**换一种载体**把同样的东西画出来（第 2 轮是面板上写字，
# 第 3 轮变成手里拿纸卷 + 胸前徽章）。所以不能靠「删掉载体」来修，
# 必须**正面指定这个角色手里拿的东西是什么**，且明确它不是纸面。
#
# 本轮改一处（武器段）：
#   「star-map scroll / book / panel」全部换成
#   「a solid glowing constellation orb held in both hands」——
#   球体没有可写字的平面，模型无从落笔；
#   骷髅徽的诱因是「circuit mark on the forehead」的第三目纹 + 衣袍纹样，
#   改为「plain unmarked forehead with a single small glowing dot」降低徽章载体。
# 仍遵守：其余逐字不动，只改这一处。
# ======================================================================================
ROUND4_OVERRIDES: dict[str, dict[str, object]] = {
    "YZ-XW-MGE-001": {
        "seed": 2309,
        "weapon": "a solid glowing blue constellation orb held in both hands, "
                  "the orb is a smooth featureless sphere of light with only star points inside, "
                  "plain unmarked forehead with a single small glowing dot",
    },
}

# 锚图原文（青角羊逐字复用）
ANCHOR_PROMPT = (
    HEAD
    + "BRIGHT JADE GREEN wool (#00E08A main, #6FFFC4 highlight, #0A7A4A mid, #06301F shadow, "
      "green not grey not white), sheep ears, exactly two proportionate natural-length glowing cyan "
      "energy-conducting horns (moderate sheep-horn size, not stubby, not exaggerated, no extra horns), "
      "self-emissive cyan eyes; lean youth body, forward-leaning charging stance, energy gauntlets, "
      "horned shoulder armor, red scarf with #FFC94D abstract circuit lines (original circuit patterns, "
      "not paper talisman), faint holographic star-map cloak projection, wood-leaf circuit motif, "
      "neon green rim light, plain empty ground."
    + RENDER
    + "Neon star-map projection accents. "
    + CORNER
    + AVOID
)


def build_prompt(cid: str, round2: bool = False, round3: bool = False,
                   round4: bool = False) -> str:
    spec = dict(CHARS[cid])
    if round2:
        spec.update(ROUND2_OVERRIDES[cid])  # type: ignore[arg-type]
    if round3:
        spec.update(ROUND3_OVERRIDES[cid])  # type: ignore[arg-type]
    if round4:
        spec.update(ROUND4_OVERRIDES[cid])  # type: ignore[arg-type]
    if spec.get("verbatim_anchor"):
        return ANCHOR_PROMPT
    main, hi, mid, shadow = spec["wool_hex"]  # type: ignore[misc]
    desc = (
        f"{spec['wool']} wool ({main} main, {hi} highlight, {mid} mid, {shadow} shadow, "
        f"{spec['wool_word']} not grey not white), sheep ears, {spec['horn']}, "
        f"self-emissive {spec['eye']} eyes; {spec['body']}, {spec['posture']}, {spec['weapon']}, "
        f"{spec['scarf']}, {spec['drape']}, {spec['motif']}, {spec['rim']} rim light, plain empty ground."
    )
    prompt = HEAD + desc + RENDER + str(spec["accent"]) + " " + CORNER + AVOID
    assert len(prompt) < 1500, (cid, len(prompt))
    return prompt


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    manifest: dict[str, dict] = {}
    for cid, spec in CHARS.items():
        prompt = build_prompt(cid)
        assert len(prompt) < 1500, (cid, len(prompt))
        char_json = json.loads((CHAR_DIR / f"{cid}.json").read_text(encoding="utf-8"))
        manifest[cid] = {
            "name": char_json["name"],
            "seed": spec["seed"],
            "chars": len(prompt),
            "verbatim_anchor": bool(spec.get("verbatim_anchor")),
            "prompt": prompt,
        }
        print(f"{cid} {char_json['name']} seed={spec['seed']} chars={len(prompt)}")
    (OUT_DIR / "hd_batch_prompts.json").write_text(
        json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    print(f"written {OUT_DIR / 'hd_batch_prompts.json'}")

    # 第二轮：只对首轮 QC 不合格的 5 张，各改一处
    if ROUND2_OVERRIDES:
        r2: dict[str, dict] = {}
        for cid, ov in ROUND2_OVERRIDES.items():
            prompt = build_prompt(cid, round2=True)
            assert len(prompt) < 1500, (cid, len(prompt))
            char_json = json.loads((CHAR_DIR / f"{cid}.json").read_text(encoding="utf-8"))
            r2[cid] = {
                "name": char_json["name"],
                "seed": ov["seed"],
                "chars": len(prompt),
                "changed_fields": sorted(k for k in ov if k != "seed"),
                "round1_seed": CHARS[cid]["seed"],
                "prompt": prompt,
            }
            print(f"[round2] {cid} {char_json['name']} seed={ov['seed']} "
                  f"chars={len(prompt)} changed={r2[cid]['changed_fields']}")
        (OUT_DIR / "hd_batch_prompts_round2.json").write_text(
            json.dumps(r2, ensure_ascii=False, indent=2), encoding="utf-8"
        )
        print(f"written {OUT_DIR / 'hd_batch_prompts_round2.json'}")

    # 第三轮：只对第二轮 QC 仍不合格的 3 张，各改一处
    if ROUND3_OVERRIDES:
        r3: dict[str, dict] = {}
        for cid, ov in ROUND3_OVERRIDES.items():
            prompt = build_prompt(cid, round2=cid in ROUND2_OVERRIDES, round3=True)
            assert len(prompt) < 1500, (cid, len(prompt))
            char_json = json.loads((CHAR_DIR / f"{cid}.json").read_text(encoding="utf-8"))
            r3[cid] = {
                "name": char_json["name"],
                "seed": ov["seed"],
                "chars": len(prompt),
                "changed_fields": sorted(k for k in ov if k != "seed"),
                "round1_seed": CHARS[cid]["seed"],
                "round2_seed": (ROUND2_OVERRIDES.get(cid) or {}).get("seed"),
                "prompt": prompt,
            }
            print(f"[round3] {cid} {char_json['name']} seed={ov['seed']} "
                  f"chars={len(prompt)} changed={r3[cid]['changed_fields']}")
        (OUT_DIR / "hd_batch_prompts_round3.json").write_text(
            json.dumps(r3, ensure_ascii=False, indent=2), encoding="utf-8"
        )
        print(f"written {OUT_DIR / 'hd_batch_prompts_round3.json'}")

    # 第四轮：只对第三轮 QC 仍不合格的 1 张，改一处
    if ROUND4_OVERRIDES:
        r4: dict[str, dict] = {}
        for cid, ov in ROUND4_OVERRIDES.items():
            prompt = build_prompt(cid, round2=cid in ROUND2_OVERRIDES,
                                  round3=cid in ROUND3_OVERRIDES, round4=True)
            assert len(prompt) < 1500, (cid, len(prompt))
            char_json = json.loads((CHAR_DIR / f"{cid}.json").read_text(encoding="utf-8"))
            r4[cid] = {
                "name": char_json["name"],
                "seed": ov["seed"],
                "chars": len(prompt),
                "changed_fields": sorted(k for k in ov if k != "seed"),
                "round1_seed": CHARS[cid]["seed"],
                "round2_seed": (ROUND2_OVERRIDES.get(cid) or {}).get("seed"),
                "round3_seed": (ROUND3_OVERRIDES.get(cid) or {}).get("seed"),
                "prompt": prompt,
            }
            print(f"[round4] {cid} {char_json['name']} seed={ov['seed']} "
                  f"chars={len(prompt)} changed={r4[cid]['changed_fields']}")
        (OUT_DIR / "hd_batch_prompts_round4.json").write_text(
            json.dumps(r4, ensure_ascii=False, indent=2), encoding="utf-8"
        )
        print(f"written {OUT_DIR / 'hd_batch_prompts_round4.json'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
