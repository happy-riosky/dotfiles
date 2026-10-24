#!/usr/bin/env python3
"""检测已连接的 Vial 键盘，经 vitaly 无头加载对应 .vil（缺省回读校验）。

用法：
  python3.14 flash.py               # 加载所有已识别的键盘（先确认，--yes 跳过确认）
  python3.14 flash.py --list        # 仅列出设备与 product_name 匹配情况
  python3.14 flash.py --no-verify   # 跳过加载后的回读校验
"""
import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build  # noqa: E402

DEV_RE = re.compile(r'Product name:\s*"(?P<name>[^"]+)"[^\n]*?\bid:\s*(?P<id>\d+)')


def sh(*cmd):
    return subprocess.run(list(cmd), capture_output=True, text=True)


def print_out(r):
    for line in (r.stdout or "").splitlines():
        if line.strip():
            print("        " + line.strip())
    if r.returncode != 0 and (r.stderr or "").strip():
        print("        stderr: " + r.stderr.strip())


def verify(dev_id, kind, src):
    with tempfile.TemporaryDirectory() as td:
        tmp = Path(td) / "saveback.vil"
        r = sh("vitaly", "-i", dev_id, "save", "-f", str(tmp))
        if r.returncode != 0 or not tmp.is_file():
            print("        回读校验失败：save 未成功")
            print_out(r)
            return False
        try:
            saved = json.loads(tmp.read_text(encoding="utf-8"))
        except ValueError:
            print("        回读校验跳过：save 输出不是 JSON（可加 --no-verify 忽略）")
            return False
        kd = build.detect_kind(saved, tmp)
        diffs = build.compare_vil(saved, kd, src)
        if diffs:
            print("        回读校验：%d 处与 keymap.toml 不一致！" % len(diffs))
            for scope, label, want, got in diffs[:10]:
                print("            %-9s %-8s 期望=%-30s 实际=%s" % (scope, label, build.fmt(want), build.fmt(got)))
            return False
        print("        回读校验通过：共享范围与 keymap.toml 一致")
        return True


def main():
    ap = argparse.ArgumentParser(description="vitaly 无头加载 .vil 到已连接键盘（详见文件头用法说明）")
    ap.add_argument("--yes", action="store_true", help="跳过加载前确认")
    ap.add_argument("--no-verify", dest="verify", action="store_false", help="跳过加载后的回读校验")
    ap.add_argument("--force", action="store_true", help=".vil 与 keymap.toml 不一致时仍然加载")
    ap.add_argument("--list", action="store_true", help="仅列出设备与匹配情况，不加载")
    args = ap.parse_args()

    if not shutil.which("vitaly"):
        sys.exit("未找到 vitaly：brew install bskaplou/tap/vitaly")
    src = build.load_source()

    r = sh("vitaly", "devices")
    devices = [m.groupdict() for m in DEV_RE.finditer(r.stdout or "")]
    if args.list:
        if not devices:
            print("未检测到 VIA/Vial 兼容键盘")
        for d in devices:
            matched = [k for k, cfg in src["keyboards"].items()
                       if cfg["product_name"] and cfg["product_name"].lower() in d["name"].lower()]
            print('%s (id %s)%s' % (d["name"], d["id"], "  ← 匹配 " + ",".join(matched) if matched else ""))
        for k, cfg in src["keyboards"].items():
            if not cfg["product_name"]:
                print("提示：[keyboards.%s].product_name 未配置，无法匹配" % k)
        return
    if not devices:
        sys.exit("未检测到 VIA/Vial 兼容键盘（确认键盘已连接；--list 可查看）")

    plan = []
    for kind, cfg in src["keyboards"].items():
        pn = cfg["product_name"]
        if not pn:
            print("跳过 %s：[keyboards.%s].product_name 未配置（--list 查看设备名）" % (kind, kind))
            continue
        for d in devices:
            if pn.lower() in d["name"].lower():
                plan.append((kind, cfg, d))
    if not plan:
        names = ", ".join('%s (id %s)' % (d["name"], d["id"]) for d in devices)
        sys.exit("已连接设备 %s 均未匹配 product_name；用 --list 检查后更新 keymap.toml" % names)

    for kind, cfg, d in plan:
        vil = build.ROOT / cfg["vil"]
        data = json.loads(vil.read_text(encoding="utf-8"))
        diffs = build.compare_vil(data, kind, src)
        if diffs and not args.force:
            sys.exit("%s 的 %s 与 keymap.toml 有 %d 处差异：先运行 build.py --write（或 --force 强制加载）"
                     % (d["name"], vil.name, len(diffs)))

    print("将加载：")
    for kind, cfg, d in plan:
        print("  %-8s %-20s (id %s) ← %s" % (kind, d["name"], d["id"], cfg["vil"]))
    if not args.yes:
        if input("继续？[y/N] ").strip().lower() not in ("y", "yes"):
            sys.exit("已取消")

    failed = False
    for kind, cfg, d in plan:
        vil = build.ROOT / cfg["vil"]
        r = sh("vitaly", "-i", d["id"], "load", "-f", str(vil))
        err_lines = [l.strip() for l in ((r.stdout or "") + "\n" + (r.stderr or "")).splitlines()
                     if l.strip().lower().startswith("error")]
        vitaly_err = err_lines[0] if err_lines else None
        ok = r.returncode == 0 and not vitaly_err
        print("%-8s load: %s" % (kind, "OK" if ok else "失败"))
        if vitaly_err:
            print("        " + vitaly_err)
            if "locked" in vitaly_err.lower():
                print("        键盘启用了 Vial 安全锁：先解锁再加载——")
                print("          vitaly -i %s lock -u   （随后在键盘上输入解锁口令）" % d["id"])
        if r.returncode != 0 or not ok:
            print_out(r)
            failed = True
            continue
        if args.verify:
            if not verify(d["id"], kind, src):
                failed = True
    if failed:
        sys.exit("存在失败项，请检查输出")
    print("完成：%d 块键盘已加载" % len(plan))


if __name__ == "__main__":
    main()
