# vial/ — 键盘键位映射管理

管理 **silakka** / **w-corne** / **sharp34** 三块键盘的 Vial 布局文件。三块键盘共用同一套 34 键布局（左 15 + 右 15 + 拇指 4），但矩阵结构不同。自 2026-10-07 起，共享布局以 **`keymap.toml` 为单一事实源**：改 TOML → `build.py --write` 生成三份 `.vil` → `flash.py` 经 [vitaly](https://github.com/bskaplou/vitaly) 无头加载到键盘，全程无需 Vial GUI。

## 当前布局文件

每块键盘在 `outputs/` 只保留一个当前使用的 `.vil`（无后缀命名），历史版本全部在本地 `archive/`。

| 文件 | 键盘 | 状态 |
|---|---|---|
| `keymap.toml` | 三键盘共享 | **单一事实源**（由 `build.py` 消费） |
| `outputs/sharp34.vil` | sharp34 | 由 keymap.toml 生成 |
| `outputs/w-corne.vil` | w-corne | 由 keymap.toml 生成 |
| `outputs/silakka.vil` | silakka | 由 keymap.toml 生成 |
| `archive/` | — | 历史版本、备份与实验版，只存不改（**仅本地，不入库**；`plans/`、`reference/`、`record.md` 已移除——历史内容均可从 GitHub 远端 `happy-riosky/vial` 找回） |

2026-10-04 变更：三键盘统一新增 **L5 媒体/F 合并层**、清空 **L6/L7**（原游戏层），详见「层结构」。

## 归档约定

- 新版本取代旧版后，旧版 `.vil` 移入 `archive/`
- 时间戳备份（`.bak.vil`，`build.py --write` 自动生成到本地 `archive/`）与实验/派生版本同样归档
- 归档前若与 archive 内已有文件内容完全相同，直接删除即可
- 2026-10-24 起（纳入 dotfiles 时）：`archive/`、`plans/`、`reference/`、`record.md` 不入仓库（忽略规则在仓库根 `.gitignore`）；`build.py --write` 的自动备份仍会生成到本地 `archive/`，键位变更记录改写 `docs/progress.md`

## 键盘矩阵

| 键盘 | 矩阵（每层） | 说明 |
|---|---|---|
| silakka | 10 行 × 6 列 | 上下两半堆叠（行 0-4 左半 / 5-9 右半），右半列序在文件中为镜像存储 |
| w-corne | 4 行 × 12 列 | 标准 corne |
| sharp34 | 4 行 × 11 列 | 44 个矩阵位中仅 34 键可触发：第 0/2 行（Q、Z 行）空位在最右列 10，第 1 行（A 行）空位在列 1，第 3 行仅列 3/5/7/8 存在拇指，其余为 KC_NO / -1 |

## 层结构（三键盘共用）

| 层 | 用途 | 触发方式 |
|---|---|---|
| 0 | base：字母（F/J 为 home-row Ctrl：`LCTL_T`/`RCTL_T`）+ 拇指 LT1-4 | — |
| 1 | 符号 + 右手数字小键盘 | 按住左拇指 TAB（LT1） |
| 2 | 导航 | 按住左拇指 SPACE（LT2） |
| 3 | 上档符号 + 右手单侧修饰 | 按住右拇指 BSPACE（LT3） |
| 4 | 鼠标 | 按住右拇指 ENTER（LT4） |
| 5 | 媒体（左手）+ F 键（右手） | combo：左拇指 TAB+SPACE 同按 或 右拇指 BSPACE+ENTER 同按 → MO(5) |
| 6+ | 空层闲置（原 L6/L7 游戏层 2026-10-04 清空；sharp34 的 L8-L11 亦为空） | — |

### L5 布局

```
 左手 · 媒体                      右手 · F（对齐 L1 数字布局）
 Q  W    E     R    T      Y  U  I  O  P
 ·  PLAY PREV  NEXT ·      ·  F7 F8 F9 ·      Y/H/N 列（数字层空列）
 A  S    D     F    G      ·  F4 F5 F6 ·      从下往上 = F10/F11/F12
 ·  MUTE VOL-  VOL+ ·      ·  F1 F2 F3 ·
 Z  X    C     V    B
 ·  ·    BRI-  BRI+ ·      其余键（含拇指）= KC_NO
```

### Combo（Vial 动态 combo，三键盘同步）

| 触发 | 动作 |
|---|---|
| F + J | CapsLock |
| S + D | Esc |
| J + K | OSM(RShift) |
| D + F | OSM(LShift) |
| 左拇指 TAB+SPACE 同按 | MO(5)（右手按 F 键） |
| 右拇指 BSPACE+ENTER 同按 | MO(5)（左手按媒体键） |

注：combo 触发键写的是 keymap 完整键值——拇指 combo 为 `LT1(KC_TAB)` 等 tap-hold 键；2026-10-07 起 F/J 为 home-row Ctrl（`LCTL_T(KC_F)` / `RCTL_T(KC_J)`），F+J / D+F / J+K 三个 combo 的触发键已随之更新。两键须在 COMBO_TERM（当前 50ms）内同按。

## 日常流程（推荐：keymap.toml → .vil → 键盘）

```bash
# 0) 一次性环境准备
brew install bskaplou/tap/vitaly        # Vial/VIA 命令行工具（headless 加载）

# 1) 编辑 keymap.toml（共享 34 键 × 全部层 + combo/tap_dance/macro/key_override）

# 2) 校验差异（缺省 dry-run，不写入）
python3.14 build.py

# 2b) 随时查看共享布局（无需键盘）
python3.14 explore.py                     # 交互浏览：h/l 翻层、j/k 行走（行高亮+整行详情）、
                                          #   0-7 跳层、Tab 切 Combo/TapDance/Macro、? 帮助
python3.14 explore.py --print [层号]       # 静态渲染一次（如 --print 1,3；缺省全部层）

# 3) 写入三份 .vil（archive/ 自动时间戳备份 + 写后校验必须 0 差异）
python3.14 build.py --write             # 可加 --kb silakka 只处理某块

# 4) 无头加载到已连接的键盘（自动按 product_name 匹配，加载后回读校验）
python3.14 flash.py                     # --list 看设备；--yes 跳过确认；--no-verify 跳过回读

# 4b) silakka54 启用了 Vial 安全锁：重连后处于锁定态，load 会被拒绝，先解锁再 flash
vitaly -i <id> lock -u                  # 阻塞等待，随后直接在键盘上输入解锁口令（id 用 vitaly devices 查）
```

### keymap.toml 结构

- **坐标**：规范坐标（= w-corne 矩阵）。`rows` 每行为左 5 键 + 右 5 键；`thumbs` 顺序 L1/L2/R1/R2（base 层 TAB / SPACE / BSPACE / ENTER 位）。键值即 Vial 记法（`KC_Q`、`LT1(KC_TAB)`、`MO(5)`、`KC_NO`…）
- **层**：`[[layer]]` 按 `index` 连续编号；写入时只改 TOML 已定义的层（sharp34 的 L8-L11 不受影响），层数超出目标 `.vil` 会报错
- **配置段**：`combo`（`keys` 1-4 个触发键，自动补 `KC_NO`）、`tap_dance` / `macro`（按 `index` 槽位写入）、`key_override`。TOML 未包含的段不被接管、保持各 `.vil` 原样；段内条目少于固件槽位时自动补空槽（保留各 `.vil` 原有槽位数）
- **`[keyboards.<名>]`**：`vil` 文件名 + `product_name`（`flash.py` 用它匹配 `vitaly devices` 的产品名，子串匹配不区分大小写）
- **不进入 TOML（各键盘私有）**：外侧列与多余拇指位、`KC_NO`/`-1` 空位、`settings`、`uid`、`encoder_layout` 等；这些仍用 Vial GUI 或直接改 `.vil`

### 陷阱与注意

- `build.py` / `flash.py` 需要 Python 3.11+（tomllib）；脚本会用 `python3.14` 自动重启（PATH 里的 `python3` 是 3.9）
- **勿用 `LCG`/`RCG` 等较新的 QMK 别名**：vitaly 不识别（把 `LCG(KC_J)` 误当宏名报 "can't find macro LCG"）且 exit code 仍为 0。双修饰一律写嵌套形式（`LCTL(LGUI(KC_J))`）；flash.py 会扫描输出中的 Error 行拦截此类失败
- vitaly `load` 会连同 settings/编码器一起按 .vil 恢复（"Settings restored"）；各 `.vil` 内的 settings 本就是该键盘自己的值，无串扰。校验比较已做记法归一化（`KC_SCOLON`↔`KC_SEMICOLON`、`LT1(..)`↔`LT(1,..)`、`SGUI`↔`LSG`、双修饰十六进制 `0x90d` 等）
- **silakka54 的 Vial 安全锁**：固件启用了 security lock，重连/上电后为锁定态，`vitaly load` 报 `Keyboard is locked` 且 exit 0（flash.py 会拦截并提示）。解锁：`vitaly -i <id> lock -u` 阻塞等待时**在键盘上**输入口令（即当初 Vial GUI Security 设置的那串），或经 Vial GUI 解锁；不想每次解锁可在 Vial GUI 关闭该功能。锁定期间键盘仍保持旧布局（写入被静默忽略，靠回读校验发现）
- 在 Vial GUI 里直改键盘后，键盘与 keymap.toml 会漂移：`flash.py` 加载前会做 .vil ↔ TOML 一致性检查拦截；`vitaly -i <id> save -f x.vil` 导回后，用 `build.py init --from <导出.vil>` 从该文件重引导 keymap.toml（`[keyboards]` 段需核对 product_name），或按 `build.py` 的 dry-run 差异手工改回 TOML

## 同步范围

适用于 `build.py`（keymap.toml ↔ .vil；历史上有 `sync-vil.py` 做 .vil ↔ .vil 两两同步，2026-10-24 随 TOML 工作流稳固而移除，需要时可从 GitHub vial 远端找回）：

**会同步：**
- 34 共享键 × N 层的键位。位置映射以 w-corne 坐标为规范坐标：
  - 左手字母区（3 行 × 5 列，规范坐标 `(r, 1..5)`）：w-corne 同坐标；silakka `(r+1, c)`；sharp34 第 0/2 行（Q、Z 行）`(r, c-1)`、第 1 行（A 行）`c=1 → (r,0)`、`c=2..5` 同坐标
  - 右手字母区（3 行 × 5 列，规范坐标 `(r, 7..11)`）：w-corne 同坐标；silakka `(r+6, 12-c)`；sharp34 第 0/2 行 `(r, c-2)`、第 1 行 `(r, c-1)`
  - 拇指 L1/L2/R1/R2（base 层 TAB / SPACE / BSPACE / ENTER）：w-corne `(3,4)/(3,5)/(3,6)/(3,7)`；silakka `(4,4)/(4,5)/(9,5)/(9,4)`；sharp34 `(3,3)/(3,5)/(3,7)/(3,8)`
- 配置段：`combo`、`tap_dance`、`macro`、`key_override`。Vial 动态 combo 按 keycode 匹配、与物理位置无关，可直接跨键盘拷贝（前提：触发键在两块键盘的 base 层都存在）

**不会同步（各键盘私有）：**
- corne 外侧列与多余拇指位（音量/亮度等）、silakka 外侧列与多余拇指位、sharp34 的 KC_NO / -1 空位
- `encoder_layout`、`settings`、`uid`、`layout_options` 等板子级配置

## 位置命名

diff 输出中的位置以 w-corne 坐标（即规范坐标）为参考：`左r0c4` = 左手第 0 行第 4 列；`拇指L1/L2/R1/R2` = 左内/左外/右内/右外拇指键（对应 base 层的 TAB / SPACE / BSPACE / ENTER）。

## 已知差异

- 2026-10-07 起三块键盘与 keymap.toml 完全对齐（silakka 的 17 处历史差异已在引入 keymap.toml 时消除，改前备份 `archive/silakka.20261007-165939.bak.vil`）
- macro/combo 等槽位数以各 `.vil` 现有为准：`build.py` 写入时自动补空槽、不会增减槽位数量（当前三份 `.vil` 均为 combo/tap_dance/key_override 32 槽、macro 16 槽）
