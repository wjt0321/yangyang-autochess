# -*- coding: utf-8 -*-
"""T24 HD 资产入库工具（asset_intake_hd.py）。

与 T12 的 tools/asset_intake.py（像素风专用）**并列**存在，不改像素风工具的行为：
  像素风工具（不可用于 HD）：块对齐 nearest 降采样 + <=16 色量化 + GMM 场景分割。
  HD 工具（本文件）：不做 16 色量化、不做块对齐降采样。

链路：魔数校验 -> 重编码真 PNG -> HD 抠图（墨线屏障洪水填充 + 竖条开运算取高瘦核心
+ 逐行 x 范围约束（双腿分段）+ 脚底裁切）-> 软 alpha -> 画布装配
-> Lanczos 预乘 alpha 降采样 -> Godot 导入 -> .import 关键项校验
-> 无头 AssetResolver 命中断言（has=true / fallback=false / tint=白）。

复用 asset_intake.py 的机械件（魔数检测 / 落盘路径解析 / Godot 导入 / .import 校验 /
无头 resolve 断言 / 清单状态列），避免两套实现漂移。
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Any

try:
    import numpy as np
except ImportError:  # pragma: no cover
    sys.stderr.write("[asset_intake_hd] 需要 numpy：pip install numpy\n")
    raise

try:
    from PIL import Image
except ImportError:  # pragma: no cover
    sys.stderr.write("[asset_intake_hd] 需要 Pillow：pip install Pillow\n")
    raise

try:
    from scipy import ndimage as _ndimage
except ImportError:  # pragma: no cover
    sys.stderr.write("[asset_intake_hd] 需要 scipy（形态学运算）：pip install scipy\n")
    raise

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import asset_intake as px  # noqa: E402  像素风工具：本文件只复用其机械件


# --------------------------------------------------------------------------------------
# HD 参数（相对量，随源图尺寸自适应）
# --------------------------------------------------------------------------------------

# A4 棋盘精灵落盘尺寸。理由（详见 docs/tasks/t14-asset-production.md §HD 口径）：
#   A4 的显示框最大 = `ui/battle_stage.gd` `ART_SIZE := 104.0`（2× 迁移后），其余为
#   战前棋盘立绘 96×68 / 板凳立绘 72×52 / 对手预览 32×32。
#   256 相对最大显示框 104 有 2.46× 余量：既覆盖 1:1 设备像素，又在 1.5× 高 DPI
#   （手机 Web 画布 1080×2400）下仍不糊。
#   用方形画布（而非逐角色紧裁）—— 10 个角色在同一画布内按同一比例缩放，
#   棋盘上各角色的**视觉体量一致**（紧裁会让高瘦角色与矮壮角色大小不一）。
HD_TARGET_SIZES: dict[str, tuple[int, int]] = {
    "A2": (256, 256),
    "A3": (256, 256),
    "A4": (256, 256),
}

# --- 抠图参数（全部按源图尺寸归一，1024 基准） ---
HD_INK_STD = 4.0          # 墨线判定的局部标准差阈值（绝对亮度级）
HD_INK_DARK = 1.0         # 墨线判定的「比邻域暗」阈值
HD_INK_CLOSE = 5          # 墨线闭运算核
HD_INK_DILATE = 5         # 墨线膨胀核（成屏障）
HD_VOPEN = 0.068          # 竖条开运算长度（×短边）：角色「高瘦」，地面圆纹「扁平」
HD_VOPEN_MIN = 0.12      # 竖条开运算的最小长度（×短边）：低于此长度的「高瘦」结构不予采信
HD_ROWPAD = 0.026         # 单段行的 x 范围外扩（×短边）—— 保留围巾/披风的横向细节
HD_LEGPAD = 8             # 多段行（双腿）各段的外扩（像素）—— 排除腿间的地面阴影
HD_RUN_GAP = 6            # 判定「多段」的列间隔（像素）
HD_FOOT_TRUNK = 0.55      # 脚底判据：行宽 >= 躯干宽 × 该系数 视为「躯干级」
HD_FOOT_TRUNK_H = 0.45    # 躯干宽取样区间（角色高度的上半部分）
HD_FOOT_PAD = 6           # 脚底裁切的余量（像素）
HD_SMOKE_MAX = 0.03       # 相对最大连通域的碎片上限（绿烟 / 火星）
HD_EDGE_BAND = 5          # 软边带宽度（像素）
HD_MARGIN = 0.03          # 画布留白比


# --------------------------------------------------------------------------------------
# 形态学工具
# --------------------------------------------------------------------------------------

def _border_components(mask: np.ndarray) -> np.ndarray:
    """返回所有与画幅边界连通的连通域（洪水填充背景的结果）。"""
    lab, n = _ndimage.label(mask)
    if n == 0:
        return np.zeros_like(mask)
    border = set()
    for arr in (lab[0, :], lab[-1, :], lab[:, 0], lab[:, -1]):
        border.update(int(v) for v in np.unique(arr) if v)
    keep = np.zeros(n + 1, dtype=bool)
    keep[list(border)] = True
    return keep[lab]


def _components(mask: np.ndarray) -> list[tuple[int, np.ndarray]]:
    lab, n = _ndimage.label(mask)
    out = []
    for i in range(1, n + 1):
        m = lab == i
        size = int(m.sum())
        if size > 0:
            out.append((size, m))
    out.sort(key=lambda kv: -kv[0])
    return out


# --------------------------------------------------------------------------------------
# HD 抠图
# --------------------------------------------------------------------------------------

def hd_cutout(rgb: Image.Image) -> tuple[np.ndarray, dict[str, Any]]:
    """输入 RGB 图像，输出 (float alpha 0..1, 统计字典)。

    步骤（每一步都针对锚图的两个已知问题设计）：
    1. **墨线屏障洪水填充**：赛璐璐插画有连贯墨线轮廓，背景是平滑渐变。
       把「局部标准差高且比邻域暗」的像素当屏障，从画幅边界做洪水填充；
       填不到的封闭区域 = 角色（含深色躯干与墨线，不会被背景色吞掉）。
    2. **竖条开运算取高瘦核心**：角色是「高瘦」结构，脚下的发光地面圆纹与
       绿色烟缕是「扁平/断续」结构。竖条结构元开运算抹掉扁平笔画。
    3. **逐行 x 范围约束**：
       - 单段行（躯干/上半身）：允许整行范围 + 外扩，保留围巾/披风等横向细节；
       - 多段行（双腿）：只保留各段本身，**排除腿间的地面阴影**
         （那段阴影被脚下辉光围住，会被洪水填充误判为前景）。
    4. **脚底裁切**：核心的行宽若回到「躯干级」，其下就是地面圆纹。
       取**从下往上最后一个躯干级宽行**为脚底。
    5. **碎片清理**：绿烟 / 火星是分离的小碎块，丢弃。
    6. **软 alpha**：主体内部 alpha=1；边缘 5px 带按局部对比度衰减。
    """
    a = np.asarray(rgb.convert("RGB")).astype(np.float32)
    h, w, _ = a.shape
    short = float(min(h, w))
    lum = a.mean(axis=2)

    # --- 1. 墨线屏障 + 洪水填充 ---
    mean = _ndimage.uniform_filter(lum, size=5)
    mean2 = _ndimage.uniform_filter(lum * lum, size=5)
    std = np.sqrt(np.maximum(mean2 - mean * mean, 0.0))
    ink = (std > HD_INK_STD) & ((mean - lum) > HD_INK_DARK)
    ink = _ndimage.binary_closing(ink, structure=np.ones((HD_INK_CLOSE, HD_INK_CLOSE)))
    barrier = _ndimage.binary_dilation(ink, structure=np.ones((HD_INK_DILATE, HD_INK_DILATE)))

    outside = _border_components(~barrier)
    fg = ~outside
    fg[:2, :] = False
    fg[-2:, :] = False
    fg[:, :2] = False
    fg[:, -2:] = False

    # --- 2. 竖条开运算核心 ---
    vlen = max(8, int(round(HD_VOPEN * short)))
    vopen = _ndimage.binary_opening(fg, structure=np.ones((vlen, 1)))
    comps = _components(vopen)
    if not comps:
        raise px.IntakeError("抠图失败：竖条开运算后无主体结构（源图可能不是单角色立绘）")
    biggest = comps[0][0]
    core = np.zeros_like(fg)
    for s, m in comps:
        if s >= biggest * 0.12:
            core |= m
    # 更长结构元：只保留**确实高瘦**的躯干/腿（把扁平地面圆纹彻底排除）
    vlong = max(vlen + 1, int(round(HD_VOPEN_MIN * short)))
    tall = _ndimage.binary_opening(core, structure=np.ones((vlong, 1)))
    tall_comps = _components(tall)
    if tall_comps:
        tb = tall_comps[0][0]
        tall_core = np.zeros_like(core)
        for s, m in tall_comps:
            if s >= tb * 0.12:
                tall_core |= m
        core = tall_core

    # --- 4a. 脚底线：核心逐行宽度的「躯干级」判据 ---
    roww: dict[int, int] = {}
    for y in range(h):
        xs = np.where(core[y])[0]
        if len(xs):
            roww[y] = int(xs.max() - xs.min() + 1)
    ys = sorted(roww)
    if not ys:
        raise px.IntakeError("抠图失败：核心为空")
    top, bottom = ys[0], ys[-1]
    trunk_w = int(np.median([roww[y] for y in ys if y <= top + HD_FOOT_TRUNK_H * (bottom - top)]))
    foot = bottom
    for y in sorted(ys, reverse=True):
        if roww[y] >= HD_FOOT_TRUNK * trunk_w:
            foot = y
            break
    foot = min(h - 1, foot + HD_FOOT_PAD)

    # --- 3. 逐行 x 范围约束 ---
    pad = max(4, int(round(HD_ROWPAD * short)))
    rowmask = np.zeros_like(fg)
    for y in range(h):
        xs = np.where(core[y])[0]
        if len(xs) == 0:
            continue
        splits = np.where(np.diff(xs) > HD_RUN_GAP)[0]
        runs = np.split(xs, splits + 1)
        if len(runs) == 1:
            # 单段（躯干/上半身）：保留横向细节（围巾、披风、甲片）
            rowmask[y, max(0, xs.min() - pad):min(w - 1, xs.max() + pad) + 1] = True
        else:
            # 多段（双腿）：只保留各段，排除腿间的地面阴影
            for g in runs:
                rowmask[y, max(0, g.min() - HD_LEGPAD):min(w - 1, g.max() + HD_LEGPAD) + 1] = True

    char = fg & rowmask
    char[foot + 1:, :] = False

    # --- 5. 碎片清理 ---
    comps2 = _components(char)
    if not comps2:
        raise px.IntakeError("抠图失败：清理后无主体")
    biggest2 = comps2[0][0]
    for s, m in comps2:
        if s < biggest2 * HD_SMOKE_MAX:
            char &= ~m

    # --- 6. 软 alpha ---
    inner = _ndimage.binary_erosion(char, structure=np.ones((HD_EDGE_BAND, HD_EDGE_BAND)))
    edge = char & ~inner
    alpha = np.zeros((h, w), np.float32)
    alpha[inner] = 1.0
    blur = _ndimage.uniform_filter(lum, size=15)
    alpha[edge] = np.clip(np.abs(lum[edge] - blur[edge]) / 12.0, 0.15, 1.0)

    ys2, xs2 = np.where(alpha > 0.5)
    stats = {
        "ink_barrier_px": int(barrier.sum()),
        "flood_fg_px": int(fg.sum()),
        "vopen_len": vlen,
        "core_px": int(core.sum()),
        "char_px": int(char.sum()),
        "trunk_width": trunk_w,
        "foot_line": foot,
        "bbox": [int(xs2.min()), int(ys2.min()), int(xs2.max()), int(ys2.max())] if len(ys2) else [],
    }
    return alpha, stats


def hd_compose(rgb: Image.Image, alpha: np.ndarray, size: tuple[int, int],
               margin_ratio: float = HD_MARGIN) -> Image.Image:
    """按脚底裁切（主体 bbox）后等比缩放，装配进目标画布并居中。

    bbox 底边即脚底 —— 地面圆纹 / 绿色烟缕不在主体掩膜内，天然被排除。
    """
    solid = alpha > 0.5
    ys, xs = np.where(solid)
    if len(ys) == 0:
        raise px.IntakeError("抠图结果为空（主体完全丢失）")
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    x0, x1 = int(xs.min()), int(xs.max()) + 1
    body_rgb = rgb.crop((x0, y0, x1, y1))
    body_a = Image.fromarray((alpha[y0:y1, x0:x1] * 255).astype(np.uint8), mode="L")

    tw, th = size
    m = int(min(tw, th) * margin_ratio)
    scale = min((tw - 2 * m) / body_rgb.width, (th - 2 * m) / body_rgb.height)
    nw, nh = max(1, int(round(body_rgb.width * scale))), max(1, int(round(body_rgb.height * scale)))
    body_rgb = body_rgb.resize((nw, nh), Image.LANCZOS)
    body_a = body_a.resize((nw, nh), Image.LANCZOS)

    canvas = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
    canvas.paste(body_rgb, ((tw - nw) // 2, (th - nh) // 2), body_a)
    return canvas


def downsample_hd(img: Image.Image, size: tuple[int, int]) -> Image.Image:
    """Lanczos 降采样 + 预乘 alpha（避免半透明边缘出黑边/白边）。

    **不做**色板量化、**不做**块对齐降采样 —— 那是像素风专用，会毁掉插画渐变。
    """
    if img.size == size:
        return img
    arr = np.asarray(img.convert("RGBA")).astype(np.float32) / 255.0
    al = arr[:, :, 3:4]
    pre = np.concatenate([arr[:, :, :3] * al, al], axis=2)
    pre_img = Image.fromarray((pre * 255).round().astype(np.uint8), "RGBA")
    small = pre_img.resize(size, Image.LANCZOS)
    out = np.asarray(small).astype(np.float32) / 255.0
    oa = out[:, :, 3:4]
    orgb = np.where(oa > 1e-6, out[:, :, :3] / np.maximum(oa, 1e-6), 0.0)
    return Image.fromarray((np.concatenate([np.clip(orgb, 0, 1), oa], axis=2) * 255)
                           .round().astype(np.uint8), "RGBA")


# --------------------------------------------------------------------------------------
# .import 关键项
# --------------------------------------------------------------------------------------

# HD 资产 .import 关键项。与风格锚一致的部分：fix_alpha_border=true / compress/mode=0
# （无损）/ vram_texture=false。
# 差异：**mipmaps/generate=true** —— HD 源 256 要缩到 96×68 / 72×52 / 32×32 显示，
# 最小缩到 1/8；不开 mipmap 的双线性在 8× 缩小下会明显锯齿/闪烁。纹理各向同性缩放
# （无旋转/无图集拼接），mipmap 不会引入图块间渗色。
HD_IMPORT_KEYS: dict[str, str] = {
    "process/fix_alpha_border": "true",
    "compress/mode": "0",
    "mipmaps/generate": "true",
    "vram_texture": "false",
}


def _write_import_params(import_path: Path, keys: dict[str, str]) -> list[str]:
    """把 .import 的 [params] 段改成给定关键项（保留 uid / path / deps 不动）。

    返回实际改动的键名。Godot 下次导入会按新参数重建 .ctex。
    """
    if not import_path.exists():
        raise px.IntakeError(f".import 文件不存在: {import_path}")
    text = import_path.read_text(encoding="utf-8")
    changed: list[str] = []
    for key, value in keys.items():
        pat = re.compile(rf"^{re.escape(key)}\s*=\s*\S+\s*$", re.MULTILINE)
        if pat.search(text):
            new_text = pat.sub(f"{key} = {value}", text)
        else:
            new_text = text.rstrip("\n") + f"\n{key} = {value}\n"
        if new_text != text:
            changed.append(key)
        text = new_text
    import_path.write_text(text, encoding="utf-8", newline="\n")
    return changed


def check_hd_import(import_path: Path) -> dict[str, Any]:
    if not import_path.exists():
        return {"ok": False, "missing": str(import_path), "settings": {}, "mismatches": []}
    text = import_path.read_text(encoding="utf-8", errors="replace")
    settings: dict[str, str] = {}
    for key in HD_IMPORT_KEYS:
        if key == "vram_texture":
            m = re.search(r'"vram_texture"\s*:\s*(\w+)', text)
        else:
            m = re.search(rf"^{re.escape(key)}\s*=\s*(\S+)\s*$", text, re.MULTILINE)
        if m:
            settings[key] = m.group(1)
    mismatches = [f"{k}={settings.get(k)}（期望 {v}）"
                  for k, v in HD_IMPORT_KEYS.items() if settings.get(k) != v]
    return {"ok": not mismatches, "missing": None, "settings": settings, "mismatches": mismatches}


# --------------------------------------------------------------------------------------
# 单资产入库
# --------------------------------------------------------------------------------------

def intake_hd_one(asset_id: str, source: Path, project: Path, *,
                   size_override: tuple[int, int] | None,
                   do_import: bool, do_resolve: bool, godot: str,
                   margin_ratio: float = HD_MARGIN) -> dict[str, Any]:
    if not source.exists():
        raise px.IntakeError(f"源文件不存在: {source}")

    kind, key, category = px.parse_asset_id(asset_id)
    target, target_size = px.resolve_target(asset_id, project, size_override)
    if target_size is None:
        target_size = HD_TARGET_SIZES.get(category.upper(), (256, 256))

    data = source.read_bytes()
    fmt = px.detect_format(data)
    if fmt == "UNKNOWN":
        raise px.IntakeError(f"未知格式，拒收（魔数 {px.magic_hex(data)}）: {source}")

    entry: dict[str, Any] = {
        "asset_id": asset_id,
        "source": str(source),
        "path": str(target.relative_to(project)).replace("\\", "/"),
        "source_format": fmt,
        "source_magic": px.magic_hex(data),
        "reencoded_from": None if fmt == "PNG" else fmt,
        "qc_status": "pending",
        "qc_notes": [],
        "auto_checks": {},
        "pipeline": "hd-v4",
    }

    img, fmt, magic = px.load_source_image(source)
    entry["source_format"] = fmt
    entry["source_magic"] = magic
    rgb = img.convert("RGB")

    alpha, stats = hd_cutout(rgb)
    entry["cutout"] = stats

    composed = hd_compose(rgb, alpha, target_size, margin_ratio=margin_ratio)
    final = downsample_hd(composed, target_size)

    target.parent.mkdir(parents=True, exist_ok=True)
    final.save(target, format="PNG", optimize=True)
    written = target.read_bytes()
    entry["magic"] = px.magic_hex(written)
    entry["size"] = list(final.size)
    entry["bytes"] = len(written)

    arr = np.asarray(final)
    entry["auto_checks"]["png_magic"] = entry["magic"].startswith("89504e47")
    entry["auto_checks"]["has_alpha"] = bool((arr[:, :, 3] < 255).any())
    entry["auto_checks"]["target_size"] = list(final.size) == list(target_size)
    entry["auto_checks"]["bg_transparent"] = bool((arr[0, :, 3] == 0).all())
    if entry["auto_checks"]["has_alpha"]:
        px_rgb = arr[:, :, :3][arr[:, :, 3] > 200]
        if len(px_rgb):
            uniq = int(len(np.unique(px_rgb.reshape(-1, 3), axis=0)))
            entry["opaque_colors"] = uniq
            # HD 不量化 —— 真实色数必须远大于 16（否则说明被量化过）
            entry["auto_checks"]["not_quantized"] = uniq > 16

    import_path = target.with_suffix(target.suffix + ".import")
    if do_import:
        if import_path.exists():
            entry["import_params_rewritten"] = _write_import_params(import_path, HD_IMPORT_KEYS)
        rc, out = px.run_godot_import(project, godot)
        entry["import_rc"] = rc
        entry["auto_checks"]["import_clean"] = rc == 0
        chk = check_hd_import(import_path)
        entry["import_settings"] = chk["settings"]
        entry["auto_checks"]["import_settings"] = bool(chk["ok"])
        entry["import_mismatches"] = chk["mismatches"]

    if do_resolve:
        res = px.verify_resolve(asset_id, project, godot)
        entry["resolve"] = res.get("fields") or res.get("line")
        entry["auto_checks"]["resolve_hit"] = bool(res.get("ok"))

    return entry


# --------------------------------------------------------------------------------------
# CLI
# --------------------------------------------------------------------------------------

def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(
        prog="asset_intake_hd.py",
        description=("HD 资产入库工具：魔数校验 -> 真 PNG -> HD 抠图（墨线屏障洪水填充 + "
                     "竖条开运算核心 + 逐行 x 范围约束 + 脚底裁切）-> Lanczos 降采样 "
                     "-> 落盘 -> Godot 导入 -> .import 校验 -> 无头 resolve 断言。"
                     "**不做** 16 色量化 / 块对齐降采样。"),
    )
    p.add_argument("--project", default=None)
    p.add_argument("--godot", default=px.DEFAULT_GODOT)
    sub = p.add_subparsers(dest="command", required=True)

    ip = sub.add_parser("intake", help="把一张 HD 源图按编号落盘")
    ip.add_argument("--asset-id", required=True)
    ip.add_argument("--source", required=True)
    ip.add_argument("--size", type=px.parse_size, default=None, help="覆盖目标尺寸 WxH")
    ip.add_argument("--margin-ratio", type=float, default=HD_MARGIN)
    ip.add_argument("--no-import", action="store_true")
    ip.add_argument("--no-resolve", action="store_true")

    bp = sub.add_parser("batch", help="按 manifest 批量入库")
    bp.add_argument("--manifest", required=True)
    bp.add_argument("--no-import", action="store_true")
    bp.add_argument("--no-resolve", action="store_true")
    bp.add_argument("--preview-dir", default=None, help="额外输出 RGBA 预览 PNG")

    cp = sub.add_parser("preview", help="只做抠图并输出预览（不落盘到 assets/）")
    cp.add_argument("--source", required=True)
    cp.add_argument("--out", required=True)
    cp.add_argument("--size", type=px.parse_size, default=(256, 256))

    args = p.parse_args(argv)
    project = Path(args.project).resolve() if args.project else px.default_project()

    try:
        if args.command == "intake":
            entry = intake_hd_one(
                args.asset_id, Path(args.source), project,
                size_override=args.size,
                do_import=not args.no_import,
                do_resolve=not args.no_resolve,
                godot=args.godot,
                margin_ratio=args.margin_ratio,
            )
            print(json.dumps(entry, indent=2, ensure_ascii=False))
            failed = [k for k, v in entry.get("auto_checks", {}).items() if v is False]
            if failed:
                sys.stderr.write(f"[asset_intake_hd] 机械校验未通过: {failed}\n")
                return 4
            return 0

        if args.command == "batch":
            manifest = json.loads(Path(args.manifest).read_text(encoding="utf-8"))
            rc = 0
            for item in manifest:
                size_override = px.parse_size(item["size"]) if item.get("size") else None
                entry = intake_hd_one(
                    item["asset_id"], Path(item["source"]), project,
                    size_override=size_override,
                    do_import=not args.no_import,
                    do_resolve=not args.no_resolve,
                    godot=args.godot,
                )
                print(f"{item['asset_id']} -> {entry['path']} {entry.get('size')} "
                      f"{entry.get('magic')} colors={entry.get('opaque_colors')} "
                      f"checks={entry['auto_checks']}")
                if args.preview_dir:
                    Path(args.preview_dir).mkdir(parents=True, exist_ok=True)
                    img, _, _ = px.load_source_image(Path(item["source"]))
                    alpha, _ = hd_cutout(img.convert("RGB"))
                    canvas = hd_compose(img.convert("RGB"), alpha, tuple(entry["size"]))
                    canvas.save(Path(args.preview_dir) /
                                (Path(item["asset_id"]).name + ".png"))
                if any(v is False for v in entry["auto_checks"].values()):
                    rc = 4
            return rc

        if args.command == "preview":
            img, _, _ = px.load_source_image(Path(args.source))
            alpha, stats = hd_cutout(img.convert("RGB"))
            canvas = hd_compose(img.convert("RGB"), alpha, args.size)
            Path(args.out).parent.mkdir(parents=True, exist_ok=True)
            canvas.save(args.out)
            print(json.dumps(stats, indent=2, ensure_ascii=False))
            print(f"written {args.out}")
            return 0

    except px.IntakeError as exc:
        sys.stderr.write(f"[asset_intake_hd] 失败: {exc}\n")
        return 2
    except Exception as exc:  # noqa: BLE001
        sys.stderr.write(f"[asset_intake_hd] 未预期错误: {exc}\n")
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(main())
