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
                  jump=False, hint_position="left", locale="en_US.UTF-8"):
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
            tmux("set", "-g", "@fingers-pattern-test", pattern)
            tmux("set", "-g", "@fingers-use-system-clipboard", "0")
            tmux("set", "-g", "@fingers-hint-position", hint_position)
            pane, tty, pid = tmux("display-message", "-p", "#{pane_id} #{pane_tty} #{pid}").split()
            env["TMUX"] = f"{socket},{pid},0"
            fingers_env = {**env, "LC_ALL": locale}
            subprocess.run([binary, "load-config"], env=fingers_env, check=True)
            with open(tty, "w", encoding="utf-8") as pane_tty:
                pane_tty.write("\r\n".join(rows))
            wait_for(lambda: expected in tmux("capture-pane", "-pJ"))
            process = subprocess.Popen(
                [binary, "start", pane, "--patterns", "test", "--main-action", ":copy:"]
                + (["--mode", "jump"] if jump else []), env=fingers_env
            )

            def capture_overlay():
                assert process.poll() is None, (process.returncode, list(Path(tmp).rglob("*")))
                if not any(Path(tmp).rglob("fingers.sock")):
                    return None
                return tmux("capture-pane", "-p").splitlines()

            overlay = wait_for(capture_overlay)
            hint_row, hint_column = hint_at
            hint = overlay[hint_row][hint_column]
            overlay[hint_row] = overlay[hint_row][:hint_column] + "?" + overlay[hint_row][hint_column + 1:]
            assert overlay == rendered, overlay
            subprocess.run([binary, "send-input", f"hint:{hint}:main"], env=fingers_env, check=True)
            assert process.wait(timeout=5) == 0
            assert tmux("show-buffer") == expected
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
    print("tmux-fingers overlay and selection checks passed")
