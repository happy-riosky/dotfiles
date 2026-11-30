#!/usr/bin/env bash
# sisyphus.sh - prefix+C-s 弹窗入口：nvim 打开 Obsidian vault 根部的
# sisyphus.md；--direct 供 3.8+ floating pane 直跑，无参数保持嵌套会话。
# vault 不存在时静默退出（exit 0，弹窗一闪而过）。
# q 快退：实例级全局映射 :wqa（自动保存+退出→嵌套会话消亡→弹窗
# 关闭）；-c 逐次注入故仅此 nvim 实例生效——切 buffer 仍有效，其他 nvim
# 与共享配置零影响；仅 normal mode，insert 打字不受影响；代价是整个弹窗
# 实例内 q 不再录宏。C-d 保持原生半页滚动（不退出）。
set -euo pipefail

vault="$HOME/Documents/Obsidian/sisyphus"
note="$vault/sisyphus.md"
[ -f "$note" ] || exit 0

if [ "${1:-}" = "--direct" ]; then
  cd "$vault"
  exec nvim -c 'nnoremap q :wqa<CR>' "$note"
fi

exec tmux new-session -c "$vault" \
  nvim -c 'nnoremap q :wqa<CR>' "$note" \
  \; set status off \; set destroy-unattached on
