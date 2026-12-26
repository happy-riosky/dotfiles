"""Exercise the hint overlay in an isolated tmux server: python3 tests/tmux-fingers.py BINARY."""

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time


def wait_for(check):
    deadline = time.monotonic() + 5
    while time.monotonic() < deadline:
        if result := check():
            return result
        time.sleep(0.02)
    raise AssertionError("timed out waiting for tmux-fingers")


def check_overlay(binary, width, rows, pattern, expected, rendered, hint_at=(-1, 0), *,
                  jump=False, hint_position="left", locale="en_US.UTF-8", patterns="test"):
    # macOS's default TMPDIR leaves too little room for the plugin's Unix socket.
    with tempfile.TemporaryDirectory(prefix="fingers-test-", dir="/tmp" if sys.platform == "darwin" else None) as tmp:
        socket = f"{tmp}/tmux"
        env = {**os.environ, "HOME": tmp, "LC_ALL": "en_US.UTF-8", "TERM": "xterm",
               "XDG_STATE_HOME": f"{tmp}/state"}
        env.pop("TMUX", None)
        Path(env["XDG_STATE_HOME"]).mkdir()

        def tmux(*args):
            return subprocess.check_output(
                ["tmux", "-S", socket, "-f", "/dev/null", *args], env=env, text=True
            )

        tmux("new-session", "-d", "-x", str(width), "-y", str(len(rendered)), "sleep 60")
        process = None
        try:
            tmux("set", "-g", "status", "off")
            if pattern is not None:
                tmux("set", "-g", "@fingers-pattern-test", pattern)
            tmux("set", "-g", "@fingers-use-system-clipboard", "0")
            tmux("set", "-g", "@fingers-hint-position", hint_position)
            pane, tty, pid = tmux("display-message", "-p", "#{pane_id} #{pane_tty} #{pid}").split()
            env["TMUX"] = f"{socket},{pid},0"
            fingers_env = {**env, "LC_ALL": locale}
            subprocess.run([binary, "load-config"], env=fingers_env, check=True)
            with open(tty, "w", encoding="utf-8") as pane_tty:
                pane_tty.write("\r\n".join(rows))
            wait_for(lambda: rows[-1] in tmux("capture-pane", "-pJ"))
            process = subprocess.Popen(
                [binary, "start", pane, "--main-action", ":copy:"]
                + (["--patterns", patterns] if patterns else [])
                + (["--mode", "jump"] if jump else []), env=fingers_env
            )

            def capture_overlay():
                assert process.poll() is None, (process.returncode, list(Path(tmp).rglob("*")))
                if not any(Path(tmp).rglob("fingers.sock")):
                    return None
                return tmux("capture-pane", "-p").splitlines()

            overlay = wait_for(capture_overlay)
            hint = overlay[hint_at[0]][hint_at[1]]
            assert len(overlay) == len(rendered), overlay
            for actual, wanted in zip(overlay, rendered):
                if "?" in wanted:
                    column = wanted.index("?")
                    assert actual[column].isascii() and actual[column].islower(), overlay
                    actual = actual[:column] + "?" + actual[column + 1:]
                assert actual == wanted, overlay
            subprocess.run([binary, "send-input", f"hint:{hint}:main"], env=fingers_env, check=True)
            assert process.wait(timeout=5) == 0
            copied = tmux("show-buffer")
            assert copied == expected, (copied, expected)
            if jump:
                assert tmux("display-message", "-p", "#{copy_cursor_x}").strip() == "4"
        finally:
            if process is not None and process.poll() is None:
                process.terminate()
                process.wait(timeout=5)
            tmux("kill-server")


if __name__ == "__main__":
    binary = str(Path(sys.argv[1]).resolve())
    chinese = ["中文汉字测试"] * 4
    check_overlay(binary, 12, chinese + ["target"], "target", "target", chinese + ["?arget"])
    check_overlay(binary, 12, ["中语abc界xyz"], "语", "语", ["中? abc界xyz"], hint_at=(0, 1))
    check_overlay(binary, 12, ["中语abc界xyz"], "语", "语", ["中 ?abc界xyz"], hint_at=(0, 2),
                  hint_position="right", locale="C")
    check_overlay(binary, 12, ["abcdefghijkl", "target"], "target", "target", ["abcdefghijkl", "?arget"])
    check_overlay(binary, 12, ["中\t字ab", "target"], "target", "target", ["中      字ab", "?arget"])
    check_overlay(binary, 12, ["中é e\u0301 😀abcd", "target"], "target", "target", ["中é e\u0301 😀abcd", "?arget"])
    check_overlay(binary, 12, ["中文汉字testtarget"], "testtarget", "testtarget",
                  ["中文汉字?est", "target"], hint_at=(0, 4))
    check_overlay(binary, 11, ["中文汉字测试", "target"], "target", "target",
                  ["中文汉字测", "试", "?arget"])
    check_overlay(binary, 12, ["中文target"], "target", "target", ["中文?arget"], hint_at=(0, 2), jump=True)
    check_overlay(binary, 36, ["https://example.com/releases/", "  stable.zip"], None,
                  "https://example.com/releases/stable.zip",
                  ["?ttps://example.com/releases/", "  stable.zip"], hint_at=(0, 0), patterns="url")
    check_overlay(binary, 36, ["/opt/tool/share/", "docs/readme.md"], None,
                  "/opt/tool/share/docs/readme.md",
                  ["?opt/tool/share/", "docs/readme.md"], hint_at=(0, 0), patterns="url,path")
    check_overlay(binary, 36, ["https://example.com/", "https://other.example/"], None,
                  "https://example.com/", ["?ttps://example.com/", "?ttps://other.example/"],
                  hint_at=(0, 0), patterns="url")
    check_overlay(binary, 36, ["/opt/tool/", "  /usr/share/docs"], None,
                  "/usr/share/docs", ["?opt/tool/", "  ?usr/share/docs"],
                  hint_at=(1, 2), patterns="path")
    check_overlay(binary, 36, ["/opt/", "  tool/share/", "  docs/readme.md"], None,
                  "/opt/tool/share/docs/readme.md", ["?opt/", "  tool/share/", "  docs/readme.md"],
                  hint_at=(0, 0), patterns="path")
    check_overlay(binary, 36, ["https://example.com/?page=2&", "sort=name"], None,
                  "https://example.com/?page=2&sort=name", ["?ttps://example.com/?page=2&", "sort=name"],
                  hint_at=(0, 0), patterns="url")
    check_overlay(binary, 20, ["https://example.com/releases/stable.zip"], None,
                  "https://example.com/releases/stable.zip", ["?ttps://example.com/", "releases/stable.zip"],
                  hint_at=(0, 0), patterns="url")
    check_overlay(binary, 36, ["/Users/me/very-long-file", "  name.png"],
                  r"(?<![/\w.\-@~$])[\w.\-@]+\.[pP][nN][gG](?![/\w.\-@])",
                  "/Users/me/very-long-filename.png", ["?Users/me/very-long-file", "  name.png"],
                  hint_at=(0, 0), patterns=None)
    check_overlay(binary, 21, ["/Users/me/project-dir", "ectory/file.txt"], None,
                  "/Users/me/project-directory/file.txt", ["?Users/me/project-dir", "ectory/file.txt"],
                  hint_at=(0, 0), patterns=None)
    check_overlay(binary, 21, ["/Users/me/project-dir", "  /etc/hosts"], None,
                  "/etc/hosts", ["?Users/me/project-dir", "  ?etc/hosts"],
                  hint_at=(1, 2), patterns=None)
    check_overlay(binary, 36, ["/Users/me/目录/文件", "  名.txt"], None,
                  "/Users/me/目录/文件名.txt", ["?Users/me/目录/文件", "  名.txt"],
                  hint_at=(0, 0), patterns=None)
    with tempfile.TemporaryDirectory(prefix="fingers-path-") as tmp:
        path = Path(tmp) / "opencode" / "swanlab-contact-redesign-mobile.png"
        path.parent.mkdir()
        path.touch()
        for suffix in ("-mobile.png", "/" + path.name):
            first = str(path).removesuffix(suffix)
            check_overlay(binary, len(str(path)) + 20, [first, suffix], None,
                          str(path), ["?" + first[1:], suffix], hint_at=(0, 0), patterns=None)
        head = Path(tmp) / "other"
        duplicate = head / str(path).lstrip("/")
        duplicate.parent.mkdir(parents=True)
        duplicate.touch()
        check_overlay(binary, len(str(path)) + 20, [str(head), str(path)], None, str(path),
                      ["?" + str(head)[1:], "?" + str(path)[1:]], patterns=None)
    print("tmux-fingers overlay and selection checks passed")
