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
| `alt-h/j/k/l` | 按方向移动焦点（vim 风格，wrap-around）；聚焦浮动窗口时无效（见二） |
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
折叠成 30px（`accordion-padding`，改配置调宽窄）标题条，可点击切换；
`v_accordion` 用 `alt-j/k`、`h_accordion` 用 `alt-h/l` 沿折叠条线性切换。
注意 `resize` 与 `balance-sizes` 在 accordion 中无效——没有可调的分割比例
（上游 [#734](https://github.com/nikitabobko/AeroSpace/issues/734)）。
窗口太多 tiles 每格太小时当"标签页"用，`alt-slash` 退回。

### 工作区

| 键 | 作用 |
|---|---|
| `alt-<字母>` | 切换工作区 |
| `alt-shift-<同键>` | 把当前窗口移到该工作区，焦点跟随 |
| `alt-up` / `alt-down` | 只在聚焦屏的非空工作区间循环 |
| `alt-shift-down` | 当前窗口送进本屏下一个**空**工作区 |
| `alt-tab` | 来回切换上一个工作区（`workspace-back-and-forth`） |
| `alt-shift-up` | 打开 AeroSpace 托盘菜单（osascript 模拟点击） |

工作区集合：仅字母（数字工作区已删，见下节），全部 persistent（空了也在）。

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

- **工作区集合**：仅字母——数字 1–9 已删（应用归位全用字母工作区）；又删了
  G/N/P（`alt-shift-n/p` 改派显示器移动，见下）与 T/I（让给 Bob `alt-t` /
  Maccy `alt-i` 全局热键）；缺席字母及原因写在 `persistent-workspaces` 上方
  注释：F 留给 fullscreen/floating，H/J/K/L 与 `alt-hjkl` 焦点键冲突，
  T/I 让给 Bob/Maccy。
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
- **`workspace-to-monitor-force-assignment`（仅 W/X/Y/Z）**：`['redmi', 'main']`
  回退数组——双外接时钉在 Redmi，Redmi 不在时回落 main。代价：这四个工作区
  `alt-shift-tab` 失效；其余工作区不 force，走手动流。
- 其他：`gaps = 0`、`focus-follows-mouse` 关、`qwerty` 映射、
  `on-focused-monitor-changed` 鼠标跟随到聚焦屏中心。
- **`alt-h/j/k/l` 浮动守卫**：绑定加了前缀
  `test-not "%{window-layout}" = floating &&`，聚焦浮动窗口时方向键变 no-op
  （焦点不乱跳）。按键仍被 AeroSpace 全局热键吃掉，**不会转发给应用**（无
  pass-through 机制）；想让应用收到 opt-hjkl 只能不绑这几个键。

- **`on-window-detected` 规则**：两类。① 浮动——Bob/Maccy/Finder/系统设置
  新窗口自动 `layout floating`；② 归位——Claude→A、Chrome→C、kitty→D、
  Edge→E、网易云→M、Obsidian→O；飞书→W、微信/QQ→Q（这三类叠加浮动）。
  全部 bundle id 匹配，不加 `--focus-follows-window` 不抢焦点。规则只在
  窗口新开时触发一次，之后窗口可自由移动；对存量窗口用
  `aerospace run-callback --for-every-window on-window-detected` 批量补跑。

## 三、跨显示器工作流

适用：合盖 + 双外接（Mi `main` + Redmi），或单独使用 MacBook。

### 心智模型

- 所有显示器**共享一个工作区池**；每个工作区固定属于某块显示器。
- 未分配时**一律挂在 `main`**（系统设置 "Use as Main Display" 的那块）。
- 每块屏同一时刻只显示一个工作区；一个工作区不能同时出现在两块屏。
- `alt-<ws>` 切换 = 把工作区放到**它所属的屏**上显示并聚焦。默认全挂
  main，所以切换后工作区总出现在主屏——预期行为，不是 bug。

### 标准流程

**W/X/Y/Z 自动**：force-assignment 已把这四个钉在 Redmi（不在时回落内置
屏/Mi），插上即自动跟过去，无需任何操作；飞书（→W）也因此自动落在 Redmi。

**其余工作区（手动，可选）**：想摆更多工作区上 Redmi，如把 E 摆过去：
`alt-e` → `alt-shift-tab`，幽灵工作区随即自动消失（见下）。

**日常**：`alt-w/x/y/z` 去 Redmi，`alt-a/c/d/e` 回 Mi；单窗口跨屏
`alt-shift-n/p`。

**拔显示器**：原屏工作区自动迁到剩余显示器，窗口不丢（W/X/Y/Z 因回退
数组自动回落 main，重插再自动回去）。

**单独用 MacBook**：无需操作，所有工作区都在内置屏。

### Phantom workspace（幽灵工作区，by design）

显示器接入时 AeroSpace 无法替你决定挪哪个已有工作区过去，于是自动创建一个
顺延编号的临时工作区（如 10/11）。**空且不可见时自动消失**。
见 [#222](https://github.com/nikitabobko/AeroSpace/issues/222)、
[#675](https://github.com/nikitabobko/AeroSpace/issues/675)。

它没有键位，切过去：`aerospace workspace <名字>`，或 `alt-shift-n` 甩窗口
过去（焦点跟随）。让它消失：窗口挪走 + 切走。

### 已知限制与替代

- **手动流分配不落盘**：`alt-shift-tab` 的归属只在运行期有效，AeroSpace
  重启后回 main，需重摆一次（官方已知空白
  [#123](https://github.com/nikitabobko/AeroSpace/issues/123)）。W/X/Y/Z
  已用 force-assignment 免除此问题；其余工作区如也想要，照抄回退数组
  写法即可，代价同上（`alt-shift-tab` 失效）。

## 四、CLI 速查

```bash
aerospace list-monitors --format '%{monitor-id} %{monitor-name}'
aerospace list-workspaces --monitor all --visible                       # 每屏显示什么
aerospace list-workspaces --all --format '%{monitor-id} %{workspace}'   # 工作区归属
aerospace list-windows --all --format '%{app-name} %{window-layout}'    # window-layout=floating 可筛浮动
aerospace list-windows --all --format '%{app-name} %{window-is-fullscreen}'  # 筛 fullscreen
aerospace workspace <名> | reload-config | balance-sizes
aerospace trigger-binding --mode main <键名>    # 如 alt-shift-up
```

托盘菜单栏记号（格式：各屏可见工作区按显示器编号排列，`│` 分隔）：
`*X` = 聚焦工作区；`[X]` = 该工作区内有 fullscreen 窗口；浮动窗口无记号
（均为内建行为，无格式配置项）。
