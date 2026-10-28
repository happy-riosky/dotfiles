#!/usr/bin/env bash
# yazi opener：在 macOS 默认浏览器中打开文件。Invoked from yazi.toml as:
# open-browser.sh <file>...
# 裸 `open <file>` 走文件类型关联（.html 常是编辑器）；这里经 NSWorkspace
# URLForApplicationToOpenURL("https:") 解析默认浏览器 bundle id，再
# open -b 打开（等价 AppleScript "tell application id … to open"，浏览器
# 以 file:// 文档事件接收）。
set -euo pipefail

bid="$(osascript -l JavaScript -e '
	ObjC.import("Foundation");
	ObjC.import("AppKit");
	const a = $.NSWorkspace.sharedWorkspace.URLForApplicationToOpenURL(
		$.NSURL.URLWithString("https:"));
	a.isNil() ? "" : $.NSBundle.bundleWithPath(a.path).bundleIdentifier.js
')"

if [ -z "$bid" ]; then
	echo "open-browser: cannot resolve default web browser" >&2
	exit 1
fi

exec open -b "$bid" "$@"
