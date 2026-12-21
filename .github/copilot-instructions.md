# Copilot 工作规矩（melos-app）

本文件管怎么写码，DESIGN.md 管长什么样。两者冲突时，以 DESIGN.md 的视觉要求为准，写法仍按本文件。

## 总则
- 公开仓库：提交前自查，绝不写入真实个人数据，包括真实姓名、学号、账号、真实课表、真实邮箱、密钥。
- 示例数据一律虚构，并在注释或文案里注明是示例。
- 提交信息一律用中文，写清做了什么。

## 技术栈
- Flutter Material 3 原生组件，依赖版本用 pub.dev 现行最新稳定版。
- 动手写界面代码前，先查 Flutter 官方文档确认组件名、参数和用法，不要凭记忆编造 API。
- 控件只用 Flutter Material 3 原生组件，如 AppBar、Card、NavigationBar、Chip、Badge、ListTile、SegmentedButton，不许引入第三方 UI 套件。
- 不许手写原生组件已有同类控件，如自绘按钮、列表行、导航栏。

## 门户 WebView 架构（第 10 轮定版，不许回退）
- 全 app 只有一个常驻 InAppWebView（PortalWebViewPage 宿主页挂根覆盖层，进程期不销毁；停靠=1280×800 移出屏幕 + IgnorePointer）。禁止再按页面/按任务新建 WebView，禁止 headless（Windows 上 headless 不能转可见），禁止 0×0 与用 Offstage 包 WebView 本体。
- 所有门户交互经 PortalSessionController 串行成 PortalSessionRequest；后台任务另经 BackgroundTaskScheduler 单槽。可见功能页=前台独占，先协作式抢占在跑的抓取（token.cancel，不许 stopLoading 硬中断）。
- 登录判定以会话指标（残り約N分/ログアウト）优先于登录表单：壳页已登录时表单与指标同页共存，见表单不等于未登录，禁止无条件提交凭据。
- 用户手动操作最高优先级（第 11 轮定版）：可见浏览请求活动时，页面状态机禁止静默提交凭据（判定走 portal_auth.dart 的 silentLoginSuppressedForVisibleBrowsing，原生登录表单提交流程除外）；后台/待命路径的 login 报告须先过 800ms 防抖（状态翻转即按瞬时误报丢弃）才许提交。门户页内导航一律放行：http/https 之外，页面自身的 javascript: 动作与 about:blank 帧导航也不许拦，shouldOverrideUrlLoading 只看 URL、不许引用忙碌/抓取状态。深链/抓取/导出的每一步之间必须查请求取代/取消（_requestSuperseded），取消后禁止任何页内副作用（点菜单/切学期/注入脚本）与收尾导航。宿主页可见性只能由活动请求派生（_portalVisible getter），不许再存并行 bool；栏目加载等待（loadSection）必须按导航代次 + 落点 tabId 校验才许完成，主帧加载错误时立即解开等待，不许被无关加载误完成、也不许空等满超时。
- 导航走门户外壳内原生菜单点击（日文栏目名/子目标名精确匹配），不拼深链 URL；loadUrl 只作菜单点不到时的栏目地址兜底。
- 原生通知功能已删除（2026-12-16 裴哥拍板），不许恢复原生通知页/抓取/解析器；门户原「新着掲示」只作普通只读功能。

## 界面与数据
- 默认日文界面；三语文案集中放在示例文案表里切换，不要把文案散落在各页硬编码。
- 课程名、时限、教室、老师分行展示，绝不挤在一行。
- 颜色、圆角、边距只走 DESIGN.md 与 ColorScheme，不许写死 DESIGN.md 之外的颜色值。
- 未接真实数据前，所有页面只用虚构示例数据，并注明开发中。

## 质量
- 改完跑 flutter analyze，通过才提交；修不好要如实记录原因。
- 保持改动最小：不要顺手重构无关文件，不要升级无关依赖。
