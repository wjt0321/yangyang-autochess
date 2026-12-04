#!/usr/bin/env python3
"""T9 出包链路验证工具（字体子集化 / 产物体积核验 / 浏览器闭环冒烟）。

子命令
------
fetch-font    下载开源 CJK 字体源文件与授权（Noto Sans SC / OFL 1.1），到本机缓存目录。
              源字体不进仓库（17MB），只把**子集产物 + 授权**入库。
subset        收集工程用字 → 实例化可变字体 → fonttools 子集化 → assets/fonts/*.ttf。
              文案变更后重跑本命令即可刷新子集（可复跑、幂等）。
layout        跑无头布局探针（tools/export_verify_layout.tscn），导出主菜单/游戏/结算
              界面关键控件矩形，供 browser-smoke 定位点击。
verify        核验导出产物体积（总包 / pck / wasm / 字体）+ 包体硬断言（wasm / pck / 总包超限即失败），
              并报告 index.wasm 的 brotli q11 压缩体积与抖音 4MB 主包门槛的差距（只报告不判定）。
browser-smoke 本地起 HTTP 服务 + 真浏览器（Chrome 360×640 视口）跑完整闭环，
              逐步截图并回收 JS 错误。
chars         打印用字清单（调试用，不写文件）。

用法示例
--------
    python tools/export_verify.py fetch-font --cache-dir E:/DevCache/fonts
    python tools/export_verify.py subset --source-font E:/DevCache/fonts/NotoSansSC-wght.ttf
    python tools/export_verify.py layout --godot D:/mydev/games/Godot_v4.5.1-stable_win64.exe
    python tools/export_verify.py browser-smoke --build export/builds/web --shots export/screenshots
    python tools/export_verify.py verify --build export/builds/web
    python tools/export_verify.py verify --build export/builds/web --no-brotli   # 跳过 brotli 报告

依赖：Python 3.9+；字体子集需 fonttools（pip install fonttools）；浏览器冒烟需 playwright
      （pip install playwright）与系统 Chrome（channel=chrome）。
"""
from __future__ import annotations

import argparse
import functools
import http.server
import json
import pathlib
import shutil
import socketserver
import subprocess
import sys
import threading
import time
import urllib.request
from typing import Iterable

try:
    from fontTools import subset as ft_subset
    from fontTools.ttLib import TTFont
    from fontTools.varLib import instancer as ft_instancer
except ImportError:  # pragma: no cover - 环境缺依赖时给出可操作提示
    print("[export_verify] 需要 fonttools：pip install fonttools", file=sys.stderr)
    raise SystemExit(2)

# --- 字体源（Noto Sans SC，SIL Open Font License 1.1，可商用） ---
FONT_NAME = "NotoSansSC"
FONT_URL = "https://raw.githubusercontent.com/google/fonts/main/ofl/notosanssc/NotoSansSC%5Bwght%5D.ttf"
FONT_LICENSE_URL = "https://raw.githubusercontent.com/google/fonts/main/ofl/notosanssc/OFL.txt"
FONT_LICENSE_NAME = "LICENSE"

REPO = pathlib.Path(__file__).resolve().parent.parent
FONT_DIR = REPO / "assets" / "fonts"
FONT_OUT_NAME = "NotoSansSC-Subset.ttf"
FONT_SIZE_LIMIT = 500 * 1024  # 契约上限 500KB

# 包体防回归阈值（硬断言：超限即 verify 失败）
WASM_SIZE_LIMIT = 40_000_000      # index.wasm 上限（实测 38,034,280）
PCK_SIZE_LIMIT = 600_000           # index.pck 上限（剔 tests 后实测 522,408）
TOTAL_SIZE_LIMIT = 40_000_000      # 导出目录总包上限（实测 38,920,369）

# 抖音主包门槛（research/R01）：单个主包 ≤ 4 MB。仅用于报告差距，不做断言。
DOUYIN_MAIN_PACK_LIMIT = 4 * 1024 * 1024
BROTLI_QUALITY = 11                # brotli q11

# 变体实例化字重（Noto Sans SC 可变轴 wght 100–900；取 Regular 400）
INSTANCE_WEIGHT = 400

# 用字采集范围（相对仓库根）：场景与脚本的全部文本 + 数据表里的中文文案
TEXT_GLOBS = [
    "ui/*.tscn",
    "ui/*.gd",
    "core/data/characters/*.json",
    "core/data/synergies.json",
    "core/data/balance.json",
]

# ASCII 可打印区 + 常用中英文标点/全角符号/空白（运行时格式化产物兜底）
EXTRA_CHARS = "".join(chr(c) for c in range(0x20, 0x7F)) + (
    "　、。〃々〈〉《》「」『』【】〔〕〖〗〝〞・ー"
    "！＂＃＄％＆＇（）＊＋，－．／０１２３４５６７８９"
    "：；＜＝＞？＠ＡＢＣＤＥＦＧＨＩＪＫＬＭＮＯＰＱＲＳＴＵＶＷＸＹＺ"
    "［＼］＾＿｀ａｂｃｄｅｆｇｈｉｊｋｌｍｎｏｐｑｒｓｔｕｖｗｘｙｚ｛｜｝～"
    "…‥﹏‘’“”‧•※§¶©®™°±×÷≤≥≠≈∞"
    "①②③④⑤⑥⑦⑧⑨⑩ⅠⅡⅢⅣⅤ←→↑↓★☆♪✓✔✕✖♥♦♣♠"
)

LAYOUT_SCENE = "tools/export_verify_layout.tscn"
LAYOUT_BEGIN = "LAYOUT_JSON_BEGIN"
LAYOUT_END = "LAYOUT_JSON_END"

DEFAULT_GODOT = r"D:\mydev\games\Godot_v4.5.1-stable_win64.exe"


def _read_text(path: pathlib.Path) -> str:
    try:
        return path.read_text(encoding="utf-8")
    except (UnicodeDecodeError, OSError):
        return ""


def collect_chars(repo: pathlib.Path = REPO) -> set[str]:
    """收集工程实际用字：场景/脚本全文 + 数据表中文 + ASCII/标点兜底。"""
    chars: set[str] = set(EXTRA_CHARS)
    for pattern in TEXT_GLOBS:
        for path in sorted(repo.glob(pattern)):
            chars |= set(_read_text(path))
    # 数据表里的中文文案（JSON 里可能藏 \\uXXXX 转义，这里补一次解码）
    for pattern in ("core/data/characters/*.json", "core/data/synergies.json", "core/data/balance.json"):
        for path in sorted(repo.glob(pattern)):
            raw = _read_text(path)
            try:
                data = json.loads(raw)
            except json.JSONDecodeError:
                continue
            chars |= set(_walk_strings(data))
    return {c for c in chars if c.isprintable() or c == "　"}


def _walk_strings(node) -> Iterable[str]:
    if isinstance(node, str):
        yield node
    elif isinstance(node, dict):
        for value in node.values():
            yield from _walk_strings(value)
    elif isinstance(node, list):
        for value in node:
            yield from _walk_strings(value)


def cjk_only(chars: set[str]) -> list[str]:
    return sorted(c for c in chars if "一" <= c <= "鿿")


# --------------------------------------------------------------- fetch-font

def cmd_fetch_font(args: argparse.Namespace) -> int:
    cache = pathlib.Path(args.cache_dir)
    cache.mkdir(parents=True, exist_ok=True)
    ttf = cache / "NotoSansSC-wght.ttf"
    lic = cache / "OFL.txt"
    for url, dest in ((FONT_URL, ttf), (FONT_LICENSE_URL, lic)):
        if dest.exists() and dest.stat().st_size > 0 and not args.force:
            print(f"[export_verify] 已存在，跳过：{dest}（{dest.stat().st_size} bytes）")
            continue
        print(f"[export_verify] 下载 {url}")
        req = urllib.request.Request(url, headers={"User-Agent": "export-verify/1.0"})
        opener = urllib.request.build_opener()
        if args.proxy:
            opener = urllib.request.build_opener(
                urllib.request.ProxyHandler({"http": args.proxy, "https": args.proxy})
            )
        with opener.open(req, timeout=args.timeout) as resp, open(dest, "wb") as out:
            out.write(resp.read())
        print(f"[export_verify] 已保存 {dest}（{dest.stat().st_size} bytes）")
    return 0


# ------------------------------------------------------------------ subset

def cmd_subset(args: argparse.Namespace) -> int:
    source = pathlib.Path(args.source_font)
    if not source.exists():
        print(f"[export_verify] 源字体不存在：{source}（先跑 fetch-font）", file=sys.stderr)
        return 1

    chars = collect_chars()
    text = "".join(sorted(chars))
    cjk = cjk_only(chars)
    print(f"[export_verify] 用字总数 {len(chars)}（CJK {len(cjk)}）")

    # 1) 可变字体 → 静态实例（wght=400 Regular），避免把 gvar 整包带进子集
    font = TTFont(str(source))
    if "fvar" in font:
        print(f"[export_verify] 可变字体 → 实例化 wght={INSTANCE_WEIGHT}")
        ft_instancer.instantiateVariableFont(font, {"wght": INSTANCE_WEIGHT}, inplace=True, updateFontNames=False)

    # 2) 子集化
    options = ft_subset.Options()
    options.flavor = None                 # 保持 TTF（Godot 4.5 稳态支持）
    options.layout_features = ["*"]       # 保留 CJK 排版特性
    options.name_IDs = ["*"]
    options.name_legacy = True
    options.name_languages = ["*"]
    options.notdef_outline = True
    options.recalc_bounds = True
    options.drop_tables += ["DSIG"]       # 签名表无用且占体积
    options.glyph_names = False
    options.recommended_glyphs = False
    options.passthrough_tables = False

    subsetter = ft_subset.Subsetter(options=options)
    subsetter.populate(text=text)
    subsetter.subset(font)

    FONT_DIR.mkdir(parents=True, exist_ok=True)
    out_path = FONT_DIR / FONT_OUT_NAME
    ft_subset.save_font(font, str(out_path), options)
    font.close()

    size = out_path.stat().st_size
    print(f"[export_verify] 子集字体：{out_path.relative_to(REPO)}（{size} bytes = {size / 1024:.1f} KB）")
    if size > FONT_SIZE_LIMIT:
        print(f"[export_verify] 失败：字体 {size} bytes 超契约上限 {FONT_SIZE_LIMIT} bytes（500KB）", file=sys.stderr)
        return 1

    # 3) 授权文件随字体入库
    license_src = pathlib.Path(args.license_file) if args.license_file else source.parent / "OFL.txt"
    license_dst = FONT_DIR / FONT_LICENSE_NAME
    if license_src.exists():
        license_dst.write_text(license_src.read_text(encoding="utf-8"), encoding="utf-8")
        print(f"[export_verify] 授权文件：{license_dst.relative_to(REPO)}")
    else:
        print(f"[export_verify] 警告：未找到授权文件（{license_src}），请手工放入 {FONT_DIR / FONT_LICENSE_NAME}", file=sys.stderr)
        return 1
    return 0


# ------------------------------------------------------------------ layout

def cmd_layout(args: argparse.Namespace) -> int:
    godot = args.godot
    if not pathlib.Path(godot).exists():
        print(f"[export_verify] 找不到引擎：{godot}", file=sys.stderr)
        return 1
    proc = subprocess.run(
        [godot, "--headless", "--path", str(REPO), LAYOUT_SCENE],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=300,
    )
    out = proc.stdout + proc.stderr
    if LAYOUT_BEGIN not in out:
        print("[export_verify] 布局探针未产出 JSON", file=sys.stderr)
        print(out[-2000:], file=sys.stderr)
        return 1
    body = out.split(LAYOUT_BEGIN, 1)[1].split(LAYOUT_END, 1)[0].strip()
    data = json.loads(body)
    if args.out:
        pathlib.Path(args.out).write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf-8")
        print(f"[export_verify] 布局已写入 {args.out}")
    else:
        print(json.dumps(data, ensure_ascii=False, indent=1))
    return 0


# ------------------------------------------------------------------ verify

def _dir_report(build: pathlib.Path) -> dict:
    files = sorted(p for p in build.rglob("*") if p.is_file())
    total = sum(p.stat().st_size for p in files)
    by_ext: dict[str, int] = {}
    for path in files:
        key = path.suffix.lower() or "(无扩展名)"
        by_ext[key] = by_ext.get(key, 0) + path.stat().st_size
    return {"files": files, "total": total, "by_ext": by_ext}


def _brotli_size(path: pathlib.Path) -> tuple[int | None, str]:
    """返回 (brotli q11 压缩后字节数, 实现名)；无可用实现时返回 (None, "")。

    优先用 brotli CLI（与 export/README.md 记录的实测数字同口径），
    回退 Python brotli 模块。压缩在内存/管道内完成，不落盘到导出目录。
    """
    data = path.read_bytes()
    cli = shutil.which("brotli")
    if cli:
        try:
            proc = subprocess.run([cli, "-q", str(BROTLI_QUALITY), "-c"], input=data,
                                  stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=900)
            if proc.returncode == 0:
                return len(proc.stdout), "brotli-cli"
        except (OSError, subprocess.SubprocessError):
            pass
    try:
        import brotli
    except ImportError:
        return None, ""
    try:
        return len(brotli.compress(data, quality=BROTLI_QUALITY)), "python-brotli"
    except Exception:
        return None, ""


def cmd_verify(args: argparse.Namespace) -> int:
    build = pathlib.Path(args.build)
    ok = True
    print("=== 字体 ===")
    font_path = FONT_DIR / FONT_OUT_NAME
    if font_path.exists():
        size = font_path.stat().st_size
        limit_note = "≤ 500KB ✓" if size <= FONT_SIZE_LIMIT else "超限 ✗"
        print(f"  {font_path.name}: {size} bytes（{size / 1024:.1f} KB）{limit_note}")
        if size > FONT_SIZE_LIMIT:
            ok = False
    else:
        print(f"  未找到 {font_path}（先跑 subset）")
        ok = False
    lic = FONT_DIR / FONT_LICENSE_NAME
    print(f"  授权文件 {lic.name}: {'存在 ✓' if lic.exists() else '缺失 ✗'}")
    if not lic.exists():
        ok = False

    print("=== 导出产物 ===")
    if not build.exists():
        print(f"  未找到导出目录 {build}（先跑 --export-release \"Web\"）")
        return 1
    report = _dir_report(build)
    print(f"  总包：{report['total']} bytes（{report['total'] / 1024 / 1024:.2f} MB）")
    for ext, size in sorted(report["by_ext"].items(), key=lambda kv: -kv[1]):
        print(f"    {ext}: {size} bytes（{size / 1024:.1f} KB）")
    index = build / "index.html"
    if index.exists():
        print(f"  index.html: {index.stat().st_size} bytes")
    for path in sorted(build.glob("*.wasm")) + sorted(build.glob("*.pck")):
        print(f"  {path.name}: {path.stat().st_size} bytes（{path.stat().st_size / 1024 / 1024:.2f} MB）")

    print("=== 包体断言 ===")
    for name, limit in (("index.wasm", WASM_SIZE_LIMIT), ("index.pck", PCK_SIZE_LIMIT)):
        path = build / name
        if not path.exists():
            print(f"  失败：缺少 {name}（先跑 --export-release \"Web\"）", file=sys.stderr)
            ok = False
            continue
        size = path.stat().st_size
        if size > limit:
            print(f"  失败：{name} 实测 {size} bytes 超上限 {limit} bytes", file=sys.stderr)
            ok = False
        else:
            print(f"  {name}: {size} bytes ≤ {limit} bytes ✓")
    if report["total"] > TOTAL_SIZE_LIMIT:
        print(f"  失败：导出目录总包 实测 {report['total']} bytes 超上限 {TOTAL_SIZE_LIMIT} bytes", file=sys.stderr)
        ok = False
    else:
        print(f"  导出目录总包: {report['total']} bytes ≤ {TOTAL_SIZE_LIMIT} bytes ✓")

    print("=== brotli 压缩体积（参考值 · 不参与判定）===")
    wasm_path = build / "index.wasm"
    if getattr(args, "no_brotli", False):
        print("  已按 --no-brotli 跳过")
    elif not wasm_path.exists():
        print("  跳过：未找到 index.wasm")
    else:
        br, impl = _brotli_size(wasm_path)
        if br is None:
            print("  跳过：未找到可用的 brotli（CLI 或 Python 模块）")
        else:
            print(f"  index.wasm brotli q{BROTLI_QUALITY}: {br} bytes（{br / 1024 / 1024:.2f} MB，{impl}）")
            gap = br - DOUYIN_MAIN_PACK_LIMIT
            if gap > 0:
                print(f"  距抖音主包 4MB 上限还差 {gap} bytes（{gap / 1024 / 1024:.2f} MB）——需换裁剪模板 + 分包，见 export/README.md")
            else:
                print(f"  已低于抖音主包 4MB 上限，余量 {-gap} bytes")

    print("=== 结论 ===")
    print("  通过" if ok else "  未通过")
    return 0 if ok else 1


# ----------------------------------------------------------- browser-smoke

def _center(rect: list) -> tuple[float, float]:
    if not rect or len(rect) < 4:
        return (0.0, 0.0)
    return (rect[0] + rect[2] / 2.0, rect[1] + rect[3] / 2.0)


def _screenshot_stats(path: pathlib.Path) -> dict:
    try:
        from PIL import Image
    except ImportError:
        return {"ok": False, "reason": "PIL 缺失，跳过像素统计"}
    with Image.open(path) as img:
        gray = img.convert("L")
        pixels = list(gray.getdata())
    if not pixels:
        return {"ok": False, "reason": "空图片"}
    mean = sum(pixels) / len(pixels)
    var = sum((p - mean) ** 2 for p in pixels) / len(pixels)
    bright = sum(1 for p in pixels if p > 120) / len(pixels)
    return {"ok": True, "mean": round(mean, 2), "stddev": round(var ** 0.5, 2), "bright_ratio": round(bright, 5)}


def cmd_browser_smoke(args: argparse.Namespace) -> int:
    try:
        from playwright.sync_api import sync_playwright
    except ImportError:
        print("[export_verify] 需要 playwright：pip install playwright", file=sys.stderr)
        return 2

    build = pathlib.Path(args.build)
    if not (build / "index.html").exists():
        print(f"[export_verify] 未找到 {build / 'index.html'}（先导出）", file=sys.stderr)
        return 1

    layout: dict = {}
    if args.layout and pathlib.Path(args.layout).exists():
        layout = json.loads(pathlib.Path(args.layout).read_text(encoding="utf-8"))
    else:
        tmp = REPO / "export" / "builds" / "layout.json"
        tmp.parent.mkdir(parents=True, exist_ok=True)
        rc = cmd_layout(argparse.Namespace(godot=args.godot, out=str(tmp)))
        if rc != 0:
            return rc
        layout = json.loads(tmp.read_text(encoding="utf-8"))

    shots = pathlib.Path(args.shots)
    shots.mkdir(parents=True, exist_ok=True)
    for old in shots.glob("*.png"):
        old.unlink()

    handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=str(build))
    httpd = socketserver.TCPServer(("127.0.0.1", 0), handler)
    port = httpd.server_address[1]
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    print(f"[export_verify] 本地服务 http://127.0.0.1:{port}/index.html")

    errors: list[str] = []
    console_errors: list[str] = []
    steps: list[dict] = []

    def click(page, rect, label: str) -> None:
        x, y = _center(rect)
        page.mouse.click(x, y)
        page.wait_for_timeout(args.step_wait)
        print(f"[export_verify] 点击 {label} @ ({x:.0f},{y:.0f})")

    def shot(page, name: str, note: str) -> None:
        path = shots / name
        page.screenshot(path=str(path))
        stats = _screenshot_stats(path)
        steps.append({"shot": name, "note": note, "stats": stats})
        print(f"[export_verify] 截图 {name}：{stats}")

    with sync_playwright() as p:
        browser = p.chromium.launch(headless=args.headless, channel=args.channel)
        page = browser.new_page(viewport={"width": args.width, "height": args.height}, device_scale_factor=1)
        page.on("pageerror", lambda e: errors.append(f"pageerror: {e}"))
        page.on("console", lambda m: console_errors.append(f"console.{m.type}: {m.text}") if m.type == "error" else None)
        page.goto(f"http://127.0.0.1:{port}/index.html", wait_until="load")

        # 等待引擎启动：轮询画面像素方差，出画面（不是纯底色）即算就绪
        ready = False
        boot_probe = shots / "_boot_probe.png"
        for _ in range(60):
            page.wait_for_timeout(500)
            info = page.evaluate(
                "() => { const c = document.querySelector('canvas');"
                " return c ? {w: c.width, h: c.height, cw: c.clientWidth, ch: c.clientHeight} : null; }"
            )
            if not info:
                continue
            page.screenshot(path=str(boot_probe))
            stats = _screenshot_stats(boot_probe)
            if stats.get("ok") and float(stats.get("stddev", 0)) >= 6.0:
                ready = True
                break
        if boot_probe.exists():
            boot_probe.unlink()
        if not ready:
            print("[export_verify] 等待引擎出画面超时", file=sys.stderr)
            browser.close()
            httpd.shutdown()
            return 1

        canvas_info = page.evaluate(
            "() => { const c = document.querySelector('canvas');"
            " return {w: c.width, h: c.height, cw: c.clientWidth, ch: c.clientHeight,"
            " win: [window.innerWidth, window.innerHeight]}; }"
        )
        print(f"[export_verify] 画布信息 {canvas_info}")

        shot(page, "01_menu.png", "主菜单（中文渲染检查）")

        menu = layout.get("menu", {})
        click(page, menu.get("Center/VBox/StartButton"), "开始挑战")
        shot(page, "02_shop.png", "对局界面 · 商店")

        game = layout.get("game", {})
        cards = game.get("shop_cards", [])
        if cards:
            click(page, cards[0], "商店卡 0（购买）")
        shot(page, "03_bought.png", "购棋后 · 板凳出现单位")

        bench = game.get("bench_units", [])
        if bench:
            click(page, bench[0], "板凳单位 0（选中）")
        cells = game.get("board_cells", [])
        if cells:
            click(page, cells[0], "棋盘格 0（布阵）")
        shot(page, "04_placed.png", "布阵完成")

        battle_btn = game.get("Controls/BattleButton")
        click(page, battle_btn, "布阵按钮（SHOP→PREP）")
        shot(page, "05_prep.png", "准备阶段（按钮变「开战」）")
        click(page, battle_btn, "开战按钮（PREP→BATTLE）")
        page.wait_for_timeout(args.battle_wait)
        shot(page, "06_settlement.png", "回合结算")

        settle = layout.get("settlement", {})
        click(page, settle.get("AgainButton"), "下一回合")
        shot(page, "07_next_round.png", "回到对局（下一回合）")

        browser.close()
    httpd.shutdown()

    report = {
        "viewport": [args.width, args.height],
        "canvas": canvas_info,
        "steps": steps,
        "page_errors": errors,
        "console_errors": console_errors,
    }
    report_path = shots / "report.json"
    report_path.write_text(json.dumps(report, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"[export_verify] 报告：{report_path}")
    if console_errors:
        print("[export_verify] 控制台报错（仅提示）：")
        for e in console_errors:
            print("  " + e)
    if errors:
        print("[export_verify] 页面异常（判失败）：", file=sys.stderr)
        for e in errors:
            print("  " + e, file=sys.stderr)
        return 1
    print("[export_verify] 浏览器闭环完成，无 JS 异常")
    return 0


# ------------------------------------------------------------------- chars

def cmd_chars(args: argparse.Namespace) -> int:
    chars = collect_chars()
    cjk = cjk_only(chars)
    print(f"用字总数 {len(chars)}（CJK {len(cjk)}）")
    print("CJK:", "".join(cjk))
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="T9 出包链路验证工具")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_fetch = sub.add_parser("fetch-font", help="下载 CJK 字体源文件与授权")
    p_fetch.add_argument("--cache-dir", default="E:/DevCache/fonts")
    p_fetch.add_argument("--proxy", default="http://127.0.0.1:10808",
                          help="本地代理（直连慢时用；置空串则直连）")
    p_fetch.add_argument("--timeout", type=int, default=600)
    p_fetch.add_argument("--force", action="store_true")
    p_fetch.set_defaults(func=cmd_fetch_font)

    p_subset = sub.add_parser("subset", help="收集用字并子集化字体")
    p_subset.add_argument("--source-font", default="E:/DevCache/fonts/NotoSansSC-wght.ttf")
    p_subset.add_argument("--license-file", default=None, help="授权文件路径（默认取源字体同目录 OFL.txt）")
    p_subset.set_defaults(func=cmd_subset)

    p_layout = sub.add_parser("layout", help="跑布局探针，导出关键控件矩形")
    p_layout.add_argument("--godot", default=DEFAULT_GODOT)
    p_layout.add_argument("--out", default=None, help="输出 JSON 路径（默认打印到 stdout）")
    p_layout.set_defaults(func=cmd_layout)

    p_verify = sub.add_parser("verify", help="核验导出产物体积 + 包体断言")
    p_verify.add_argument("--build", default="export/builds/web")
    p_verify.add_argument("--no-brotli", action="store_true", help="跳过 brotli 压缩体积报告（q11 压 wasm 约 1 分钟）")
    p_verify.set_defaults(func=cmd_verify)

    p_smoke = sub.add_parser("browser-smoke", help="真浏览器跑完整闭环并截图")
    p_smoke.add_argument("--build", default="export/builds/web")
    p_smoke.add_argument("--shots", default="export/screenshots")
    p_smoke.add_argument("--layout", default=None, help="布局 JSON（缺省现跑探针）")
    p_smoke.add_argument("--godot", default=DEFAULT_GODOT)
    p_smoke.add_argument("--width", type=int, default=360)
    p_smoke.add_argument("--height", type=int, default=640)
    p_smoke.add_argument("--headless", action="store_true", default=True)
    p_smoke.add_argument("--no-headless", dest="headless", action="store_false")
    p_smoke.add_argument("--channel", default="chrome", help="浏览器通道（chrome / chromium）")
    p_smoke.add_argument("--boot-wait", type=int, default=4000, help="引擎启动等待（ms）")
    p_smoke.add_argument("--step-wait", type=int, default=700, help="每次点击后等待（ms）")
    p_smoke.add_argument("--battle-wait", type=int, default=9000, help="战斗动画等待（ms）")
    p_smoke.set_defaults(func=cmd_browser_smoke)

    p_chars = sub.add_parser("chars", help="打印用字清单")
    p_chars.set_defaults(func=cmd_chars)

    args = parser.parse_args()
    if getattr(args, "proxy", None) == "":
        args.proxy = None
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
