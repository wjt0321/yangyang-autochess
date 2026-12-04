#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""T12 资产入库工具（asset_intake.py）。

S4 前置管道：把 mmx / 手工产出的原始图按清单编号落盘进 Godot 资源目录，
全链：魔数校验 -> 去背 -> 降采样 -> 色板量化 -> 真 PNG 落盘 -> Godot 导入 -> 校验 -> 报告。

真相源：
  - 编号规则：assets/ASSET_INVENTORY.md §1（<角色ID>/<A类别>/<变体>、COM-<类别>-<三位序号>）
  - 落盘路径契约：core/assets/asset_resolver.gd 的 CATEGORY_TEMPLATES（探测 .png/.svg/.webp）
  - 显示框尺寸（落盘目标，非 R04 书面规格）：
      A4 棋盘精灵 52x52   ui/battle_stage.gd:41 ART_SIZE := 52.0
      A3 商店卡面 60x42   ui/shop_card.tscn Art 节点美术区
      A2 图鉴立绘 96x96   ui/codex.tscn Portrait custom_minimum_size
    project.godot default_texture_filter=0（Nearest）-> 非整数倍缩放掉像素，必须按显示框出图。

工具不自动判图：QC 检查单里「人工判定项」只出清单，判定由人工录入（qc 子命令）。
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

try:
    from PIL import Image, ImageFilter
except ImportError:  # pragma: no cover
    sys.stderr.write("[asset_intake] 需要 Pillow：pip install Pillow\n")
    raise

try:
    import numpy as np
except ImportError:  # pragma: no cover
    sys.stderr.write("[asset_intake] 需要 numpy：pip install numpy\n")
    raise


# --------------------------------------------------------------------------------------
# 常量：编号 / 路径 / 尺寸 / 导入关键项
# --------------------------------------------------------------------------------------

PNG_MAGIC = b"\x89PNG\r\n\x1a\n"
JPEG_MAGIC = b"\xff\xd8\xff"

# A 类别 -> assets/ 下相对目录（与 AssetResolver.CATEGORY_TEMPLATES 一致）
CATEGORY_DIRS: dict[str, str] = {
    "A2": "assets/codex",
    "A3": "assets/cards",
    "A4": "assets/sprites",
    "A5": "assets/sprites",
    "A6": "assets/fx",
    "A8": "assets/icons",
}

# 落盘目标尺寸（= 代码实际显示框）。可配置，默认即下表。
DEFAULT_TARGET_SIZES: dict[str, tuple[int, int]] = {
    "A2": (96, 96),
    "A3": (60, 42),
    "A4": (52, 52),
}

# 第一阶段不做的类别（代码零消费点），需要显式 --size 才启用
PHASE2_CATEGORIES = ("A5", "A6", "A8")

# 通用资产编号 -> (相对目录, 文件名)。目录依 ASSET_INVENTORY.md §3「位置」列。
COMMON_ASSETS: dict[str, tuple[str, str]] = {
    "COM-SPR-001": ("assets/sprites/common", "placeholder_sheep.svg"),
    "COM-SPR-002": ("assets/sprites/common", "placeholder_sheep_tint.svg"),
    "COM-FX-001": ("assets/fx/common", "common_hit.png"),
    "COM-FX-002": ("assets/fx/common", "common_shield.png"),
    "COM-FX-003": ("assets/fx/common", "common_heal.png"),
    "COM-FX-004": ("assets/fx/common", "common_burn.png"),
    "COM-FX-005": ("assets/fx/common", "common_crit.png"),
    "COM-FX-006": ("assets/fx/common", "common_debuff.png"),
    "COM-AU-001": ("assets/audio/common", "common_click.ogg"),
    "COM-AU-002": ("assets/audio/common", "common_hit.ogg"),
    "COM-AU-003": ("assets/audio/common", "bgm_common.ogg"),
    "COM-AU-004": ("assets/audio/common", "common_skill_slash.ogg"),
    "COM-AU-005": ("assets/audio/common", "common_skill_fire.ogg"),
    "COM-AU-006": ("assets/audio/common", "common_skill_arcane.ogg"),
    "COM-AU-007": ("assets/audio/common", "common_skill_heal.ogg"),
    "COM-AU-008": ("assets/audio/common", "common_skill_shield.ogg"),
    "COM-UI-001": ("assets/icons/common", "common_card_frame.png"),
    "COM-UI-002": ("assets/icons/common", "common_star_badge.png"),
    "COM-UI-003": ("assets/icons/common", "common_synergy_frame.png"),
    "COM-UI-004": ("assets/icons/common", "prof_chg.png"),
    "COM-UI-005": ("assets/icons/common", "prof_grd.png"),
    "COM-UI-006": ("assets/icons/common", "prof_hrd.png"),
    "COM-UI-007": ("assets/icons/common", "prof_arc.png"),
    "COM-UI-008": ("assets/icons/common", "prof_asa.png"),
    "COM-UI-009": ("assets/icons/common", "prof_mge.png"),
    "COM-UI-010": ("assets/icons/common", "prof_sct.png"),
    "COM-UI-011": ("assets/icons/common", "camp_ql.png"),
    "COM-UI-012": ("assets/icons/common", "camp_mt.png"),
    "COM-UI-013": ("assets/icons/common", "camp_qh.png"),
    "COM-UI-014": ("assets/icons/common", "camp_xw.png"),
    "COM-UI-015": ("assets/icons/common", "camp_bh.png"),
    "COM-SC-001": ("assets/scenes/common", "board_neon_arena.png"),
    "COM-SC-002": ("assets/scenes/common", "main_menu_bg.png"),
}

# 新资产 .import 必须与风格锚 assets/style_anchor/mmx_probe/mmx2_ql_5005.png.import 关键项一致
IMPORT_KEY_SETTINGS: dict[str, str] = {
    "process/fix_alpha_border": "true",
    "compress/mode": "0",
    "mipmaps/generate": "false",
    "vram_texture": "false",
}

DEFAULT_GODOT = r"D:\mydev\games\Godot_v4.5.1-stable_win64.exe"

# --------------------------------------------------------------------------------------
# QC 检查单（人工判定项由人录，工具只出清单）
# --------------------------------------------------------------------------------------

QC_MANUAL_ITEMS: list[tuple[str, str]] = [
    ("horns_count", "角数正确（双角；麟甲羊为单角）"),
    ("horns_shape", "角型与角长自然比例，不秃不夸张"),
    ("wool_ramp", "毛色归 art_direction.neon_ramp，不向白/灰漂"),
    ("upright_biped", "非四足，拟人直立双足"),
    ("no_fake_text", "无伪文字水印"),
    ("no_hanzi", "无似字纹/汉字（尤其霜牙羊盾面）"),
    ("no_extra_fx", "无额外 FX（电弧/漂浮道具/全息旗）"),
    ("no_tassel", "无围巾流苏"),
    ("standing", "姿态站立不坐"),
    ("no_skull_mask", "无似骷髅面甲（合规必改项）"),
    ("no_crop", "单角色无裁切"),
    ("bg_clean", "去背干净，无背景残留"),
]

QC_AUTO_ITEMS: list[tuple[str, str]] = [
    ("target_size", "落盘尺寸 == 目标显示框尺寸"),
    ("palette", "量化色数 <= 上限（保住霓虹三档）"),
    ("png_magic", "真 PNG 魔数 89504e47"),
    ("has_alpha", "含 alpha 通道且背景透明"),
    ("import_clean", "Godot 导入零报错"),
    ("import_settings", ".import 关键项与风格锚一致"),
    ("resolve_hit", "AssetResolver.resolve 命中正式路径（fallback=false / tint=WHITE）"),
]

# --------------------------------------------------------------------------------------
# A1-2 编号转换对照表（ASSET_INVENTORY.md §3 裁决增补，规则不改，只执行）
# --------------------------------------------------------------------------------------

ID_CONVERSION: dict[str, dict[str, str]] = {
    "fx": {
        "common_hit": "COM-FX-001",
        "common_shield": "COM-FX-002",
        "common_heal": "COM-FX-003",
        "common_burn": "COM-FX-004",
        "common_crit": "COM-FX-005",
        "common_debuff": "COM-FX-006",
    },
    "audio": {
        "common_hit": "COM-AU-002",
        "common_skill_slash": "COM-AU-004",
        "common_skill_fire": "COM-AU-005",
        "common_skill_arcane": "COM-AU-006",
        "common_skill_heal": "COM-AU-007",
        "common_skill_shield": "COM-AU-008",
    },
    "icons": {
        "prof_CHG": "COM-UI-004",
        "prof_GRD": "COM-UI-005",
        "prof_HRD": "COM-UI-006",
        "prof_ARC": "COM-UI-007",
        "prof_ASA": "COM-UI-008",
        "prof_MGE": "COM-UI-009",
        "prof_SCT": "COM-UI-010",
        "camp_QL": "COM-UI-011",
        "camp_MT": "COM-UI-012",
        "camp_QH": "COM-UI-013",
        "camp_XW": "COM-UI-014",
        "camp_BH": "COM-UI-015",
    },
}


class IntakeError(RuntimeError):
    """入库失败（对应非零退出码）。"""


# --------------------------------------------------------------------------------------
# 魔数校验
# --------------------------------------------------------------------------------------

def detect_format(data: bytes) -> str:
    """按文件头判定真实格式（不看扩展名）。"""
    if data.startswith(PNG_MAGIC):
        return "PNG"
    if data.startswith(JPEG_MAGIC):
        return "JPEG"
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "WEBP"
    if data.startswith(b"GIF8"):
        return "GIF"
    if data.startswith(b"BM"):
        return "BMP"
    if data.startswith(b"OggS"):
        return "OGG"
    if data[:4] == b"RIFF" and data[8:12] == b"WAVE":
        return "WAV"
    if data.startswith(b"fLaC"):
        return "FLAC"
    if data[:3] == b"ID3" or data[:2] == b"\xff\xfb":
        return "MP3"
    return "UNKNOWN"


def magic_hex(data: bytes) -> str:
    return data[:8].hex()


# --------------------------------------------------------------------------------------
# 去背
# --------------------------------------------------------------------------------------

def remove_background(
    img: Image.Image,
    bg_rgb: tuple[int, int, int],
    tolerance: float,
    soft_range: float,
    feather: float,
) -> tuple[Image.Image, dict[str, Any]]:
    """把烘死的背景色抠成透明 alpha。

    alpha = clip((dist - tolerance) / soft_range, 0, 1)，再做高斯羽化。
    容差小 -> 只切掉近乎纯背景；霓虹光晕（与背景色亮度接近但有偏差）得以保留。
    """
    arr = np.asarray(img.convert("RGBA")).astype(np.float32)
    rgb = arr[:, :, :3]
    bg = np.array(bg_rgb, dtype=np.float32)
    weights = np.array([2.0, 4.0, 3.0], dtype=np.float32) / 3.0
    dist = np.sqrt((((rgb - bg) * weights) ** 2).sum(axis=2))
    alpha = np.clip((dist - tolerance) / max(soft_range, 1e-6), 0.0, 1.0)
    alpha_img = Image.fromarray((alpha * 255.0).astype(np.uint8), mode="L")
    if feather > 0:
        alpha_img = alpha_img.filter(ImageFilter.GaussianBlur(radius=feather))
    out = img.convert("RGBA").copy()
    out.putalpha(alpha_img)
    a = np.asarray(alpha_img).astype(np.float32) / 255.0
    stats = {
        "bg_rgb": "#%02X%02X%02X" % bg_rgb,
        "transparent_ratio": float((a < 0.02).mean()),
        "partial_ratio": float(((a >= 0.02) & (a < 0.98)).mean()),
        "opaque_ratio": float((a >= 0.98).mean()),
        "residual_bg_ratio": float(((a >= 0.98) & (dist <= tolerance)).mean()),
    }
    return out, stats


def auto_bg_color(img: Image.Image) -> tuple[int, int, int]:
    """取四角 8x8 区域的中位色作为背景色。"""
    arr = np.asarray(img.convert("RGB"))
    h, w = arr.shape[:2]
    k = max(2, min(h, w) // 32)
    corners = [
        arr[0:k, 0:k].reshape(-1, 3),
        arr[0:k, -k:].reshape(-1, 3),
        arr[-k:, 0:k].reshape(-1, 3),
        arr[-k:, -k:].reshape(-1, 3),
    ]
    med = np.median(np.concatenate(corners, axis=0), axis=0)
    return tuple(int(v) for v in med)


# --------------------------------------------------------------------------------------
# 降采样（预乘 alpha，避免透明背景色渗入边缘）
# --------------------------------------------------------------------------------------

def downsample_rgba(img: Image.Image, size: tuple[int, int], method: str) -> Image.Image:
    resample = Image.Resampling.BOX if method == "box" else Image.Resampling.LANCZOS
    arr = np.asarray(img.convert("RGBA")).astype(np.float32)
    rgb = arr[:, :, :3]
    alpha = arr[:, :, 3:4] / 255.0
    premul = np.clip(rgb * alpha, 0.0, 255.0).astype(np.uint8)
    a_img = Image.fromarray((alpha[:, :, 0] * 255.0).astype(np.uint8), mode="L")
    premul_img = Image.fromarray(premul, mode="RGB")
    premul_img = premul_img.resize(size, resample)
    a_img = a_img.resize(size, resample)
    new_a = np.asarray(a_img).astype(np.float32)
    new_p = np.asarray(premul_img).astype(np.float32)
    with np.errstate(divide="ignore", invalid="ignore"):
        new_rgb = np.where(new_a[:, :, None] > 0.5, new_p * 255.0 / np.maximum(new_a[:, :, None], 0.5), 0.0)
    new_rgb = np.clip(new_rgb, 0.0, 255.0).astype(np.uint8)
    out = Image.fromarray(np.dstack([new_rgb, new_a.astype(np.uint8)]), mode="RGBA")
    return out


# --------------------------------------------------------------------------------------
# 色板量化（median cut + 霓虹三档保留）
# --------------------------------------------------------------------------------------

def _luminance(rgb: np.ndarray) -> np.ndarray:
    return rgb.astype(np.float32) @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)


def _median_cut(uniq: np.ndarray, weights: np.ndarray, n_boxes: int) -> np.ndarray:
    boxes: list[tuple[np.ndarray, np.ndarray]] = [(uniq, weights)]
    while len(boxes) < n_boxes:
        best = -1
        best_score = -1
        best_axis = 0
        for i, (cols, w) in enumerate(boxes):
            if len(cols) < 2:
                continue
            rng = cols.max(axis=0).astype(np.int64) - cols.min(axis=0).astype(np.int64)
            axis = int(np.argmax(rng))
            if rng[axis] <= 0:
                continue
            score = int(rng[axis]) * max(int(w.sum()), 1)
            if score > best_score:
                best_score = score
                best = i
                best_axis = axis
        if best < 0:
            break
        cols, w = boxes[best]
        vals = cols[:, best_axis]
        med = np.median(vals)
        mask = vals <= med
        if mask.all() or not mask.any():
            break
        boxes[best : best + 1] = [(cols[mask], w[mask]), (cols[~mask], w[~mask])]
    palette = []
    for cols, w in boxes:
        total = max(int(w.sum()), 1)
        avg = (cols.astype(np.float64) * w[:, None].astype(np.float64)).sum(axis=0) / total
        palette.append(np.clip(np.round(avg), 0, 255).astype(np.uint8))
    return np.array(palette, dtype=np.uint8)


def build_palette(img: Image.Image, max_colors: int, reserve_tiers: int = 3) -> np.ndarray:
    """构造色板：先按亮度分位预留「亮芯 / halo / spill」三档代表色，再 median cut 补满。"""
    arr = np.asarray(img.convert("RGBA"))
    core = arr[arr[:, :, 3] >= 200][:, :3]
    if len(core) == 0:
        core = arr[:, :, :3].reshape(-1, 3)
    uniq, counts = np.unique(core, axis=0, return_counts=True)
    reserved: list[np.ndarray] = []
    if reserve_tiers > 0 and len(uniq) > 1:
        lum = _luminance(uniq)
        lo, hi = float(lum.min()), float(lum.max())
        used: set[int] = set()
        for q in (1.0, 0.65, 0.30):  # 亮芯 / halo / spill
            if len(reserved) >= reserve_tiers:
                break
            target = lo + q * (hi - lo)
            best_idx = -1
            best_d = None
            for idx in range(len(uniq)):
                if idx in used:
                    continue
                d = abs(float(lum[idx]) - target)
                if best_d is None or d < best_d:
                    best_d = d
                    best_idx = idx
            if best_idx >= 0:
                used.add(best_idx)
                reserved.append(uniq[best_idx])
    if reserved:
        reserved_arr = np.array(reserved, dtype=np.uint8)
        remaining_mask = ~np.isin(uniq, reserved_arr).all(axis=1)
    else:
        remaining_mask = np.ones(len(uniq), dtype=bool)
    rem_uniq = uniq[remaining_mask]
    rem_counts = counts[remaining_mask]
    n_boxes = max(1, max_colors - len(reserved))
    if len(rem_uniq) > 0:
        cut = _median_cut(rem_uniq, rem_counts, n_boxes)
    else:
        cut = np.zeros((0, 3), dtype=np.uint8)
    palette = np.concatenate([np.array(reserved, dtype=np.uint8), cut]) if reserved else cut
    if len(palette) == 0:
        palette = np.array([[0, 0, 0]], dtype=np.uint8)
    _, first = np.unique(palette, axis=0, return_index=True)
    palette = palette[np.sort(first)]
    return palette


def quantize_to_palette(img: Image.Image, palette: np.ndarray, alpha_steps: int = 0) -> Image.Image:
    arr = np.asarray(img.convert("RGBA"))
    rgb = arr[:, :, :3].reshape(-1, 3).astype(np.int16)
    pal = palette.astype(np.int16)
    dist = ((rgb[:, None, :] - pal[None, :, :]) ** 2).sum(axis=2)
    idx = np.argmin(dist, axis=1)
    out_rgb = palette[idx].reshape(arr.shape[0], arr.shape[1], 3)
    alpha = arr[:, :, 3]
    if alpha_steps > 1:
        levels = np.linspace(0, 255, alpha_steps).astype(np.uint8)
        alpha = levels[np.argmin(np.abs(alpha[:, :, None].astype(np.int16) - levels.astype(np.int16)), axis=2)]
    out = np.dstack([out_rgb, alpha]).astype(np.uint8)
    return Image.fromarray(out, mode="RGBA")


def count_palette_colors(img: Image.Image) -> tuple[int, int]:
    arr = np.asarray(img.convert("RGBA"))
    visible = arr[arr[:, :, 3] > 0]
    if len(visible) == 0:
        return 0, 0
    rgb_uniq = len(np.unique(visible[:, :3], axis=0))
    rgba_uniq = len(np.unique(visible, axis=0))
    return rgb_uniq, rgba_uniq


# --------------------------------------------------------------------------------------
# 路径解析：编号 -> 落盘相对路径
# --------------------------------------------------------------------------------------

def parse_asset_id(asset_id: str) -> tuple[str, str, str]:
    """返回 (kind, char_id_or_com, category)。

    角色资产：<角色ID>/<A类别>/<变体>   通用资产：COM-<类别>-<三位序号>
    """
    aid = asset_id.strip()
    if "/" in aid:
        parts = [p for p in aid.split("/") if p]
        if len(parts) != 3:
            raise IntakeError(f"角色资产编号需 3 段 <角色ID>/<A类别>/<变体>，收到: {asset_id}")
        return "character", parts[0], parts[1].upper()
    if aid.upper().startswith("COM-"):
        return "common", aid.upper(), ""
    raise IntakeError(f"无法识别资产编号: {asset_id}")


def target_path_for_character(char_id: str, category: str, variant: str, project: Path) -> tuple[Path, tuple[int, int] | None]:
    rel_dir = CATEGORY_DIRS[category]
    if category == "A5":
        out = project / rel_dir / char_id / "frames" / f"{variant}.png"
    else:
        out = project / rel_dir / char_id / f"{variant}.png"
    return out, DEFAULT_TARGET_SIZES.get(category)


def resolve_target(asset_id: str, project: Path, size_override: tuple[int, int] | None = None) -> tuple[Path, tuple[int, int] | None]:
    """编号 -> (落盘绝对路径, 目标尺寸 or None)。"""
    kind, key, category = parse_asset_id(asset_id)
    if kind == "common":
        if key not in COMMON_ASSETS:
            raise IntakeError(f"通用资产编号未登记: {key}")
        rel_dir, filename = COMMON_ASSETS[key]
        return project / rel_dir / filename, size_override
    parts = [p for p in asset_id.split("/") if p]
    variant = parts[2]
    path, default_size = target_path_for_character(parts[0], category, variant, project)
    return path, (size_override or default_size)


# --------------------------------------------------------------------------------------
# Godot 导入 / .import 校验
# --------------------------------------------------------------------------------------

def run_godot_import(project: Path, godot: str) -> tuple[int, str]:
    exe = godot if godot else DEFAULT_GODOT
    if not Path(exe).exists():
        raise IntakeError(f"Godot 可执行文件不存在: {exe}")
    cmd = [exe, "--headless", "--import", "--path", str(project)]
    try:
        proc = subprocess.run(
            cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=600
        )
    except subprocess.TimeoutExpired as exc:
        return 124, f"Godot 导入超时（600s）: {exc}"
    return proc.returncode, (proc.stdout or "") + (proc.stderr or "")


def read_import_settings(import_path: Path) -> dict[str, str]:
    """从 .import 文件里抽出关键项。"""
    text = import_path.read_text(encoding="utf-8", errors="replace")
    found: dict[str, str] = {}
    for key in IMPORT_KEY_SETTINGS:
        if key == "vram_texture":
            m = re.search(r'"vram_texture"\s*:\s*(\w+)', text)
        else:
            m = re.search(rf"^{re.escape(key)}\s*=\s*(\S+)\s*$", text, re.MULTILINE)
        if m:
            found[key] = m.group(1)
    return found


def check_import_settings(import_path: Path) -> dict[str, Any]:
    if not import_path.exists():
        return {"ok": False, "missing": str(import_path), "settings": {}, "mismatches": []}
    settings = read_import_settings(import_path)
    mismatches = []
    for key, expected in IMPORT_KEY_SETTINGS.items():
        actual = settings.get(key)
        if actual is None:
            mismatches.append(f"{key}=<缺失>（期望 {expected}）")
        elif actual != expected:
            mismatches.append(f"{key}={actual}（期望 {expected}）")
    return {
        "ok": not mismatches,
        "missing": None,
        "settings": settings,
        "mismatches": mismatches,
    }


# --------------------------------------------------------------------------------------
# 无头断言：AssetResolver 命中正式路径
# --------------------------------------------------------------------------------------

VERIFY_GD_TEMPLATE = """extends SceneTree

const PATH_ASSET := "res://core/assets/asset_resolver.gd"

var asset_id := %s
var _done := false

func _process(_delta) -> bool:
\tif _done:
\t\treturn true
\t_done = true
\tvar ar = load(PATH_ASSET)
\tvar has_formal = ar.call("has_formal_asset", asset_id)
\tvar entry = ar.call("resolve_entry", asset_id)
\tvar fallback = bool(entry.get("fallback", true))
\tvar tint = entry.get("tint", Color.WHITE)
\tvar source = str(entry.get("source", ""))
\tprint("INTAKE_RESOLVE|", asset_id, "|has=", has_formal, "|fallback=", fallback,
\t\t"|tint=", tint, "|is_white=", tint == Color.WHITE, "|source=", source)
\tif has_formal and not fallback and tint == Color.WHITE:
\t\tquit(0)
\telse:
\t\tquit(3)
\treturn true
"""


def verify_resolve(asset_id: str, project: Path, godot: str) -> dict[str, Any]:
    exe = godot if godot else DEFAULT_GODOT
    if not Path(exe).exists():
        raise IntakeError(f"Godot 可执行文件不存在: {exe}")
    tmpdir = Path(tempfile.mkdtemp(prefix="t12_verify_"))
    try:
        script = tmpdir / "t12_verify_resolve.gd"
        script.write_text(VERIFY_GD_TEMPLATE % json.dumps(asset_id), encoding="utf-8")
        try:
            proc = subprocess.run(
                [exe, "--headless", "--path", str(project), "--script", str(script)],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=120,
            )
        except subprocess.TimeoutExpired as exc:
            return {
                "ok": False,
                "returncode": 124,
                "line": None,
                "output": f"无头断言超时（120s）: {exc}",
            }
        out = (proc.stdout or "") + (proc.stderr or "")
        match = None
        for line in out.splitlines():
            if "INTAKE_RESOLVE|" in line:
                match = line.strip()
                break
        result: dict[str, Any] = {"returncode": proc.returncode, "line": match, "output": out}
        if match:
            parts = match.split("|")
            fields = {}
            for kv in parts[2:]:
                if "=" in kv:
                    k, v = kv.split("=", 1)
                    fields[k] = v
            result["fields"] = fields
            result["ok"] = (
                fields.get("has") == "true"
                and fields.get("fallback") == "false"
                and fields.get("is_white") == "true"
            )
        else:
            result["ok"] = False
        return result
    finally:
        shutil.rmtree(tmpdir, ignore_errors=True)


# --------------------------------------------------------------------------------------
# 报告
# --------------------------------------------------------------------------------------

BT = chr(96)


def report_dir(project: Path) -> Path:
    return project / "assets" / "intake_reports"


def load_report(project: Path) -> dict[str, Any]:
    path = report_dir(project) / "intake_report.json"
    if not path.exists():
        return {"entries": {}}
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        return {"entries": {}}


def save_report(project: Path, report: dict[str, Any]) -> Path:
    d = report_dir(project)
    d.mkdir(parents=True, exist_ok=True)
    path = d / "intake_report.json"
    path.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return path


def write_markdown_report(project: Path, report: dict[str, Any]) -> Path:
    d = report_dir(project)
    d.mkdir(parents=True, exist_ok=True)
    path = d / "intake_report.md"
    lines = [
        "# 资产入库报告（asset_intake 自动生成）",
        "",
        "工具不自动判图：QC 人工项须由人工用 asset_intake.py qc 录入后才可置 ✅。",
        "",
        "| 编号 | 落盘路径 | 格式 | 尺寸 | 魔数 | 色板色数 | QC 状态 |",
        "|---|---|---|---|---|---|---|",
    ]
    for aid, entry in sorted(report.get("entries", {}).items()):
        size = entry.get("size")
        size_s = f"{size[0]}x{size[1]}" if size else "-"
        lines.append(
            "| {aid} | {path} | {fmt} | {size} | {magic} | {pal} | {qc} |".format(
                aid=aid,
                path=BT + str(entry.get("path", "-")) + BT,
                fmt=entry.get("format", "-"),
                size=size_s,
                magic=BT + str(entry.get("magic", "-")) + BT,
                pal=entry.get("palette_colors", "-"),
                qc=entry.get("qc_status", "pending"),
            )
        )
    lines.append("")
    lines.append("## QC 检查单模板")
    lines.append("")
    lines.append("### 人工判定项（工具不自动判图）")
    lines.append("")
    for key, text in QC_MANUAL_ITEMS:
        lines.append(f"- [ ] {BT}{key}{BT} {text}")
    lines.append("")
    lines.append("### 机械校验项（工具自动判定）")
    lines.append("")
    for key, text in QC_AUTO_ITEMS:
        lines.append(f"- [x] {BT}{key}{BT} {text}")
    lines.append("")
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return path


# --------------------------------------------------------------------------------------
# 入库主流程
# --------------------------------------------------------------------------------------

IMAGE_FORMATS = ("PNG", "JPEG", "WEBP", "GIF", "BMP")
AUDIO_FORMATS = ("OGG", "WAV", "MP3", "FLAC")
AUDIO_EXTS = {".ogg": "OGG", ".wav": "WAV", ".mp3": "MP3", ".flac": "FLAC"}


def load_source_image(source: Path) -> tuple[Image.Image, str, str]:
    """读源图 + 魔数校验。返回 (图像, 真实格式, 魔数 hex)。"""
    data = source.read_bytes()
    if not data:
        raise IntakeError(f"源文件为空: {source}")
    fmt = detect_format(data)
    magic = magic_hex(data)
    if fmt == "UNKNOWN":
        raise IntakeError(f"未知格式，拒收（魔数 {magic}）: {source}")
    if fmt not in IMAGE_FORMATS:
        raise IntakeError(f"非图像格式 {fmt}（魔数 {magic}）: {source}")
    import io

    try:
        img = Image.open(io.BytesIO(data))
        img.load()
    except Exception as exc:  # noqa: BLE001
        raise IntakeError(f"图像解码失败（{fmt}，魔数 {magic}）: {source}: {exc}") from exc
    return img, fmt, magic


def intake_one(
    asset_id: str,
    source: Path,
    project: Path,
    *,
    size_override: tuple[int, int] | None,
    max_colors: int,
    bg_color: tuple[int, int, int] | None,
    auto_bg: bool,
    tolerance: float,
    soft_range: float,
    feather: float,
    downsample: str,
    force_bg: bool,
    alpha_steps: int,
    do_import: bool,
    do_resolve: bool,
    godot: str,
) -> dict[str, Any]:
    source = Path(source)
    if not source.exists():
        raise IntakeError(f"源文件不存在: {source}")

    target, target_size = resolve_target(asset_id, project, size_override)
    kind, key, category = parse_asset_id(asset_id)
    if target_size is None and kind == "character":
        raise IntakeError(
            f"类别 {category} 第一阶段未启用（代码零消费点），请显式传 --size WxH"
        )

    data = source.read_bytes()
    fmt = detect_format(data)
    if fmt == "UNKNOWN":
        raise IntakeError(f"未知格式，拒收（魔数 {magic_hex(data)}）: {source}")

    entry: dict[str, Any] = {
        "asset_id": asset_id,
        "source": str(source),
        "path": str(target.relative_to(project)).replace("\\", "/"),
        "source_format": fmt,
        "source_magic": magic_hex(data),
        "reencoded_from": None,
        "qc_status": "pending",
        "qc_notes": [],
        "auto_checks": {},
    }

    # --- 音频：直通（不做图像后处理），仅魔数校验 ---
    if fmt in AUDIO_FORMATS:
        ext = source.suffix.lower()
        if target.suffix.lower() != ext:
            target = target.with_suffix(ext)
            entry["path"] = str(target.relative_to(project)).replace("\\", "/")
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, target)
        written = target.read_bytes()
        entry["format"] = detect_format(written)
        entry["magic"] = magic_hex(written)
        entry["size"] = None
        entry["auto_checks"]["png_magic"] = False
        entry["auto_checks"]["audio_passthrough"] = True
        entry["qc_status"] = "pending"
        return entry

    img, fmt, magic = load_source_image(source)
    entry["source_format"] = fmt
    entry["source_magic"] = magic
    if fmt != "PNG":
        entry["reencoded_from"] = fmt

    rgba = img.convert("RGBA")

    # --- 去背 ---
    alpha_present = bool((np.asarray(rgba)[:, :, 3] < 255).any())
    bg_stats: dict[str, Any] = {}
    if force_bg or not alpha_present:
        bg = auto_bg_color(img) if auto_bg else (bg_color or (20, 27, 46))
        rgba, bg_stats = remove_background(rgba, bg, tolerance, soft_range, feather)
        entry["bg_removal"] = bg_stats
        entry["bg_color_used"] = "#%02X%02X%02X" % bg
    else:
        entry["bg_removal"] = {"skipped": "源图已带 alpha"}

    # --- 降采样 ---
    if target_size:
        rgba = downsample_rgba(rgba, target_size, downsample)
        entry["downsample"] = {"method": downsample, "size": list(target_size)}
    else:
        entry["downsample"] = {"method": "none"}

    # --- 量化 ---
    if max_colors > 0:
        palette = build_palette(rgba, max_colors)
        rgba = quantize_to_palette(rgba, palette, alpha_steps)
        entry["palette_size"] = int(len(palette))
    else:
        entry["palette_size"] = None

    # --- 落盘（真 PNG） ---
    target.parent.mkdir(parents=True, exist_ok=True)
    rgba.save(target, format="PNG", optimize=True)
    written = target.read_bytes()
    if not written.startswith(PNG_MAGIC):
        raise IntakeError(f"落盘魔数异常，期望 89504e47 实得 {magic_hex(written)}: {target}")
    written_img = Image.open(target)
    written_img.load()
    rgb_colors, rgba_colors = count_palette_colors(written_img)
    arr = np.asarray(written_img.convert("RGBA"))
    entry["format"] = detect_format(written)
    entry["magic"] = magic_hex(written)
    entry["size"] = [written_img.width, written_img.height]
    entry["palette_colors"] = rgb_colors
    entry["rgba_colors"] = rgba_colors
    entry["has_alpha"] = bool((arr[:, :, 3] < 255).any())
    entry["transparent_ratio"] = float((arr[:, :, 3] == 0).mean())
    entry["auto_checks"]["target_size"] = (
        target_size is None or (written_img.width, written_img.height) == tuple(target_size)
    )
    entry["auto_checks"]["palette"] = max_colors <= 0 or rgb_colors <= max_colors
    entry["auto_checks"]["png_magic"] = True
    entry["auto_checks"]["has_alpha"] = entry["has_alpha"]
    entry["auto_checks"]["bg_clean"] = float(bg_stats.get("residual_bg_ratio", 0.0)) < 0.01

    # --- Godot 导入 + .import 校验 ---
    if do_import:
        code, log = run_godot_import(project, godot)
        errors = [ln for ln in log.splitlines() if "ERROR" in ln or "SCRIPT ERROR" in ln]
        entry["auto_checks"]["import_clean"] = code == 0 and not errors
        entry["import_returncode"] = code
        entry["import_errors"] = errors[:10]
        import_path = target.with_suffix(target.suffix + ".import")
        chk = check_import_settings(import_path)
        entry["import_settings"] = chk.get("settings", {})
        entry["import_settings_mismatches"] = chk.get("mismatches", [])
        entry["auto_checks"]["import_settings"] = bool(chk.get("ok"))

    # --- 无头断言：resolve 命中正式路径 ---
    if do_resolve:
        vr = verify_resolve(asset_id, project, godot)
        entry["resolve_check"] = {
            "ok": vr.get("ok"),
            "line": vr.get("line"),
            "returncode": vr.get("returncode"),
        }
        entry["auto_checks"]["resolve_hit"] = bool(vr.get("ok"))

    entry["qc_status"] = "pending"
    return entry


# --------------------------------------------------------------------------------------
# A1-2 编号转换
# --------------------------------------------------------------------------------------

ASSETS_BLOCK_RE = re.compile(r'("assets"\s*:\s*\{)([^{}]*?)(\n([ \t]*)\})', re.DOTALL)


def _array_indents(arr_text: str) -> tuple[str, str, str]:
    m_first = re.search(r"\[\s*\n([ \t]*)", arr_text)
    indent = m_first.group(1) if m_first else "      "
    m_close = re.search(r"\n([ \t]*)\]", arr_text)
    close_indent = m_close.group(1) if m_close else "    "
    nl = "\r\n" if "\r\n" in arr_text else "\n"
    return indent, close_indent, nl


def replace_string_array(block: str, key: str, new_items: list[str]) -> tuple[str, bool]:
    """把 block 里 "key": [...] 换成新数组（保留缩进与换行风格）。"""
    arr_re = re.compile(rf'("{key}"\s*:\s*\[)(.*?)(\])', re.DOTALL)
    m = arr_re.search(block)
    if not m:
        raise IntakeError(f"assets 里找不到 {key} 数组")
    arr_text = m.group(0)
    indent, close_indent, nl = _array_indents(arr_text)
    if not new_items:
        new_arr = f"{m.group(1)}]{m.group(3)}"
    else:
        body = ("," + nl + indent).join(json.dumps(v, ensure_ascii=False) for v in new_items)
        new_arr = f"{m.group(1)}{nl}{indent}{body}{nl}{close_indent}{m.group(3)}"
    return block[: m.start()] + new_arr + block[m.end():], new_arr != arr_text


def convert_characters(project: Path, apply: bool) -> list[dict[str, Any]]:
    char_dir = project / "core" / "data" / "characters"
    results: list[dict[str, Any]] = []
    for path in sorted(char_dir.glob("*.json")):
        raw = path.read_bytes()
        text = raw.decode("utf-8")
        data = json.loads(text)
        assets = data.get("assets", {})
        plan: dict[str, tuple[list[str], list[str]]] = {}
        for key in ("fx", "audio", "icons"):
            old = list(assets.get(key, []))
            mapping = ID_CONVERSION[key]
            new = [mapping.get(x, x) for x in old]
            plan[key] = (old, new)
        changed = any(old != new for old, new in plan.values())
        results.append(
            {
                "file": path.name,
                "changed": changed,
                "plan": {k: {"before": o, "after": n} for k, (o, n) in plan.items()},
            }
        )
        if not changed:
            continue
        if not apply:
            continue
        bm = ASSETS_BLOCK_RE.search(text)
        if not bm:
            raise IntakeError(f"{path.name}: 找不到 assets 对象")
        block = bm.group(2)
        for key, (_old, new) in plan.items():
            block, _ = replace_string_array(block, key, new)
        new_text = text[: bm.start(2)] + block + text[bm.end(2) :]
        # 自检：只应改 assets 块内
        new_data = json.loads(new_text)
        for key, (_old, new) in plan.items():
            if new_data["assets"][key] != new:
                raise IntakeError(f"{path.name}: {key} 转换后校验不一致")
        for key in ("stats", "skill_active", "skill_passive", "star_growth", "art_direction", "id", "name"):
            if new_data.get(key) != data.get(key):
                raise IntakeError(f"{path.name}: 禁改字段 {key} 发生变化")
        path.write_bytes(new_text.encode("utf-8"))
    return results


# --------------------------------------------------------------------------------------
# 活清单状态列维护
# --------------------------------------------------------------------------------------

STATUS_OK = "\u2705"      # ✅
STATUS_WIP = "\u26a1"     # 🟡
STATUS_TODO = "\u2b1c"    # ⬜
STATUS_LOCK = "\U0001f512"  # 🔒


def update_inventory(project: Path, asset_id: str, status: str) -> dict[str, Any]:
    inv_path = project / "assets" / "ASSET_INVENTORY.md"
    raw = inv_path.read_bytes()
    text = raw.decode("utf-8")
    kind, key, category = parse_asset_id(asset_id)
    lines = text.split("\n")
    changed_line = -1
    for i, line in enumerate(lines):
        if not line.startswith("|"):
            continue
        cells = line.split("|")
        if kind == "character":
            if len(cells) < 12:
                continue
            if cells[1].strip() != key:
                continue
            col = {"A1": 3, "A2": 4, "A3": 5, "A4": 6, "A5": 7, "A6": 8, "A7": 9, "A8": 10, "A9": 11}[category]
            cells[col] = f" {status} "
            lines[i] = "|".join(cells)
            changed_line = i
            break
        else:
            if len(cells) < 6:
                continue
            if cells[1].strip() != key:
                continue
            cells[4] = f" {status} "
            lines[i] = "|".join(cells)
            changed_line = i
            break
    if changed_line < 0:
        raise IntakeError(f"活清单里找不到行: {asset_id}")
    new_text = "\n".join(lines)
    inv_path.write_bytes(new_text.encode("utf-8"))
    return {"file": "assets/ASSET_INVENTORY.md", "line": changed_line + 1, "status": status}


# --------------------------------------------------------------------------------------
# CLI
# --------------------------------------------------------------------------------------

def default_project() -> Path:
    return Path(__file__).resolve().parent.parent


def parse_size(text: str) -> tuple[int, int]:
    m = re.fullmatch(r"(\d+)\s*[xX*]\s*(\d+)", text.strip())
    if not m:
        raise argparse.ArgumentTypeError(f"尺寸格式应为 WxH，例如 52x52，收到: {text}")
    return int(m.group(1)), int(m.group(2))


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(
        prog="asset_intake.py",
        description=(
            "T12 资产入库工具：魔数校验 -> 去背 -> 降采样 -> 色板量化 -> 真 PNG 落盘 "
            "-> Godot 导入 -> .import 校验 -> 无头 resolve 断言 -> 入库报告 + QC 检查单。"
        ),
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=(
            "示例：\n"
            "  python tools/asset_intake.py intake --asset-id YZ-QL-CHG-001/A4/sheet01 \\\n"
            "      --source assets/style_anchor/mmx_probe/mmx2_ql_5005.png\n"
            "  python tools/asset_intake.py convert-ids --apply\n"
            "  python tools/asset_intake.py qc --asset-id YZ-QL-CHG-001/A4/sheet01 --result pass\n"
            "  python tools/asset_intake.py update-inventory --asset-id YZ-QL-CHG-001/A4/sheet01\n"
        ),
    )
    p.add_argument("--project", default=None, help="项目根目录（默认 = 脚本上级目录）")
    p.add_argument("--godot", default=DEFAULT_GODOT, help="Godot 可执行文件路径")
    sub = p.add_subparsers(dest="command", required=True)

    ip = sub.add_parser("intake", help="把一张源图按编号落盘（含后处理链与校验）")
    ip.add_argument("--asset-id", required=True, help="资产编号，如 YZ-QL-CHG-001/A4/sheet01")
    ip.add_argument("--source", required=True, help="源图路径")
    ip.add_argument("--size", type=parse_size, default=None, help="覆盖目标尺寸 WxH")
    ip.add_argument("--max-colors", type=int, default=16, help="色板上限（默认 16，0 = 不量化）")
    ip.add_argument("--bg-color", default=None, help="背景色 #RRGGBB（默认 #141B2E）")
    ip.add_argument("--auto-bg", action="store_true", help="自动取四角中位色作背景色")
    ip.add_argument("--tolerance", type=float, default=12.0, help="背景容差（距离 <= 此值判为背景）")
    ip.add_argument("--soft-range", type=float, default=24.0, help="alpha 过渡带宽度")
    ip.add_argument("--feather", type=float, default=1.5, help="alpha 边缘羽化半径（源图像素）")
    ip.add_argument("--downsample", choices=["box", "lanczos"], default="box", help="降采样滤波")
    ip.add_argument("--force-bg", action="store_true", help="即使源图已带 alpha 也执行去背")
    ip.add_argument("--alpha-steps", type=int, default=0, help="alpha 量化档数（0 = 连续）")
    ip.add_argument("--no-import", action="store_true", help="跳过 Godot 导入")
    ip.add_argument("--no-resolve", action="store_true", help="跳过无头 resolve 断言")
    ip.add_argument("--no-report", action="store_true", help="不写报告文件")

    bp = sub.add_parser("batch", help="按 manifest 批量入库")
    bp.add_argument("--manifest", required=True, help="manifest JSON：[{asset_id, source, size?}, ...]")
    bp.add_argument("--no-import", action="store_true")
    bp.add_argument("--no-resolve", action="store_true")
    bp.add_argument("--no-report", action="store_true")

    cp = sub.add_parser("checklist", help="输出 QC 检查单模板")
    cp.add_argument("--out", default=None, help="写到文件（默认打印到 stdout）")

    qp = sub.add_parser("qc", help="录入人工 QC 判定")
    qp.add_argument("--asset-id", required=True)
    qp.add_argument("--result", required=True, choices=["pass", "fail", "pending"])
    qp.add_argument("--note", default="", help="判定备注")

    vp = sub.add_parser("verify-import", help="校验某资产的 .import 关键项")
    vp.add_argument("--asset-id", required=True)

    rp = sub.add_parser("verify-resolve", help="无头断言 AssetResolver 命中正式路径")
    rp.add_argument("--asset-id", required=True)

    up = sub.add_parser("update-inventory", help="更新活清单状态列")
    up.add_argument("--asset-id", required=True)
    up.add_argument("--status", default=STATUS_OK, help="状态字符（默认 ✅）")

    cp2 = sub.add_parser("convert-ids", help="A1-2 编号转换（旧式名 -> 清单编号）")
    cp2.add_argument("--apply", action="store_true", help="真正写盘（默认 dry-run）")

    rp2 = sub.add_parser("report", help="打印当前入库报告")
    rp2.add_argument("--json", action="store_true", help="输出原始 JSON")

    return p


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    project = Path(args.project).resolve() if args.project else default_project()
    godot = args.godot

    try:
        if args.command == "intake":
            size_override = args.size
            bg = None
            if args.bg_color:
                h = args.bg_color.lstrip("#")
                if len(h) != 6:
                    raise IntakeError(f"--bg-color 需 #RRGGBB，收到: {args.bg_color}")
                bg = tuple(int(h[i : i + 2], 16) for i in (0, 2, 4))
            entry = intake_one(
                args.asset_id,
                Path(args.source),
                project,
                size_override=size_override,
                max_colors=args.max_colors,
                bg_color=bg,
                auto_bg=args.auto_bg,
                tolerance=args.tolerance,
                soft_range=args.soft_range,
                feather=args.feather,
                downsample=args.downsample,
                force_bg=args.force_bg,
                alpha_steps=args.alpha_steps,
                do_import=not args.no_import,
                do_resolve=not args.no_resolve,
                godot=godot,
            )
            if not args.no_report:
                report = load_report(project)
                report.setdefault("entries", {})[args.asset_id] = entry
                save_report(project, report)
                write_markdown_report(project, report)
            print(json.dumps(entry, indent=2, ensure_ascii=False))
            failed = [k for k, v in entry.get("auto_checks", {}).items() if v is False]
            if failed:
                sys.stderr.write(f"[asset_intake] 机械校验未通过: {failed}\n")
                return 4
            return 0

        if args.command == "batch":
            manifest = json.loads(Path(args.manifest).read_text(encoding="utf-8"))
            report = load_report(project)
            report.setdefault("entries", {})
            rc = 0
            for item in manifest:
                size_override = parse_size(item["size"]) if item.get("size") else None
                entry = intake_one(
                    item["asset_id"],
                    Path(item["source"]),
                    project,
                    size_override=size_override,
                    max_colors=int(item.get("max_colors", 16)),
                    bg_color=None,
                    auto_bg=bool(item.get("auto_bg", False)),
                    tolerance=float(item.get("tolerance", 12.0)),
                    soft_range=float(item.get("soft_range", 24.0)),
                    feather=float(item.get("feather", 1.5)),
                    downsample=str(item.get("downsample", "box")),
                    force_bg=bool(item.get("force_bg", False)),
                    alpha_steps=int(item.get("alpha_steps", 0)),
                    do_import=not args.no_import,
                    do_resolve=not args.no_resolve,
                    godot=godot,
                )
                report["entries"][item["asset_id"]] = entry
                print(f"{item['asset_id']} -> {entry['path']} {entry.get('size')} {entry.get('magic')}")
                if not args.no_report:
                    save_report(project, report)
                    write_markdown_report(project, report)
            return rc

        if args.command == "checklist":
            lines = ["# QC 检查单（人工判定项由人勾选，工具不自动判图）", ""]
            lines.append("## 人工判定项")
            lines.append("")
            for key, text in QC_MANUAL_ITEMS:
                lines.append(f"- [ ] {key} — {text}")
            lines.append("")
            lines.append("## 机械校验项（工具自动判定）")
            lines.append("")
            for key, text in QC_AUTO_ITEMS:
                lines.append(f"- [x] {key} — {text}")
            lines.append("")
            content = "\n".join(lines)
            if args.out:
                Path(args.out).write_text(content, encoding="utf-8")
                print(f"written {args.out}")
            else:
                print(content)
            return 0

        if args.command == "qc":
            report = load_report(project)
            entries = report.get("entries", {})
            if args.asset_id not in entries:
                raise IntakeError(f"报告里没有该资产: {args.asset_id}（先跑 intake）")
            entry = entries[args.asset_id]
            entry["qc_status"] = args.result
            if args.note:
                entry.setdefault("qc_notes", []).append(args.note)
            entry["qc_manual"] = {k: args.result for k, _ in QC_MANUAL_ITEMS}
            save_report(project, report)
            write_markdown_report(project, report)
            print(f"{args.asset_id} qc_status={args.result}")
            return 0

        if args.command == "verify-import":
            target, _ = resolve_target(args.asset_id, project)
            chk = check_import_settings(target.with_suffix(target.suffix + ".import"))
            print(json.dumps(chk, indent=2, ensure_ascii=False))
            return 0 if chk.get("ok") else 5

        if args.command == "verify-resolve":
            res = verify_resolve(args.asset_id, project, godot)
            print(res.get("line") or res.get("output"))
            return 0 if res.get("ok") else 6

        if args.command == "update-inventory":
            info = update_inventory(project, args.asset_id, args.status)
            print(json.dumps(info, ensure_ascii=False))
            return 0

        if args.command == "convert-ids":
            results = convert_characters(project, args.apply)
            for r in results:
                if r["changed"]:
                    print(f"{r['file']}:")
                    for key, plan in r["plan"].items():
                        if plan["before"] != plan["after"]:
                            print(f"  {key}: {plan['before']} -> {plan['after']}")
                else:
                    print(f"{r['file']}: 无需转换")
            if not args.apply:
                print("(dry-run：加 --apply 才写盘)")
            return 0

        if args.command == "report":
            report = load_report(project)
            if args.json:
                print(json.dumps(report, indent=2, ensure_ascii=False))
            else:
                for aid, entry in sorted(report.get("entries", {}).items()):
                    print(f"{aid} | {entry.get('path')} | {entry.get('size')} | {entry.get('magic')} | QC={entry.get('qc_status')}")
            return 0

    except IntakeError as exc:
        sys.stderr.write(f"[asset_intake] 失败: {exc}\n")
        return 2
    except Exception as exc:  # noqa: BLE001
        sys.stderr.write(f"[asset_intake] 未预期错误: {exc}\n")
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(main())
