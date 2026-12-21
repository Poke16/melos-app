# MELOS App 设计规范（DESIGN.md）

本文件管长什么样，.github/copilot-instructions.md 管怎么写码。写码的 AI 照着本文件生成界面，保证长相统一。

> 2026-12-12 改版：TDesign 已废弃。裴哥拍板，界面直接用 Flutter Material 3 原生组件，不再引入任何第三方 UI 套件。本文件以下所有官方配色均指 Material 3 的 ColorScheme 与 textTheme，不再是 TDesign。

## 1 视觉主题与氛围
- 清爽、克制、学生一眼看懂；信息密度低，一屏只讲一件事。
- 以内容为主，装饰为辅；不堆渐变、不堆阴影、不堆彩色标签。
- 所有示例数据都一眼看出是示例，不与真实数据混淆。

## 2 色板与角色
- 主色：#0052d9，只用于主按钮、选中态、关键链接。本色是 Material 3 配色的种子色（ColorScheme.fromSeed），整套配色由它生成。
- 页面底色：ColorScheme.surfaceContainerLow（浅灰）；内容卡片：surfaceContainerLowest（纯白）。
- 选中态：scheme.primary；未选中：onSurfaceVariant 灰。
- 有课格子：#ECF2FE；今天列空格：#E4EDFB；公告条：底 #FFF8E1、边 #F0D98C。
- 语义色：成功、警告、错误、信息四色用 Material 3 默认，不自造色值。
- 深色模式：沿用 ColorScheme.fromSeed 生成，不单独调色。

## 3 字体规则
- 系统字体；字号层级走 Material textTheme，不逐处自定字号。
- 课程名：titleMedium 加粗；教室+老师：bodySmall，次级灰（onSurfaceVariant）。
- 时限标签：Chip，中等字重。

## 4 组件样式
- 标题栏：AppBar，surfaceContainerLowest，elevation 0；左侧放校徽（32px，留白规范，不拉伸变形）。
- 卡片：Card，圆角 12，elevation 0，outlineVariant 细边框，margin 0。
- 底部导航：NavigationBar，图标+文字；选中态主色，未选中灰；指示器 primaryContainer。
- 时限标签：Chip，primaryContainer 底色。
- 未读数：Badge（导航栏与通知行）。
- 学期切换：SegmentedButton（前期/後期）。
- 列表行：ListTile；可点的行尾部带 chevron。
- 课表：Flutter Table（见第 10 节）。

## 5 布局原则
- 页面边距 16，卡片间距 12；间距只用 4/8/12/16/24 这套刻度。
- 卡片内边距 12；课程卡左侧一条 4px 主色竖条。
- 内容纵向排列，卡片之间层级分明；不要白底上再套白卡。

## 6 阴影与层级
- 卡片用 elevation 0 + 细边框，不用阴影，全站统一。
- 页面底色灰与卡片白形成层级；分隔线用 outlineVariant。

## 7 Do's and Don'ts
- Do：控件只用 Flutter Material 3 原生组件；颜色只走 ColorScheme 与本文件定值；课程名/时限/教室/老师分行展示。
- Don't：不许手写同类控件；不许写死本文件之外的颜色值；不许把课程名/教室/老师挤在一行；不许照抄原门户的橙色。

## 8 响应式
- 手机/平板/桌面同一套 ListView，自适应宽度。
- 课表窄屏：最小宽 560，横向滚动，不挤压格子。
- 触控目标不小于 48dp；文字溢出用省略号（课程名最多 2 行）。

## 9 给 AI 的提示速记
- 主色 #0052d9（seed）；页面边距 16；卡片间距 12；圆角 12；间距刻度 4/8/12/16/24；有课格子 #ECF2FE；触控目标不小于 48dp。

## 10 课表页版式（2026-12-12 定版）
- 列：月・火・水・木・金・土（六天，含周六）；行：1限–5限；左端时限列（数字+时间，居中，次级色）。
- 每个格子两行：课程名（中等字重，最多 2 行）+ 教室（小字灰色）。
- 表头：星期 + 当周日期数字；今天那列主色高亮（白字）。
- 有课格子：#ECF2FE 浅蓝底 + 圆角 8；空格：极浅灰；今天列的空格：#E4EDFB。
- 顶部：前期/後期切换（SegmentedButton）；骨架阶段只切换示例数据，不接真数据。
- 数据一律虚构（架空科目），绝不写入真实课程/教室信息。

## 11 校徽与启动页
- 校徽：名古屋経済大学公式シンボルマーク（官网 design-logo 页提供的 `2-NUE_mark_c_high.png`，1181×1181，透明底）。
- 图形与颜色一律不改；只做透明边距的居中裁切。
- 用途：AppBar leading（32px）、启动画面（web/index.html）、全套应用图标（Android/iOS/Web，flutter_launcher_icons 生成）。
- 本软件是学生自制的非官方应用，校徽版权归名古屋经济大学所有。
