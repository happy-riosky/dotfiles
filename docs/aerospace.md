# AeroSpace 使用指南

i3 风格的 macOS 平铺窗口管理器。配置维护在
`platforms/darwin/home/.config/aerospace/aerospace.toml`，由 `./install full`
链接到 `~/.config/aerospace/aerospace.toml`（`auto-reload-config = true`，
保存即生效）。安装与基础见 [macos.md](macos.md)，官方文档见
[Guide](https://nikitabobko.github.io/AeroSpace/guide) 与
[Commands](https://nikitabobko.github.io/AeroSpace/commands)。

注意 `start-at-login = false`：重启后需手动启动 AeroSpace。

## 一、基础使用

### 焦点与窗口

| 键 | 作用 |
|---|---|
| `alt-h/j/k/l` | 按方向移动焦点（vim 风格，wrap-around） |
| `alt-shift-h/j/k/l` | 按方向移动窗口位置 |
| `alt-minus` / `alt-equal` | 缩小 / 放大窗口（`resize smart ∓50`） |
| `alt-shift-equal` | **均分**当前工作区所有窗口尺寸（`balance-sizes`） |
| `alt-f` | fullscreen：当前窗口独占工作区、隐藏其他窗口，再按恢复 |
| `alt-shift-f` | 浮动/平铺切换；浮动窗口可拖动改大小（`ctrl-cmd`+拖任意部位移动） |

`fullscreen` 是 AeroSpace 自己的全屏（不建 Space、保留布局结构），单窗口
工作区里无感，为多窗口/浮动场景设计。

### 布局

| 键 | 作用 |
|---|---|
| `alt-slash` | tiles → horizontal → vertical 循环 |
| `alt-comma` | accordion → horizontal → vertical 循环 |

**accordion（手风琴）**：工作区窗口叠成一摞，只完整显示聚焦的那个，其余
折叠成 30px（`accordion-padding`）标题条，可点击切换；`alt-j/k` 沿折叠条
线性切换。窗口太多 tiles 每格太小时当"标签页"用，`alt-slash` 退回。

### 工作区

| 键 | 作用 |
|---|---|
| `alt-1..9`、`alt-<字母>` | 切换工作区 |
| `alt-shift-<同键>` | 把当前窗口移到该工作区，焦点跟随 |
| `alt-up` / `alt-down` | 只在聚焦屏的非空工作区间循环 |
| `alt-shift-down` | 当前窗口送进本屏下一个**空**工作区 |
| `alt-tab` | 来回切换上一个工作区（`workspace-back-and-forth`） |
| `alt-shift-up` | 打开 AeroSpace 托盘菜单（osascript 模拟点击） |

工作区集合：数字 1–9 + 字母 A–Z 中的一部分（见下节），全部
persistent（空了也在）。

### Service 模式

`alt-shift-;` 进入，执行后自动回 main：

| 键 | 作用 |
|---|---|
| `esc` | reload-config |
| `r` | flatten-workspace-tree：拆掉嵌套容器、重置整棵树（布局乱了推倒重摆） |
| `f` | 浮动/平铺切换（同 `alt-shift-f`） |
| `backspace` | 关闭当前工作区除焦点外的所有窗口 |
| `alt-shift-h/j/k/l` | join-with：把相邻窗口合并成一个容器 |

## 二、本仓库的自定义配置

相对上游默认模板（`/Applications/AeroSpace.app/Contents/Resources/default-config.toml`）
的差异：

- **工作区集合**：删了 G/N/P（`alt-shift-n/p` 改派显示器移动，见下）与
  T/I（让给 Bob `alt-t` / Maccy `alt-i` 全局热键）；有意缺席的字母及原因
  写在 `persistent-workspaces` 上方注释：F 留给 fullscreen/floating，
  H/J/K/L 与 `alt-hjkl` 焦点键冲突，T/I 让给 Bob/Maccy。
- **`alt-shift-n` / `alt-shift-p`** = `move-node-to-monitor`（上游默认无此
  绑定；原为 `ctrl-cmd-n/p`）：当前窗口移到下/上一块显示器。
- **`alt-shift-f` = floating、`alt-f` = fullscreen**：上游默认无 fullscreen
  绑定，此处互换并补齐。
- **`alt-shift-down`**：管道组合 `list-workspaces --empty | move-node-to-workspace
  --stdin next`。注意语法坑：`--empty` 不接受 `yes`，只写 `--empty` 即"仅空"，
  `--empty no` 才是反转。
- **`alt-shift-up`**：`exec-and-forget osascript` 点击托盘菜单。依赖
  **AeroSpace 本体的辅助功能权限**（系统设置 → 隐私与安全性 → 辅助功能），
  缺权限时静默失败。托盘菜单本身无内建格式配置（fullscreen 显示 `[]`、
  浮动无标记均为硬编码）。
- **无 `workspace-to-monitor-force-assignment`**：走官方手动流，理由与取舍
  见跨显示器章节。
- 其他：`gaps = 0`、`focus-follows-mouse` 关、`qwerty` 映射、
  `on-focused-monitor-changed` 鼠标跟随到聚焦屏中心。

窗口不进工作区/不自动分配：本配置无 `on-window-detected` 规则，新窗口落在
当前聚焦工作区；要按应用自动分配可自行添加
（app 名用 `aerospace list-windows --all` 核对）。

## 三、跨显示器工作流

适用：合盖 + 双外接（Mi `main` + Redmi），或单独使用 MacBook。

### 心智模型

- 所有显示器**共享一个工作区池**；每个工作区固定属于某块显示器。
- 未分配时**一律挂在 `main`**（系统设置 "Use as Main Display" 的那块）。
- 每块屏同一时刻只显示一个工作区；一个工作区不能同时出现在两块屏。
- `alt-<ws>` 切换 = 把工作区放到**它所属的屏**上显示并聚焦。默认全挂
  main，所以切换后工作区总出现在主屏——预期行为，不是 bug。

### 标准流程

**接上外接屏后（一次性）**：给新屏挪一个正式工作区，如把 8 摆上 Redmi：
`alt-8` → `alt-shift-tab`。新屏的幽灵工作区随即自动消失（见下）。

**日常**：`alt-8` 去 Redmi，`alt-1..5` 回 Mi；单窗口跨屏 `alt-shift-n/p`。

**拔显示器**：原屏工作区自动迁到剩余显示器，窗口不丢。

**单独用 MacBook**：无需操作，所有工作区都在内置屏。

### Phantom workspace（幽灵工作区，by design）

显示器接入时 AeroSpace 无法替你决定挪哪个已有工作区过去，于是自动创建一个
顺延编号的临时工作区（已有 1–9 就叫 10/11）。**空且不可见时自动消失**。
见 [#222](https://github.com/nikitabobko/AeroSpace/issues/222)、
[#675](https://github.com/nikitabobko/AeroSpace/issues/675)。

它没有键位，切过去：`aerospace workspace <名字>`，或 `alt-shift-n` 甩窗口
过去（焦点跟随）。让它消失：窗口挪走 + 切走。

### 已知限制与替代

- **分配不落盘**：`alt-shift-tab` 的归属只在运行期有效，AeroSpace 重启后
  全部回 main，需重摆一次（官方已知空白
  [#123](https://github.com/nikitabobko/AeroSpace/issues/123)）。
- 自动化替代是加回 force-assignment 用**回退数组**适配合盖/独用：

  ```toml
  [workspace-to-monitor-force-assignment]
  8 = ['redmi', 'main']   # Redmi 不在时回落 main
  ```

  代价：被 force 的工作区 `alt-shift-tab` 失效。

## 四、CLI 速查

```bash
aerospace list-monitors --format '%{monitor-id} %{monitor-name}'
aerospace list-workspaces --monitor all --visible                       # 每屏显示什么
aerospace list-workspaces --all --format '%{monitor-id} %{workspace}'   # 工作区归属
aerospace list-windows --all --format '%{app-name} %{window-layout}'    # window-layout=floating 可筛浮动
aerospace workspace <名> | reload-config | balance-sizes
aerospace trigger-binding --mode main <键名>    # 如 alt-shift-up
```
