#!/usr/bin/env python3
"""T8 无头测试 Harness 运行器（可选包装）。

用法：
    python tools/smoke_runner.py                 # 用默认引擎跑 tests/smoke.tscn
    GODOT_BIN=/path/to/godot python tools/smoke_runner.py
    python tools/smoke_runner.py --godot "D:\\tools\\Godot_v4.5.1-stable_win64.exe"

退出码与被测场景一致：全过 0，任一断言失败 1（场景内 quit(code) 决定）。
本脚本不改动任何工程文件，只负责拉起引擎并转发退出码。
"""
from __future__ import annotations

import argparse
import os
import pathlib
import subprocess
import sys

# 引擎候选路径（按优先级尝试；可用 GODOT_BIN 环境变量覆盖）。
CANDIDATES = [
    r"D:\mydev\games\Godot_v4.5.1-stable_win64.exe",
    r"D:\tools\Godot_v4.5.1-stable_win64.exe",
    "godot",
    "godot4",
]

SCENE = "tests/smoke.tscn"


def pick_godot(explicit: str | None) -> str:
    if explicit:
        return explicit
    env = os.environ.get("GODOT_BIN")
    if env:
        return env
    for cand in CANDIDATES:
        if pathlib.Path(cand).exists():
            return cand
    return CANDIDATES[-1]


def main() -> int:
    parser = argparse.ArgumentParser(description="运行 T8 无头测试 Harness")
    parser.add_argument("--godot", default=None, help="Godot 可执行文件路径（默认 GODOT_BIN 环境变量或内置候选）")
    parser.add_argument("--scene", default=SCENE, help="待跑场景（默认 tests/smoke.tscn）")
    parser.add_argument("--quiet", action="store_true", help="不转发引擎输出，只打印退出码")
    args = parser.parse_args()

    godot = pick_godot(args.godot)
    project = pathlib.Path(__file__).resolve().parent.parent
    cmd = [godot, "--headless", "--path", str(project), args.scene]

    print("[smoke_runner] " + " ".join(cmd), flush=True)
    proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if not args.quiet:
        if proc.stdout:
            print(proc.stdout, end="")
        if proc.stderr:
            print(proc.stderr, end="", file=sys.stderr)
    print("[smoke_runner] exit code = %d" % proc.returncode, flush=True)
    return proc.returncode


if __name__ == "__main__":
    sys.exit(main())
