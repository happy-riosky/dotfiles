# Karabiner Miryoku（内置键盘，对齐 keymap.toml）

把 **`manual/keyboards/vial/keymap.toml`**（三块 Vial 键盘共享布局的单一事实源）中的 34 键
层方案移植为 Karabiner-Elements complex modifications：零 UI 操作、仅内置键盘
生效、随时秒级回退。

## 文件

| 文件 | 作用 |
|---|---|
| `manual/keyboards/vial/keymap.toml` | 键位单一事实源（vial 侧管理；gen.py 只读） |
| `gen.py` | 生成器：keymap.toml → Karabiner asset（需 Python 3.11+，自动以 python3.14 重启） |
| `rules.sh` | 启停开关（jq 注入/移出 karabiner.json，热重载 ~1s） |
| `~/.config/karabiner/assets/…/miryoku.json` | 生成物（勿手改，重新生成即可） |

（2026-10-24 起源档 `miryoku-refactor.vil` 移除：keymap.toml 取代其地位，
历史版本可从 git 找回。）

## 触发键（拇指层直译；纯层键，不发射修饰键）

| hold | 层 | tap |
|---|---|---|
| `⌘L` | L1 数字/符号 | `⇥` |
| `␣` | L2 导航 | `␣` |
| `⌘R` | L3 上档符号 | `⌫` |
| `⌥R` | L4 鼠标 | `⏎` |

⌘ 只能经层获得：L2 `A`（sticky ⌘）、L3 `;`（sticky ⌘），及层内现成快捷键
（L2 `Z/X/C/V` = ⌘Z/X/C/V，L3 `␣` = ⌘␣，L4 `Z` = ⌘⇧␣）。

## 层速查（= keymap.toml，除「有意差异」外逐键一致）

- **L1（⌘L）**：`U I O / J K L / M , .` = 789/456/123（numpad 方位）；
  `E R` = `( )`，`D F` = `[ ]`，`C V` = `{ }`；`Q` = ⌃Q；`T` = ⌥T；
  `I` = ⌥I；`P` = ⌘⇧P；层内 `⌘R/⌥R` 键 = `0` / `.`
- **L2（␣）**：`H J K L ;` = `←↓↑→ ⌥⌫`；`Y U I O P` = `⌘← ⌘↓ ⌘↑ ⌘→ ⌦`；
  `N M , . /` = `Home PgDn PgUp End ⌥⌦`；`Q` = ⌘⇥；`E/R` = `⌃⇧⇥/⌃⇥`；
  `W/T` = `⌃←/⌃→`（macOS Space 桌面切换，2026-10-24 起 keymap.toml
  统一，四端一致）；
  `Z X C V` = ⌘Z/X/C/V；`A S D F` = ⌘⌥⇧⌃（点按 sticky 单发 / 按住=普通修饰且层内键继承——如 `␣+s 按住+j` = `⌥↓`、双修饰按住可叠加）；
  层内 `⌘R/⌥R` 键 = `⌃␣ / ⇧⏎`
  - **kitty 前台特例**：`E/R` → `⌃⌥p / ⌃⌥n`（tmux 上/下一 window，见
    `.tmux.conf` 的 `bind -n C-M-p/C-M-n`；合成事件不二次处理，需
    `APP_OVERRIDES` 显式补链，见踩坑 2）
- **L3（⌘R）**：左半 = `` ` ~ ' " : ! @ # $ % ^ & *``；
  右半 = `- = \ | _ + < > ?`；`J K L ;` = 右`⌃⇧⌥⌘`（点按 sticky 单发 / 按住=普通修饰）；
  层内 `⌘L` 键 = `⇥`、`␣` 键 = `⌘␣`
- **L4（⌥R）**：完整鼠标层——`E S D F` = 鼠标 `↑←↓→` 移动；
  `Y C` = 滚上、`V N` = 滚下、`X B` = 滚左/右；`M` = 左键、`/` = 右键；
  `T/G` = `⌃↑/⌃↓`，`, .` = `⌃←/⌃→`；`H J K L` = 方向键；
  `U I O` = `⌃⌘J/K/L`；`Q` = ⌃1，`R` = ⌃;；`A ;` = MEH `M/H`；`Z` = ⌘⇧␣；
  层内 `⌘L/␣` 键 = `⇥/␣`
- **combos**：`S+D` = Esc，`F+J` = CapsLock，`D+F` / `J+K` = ⇧（**瞬时
  按住式**：combo 按住即 shift、松开释放；keymap.toml 的 `OSM` 在 combo
  语境降级，见有意差异 7）

## 翻译规则（gen.py）

- `KC_NO` → 屏蔽（按下无输出）；`KC_TRNS` → passthrough（不生成规则）
- `OSM(MOD_X)` → 官方 sticky 键双模式（= QMK OSM tap/hold 语义）：
  `to: [mod]`（按住=普通修饰，真实按在 OS 层）+ `to_if_alone:
  [sticky toggle]`（点按=单发，下一键自动释放）；菜单栏有粘滞指示器；
  **鼠标点击不释放 sticky**，除非 Devices 启用鼠标。层键 `from` 均带
  `modifiers.optional:[any]`：修饰按住/闩锁时层映射照常命中且输出继承
  修饰（`␣+s+j` = `⌥↓` 而非 `⌥j`）。**combo action 里的 `OSM` 降级为
  瞬时按住式修饰键**（有意差异 7）；combos 的 `from.simultaneous` 同带
  `optional:[any]`（= QMK 非 mod-aware combo）
- `KC_MS_*` → `to.mouse_key`（移动速度 `MOUSE_MOVE=1536`）；`KC_WH_*` →
  `to.mouse_key` 滚轮（`MOUSE_WHEEL=32`；karabiner 记法：上=负值、左=正值）；
  `KC_BTN1/2` → `to.pointing_button`。常量在 gen.py 顶部，手感不适改后重新生成
- 媒体/音量/亮度（consumer key code）Karabiner **可以**合成，但 L5 整层
  **有意不复刻**（内置键盘顶排有实体媒体/F 键）
- 嵌套双修饰（`LCTL(LGUI(KC_J))`）原生解析为 `modifiers` 数组
- 全部规则限定 `device_if: is_built_in_keyboard`，外接键盘不受影响

## 与 keymap.toml 的有意差异

1. 触发键 `⌘L/␣/⌘R/⌥R` ≠ 物理拇指 TAB/SPACE/BSPC/ENTER（内置键盘无多余
   拇指位；修饰键不发射）
2. L5 媒体/F 层不复刻（实体键已有；gen.py `SKIP_LAYERS`）
3. （已关闭）L2 `W/T` = `⌃←/⌃→` 曾为内置专属 `BUILTIN_OVERRIDES`，
   2026-10-24 统一进 keymap.toml（四端一致；`BUILTIN_OVERRIDES` 机制
   保留为空备用）
4. karabiner.json 内置专属规则保留（非本 asset 生成）：`f/j` 按住 = ⌃
   （与 keymap.toml base 层 `LCTL_T(KC_F)/RCTL_T(KC_J)` 对齐）、CapsLock
   单按 Esc/按住 ⌃。（2026-10-24 曾有 `a/l` 按住 = ⌘ 的内置专属规则，
   同日移除——移除后内置 base 层与 keymap.toml 完全零差异，⌘ 仅经层获得，
   与 Vial 一致）
5. tap dance / macro / key_override / 各键盘外侧列私有键不移植
   （如 TD3 D-hold→L1 不在共享 34 键内）
6. （2026-10-24）kitty 补链从全量 `CHAIN_OVERRIDES` 收窄为 `APP_OVERRIDES`
   （仅 L2 `E/R`）：keymap.toml 把 E/R 改为 ⌃⇥ 系后，非 kitty 应用直接用
   原生 ⌃⇥/⌃⇧⇥；kitty/tmux 场景因**合成事件不二次处理**仍需补链
   `⌃⌥p/⌃⌥n`（物理 ⌃⇥ 的「kitty: ctrl+tab → ⌃⌥p/n」规则继续服务 Vial
   键盘与物理按键，两者互补）
7. （2026-10-24）combo action 内的 `OSM`（`D+F`/`J+K` 的单发 ⇧）降级为
   瞬时按住式：单发闩锁在 combo 误触（滚打 d+f/j+k）时污染后续键，
   代价过高；层内 OSM 保持 sticky 单发不变（Vial 侧 combo 仍为 OSM）

## 日常操作

```bash
manual/keyboards/karabiner-miryoku/rules.sh status    # 状态（0/6 或 6/6）
manual/keyboards/karabiner-miryoku/rules.sh disable   # 回退·轻（移出规则，热重载）
git restore platforms/darwin/home/.config/karabiner/karabiner.json  # 回退·硬（回到最近 commit）
# 回退·核（miryoku 之前的 14 条基线，2026-10-24 起 manifest 文件已删、经 git 历史取）：
#   git show 279b8f4:platforms/darwin/home/.config/karabiner/karabiner.json > ~/.config/karabiner/karabiner.json

# 官方校验生成物（曾抓出 spacebar/equal_sign 键名 bug，勿跳过）
/Library/Application\ Support/org.pqrs/Karabiner-Elements/bin/karabiner_cli \
  --lint-complex-modifications ~/.config/karabiner/assets/complex_modifications/miryoku.json

# 免按住测试某层（系统变量会持久，测完必须置 0）
karabiner_cli --set-variables '{"miryoku_l2":1}'   # 强开导航层
karabiner_cli --set-variables '{"miryoku_l2":0}'   # 恢复
```

## 同步新键位方案

```bash
# 1) 改 manual/keyboards/vial/keymap.toml（Vial 键盘侧另见 vial/README 的 build/flash 流程）
# 2) 重新生成 + lint + 刷新注入
python3.14 manual/keyboards/karabiner-miryoku/gen.py
# → 上节 lint → rules.sh disable && rules.sh enable
```

需要手改 `gen.py` 的情形：

- 内置专属覆盖变化（`BUILTIN_OVERRIDES`，如 L2 W/T）
- 前台应用补链变化（`APP_OVERRIDES`，如 L2 E/R 的 kitty/tmux 链）
- 新增/移除不复刻的层（`SKIP_LAYERS`）
- 新 keycode 记号（`KEYS`/`MODS`/`MOUSE_KEYS` 白名单补表；未知 token 直接
  报错，安全）
- 触发键或 tap 键变化（`TRIGGERS`）

## 踩坑

1. **键名**：Karabiner 用 `spacebar`/`equal_sign`（非 `space`/`equal`）；
   `jq` 校验不出，必须走 `--lint-complex-modifications`
2. **合成事件不二次处理**：层规则合成的 `to` 事件不会再经过 complex
   modifications。典型坑：L2 E/R 合成 ⌃⇥ 后，「kitty: ctrl+tab → ⌃⌥p/n」
   规则（服务物理键/Vial 键盘）接不住它 → kitty/tmux 里切不了 window。
   对策：`APP_OVERRIDES` 为层内键直接发目标应用的键（kitty 前台条件）
3. **karabiner.json 格式**：jq `--indent 4` 会归一化格式（diff 变大但语义
   不变）；大改后可做「减去 Miryoku 规则与基线语义 diff」校验
4. **combos 延迟**：同按检测给 `s d f j k` 五键带来 ~50ms 延迟
   （profile 级 `simultaneous_threshold_milliseconds` 可调）
5. **sticky_modifier**：单发生效于下一个**键盘**事件；鼠标点击不释放
   （需在 Devices 启用鼠标）；**无法顺序叠加**（第二个 sticky 键会顶掉
   第一个，官方 #3454 closed not planned）；生成器对 sticky 事件显式
   `repeat:false` 防按住抖动
6. **mouse_key 方向**：垂直滚动上=负值；水平滚动左=**正值**（与垂直不对称，
   官方文档如此）；速度/手感调 `MOUSE_MOVE`/`MOUSE_WHEEL` 常量
