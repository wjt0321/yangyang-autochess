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

T14 起新增两个可选后端（默认行为不变）：
  --seg {color,gmm}          color=纯色键控（默认）；gmm=GMM 颜色模型 + 测地膨胀（mmx 场景背景专用；
                              掩膜 = A4 试点 seg_gmm.character_mask 移植，色板量化用精确距离）
  --downsample {box,lanczos,block}  block=块对齐 nearest + 几何 pitch（主体 bbox ÷ 画布目标）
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

try:  # scipy 只用来加速形态学运算；缺失时自动回退到纯 numpy 实现
    from scipy import ndimage as _ndimage

    _HAVE_SCIPY = True
except ImportError:  # pragma: no cover
    _ndimage = None
    _HAVE_SCIPY = False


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
# T14 后处理后端：场景分割（GMM）与块对齐降采样（block）
#
# 两个后端都是「可选」的，默认行为与 T12 版本一致：
#   --seg color（默认）        纯色键控（到背景色距离 + 容差 + 羽化）
#   --seg gmm                  GMM 颜色模型 + 测地膨胀（形态学重建），专治 mmx 场景背景
#   --downsample box（默认）   面积滤波（预乘 alpha）
#   --downsample lanczos       兰zos 滤波（预乘 alpha）
#   --downsample block         块对齐 nearest + 几何 pitch（主体 bbox ÷ 画布目标）
# --------------------------------------------------------------------------------------

SEG_BACKENDS = ("color", "gmm")
DOWNSAMPLE_BACKENDS = ("box", "lanczos", "block")

# --- GMM 颜色模型 ---
GMM_COMPONENTS = 6          # 每个模型的分量数（试点验证值）
GMM_ITERS = 5               # EM 迭代次数
GMM_SEED = 3                # 前景模型随机种子；背景模型用 GMM_SEED + 1
GMM_MAX_FIT = 60000         # 拟合采样上限（控速）
GMM_MARGIN = 10.0           # 对数似然差阈值：score > -margin 视为「非背景」
GMM_CLOSE_ITER = 4          # region / 重建后的闭运算迭代数
GMM_GEO_ITER = 80           # 测地膨胀（形态学重建）最大迭代数
GMM_MIN_BLOB = 200          # 小于该像素数的碎块丢弃
# 背景模型取样带宽度（相对短边）。试点 seg_gmm.character_mask 用的是硬编码像素
# （1024 基准：上 90 / 下 60 / 左右 70）；实测统一 7% 更紧（背景模型多看到 12 px 地面 ->
# 地面法阵 / 岩块更少被吸进前景），故保留工具口径。
GMM_BG_BAND_RATIO = 0.07
GMM_SEED_OPEN_ITER = 3      # 前景种子的开运算迭代数（去散点）
GMM_SEED_MIN_PIXELS = 50    # 种子像素下限，低于此值判定「该图没有角色独有色」
GMM_SEED_COLOR_TOL = 60.0   # --seg-seed-colors 指定的独有色容差（加权 RGB 距离）

# --- 块对齐降采样 ---
BLOCK_CROP_PAD = 2           # 主体 bbox 外扩（源像素）
BLOCK_CANVAS_PAD = 2         # 画布内框 = 目标尺寸 - BLOCK_CANVAS_PAD
BLOCK_ALPHA_COV = 0.40       # 块内前景覆盖率阈值（低于此值 -> 该逻辑像素透明）
BLOCK_MIN_PITCH = 1          # 几何 pitch 下限

# 前景种子规则：角色独有的高饱和色。键 = 规则名，值 = 函数 rgb(HxWx3 uint8) -> bool 掩膜。
# 默认只开 green + red 两条（A4 试点实测：绿角 + 红围巾，掩膜与试点结果 IoU 0.997）。
# 其余色相是通用族，供其它配色角色按需开启（--seg-seed-hues）。


def _hue_green(rgb: np.ndarray) -> np.ndarray:
    """绿角 / 绿毛：高亮度且绿通道显著占优。"""
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    return (g > 150) & (g > r + 60)


def _hue_red(rgb: np.ndarray) -> np.ndarray:
    """红围巾 / 红袍：红通道显著占优且不是纯黑。"""
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    return (r > 110) & (r > g + 70) & (g > 40)


def _hue_cyan(rgb: np.ndarray) -> np.ndarray:
    """青蓝能量件（青角 / 蓝系角色）。"""
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    b = rgb[:, :, 2].astype(np.float32)
    return (b > 120) & (g > 120) & (b > r + 40) & (g > r + 40)


def _hue_gold(rgb: np.ndarray) -> np.ndarray:
    """金系角色（黄 / 金毛）。"""
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    b = rgb[:, :, 2].astype(np.float32)
    return (r > 140) & (g > 110) & (r > b + 50) & (g > b + 50)


def _hue_magenta(rgb: np.ndarray) -> np.ndarray:
    """紫 / 品红系角色。"""
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    b = rgb[:, :, 2].astype(np.float32)
    return (r > 120) & (b > 120) & (g < r - 50) & (g < b - 50)


SEED_HUE_RULES = {
    "green": _hue_green,
    "red": _hue_red,
    "cyan": _hue_cyan,
    "gold": _hue_gold,
    "magenta": _hue_magenta,
}

# 默认种子色相（A4 试点验证过的组合）
DEFAULT_SEED_HUES = ("green", "red")

# 加权 RGB 距离权重（与纯色键控同一套口径）
COLOR_WEIGHTS = np.array([2.0, 4.0, 3.0], dtype=np.float32) / 3.0

# --------------------------------------------------------------------------------------
# QC 检查单（人工判定项由人录，工具只出清单）
# --------------------------------------------------------------------------------------

QC_MANUAL_ITEMS: list[tuple[str, str]] = [
    ("horns_count", "角数正确（双角；麟甲羊为单角）"),
    ("horns_shape", "角型与角长自然比例，不秃不夸张"),
    ("wool_ramp", "毛色归 art_direction.neon_ramp，不向白/灰漂"),
    (
        "upright_biped",
        "红线项：非四足，拟人直立双足（512 出图会回退成四足 + 白毛，禁用 512）",
    ),
    ("no_fake_text", "无伪文字水印"),
    ("no_hanzi", "无似字纹/汉字（尤其霜牙羊盾面）"),
    ("no_extra_fx", "无额外 FX（电弧/漂浮道具/全息旗）"),
    ("no_ground_fx", "无发光地面法阵 / 地面圆环（v3-1024 实证：prompt 没要求也会出现，属额外 FX）"),
    (
        "no_tassel",
        "无围巾流苏（判定法：必须放大到围巾末端看图；prompt 写了 no fringe / no tassel 不算数，"
        "试点已因此误报通过）",
    ),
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


# --------------------------------------------------------------------------------------
# 场景分割：GMM 颜色模型 + 测地膨胀（形态学重建）
#
# 【为什么不能用常见的三种方案 —— A4 试点实测全部失败，别重复踩坑】
#   1) 纯色键控（到背景色距离 + 容差 + 羽化）：
#      mmx 出的图背景是「场景」（垂直渐变墨蓝 + 森林岩石 + 星空粒子），不是纯色底。
#      地面岩石的亮度接近角色，纯色键控会把地面岩石一起带进前景。
#   2) 亮度阈值（按明暗一刀切）：
#      角色躯干 / 披风是深色，与夜空背景亮度接近，阈值切下去角色下半身整块丢失。
#   3) 洪水填充（从角点 flood fill）：
#      背景本身不是连通的一片（岩石缝隙、星空粒子把背景打散），
#      而且深色躯干与背景色差小，填充会漏掉角色。
# 【可行解】
#   前景种子（角色独有高饱和色，如绿角 / 红围巾）+ 背景模型（画面外圈环带）
#   各拟合一个 GMM，取对数似然差 score = ll_fg - ll_bg；
#   score > -margin 的区域作 region，再在 region 内从种子做形态学重建
#   （测地膨胀），只扩张到 region 边界 -> 得到干净的主体掩膜。
# --------------------------------------------------------------------------------------


def _dilate1(mask: np.ndarray) -> np.ndarray:
    """3x3 二值膨胀（numpy 实现，scipy 不可用时的回退路径）。"""
    out = mask.copy()
    out[1:, :] |= mask[:-1, :]
    out[:-1, :] |= mask[1:, :]
    out[:, 1:] |= mask[:, :-1]
    out[:, :-1] |= mask[:, 1:]
    out[1:, 1:] |= mask[:-1, :-1]
    out[1:, :-1] |= mask[:-1, 1:]
    out[:-1, 1:] |= mask[1:, :-1]
    out[:-1, :-1] |= mask[1:, 1:]
    return out


def _binary_dilate(mask: np.ndarray, iterations: int = 1) -> np.ndarray:
    if _HAVE_SCIPY:
        return _ndimage.binary_dilation(mask, np.ones((3, 3), bool), iterations=iterations)
    out = mask.copy()
    for _ in range(max(0, iterations)):
        out = _dilate1(out)
    return out


def _binary_erode(mask: np.ndarray, iterations: int = 1) -> np.ndarray:
    if _HAVE_SCIPY:
        return _ndimage.binary_erosion(mask, np.ones((3, 3), bool), iterations=iterations)
    out = mask.copy()
    for _ in range(max(0, iterations)):
        out = ~_dilate1(~out)
    return out


def _binary_close(mask: np.ndarray, iterations: int = 1) -> np.ndarray:
    """与 scipy.ndimage.binary_closing 同语义：先膨胀 iterations 次，再腐蚀 iterations 次。"""
    if _HAVE_SCIPY:
        return _ndimage.binary_closing(mask, np.ones((3, 3), bool), iterations=iterations)
    return _binary_erode(_binary_dilate(mask, iterations), iterations)


def _binary_open(mask: np.ndarray, iterations: int = 1) -> np.ndarray:
    """与 scipy.ndimage.binary_opening 同语义：先腐蚀 iterations 次，再膨胀 iterations 次。"""
    if _HAVE_SCIPY:
        return _ndimage.binary_opening(mask, np.ones((3, 3), bool), iterations=iterations)
    return _binary_dilate(_binary_erode(mask, iterations), iterations)


def _binary_fill_holes(mask: np.ndarray) -> np.ndarray:
    """填洞（scipy 优先；回退路径用「从边界传播」的 numpy 实现）。"""
    if _HAVE_SCIPY:
        return _ndimage.binary_fill_holes(mask)
    bg = ~mask
    reached = np.zeros_like(bg)
    reached[0, :] |= bg[0, :]
    reached[-1, :] |= bg[-1, :]
    reached[:, 0] |= bg[:, 0]
    reached[:, -1] |= bg[:, -1]
    while True:
        # 只允许沿背景像素扩散（否则会漫到前景上，把掩膜整块吃掉）
        nxt = reached | (_dilate1(reached) & bg)
        if bool((nxt == reached).all()):
            break
        reached = nxt
    return ~reached


def _reconstruct(seed: np.ndarray, region: np.ndarray, iterations: int) -> np.ndarray:
    """形态学重建（测地膨胀）：在 region 内从 seed 反复膨胀直到收敛。"""
    rec = seed & region
    for _ in range(max(1, iterations)):
        new = _binary_dilate(rec, 1) & region
        if int(new.sum()) == int(rec.sum()):
            break
        rec = new
    return rec


def _drop_small_blobs(mask: np.ndarray, min_blob: int) -> np.ndarray:
    """丢掉面积小于 min_blob 的碎块（scipy 走连通域标记；回退路径走「腐蚀核 + 重建」）。"""
    if not mask.any():
        return mask
    if _HAVE_SCIPY:
        lab, n = _ndimage.label(mask)
        if n <= 1:
            return mask
        sizes = _ndimage.sum(mask, lab, range(1, n + 1))
        keep = np.zeros_like(mask)
        for i in range(1, n + 1):
            if sizes[i - 1] >= min_blob:
                keep |= lab == i
        return keep
    depth = max(1, (int(np.ceil(np.sqrt(max(min_blob, 1)))) - 1) // 2)
    core = mask
    for _ in range(depth):
        core = _binary_erode(core, 1)
        if not core.any():
            return np.zeros_like(mask)
    return _reconstruct(core, mask, 256)


class ColorGMM:
    """对角协方差高斯混合：k-means 初始化 + EM。numpy 纯实现（不引入新依赖）。"""

    def __init__(self, k: int = GMM_COMPONENTS, iters: int = GMM_ITERS, seed: int = GMM_SEED):
        self.k = k
        self.iters = iters
        self.rng = np.random.default_rng(seed)

    def fit(self, X: np.ndarray) -> "ColorGMM":
        X = np.asarray(X, dtype=np.float64)
        if len(X) == 0:
            raise IntakeError("GMM 拟合样本为空")
        if len(X) > GMM_MAX_FIT:
            X = X[self.rng.choice(len(X), GMM_MAX_FIT, replace=False)]
        k = min(self.k, len(X))
        self.k = k
        C = X[self.rng.choice(len(X), k, replace=False)].copy()
        for _ in range(8):  # k-means (Lloyd)
            d = ((X[:, None, :] - C[None, :, :]) ** 2).sum(axis=2)
            lab = d.argmin(axis=1)
            for j in range(k):
                m = lab == j
                if m.any():
                    C[j] = X[m].mean(axis=0)
        wts = np.full(k, 1.0 / k)
        var = np.tile(X.var(axis=0) + 1.0, (k, 1))
        for _ in range(self.iters):  # EM
            ll = self._ll(X, C, wts, var)
            ll -= ll.max(axis=1, keepdims=True)
            p = np.exp(ll)
            p /= p.sum(axis=1, keepdims=True)
            nk = p.sum(axis=0) + 1e-9
            wts = nk / nk.sum()
            for j in range(k):
                if nk[j] < 1e-6:
                    continue
                w = p[:, j]
                C[j] = (w[:, None] * X).sum(axis=0) / nk[j]
                diff = X - C[j]
                var[j] = np.maximum((w[:, None] * diff * diff).sum(axis=0) / nk[j], 1.0)
        self.C, self.wts, self.var = C, wts, var
        return self

    @staticmethod
    def _ll(X: np.ndarray, C: np.ndarray, wts: np.ndarray, var: np.ndarray) -> np.ndarray:
        diff = X[:, None, :] - C[None, :, :]
        ll = -0.5 * (diff * diff / var[None, :, :] + np.log(var)[None, :, :]).sum(axis=2)
        return ll + np.log(wts + 1e-12)[None, :]

    def loglik(self, X: np.ndarray) -> np.ndarray:
        X = np.asarray(X, dtype=np.float64)
        out = np.empty(len(X))
        step = 200000
        for i in range(0, len(X), step):
            out[i : i + step] = np.logaddexp.reduce(
                self._ll(X[i : i + step], self.C, self.wts, self.var), axis=1
            )
        return out


def parse_seed_hues(text: str) -> tuple[str, ...]:
    """解析 --seg-seed-hues（逗号分隔）。"""
    hues = tuple(h.strip().lower() for h in (text or "").split(",") if h.strip())
    for h in hues:
        if h not in SEED_HUE_RULES:
            raise IntakeError(f"未知种子色相 {h}（可选：{', '.join(SEED_HUE_RULES)}）")
    return hues


def parse_seed_colors(text: str) -> tuple[tuple[int, int, int], ...]:
    """解析 --seg-seed-colors（逗号分隔的 #RRGGBB）。"""
    out: list[tuple[int, int, int]] = []
    for item in (text or "").split(","):
        item = item.strip()
        if not item:
            continue
        h = item.lstrip("#")
        if len(h) != 6:
            raise IntakeError(f"--seg-seed-colors 需 #RRGGBB，收到: {item}")
        try:
            out.append((int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)))
        except ValueError as exc:
            raise IntakeError(f"--seg-seed-colors 解析失败: {item}") from exc
    return tuple(out)


def _gmm_bg_band_mask(h: int, w: int) -> np.ndarray:
    """背景模型取样带（画面外圈环带）：宽度 = GMM_BG_BAND_RATIO × 短边。"""
    band = max(8, int(round(GMM_BG_BAND_RATIO * min(h, w))))
    mask = np.zeros((h, w), bool)
    mask[0:band, :] = True
    mask[h - band :, :] = True
    mask[:, 0:band] = True
    mask[:, w - band :] = True
    return mask


def segment_scene_gmm(
    img: Image.Image,
    *,
    margin: float = GMM_MARGIN,
    seed_hues: tuple[str, ...] = DEFAULT_SEED_HUES,
    seed_colors: tuple[tuple[int, int, int], ...] = (),
    min_blob: int = GMM_MIN_BLOB,
    close_iter: int = GMM_CLOSE_ITER,
    geo_iter: int = GMM_GEO_ITER,
    seed_open_iter: int = GMM_SEED_OPEN_ITER,
) -> tuple[np.ndarray, dict[str, Any]]:
    """场景背景图 -> 前景掩膜（HxW bool）。返回 (掩膜, 统计)。

    本函数 = A4 试点 `seg_gmm.character_mask` 的移植（算法同构，逐像素对照见
    docs/tasks/t14-asset-production.md §6.2 的 IoU 证据）：
      1. 前景种子：角色独有高饱和色（green/red 等色相族 + --seg-seed-colors 独有色），
         开运算去散点；种子不足 -> 报错「该图没有可识别的角色独有色」。
      2. 背景模型：画面外圈环带（宽度 = 7% 短边）。
      3. 前景 / 背景各拟合一个 GMM -> score = ll_fg - ll_bg。
      4. region = score > -margin 的片（闭运算 + 填洞）。
      5. 形态学重建（测地膨胀）：在 region 内从种子扩张，只到 region 边界。
      6. 闭运算 + 填洞 + 去小碎块。

    与试点实现的两处**有意**差异（均为实测结论，不是随手改）：
      a) 取样带宽度统一 7%（试点是硬编码 上90/下60/左右70）：统一带多看到 12 px 地面 ->
         背景模型把地面法阵/岩块学得更像背景 -> 前景更紧（30 张候选里 23 张 bbox 更小，
         青鸾羊 v2f_1034 因此从 pitch 15 回到 14）。
      b) region 不与取样带求交（试点口径，工具旧版有这步）：这步会把贴到画幅边的角色
         截断（v2b_1001 实测丢左侧身体），去掉后角色完整。
    """
    rgb_u8 = np.asarray(img.convert("RGB"))
    a = rgb_u8.astype(np.float64)
    H, W, _ = a.shape

    bg_mask = _gmm_bg_band_mask(H, W)

    # 背景模型：画面外圈环带
    gb = ColorGMM(k=GMM_COMPONENTS, seed=GMM_SEED + 1).fit(a[bg_mask])

    # 前景种子：角色独有高饱和色
    seed = np.zeros((H, W), bool)
    for hue in seed_hues:
        rule = SEED_HUE_RULES.get(hue)
        if rule is None:
            raise IntakeError(f"未知种子色相: {hue}")
        seed |= rule(rgb_u8)
    for cr, cg, cb in seed_colors:
        ref = np.array([cr, cg, cb], dtype=np.float64)
        dist = np.sqrt((((a - ref) * COLOR_WEIGHTS) ** 2).sum(axis=2))
        seed |= dist <= GMM_SEED_COLOR_TOL
    seed &= ~bg_mask
    seed = _binary_open(seed, seed_open_iter)
    if int(seed.sum()) < GMM_SEED_MIN_PIXELS:
        raise IntakeError(
            f"前景种子不足（{int(seed.sum())} px < {GMM_SEED_MIN_PIXELS}）："
            "该图没有可识别的角色独有色，可用 --seg-seed-colors 指定该角色的霓虹主色，"
            "或用 --seg-seed-hues 增开色相族"
        )

    gf = ColorGMM(k=GMM_COMPONENTS, seed=GMM_SEED).fit(a[seed])
    ll_fg = gf.loglik(a.reshape(-1, 3))
    ll_bg = gb.loglik(a.reshape(-1, 3))
    score = (ll_fg - ll_bg).reshape(H, W)

    region = _binary_fill_holes(_binary_close(score > -margin, close_iter))
    # 注：region **不**与取样带求交（试点口径）—— 取样带只是背景模型的取样区，
    # 角色贴到画幅边时若被取样带截断会丢身体部件（v2b_1001 实测丢左侧）。
    seed_in = seed & region
    if int(seed_in.sum()) < 10:
        seed_in = seed & ~bg_mask
    rec = _reconstruct(seed_in, region, geo_iter)
    rec = _binary_close(rec, close_iter)
    rec = _binary_fill_holes(rec)
    rec = _drop_small_blobs(rec, min_blob)
    rec = _binary_fill_holes(rec)

    stats: dict[str, Any] = {
        "method": "gmm",
        "seed_hues": list(seed_hues),
        "seed_colors": ["#%02X%02X%02X" % c for c in seed_colors],
        "seed_pixels": int(seed.sum()),
        "bg_band_px": int(bg_mask.sum()),
        "margin": float(margin),
        "min_blob": int(min_blob),
        "fg_pixels": int(rec.sum()),
    }
    if rec.any():
        ys, xs = np.where(rec)
        stats["fg_bbox_xyxy"] = [int(xs.min()), int(ys.min()), int(xs.max()), int(ys.max())]
    else:
        stats["fg_bbox_xyxy"] = None
    return rec, stats


def remove_background_gmm(img: Image.Image, **kwargs: Any) -> tuple[Image.Image, dict[str, Any]]:
    """GMM 场景分割 -> 透明 alpha（二值 0/255，像素画要硬边）。"""
    mask, stats = segment_scene_gmm(img, **kwargs)
    arr = np.asarray(img.convert("RGBA")).copy()
    arr[:, :, 3] = np.where(mask, 255, 0).astype(np.uint8)
    arr[~mask, :3] = 0
    out = Image.fromarray(arr, mode="RGBA")
    a = arr[:, :, 3].astype(np.float32) / 255.0
    band_mask = _gmm_bg_band_mask(arr.shape[0], arr.shape[1])
    edge2 = np.zeros(arr.shape[:2], bool)
    edge2[0:2, :] = True
    edge2[-2:, :] = True
    edge2[:, 0:2] = True
    edge2[:, -2:] = True
    fg_px = max(int(mask.sum()), 1)
    stats.update(
        {
            "transparent_ratio": float((a < 0.02).mean()),
            "opaque_ratio": float((a >= 0.98).mean()),
            # 背景残留：前景贴到画幅最外圈 2 px 的比例（角色不该被画幅切断 -> 应为 0）
            "residual_bg_ratio": float((mask & edge2).sum() / fg_px),
            # 前景落进取样带的比例（仅统计：角色贴边时非 0，不代表背景残留）
            "fg_in_bg_band_ratio": float((mask & band_mask).sum() / fg_px),
            "edge_touch": bool(
                mask[0, :].any() or mask[-1, :].any() or mask[:, 0].any() or mask[:, -1].any()
            ),
        }
    )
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
# 块对齐降采样（block）：几何 pitch + 块中心采样 + nearest 对齐画布
#
# 【为什么 pitch 必须用几何规则，不能用图像自估计周期】
#   这些图是 painterly 渲染（细密笔触）而不是真正的「逻辑像素块放大」。
#   差分自相关 / FFT / comb 三种估计器在 A4 试点上都返回 4 —— 那是纹理的次谐波
#   （JPEG 压缩 + 笔触间距），不是逻辑像素块周期；重建测试证明图里根本不存在真周期。
#   任何基于图像的周期估计都会取错值。
#   几何 pitch 规则：主体 bbox 等比缩放到画布内框 -> 逻辑尺寸 (nw, nh)
#       pitch_x = bbox_w / nw,  pitch_y = bbox_h / nh
#       pitch   = round((pitch_x + pitch_y) / 2)      # 方形格距
#   这样主体逻辑分辨率与画布约 1:1（A4 v2 实测：bbox 483x505 -> 内框 48x50 -> pitch 10）。
#   试点肉眼标定（cal_strip_v2.png）结论：p=4 噪点重、p=6/8 尚可、p=10 最佳、p=12 略粗。
# --------------------------------------------------------------------------------------


def _edge_profiles(a: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """列向 / 行向差分能量剖面（下标 i 表示第 i 与 i+1 列/行之间的边）。"""
    gx = np.abs(np.diff(a, axis=1)).sum(axis=2).mean(axis=0)
    gy = np.abs(np.diff(a, axis=0)).sum(axis=2).mean(axis=1)
    return gx, gy


def _best_phase(profile: np.ndarray, period: int) -> tuple[int, float]:
    """给定周期 p，求让边缘能量落在 phi + k*p 栅格上时最大的相位 phi。"""
    n = len(profile)
    best_phase, best_s = 0, -1.0
    for phi in range(max(1, period)):
        idx = np.arange(phi, n, period)
        if len(idx) < 3:
            continue
        s = float(profile[idx].mean())
        if s > best_s:
            best_s, best_phase = s, phi
    return best_phase, best_s


def _nearest_resize(arr: np.ndarray, nw: int, nh: int) -> tuple[np.ndarray, list[int], list[int]]:
    """最近邻缩放（无插值），返回 (结果, x 索引映射, y 索引映射)。"""
    H, W = arr.shape[:2]
    xi = np.minimum((np.arange(nw) * W) // nw, W - 1)
    yi = np.minimum((np.arange(nh) * H) // nh, H - 1)
    return arr[yi][:, xi], xi.tolist(), yi.tolist()


def downsample_block(
    rgba: Image.Image,
    size: tuple[int, int],
    *,
    pitch_override: int = 0,
    alpha_cov: float = BLOCK_ALPHA_COV,
    crop_pad: int = BLOCK_CROP_PAD,
    canvas_pad: int = BLOCK_CANVAS_PAD,
) -> tuple[Image.Image, dict[str, Any]]:
    """块对齐 nearest 降采样。返回 (图, 统计)。"""
    arr = np.asarray(rgba.convert("RGBA"))
    H, W = arr.shape[:2]
    alpha = arr[:, :, 3].astype(np.float32) / 255.0
    fg = alpha > 0.5
    if fg.any():
        ys, xs = np.where(fg)
        x0 = max(0, int(xs.min()) - crop_pad)
        y0 = max(0, int(ys.min()) - crop_pad)
        x1 = min(W - 1, int(xs.max()) + crop_pad)
        y1 = min(H - 1, int(ys.max()) + crop_pad)
    else:
        x0, y0, x1, y1 = 0, 0, W - 1, H - 1
    crop = arr[y0 : y1 + 1, x0 : x1 + 1]
    ch, cw = crop.shape[:2]

    inner_w = max(1, int(size[0]) - canvas_pad)
    inner_h = max(1, int(size[1]) - canvas_pad)
    scale = min(inner_w / cw, inner_h / ch)
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))
    pitch_x = cw / nw
    pitch_y = ch / nh
    if pitch_override and pitch_override > 0:
        pitch = int(pitch_override)
        pitch_rule = "cli override"
    else:
        pitch = int(round((pitch_x + pitch_y) / 2.0))
        pitch_rule = "geometric: bbox / fitted-canvas-size"
    pitch = max(BLOCK_MIN_PITCH, pitch)

    gx, gy = _edge_profiles(crop[:, :, :3].astype(np.float64))
    phx, _ = _best_phase(gx, pitch)
    phy, _ = _best_phase(gy, pitch)

    xs_sel: list[int] = []
    k = 0
    while True:
        start = phx + k * pitch
        if start >= cw - 1:
            break
        xs_sel.append((start + min(start + pitch, cw) - 1) // 2)
        k += 1
    ys_sel: list[int] = []
    k = 0
    while True:
        start = phy + k * pitch
        if start >= ch - 1:
            break
        ys_sel.append((start + min(start + pitch, ch) - 1) // 2)
        k += 1
    xi_arr = np.array(xs_sel, dtype=int)
    yi_arr = np.array(ys_sel, dtype=int)
    logical = crop[yi_arr][:, xi_arr]
    lh, lw = logical.shape[:2]

    cov = np.zeros((lh, lw), dtype=np.float32)
    for i, sy in enumerate(ys_sel):
        ey = min(sy + pitch, ch)
        for j, sx in enumerate(xs_sel):
            ex = min(sx + pitch, cw)
            cov[i, j] = float(alpha[y0 + sy : y0 + ey, x0 + sx : x0 + ex].mean())

    if (nw, nh) != (lw, lh):
        small, _, _ = _nearest_resize(logical, nw, nh)
        cov_r, _, _ = _nearest_resize(cov, nw, nh)
    else:
        small, cov_r = logical, cov
    small_a = np.where(cov_r >= alpha_cov, 255, 0).astype(np.uint8)

    canvas = np.zeros((int(size[1]), int(size[0]), 4), dtype=np.uint8)
    ox = (int(size[0]) - nw) // 2
    oy = (int(size[1]) - nh) // 2
    canvas[oy : oy + nh, ox : ox + nw, :3] = small[:, :, :3]
    canvas[oy : oy + nh, ox : ox + nw, 3] = small_a
    canvas[canvas[:, :, 3] == 0, :3] = 0
    out = Image.fromarray(canvas, mode="RGBA")

    stats = {
        "pitch": int(pitch),
        "pitch_x": round(float(pitch_x), 4),
        "pitch_y": round(float(pitch_y), 4),
        "pitch_rule": pitch_rule,
        "bbox_xyxy": [int(x0), int(y0), int(x1), int(y1)],
        "crop_size": [int(cw), int(ch)],
        "logical_size": [int(lw), int(lh)],
        "canvas_inner_size": [int(nw), int(nh)],
        "phase": [int(phx), int(phy)],
        "alpha_cov_threshold": float(alpha_cov),
    }
    return out, stats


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


def quantize_to_palette(
    img: Image.Image,
    palette: np.ndarray,
    alpha_steps: int = 0,
) -> Image.Image:
    """量化到色板（最近邻）。

    距离一律用 **int32** 精确平方距离（2026-12-04 修，color / gmm 两条路径统一）。

    历史 bug：早先用 int16 算平方距离，(255-0)**2 = 65025 > 32767 会溢出，
    argmin 会选错色板项，画面被冲成白/青噪点（T14 A4 复盘实测：2704 px 里 2280 px 选错）。
    该 bug 同样存在于默认的 `--seg color` 路径 —— T12 起「默认路径逐字节不变」的规矩
    把错误行为一并冻结了，故 color 路径一直带病运行。本轮授权解除该约束，统一改为 int32。
    """
    arr = np.asarray(img.convert("RGBA"))
    dtype = np.int32
    rgb = arr[:, :, :3].reshape(-1, 3).astype(dtype)
    pal = palette.astype(dtype)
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
    seg: str = "color",
    seg_margin: float = GMM_MARGIN,
    seg_min_blob: int = GMM_MIN_BLOB,
    seg_seed_hues: tuple[str, ...] = DEFAULT_SEED_HUES,
    seg_seed_colors: tuple[tuple[int, int, int], ...] = (),
    downsample: str,
    pitch: int = 0,
    alpha_cov: float = BLOCK_ALPHA_COV,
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
        if seg == "gmm":
            rgba, bg_stats = remove_background_gmm(
                rgba,
                margin=seg_margin,
                seed_hues=seg_seed_hues,
                seed_colors=seg_seed_colors,
                min_blob=seg_min_blob,
            )
            entry["seg_backend"] = "gmm"
        else:
            bg = auto_bg_color(img) if auto_bg else (bg_color or (20, 27, 46))
            rgba, bg_stats = remove_background(rgba, bg, tolerance, soft_range, feather)
            entry["seg_backend"] = "color"
            entry["bg_color_used"] = "#%02X%02X%02X" % bg
        entry["bg_removal"] = bg_stats
    else:
        entry["seg_backend"] = "skipped"
        entry["bg_removal"] = {"skipped": "源图已带 alpha"}

    # --- 降采样 ---
    if target_size:
        if downsample == "block":
            rgba, ds_stats = downsample_block(
                rgba, target_size, pitch_override=pitch, alpha_cov=alpha_cov
            )
            entry["downsample"] = {"method": "block", "size": list(target_size)}
            entry["downsample"].update(ds_stats)
        else:
            rgba = downsample_rgba(rgba, target_size, downsample)
            entry["downsample"] = {"method": downsample, "size": list(target_size)}
    else:
        entry["downsample"] = {"method": "none"}

    # --- 量化 ---
    if max_colors > 0:
        palette = build_palette(rgba, max_colors)
        # 精确 int32 距离，color / gmm 两条路径统一（2026-12-04 修 int16 溢出）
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
STATUS_WIP = "\U0001f7e1"  # 🟡（2026-12-05 T44 修正：原为 "\u26a1" 即 ⚡，与 ASSET_INVENTORY.md 图例不符）
STATUS_TODO = "\u2b1c"    # ⬜
STATUS_LOCK = "\U0001f512"  # 🔒

# 图例内状态字符（与 assets/ASSET_INVENTORY.md 第 5 行「状态图例」保持一致）。
# update-inventory 会把 status 原样写进清单表格，写入图例外的字符会破坏清单可读性，
# 故此处集中声明并自检：四个常量必须互不相同且均为单字符。
STATUS_LEGEND: tuple[str, ...] = (STATUS_OK, STATUS_WIP, STATUS_TODO, STATUS_LOCK)
assert len(set(STATUS_LEGEND)) == len(STATUS_LEGEND), "STATUS_* 常量出现重复字符"
assert all(len(s) == 1 for s in STATUS_LEGEND), "STATUS_* 常量必须是单个字符"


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
            "  python tools/asset_intake.py intake --asset-id YZ-QL-CHG-001/A4/sheet01 \\\n"
            "      --source raw.png --seg gmm --downsample block\n"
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
    ip.add_argument(
        "--seg",
        choices=list(SEG_BACKENDS),
        default="color",
        help="去背后端：color=纯色键控（默认）/ gmm=GMM 场景分割（mmx 场景背景专用）",
    )
    ip.add_argument("--seg-margin", type=float, default=GMM_MARGIN, help="GMM 对数似然差阈值（score > -margin 视为非背景）")
    ip.add_argument("--seg-min-blob", type=int, default=GMM_MIN_BLOB, help="GMM 前景最小连通块像素数（小块丢弃）")
    ip.add_argument("--seg-seed-hues", default=",".join(DEFAULT_SEED_HUES), help="GMM 前景种子色相族（逗号分隔：green/red/cyan/gold/magenta）")
    ip.add_argument("--seg-seed-colors", default="", help="GMM 前景种子独有色（逗号分隔 #RRGGBB，如 #00E08A）")
    ip.add_argument(
        "--downsample",
        choices=list(DOWNSAMPLE_BACKENDS),
        default="box",
        help="降采样滤波：box（默认）/ lanczos / block（块对齐 nearest + 几何 pitch）",
    )
    ip.add_argument("--pitch", type=int, default=0, help="块对齐格距（0=自动：几何规则 主体 bbox ÷ 画布目标）")
    ip.add_argument("--alpha-cov", type=float, default=BLOCK_ALPHA_COV, help="块对齐：块内前景覆盖率阈值（低于此值 -> 该逻辑像素透明）")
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
                seg=args.seg,
                seg_margin=args.seg_margin,
                seg_min_blob=args.seg_min_blob,
                seg_seed_hues=parse_seed_hues(args.seg_seed_hues),
                seg_seed_colors=parse_seed_colors(args.seg_seed_colors),
                downsample=args.downsample,
                pitch=args.pitch,
                alpha_cov=args.alpha_cov,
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
                    seg=str(item.get("seg", "color")),
                    seg_margin=float(item.get("seg_margin", GMM_MARGIN)),
                    seg_min_blob=int(item.get("seg_min_blob", GMM_MIN_BLOB)),
                    seg_seed_hues=parse_seed_hues(
                        str(item.get("seg_seed_hues", ",".join(DEFAULT_SEED_HUES)))
                    ),
                    seg_seed_colors=parse_seed_colors(str(item.get("seg_seed_colors", ""))),
                    downsample=str(item.get("downsample", "box")),
                    pitch=int(item.get("pitch", 0)),
                    alpha_cov=float(item.get("alpha_cov", BLOCK_ALPHA_COV)),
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
