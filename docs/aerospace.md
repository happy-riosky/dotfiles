# AeroSpace 运行时笔记

实际工作区、键位和窗口规则以
`platforms/darwin/home/.config/aerospace/aerospace.toml` 为准；基础操作见官方
[Guide](https://nikitabobko.github.io/AeroSpace/guide) 与
[Commands](https://nikitabobko.github.io/AeroSpace/commands)。

## 窗口检测与浮动守卫

`on-window-detected` 只在新窗口出现时触发，不会自动整理已有窗口。需要补跑时使用
`aerospace run-callback --for-every-window on-window-detected`，并先确认规则不会
产生不希望的归位或浮动效果。

方向焦点绑定上的浮动守卫只能让 AeroSpace 不执行动作，不能把该按键转发给应用；
需要应用接收同一组合键时，只能避免占用该绑定。

## 跨显示器归属

强制显示器分配是持久配置，手动移动工作区的显示器归属则只存在于运行期；重启
AeroSpace 后，后者会回到默认显示器。两种方式也会改变手动分配入口的可用性。
上游背景见
[#123](https://github.com/nikitabobko/AeroSpace/issues/123)。

接入显示器时出现的顺延编号临时工作区是 AeroSpace 的过渡行为，不是本仓库配置
生成的持久工作区。它为空且不可见时会消失；相关讨论见
[#222](https://github.com/nikitabobko/AeroSpace/issues/222) 与
[#675](https://github.com/nikitabobko/AeroSpace/issues/675)。
