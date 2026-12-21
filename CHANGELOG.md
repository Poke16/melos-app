# 更新日志

## 已知问题
- 原生「時間割」抓取不到数据（原生「お知らせ」已于第 10 轮按裴哥拍板整体删除，不再是问题面）：1.4.6 的 VM 真机实测中，内嵌门户页里真实数据完整，但原生列表两次读取后仍为空（断点定位与修复见第 6、7 轮条目）。第 6 轮（1.4.7）拆掉抓取链上的多级硬门闸并加了可观测状态；第 7 轮（1.4.8）按 Gemini 独立审查的处方把抓取换成页内注入提取（穿透同源帧、等内容就绪再提取）并把结果建模为四态（页面没抓到／目标表没命中／命中但解析 0 条／成功，带每帧诊断），原生页小字按四态直接显示断点在哪一段。1.4.8 真机复测（2026-12-16）仍为空且小字为 interrupted，并带回了第一份真实首页脱敏快照：第 8 轮（1.4.9）据此查实 interrupted 的成因（抓取寄生可见页路由、路由 pop 守护落账，见第 8 轮条目）并重做抓取时序——抓取改走专用后台会话、提取前先等 #main-frame 的 iframe 真正加载出目标内容、导出改为先加载功能页再快照。**1.4.9 仍未真机复测**；功能页（お知らせ/時間割）真实结构仍待新版导出回来后填充夹具、做解析器对真实 DOM 的最终核对。第 9 轮（1.4.10）已按 Gemini 对第 8 轮的复核把就绪等待、后台并发、提取字段与课表解析主干全部加固，并建成夹具驱动测试台（模拟提取→真解析器→四态裁决整链可在 flutter test 里跑，真机夹具 portal_timetable_real.json / portal_notices_real.json 缺失时自动跳过、到位后自动生效）——**1.4.10 同样未真机复测，抓取是否修好仍以真机数据为准，不提前宣称**。第 12 轮（1.4.13）已拿到真实门户 DOM 证据（无障碍树实测：子功能同名入口恒 2 个、主文档 title 带 [CampusSquare] 后缀、时段格疑似 td）并据此修深链/到达/形状判定与诊断上屏（见 1.4.13 条目），**仍未真机复测**；真机夹具仍待导出回传。另有一项待核对盲区（第 9 轮报告记账）：通知页可能默认只显示未读、课表可能默认周表示，等真实功能页快照回来后核对，属实再在后续轮次处理。
- Windows 端门户页显示过曝：机理已查明——Windows 插件经 Windows.Graphics.Capture 把 WebView2 画面抓成纹理再合成，HDR 桌面下抓到的是 FP16 scRGB 帧，朴素转 BGRA8 时约 40% 线性亮度以上会被直接截成纯白（同抓取栈的已知问题），且 HDR 截图本身也会过曝。1.4.5 起已应用候选修复：全应用共用一个 WebViewEnvironment 并经 additionalBrowserArguments 传 --force-color-profile=srgb（已在 flutter_inappwebview_windows 0.6.0 源码里核实该参数会被转发给 WebView2 环境）；用户数据目录不指定、沿用 WebView2 默认位置，既有 cookie/存储不换地方。**实机效果仍待验证**（需在真实 Windows 机器上复测确认过曝消除）；若无效，下一候选是升级 flutter_inappwebview 到 6.2.x 线（Windows 实现与 WebView2 SDK 大幅更新），同样须真机回归后发布。
- Windows 端门户会话跨功能页保持：1.4.5 的共享 WebViewEnvironment **真机复测未通过**——用户点每个功能仍撞登录墙。第 5 轮（1.4.6）查实根因：门户会话在无过期时间的会话 cookie 里（只存在于 WebView2 浏览器进程内存中），而 WebView2 在环境的最后一个 WebView 关闭时结束浏览器进程、会话 cookie 随之丢弃；本应用的 WebView 全部是一过性的（登录页成功即自关、后台会话完成即 dispose、功能页每次 push/pop 新建销毁），任意两页之间都存在「零 WebView」瞬间，会话就是在那时没的——共享环境只能共享磁盘上的 profile，延不了会话 cookie 的命。1.4.6 改为应用生命周期内常驻一个共享环境中的 headless WebView（会话保活器 PortalSessionKeeper），让浏览器进程与会话 cookie 跨页存活；共享环境创建成败也改为留日志（此前静默回退，真机无从判断环境到底建成没有）。**仍待真机复测确认**（登录一次后逐个功能页验证不再要求登录；若仍失败，下一嫌疑是门户侧会话机制本身，需用真实浏览器做「登录后新标签打开功能深链」对照实验定性）。
- Windows 端登出后 Web Storage 可能残留：会话本身在 cookie 里，登出时 cookie 在全平台都删除（Windows 插件原生实现已核实）；但 flutter_inappwebview_windows 0.6.0 没有实现 WebStorageManager.deleteAllData（Dart 侧无 override、原生侧无通道处理器，2026-12-15 查插件源码确认），localStorage 等 Web Storage 在 Windows 上清不掉。1.4.3 起登出改为全平台都尝试清 Web Storage、未实现平台容忍 UnimplementedError，插件将来实现后自动生效；残留风险在此之前仍在（仅本地数据残留，服务端会话已随 cookie 删除终止）。

## 2026-12-22（第 12 轮：按真实门户 DOM 修深链/到达/课表形状，1.4.13+19）
- 触发：裴哥在自己的 PC 上真机调试 1.4.12——登录与可见门户页正常，但原生時間割启动自动抓取两次失败且原因不同（page_not_ready / navigation_not_arrived+…），导出也无弹窗无文件。随后对真实门户做只读 DOM 结构调查（无障碍树），根因全部实测落地，详见 FIX-ROUND12-2026-12-22.md。
- 根因（实测）：①子功能「履修登録状況照会」同名可点击入口恒有 2 个（绿色子菜单＋左侧「よく使うメニュー」），旧 clickChild 要求命中恰为 1 → 深链永远点不动；②主文档 title 是「履修登録状況照会 [CampusSquare]」带后缀，waitForTitle 精确比对必失败，iframe 内标题栏又非 h1–h3；③课表时段格疑似 td（无障碍树为普通 cell），而提取/等待/解析三处形状判定全要求时段在 th 里；④切学期脚本把父文本含目标学期的元素也算候选、无精确候选时兜底点 controls[0]，可能误切反面学期；⑤失败原因 UI 只显示第一段、第二段真断点被截断，导出未到达时静默拍当前页且无标记。
- 修法：F1 clickChild 改确定性优先序（主文档 > iframe、菜单容器优先、祖先包装去重），命中总数进诊断；F2 waitForTitle 改 250ms 轮询重 collect 文档集 + title 剥方括号后缀 + 静态标题栏到达信号（带同名链接包装层防误判）；F3 课表形状三处统一放宽（行首 th/td 均可、保留行内 th 旧口径；星期改整格精确匹配 {月，月曜，月曜日}）；F4 切学期只认自身文本精确候选、无则不点；F5 复合原因逐段全译上屏 + 失败带 diagnostics 时附 summary 一行 + 导出兜底标记与弹窗注明、回调没来也给失败提示；F6 版本与文档同步。两段内联 JS（点击/标题等待）抽成 portal_scripts.dart 常量，纳入 js_checks 抽取验证。
- 验证：flutter analyze 干净；flutter test **263 通过 / 2 跳过**（基线 260/2，新增解析器 td 时段夹具、复合原因全译、诊断摘要上屏各 1）；js_checks 全过（新增 C1–C3/T1–T3/E6 共 7 场景）。第 11 轮前台浏览保护未动。
- 未验/待办（诚实挂账）：①1.4.13 未真机复测——验收标准：冷启动登一次 → 原生時間割自动抓到真实课程 → 导出生成文件且弹窗正确；②时段格 tag 与 iframe 标题栏 tag/class 仍未实锤（靠本轮诊断上屏下轮判读）；③真实课表 DOM 夹具仍待导出回传后填充。

## 2026-12-20（第 11 轮：修「登录后没法切换页面」——状态机禁止抢用户方向盘，1.4.12+18）
- 触发：裴哥真机跑 1.4.11，登录成功（内嵌门户已登录、残り約30分、履修登録状況照会正常显示），但原话「登陆后没法切换页面了」——在门户页里点顶部菜单切不动页面。
- 根因（代码查实，详见 FIX-ROUND11-2026-12-20.md）：第 10 轮单实例化后常驻实例同时是用户的浏览器，但页面状态机没有「用户正在浏览」的概念：`_onPageState` 的 login 分支对任何 login 报告无条件调 `_trySilentLogin()` 提交凭据。门户壳页每次重载（用户点栏目菜单即整页重载）都被观察器从零评估，而登录 portlet 的表单是壳页静态结构的一部分（第 10 轮已查实与会话指标同页共存）、会话指标（残り約N分/ログアウト）随 portlet 异步渲染才出现在 innerText 里——表单先到、指标未到的一瞬被报成 login → 状态机当场重提凭据 → 门户登录流程（send() AJAX）把壳页重载回登录后落地页，用户刚点开的页面被扔掉。第 10 轮的指标优先修正只覆盖「同一份报告里两指标共存」的情形，覆盖不了这段瞬时窗口；且 SilentLoginGuard 在每次认证成功后清零尝试计数，干扰不自限、可每页重演。第 9 轮以前同一机制被关在一次性页面里，只表现为「每页重登」；单实例化后它开始跟用户本人抢方向盘。
- 修法（不推翻单实例架构，改动只在状态机与导航策略）：①可见浏览请求（非后台、非原生登录表单提交流程）活动时，login 报告一律不触发静默登录——判定抽成纯函数 `silentLoginSuppressedForVisibleBrowsing`（portal_auth.dart）并加单测钉死五种组合；命中时只把会话标记作废留给后续后台请求重新判定，真过期时门户自己的登录表单就在页内、用户手动登录由既有凭据监听器捕获落盘。②后台/待命路径的 login 报告加 800ms 防抖：期间已认证报告到达（状态翻转）或请求被替换/结束，本次报告按瞬时误报丢弃；800ms 后仍 login 且仍未认证才照旧静默登录（真登录页不受影响，后台 30 秒预认证兜底时间充足）。③`_shouldOverrideUrlLoading` 放行页面自身的 `javascript:` 动作（portlet 内翻页/展开等页内功能），其余非 http/https 协议维持取消。
- 明确排除：前台锁/调度器饿死（可见请求经 PortalSessionController 抢占后台抓取、截图中可见请求已激活且页面完整渲染，控制器不参与页内点击）；IgnorePointer 停靠状态失同步（截图中页面在可见区且 AppBar 正常，build 与状态同源）；抓取脚本在页内留遮罩（portal_scripts.dart 全文无注入遮罩/禁用点击的代码）。
- 外援复核（Gemini 6 条假设逐条对真代码核实，详见第 11 轮报告）：①IgnorePointer 残留/旧页 dispose 覆写前台态——证伪（全仓只有宿主页一处 IgnorePointer，无 AbsorbPointer、无 PortalViewportSlot、宿主页进程期不销毁，「每页一个 slot」的结构在第 10 轮已不存在）；②shouldOverrideUrlLoading 误拦——部分证实（javascript: 此前确实被 CANCEL，本轮已放行；又补放行 about:blank〈#main-frame 的 iframe 初始即空白帧〉；POST/子帧导航不看 method/isForMainFrame、http/https 一律 ALLOW，本来就没拦；回调只看 URL、从不引用忙碌/抓取状态；onCreateWindow 是 loadUrl 后才 return true，不吞跳转）；③后台抓取竞态——部分证实（调度器槽位释放是 whenComplete 全路径兜底、登录互斥锁在单宿主下自持有可重入不死锁、取消路径无收尾导航，这三项证伪/无问题；但坐实一条真缺口：抓取流水线在步骤之间不查取消/取代，被抢占后迟到的续段仍会注入基线脚本、点击学期标签——已加 `_requestSuperseded` 守卫：深链后、抓取每步之间、clickChild 轮询每圈、导出每个目标之间都查，命中即停手）；④onLoadStop 状态机——遮罩说证伪（全仓无 isLoading 状态、无加载遮罩盖 WebView）；「重登把用户拉回」与主根因同源、已修；⑤命中偏移——证伪（停靠几何全走 Flutter 逻辑像素，全仓无 devicePixelRatio/GestureDetector 包裹，插件原生侧按 scaleFactor 换算且尺寸变化有 SizeChangedLayoutNotification 重报）；⑥注入脚本破坏菜单 JS——证伪（全仓注入脚本无 preventDefault、无改写 window.open/表单原型、无全局 click 捕获，观察器与凭据监听器均只读）；JS 对话框处理器此前确实未挂——已补 onJsAlert/onJsConfirm/onJsPrompt 只记日志 + handledByClient: false 交回平台默认对话框（保险项，不主张是本次根因）。
- 外援复核二轮（Claude 补充 3 点，详见第 11 轮报告）：A 项澄清已写明——Dart 串行锁堵不住 WebView2 原生点击，能堵的只有 UI 输入闸门（我们只有 IgnorePointer 一处）与导航拦截重发（我们不存在此路径，shouldOverride 是纯 URL 策略）；本轮故障是状态机主动发新导航顶掉用户导航，非锁的被动阻断。B 项证实并已修：栏目加载等待（_sectionLoadCompleter）此前被任何门户 URL 的 loadStop 无条件完成（无关加载会误完成、深链在错页上继续），主帧加载中止时又只能空等 20 秒超时——已引入导航代次 _navigationEpoch + 落点 tabId 校验才许完成、主帧错误时立即解开等待；锁的持有者释放与看门狗（调度器 whenComplete、30 秒预认证）核实齐备。C 项部分采纳：_portalVisible 独立 bool 已改为由活动请求派生（单一状态源，失同步在结构上消除），不另造枚举状态机（理由见报告）；Claude 附带确认的 onCreateWindow 我们已实现、不适用；服务端流程键被后台抓取推进过期一条代码层面无法根治，标注为已知风险（单会话架构内靠串行调度缓解，真机复现再议）。
- 验证：flutter analyze 干净；flutter test 全过（条数见第 11 轮报告，含新增静默登录抑制判定 1 件 5 组合）；js_checks 未改脚本、按第 10 轮口径复跑全过。版本升至 1.4.12+18。
- 未验/待办（诚实挂账）：①1.4.12 未真机复测——验收标准：登录后在内嵌门户里连续点顶部菜单（履修/出欠/試験・成績/HOME 等）逐个切换，页面不再被弹回、不用重登；②课表真实 DOM 夹具仍待导出回传后核对（与第 10 轮挂账相同）。

## 2026-12-16（第 10 轮：单实例化重构 + 登录判定修正 + 删除原生通知，1.4.11+17）
- 触发：裴哥真机跑 1.4.10 五件套失败——①开几个功能页后闪退（首页闲置不崩）；②原生页点「ページ構造を書き出す」只跳进可见门户页、无文件生成；③每个内嵌功能页都重跑自动登录（门户会话明明 30 分钟）；④「出欠状況参照」整屏渲染门户的 JavaScript 源码；⑤14:27 抓取仍落 pageNotCaptured。代码审计（DIAG-ROUND10-2026-12-16.md）逐条查实根因，GPT/Gemini/Claude 三家外援与裴哥本人一致拍板：停止给多实例打补丁，改单实例。完整改法与证据见 FIX-ROUND10-2026-12-16.md。
- 架构（清单 1/2）：全 app 只保留一个常驻非 headless InAppWebView（PortalWebViewPage 宿主页挂根 Navigator 覆盖层，进程期不销毁；停靠=1280×800 移出屏幕 left:-10000 + IgnorePointer，不用 0×0/Offstage 包本体）。各功能页自建 WebView、headless 后台会话、PortalSessionKeeper 全部删除，职责并入唯一实例。请求经新增 PortalSessionController 串行执行：可见功能页=前台独占（打开前经调度器 cancelRunningBackgroundFetch 协作式抢占在跑抓取，去掉硬 stopLoading）；后台抓取只在无可见页时跑（调度器单槽沿用第 9 轮，实例层再排队兜底）；onRenderProcessGone 首行置空 controller 再取消令牌，换代重建串行进行、永不双实例。loadSection 改为先在门户外壳内按日文栏目名点原生菜单（保留门户自身导航/POST 状态），点不到才退回门户公布的栏目地址。
- 登录判定（清单 3）：portalPageStateFromIndicators 优先级改为会话指标（残り約N分/ログアウト）> 登录表单 > 主页 URL > 认证中。代码实锤：门户壳页已登录时登录 portlet 的表单与会话指标同页共存，旧顺序（表单绝对优先）让每个新页面都被判 login 并在页内重提凭据——cookie 本就在插件层共享，「每页重登」纯属判定错误。后台抓取加 25 分钟会话复检阈值（超时先回入口复检再深链）。
- 课表第一优先（清单 5）：启动流程改为建实例→静默登录一次→立刻在同实例抓课表（此前启动只登录不抓）。失败小字细分：四态文案后并一句用户可读原因（login_page→ログイン情報を確認できませんでした、session_expired→セッションの有効期限が切れました、navigation_*→メニューを開けませんでした、page_not_ready/capture_session_ended→ページの準備ができませんでした、capture_empty→内容が空でした、capture_script_failed→読み取り処理に失敗しました；复合原因取第一段）。Gemini 的英文 'timetable' 关键字怀疑经代码核查**不成立**：全仓导航/提取路径无任何英文关键字匹配，深链子目标一直是日文「履修登録状況照会」精确文本（portal_nav_test 新增断言钉死）。
- 出欠页源码（清单 6）：PortalContentParser 与 CourseScheduleParser 在解析入口统一剔除 script/style/noscript/template/iframe 等不可见元素（布局单元格里的内联脚本不再进正文）；提取脚本 function 目标未命中时禁止整页 HTML 兜底（回空 → capture_empty 明确失败态），js_checks 新增 X6 场景钉死（schedule/notices 的整页兜底是第 7 轮已验证行为，不动）。
- 导出一步直达（清单 7）：原生课表页/マイページ点一次 → 调度器 manualExport 任务在唯一实例上把课表页载入 #main-frame → 快照 → 写文件 → 结果回原生页弹窗显示路径。删除「先 push 可见门户页再点 AppBar 图标」的两段式入口与 enableStructureExport 开关。
- 删除原生通知（清单 8，裴哥拍板）：原生通知页、通知后台抓取、首页通知卡片、底部导航通知入口、PortalNotice/PortalNoticeParser、MelosApp 的 initialNotices* 注入全部删除，不留死代码；内嵌门户原「新着掲示」保留为普通只读功能（「すべて」里原生重排打开）。提取脚本的 notices 目标作为脚本库能力保留（js_checks 钉着），app 侧不再调用。
- 验证：flutter analyze 干净；flutter test 全过（条数见第 10 轮报告，含新增：登录判定优先级、解析器剔 script、栏目名/日文关键字、调度器前台抢占、js_checks X6）；時間割 golden 因底部导航 6→5 项更新。版本升至 1.4.11+17。
- 未验/待办（诚实挂账）：①1.4.11 未真机复测——验收标准：冷启动登一次 → 连开 20 次功能页不闪退不重登 → 出欠页正常渲染 → 导出一次生成文件 → 首页课表状态变「已更新 N 条」；②课表真实 DOM 夹具仍待新版导出回传后核对解析器。

## 2026-12-16（第 9 轮：按 Gemini 复核加固等待/并发/提取/解析，1.4.10+16）
- 触发：Gemini 对第 8 轮的独立复核提出五点（main-frame 就绪等待四坑、后台会话并发、headless 视口、默认筛选盲区、深链迁移校验），裴哥随后补齐六份完整设计（调度器、双向可中止等待、整合服务、extractFragmentsScript、夹具测试台、CampusSquare 网格解析器）与五个真机细节。本轮逐条对真代码核实后落地，完整核实结论见 FIX-ROUND9-2026-12-16.md。
- 就绪等待（第 1 条四坑）：候选每轮从 #main-frame 重新收集（含 #main-frame 自身伪帧与递归子帧，不缓存元素引用）；就绪门闸补 readyState/非空白 URL/内容根非空；reload 模式改为基线标记制——点击深链/切学期之前先注入基线（portalBaselineMarkFunctionBody），等待只认未打标记的新文档或旧文档真变更停稳 150ms，杜绝旧文档冒充；loading 遮罩检查扩到 aria-busy/.spinner/.blockUI/#loading/.now-loading 与短文本启发式，且顶层文档遮罩全局阻断（W7 回归修正）；等待全程可双向中止（waitId + window.__melosAbortHooks，Dart 侧取消即断开观察器并 resolve，Dart 侧另有 Future.any 竞速）。学期切换后若同表单有「表示」类提交按钮则补点（兜底）。js_checks 新增 W4–W10/A1/A2 共 11 个场景全过。
- 后台并发（第 2 条）：新增 BackgroundTaskScheduler（lib/services/background_task_scheduler.dart）——单执行槽位、优先级（静默登录 100/手动导出 80/后台抓取 10）、dedupeKey 合并、高优先级抢占可抢占任务（token 取消 + stopLoading 硬中断）、onRenderProcessGone 快速失败、会话过期禁止重入（action 内抛 SessionExpiredException 释放槽位，外层续期后只重试一次，再过期报 session_still_expired）。启动静默登录、课表/通知抓取、结构导出三个入口全部接进调度器；被抢占的抓取在 UI 层单独捕获取消异常、恢复原状态不记失败，导出结束后自动补发。另修一个真洞：后台会话在认证完成前结束时抓取永不落终态——补报逻辑现覆盖未启动的抓取。调度器单测 9 件覆盖抢占/合并/渲染进程退出/过期重试等全部要求场景。
- 视口（第 3 条）：抓取用 headless 已是 1280x800（第 8 轮在位）；会话保活器的常驻 WebView 此前用插件默认 -1x-1，本轮补齐 1280x800，防 Chromium 节流定时器。
- 提取脚本（补充④⑦①）：extractFragmentsScript 按参考重写并与服务层字段严格对齐（totalHtmlBytes 用 TextEncoder 计 UTF-8 真实字节、accessibleFrames/crossOriginFrames/hasPasswordInput/fragments/frameDetails）；嵌套命中去重（外层命中剔除内层）、空壳帧过滤（about:blank 帧不计有效帧、保证态 1 可准确触发）、无 #main-frame 时顶层文档密码框兜底；新增 hasSessionTimeout（日文超时文案正则）与密码框合并为过期信号、走自动续期而非误判态 2。第 7 轮已验证的 MutationObserver 提取时序（命中后静默 150ms 再收、超时兜底）保留不丢。诊断新增 pageUrl/pageTitle（深链落点可核对，第 5 条）。
- 课表解析（补充⑥⑦③）：解析主干换为通用二维网格展开 HtmlTableGridExpander（rowspan/colspan 稀疏坐标还原、只遍历直接子 tr 隔离嵌套子表），根治连堂课程在真实课表上可能的行列错位；节次识别扩到罗马数字（第Ⅱ限/第III限）；一格多门课按嵌套子表/hr/课程代码行拆分；午休空白分隔行与集中講義汇总行（整行合并格）跳过不错位；CourseEntry 新增 startPeriod/endPeriod/isConsecutive 与 quarterTag（[1Q]/（2Q）/前後半等前缀剥离为独立字段，隔週类标签保留原文）；学期过滤沿用现有真逻辑（参考实现里的 expectedTermKeyword 是空转，未采纳）。网格解析单测 9 件。
- 授業変更流水数据层（补充⑦②）：新增 ClassChangeNotice + parseClassChangeNotices（日付|曜限|科目名|担当教員|区分|備考 表头定位）+ normalizeJapaneseCourseKey（波浪号 U+301C 与 U+FF5E 同键、全半角统一、去空白）；关联键=日期+节次+规范化课程名；叠加函数 applyClassChangeNotices 默认关闭（kClassChangeOverlayEnabled=false），真实流水表结构未验前不进生效路径。单测 8 件。
- 夹具测试台（补充⑤）：FixtureDomSimulator（package:html 在内存复刻提取的跨帧/去重/字节/信号语义）+ 整链测试（模拟提取→真解析器→四态裁决）：四态变体 4 件现在跑通（blank 帧→态 1、外壳夹具→态 2、学期不符→态 3 filteredOut、相符→success）；真机夹具两件按模板落地、文件缺失时跳过、到位后自动跑脱敏校验（7 位以上连续数字检测）与解析断言。注：html 本就是主依赖（^0.15.8），无需按补充材料再加 dev_dependencies。
- 队列空闲回收（补充⑦④）：评估后未实现——抓取 WebView 都是每任务新建、结束即销毁，无常驻对象可回收；唯一常驻的保活器 WebView 本就停在外壳页且承载会话，导航它反而有风险。留待真机结构回来后一并评估。
- 验证：flutter analyze 干净；flutter test **274/274 通过、2 件跳过**（真机夹具待导出；基线 244＋新增 30：调度器 9、网格解析 9、流水数据层 8、整链 4）；js_checks **全过**（提取 E1–E5/X1–X5、快照 S1–S2、等待 W1–W10/A1/A2）。版本升至 1.4.10+16。
- 未验/待办（诚实挂账）：①1.4.10 未真机复测；②功能页真实结构仍未拿到——裴哥在新版上从原生お知らせ/時間割页各导出一次回来后，真机夹具自动生效、再做解析器对真实 DOM 的最终核对；③默认筛选盲区（通知未読のみ/课表週間表示）随真实快照一并核对；④深链为壳内菜单点击驱动门户自身 JS（非硬跳 URL），已核实，迁移校验拒绝的风险低，诊断已带最终 URL/title 可事后核对。

## 2026-12-16（第 8 轮：抓取时序按真实结构重做，1.4.9+15）
- 触发：裴哥在真机（自己的 PC）跑 1.4.8，原生時間割仍为空，小字显示「前回の読み取り：失敗（interrupted）・12/16 12:08」；他随即用导出功能贴回一份真实门户首页的脱敏 DOM 快照。
- interrupted 的确切成因（对真代码定位，不是猜）：全仓只有一处写 'interrupted'——lib/main.dart `_openPortal` 里第 6 轮加的路由 pop 守护（route.then 回调：路由关闭时若课表/通知状态仍是 running 就落 failed(reason: 'interrupted')）。而 1.4.8 的抓取正是寄生在**可见**门户页路由上跑的（`_startScheduleRead`/`_startNoticesRead` 以普通 push 打开 PortalWebViewPage、initialFunction 触发页内抓取），抓取链很长（深链两段点击＋标题等待＋学期切换＋提取，状态全程 running），终态只在页内抓取交付产物或上报页内失败时才写——用户在抓取跑完前关掉这个看起来就是普通门户页的页面（或页面被关），守护必然落 interrupted。12:08 与他截图同一分钟，与此路径吻合。附带结构问题：抓取与用户可见浏览共用同一个页面实例，用户操作与抓取互相干扰；且提取/学期脚本的 callAsyncJavaScript 在 Dart 侧没有超时，单个调用可无限期挂住。
- 真实快照给出的决定性结构：门户首页是 portlet 外壳页（campusportal.do），功能页不在顶层文档里——页面中部是 `<div class="portlet portlet-l portlet-break" id="main-frame">`，功能内容由门户 JS 异步加载进它内部的 iframe；快照共 2 帧，top 的 4 张表全是布局表/月历 portlet 表/菜单表，`top/iframe[0]` 在导出那一刻仍是空白（url 显示 nullblank、0 张表、body 全空）。两个推论：①抓取若在 iframe 内容加载完成前执行、或读错帧，必然只抓到空壳；②第 7 轮的导出只拍 WebView 当前页，用户从原生页点进来时门户停在首页——导出的正是这份外壳，功能页结构仍未拿到。
- 改法一（抓取与可见浏览隔离，任务 A/B）：课表/通知的「読み取る」改走**后台会话**（backgroundSession，headless WebView，与启动静默登录同一条既有通路），不再推出可见门户页；进行中重复点击直接忽略，不叠加会话。删除 `_openPortal` 的路由 pop interrupted 守护（抓取已无路由可 pop，守护仅剩的触发面反而是误伤：后台抓取进行中用户打开又关掉任意可见门户页都会把无辜的进行中状态打成 interrupted）。终态改由抓取流程自己保证：PortalWebViewPage 新增待抓取目标记账，后台会话在抓取未交付任何终态时被结束（超时/销毁），先经 onCaptureFailed 补报 capture_session_ended 再拆会话，不让状态永远停在进行中；抓取的收尾统一走一个出口（后台会话结束/可见页 pop），不再依赖路由关闭时机。另顺手加固：平台没有 WebView 实现时 HeadlessInAppWebView 构造抛的是断言 Error 而非 Exception，后台会话创建改为全类型兜底、按不可用收尾不拖崩页面。
- 改法二（按 main-frame 真实结构等就绪，任务 B）：新增就绪等待脚本 portalMainFrameWaitFunctionBody（portal_scripts.dart）：候选帧优先取 `#main-frame` 内的 iframe（退而取顶层全部 iframe，与真实结构一致）；load 模式就绪 = 该 iframe 文档已被替换或 URL 已变、URL 非空白、且目标形状（与提取同口径的命中判定）在该文档内出现，等待开始时已就绪则稳态接受；reload 模式（学期切换后）就绪 = 文档被替换，或 DOM 变化出现后静默 150ms 停稳——不接受「旧学期内容在且安静」冒充切换完成。12 秒超时返回 ready=false 加逐帧诊断（路径/URL/字节/表数/命中数）。抓取流程改为：深链导航 → 等 main-frame 就绪 → 学期选择（切换成功才再等一轮 reload）→ 提取；就绪结论并入 CaptureDiagnostics 新增的 mainFrameReady/mainFrameUrl 字段（小字摘要同步带出），但**不作硬门闸**（承接第 6、7 轮口径）：等不到也照常提取，最终由四态裁决。提取与学期脚本的 Dart 侧调用都加了超时（12s/10s），挂住的调用按失败收尾不再无限等。
- 改法三（导出改对，任务 C）：PortalWebViewPage 新增 exportTargets；「ページ構造を書き出す」在快照前先逐个把目标功能页按抓取同路深链进 main-frame 并等就绪，再逐个快照、逐个保存（DomSnapshotExporter 新增 label 参数，文件名带 -notices/-schedule 后缀，同秒多目标不互相覆盖；就绪等不到也照常快照，空白 iframe 本身就是诊断证据）。入口扩展到原生お知らせ/時間割页（各导本页目标），マイページ入口一次导两个目标；文案不变（日文、无括号口径不变）。
- 夹具与回归（任务 D）：按真实快照的结构特征人工构造两阶段夹具 portal-home-shell-unloaded（portlet 外壳＋空 iframe，复刻真实导出的形态）与 portal-home-shell-loaded（同外壳、iframe 内已加载履修登録状況照会），放 test/fixtures/dom/ 并在该目录 README 注明来源与构造方式（**不是快照原文**）。专用回归 test/main_frame_fixture_test.dart 钉死：未加载时两个解析器对外壳都必然失败、四态落 structureMissing 不误判 success；加载后从 iframe 帧文档能解析出课表（≥3 条）。js_checks 新增等待脚本三场景（本地 HTTP 喂真实 iframe 加载）：空白 iframe 超时 ready=false 且帧诊断 url=nullblank 与真实快照表示一致、已加载判 ready、reload 模式重渲染停稳判 ready_after_reload。widget 回归 test/capture_background_test.dart 钉死：点読み取る不推出可见门户页、状态停在进行中、切原生页不出现 interrupted、进行中重复点不叠加、导出入口在原生两页在位。
- 验证：flutter analyze 干净；flutter test **244/244 全过**（229 基线＋新增 15：main-frame 两阶段夹具与就绪定型 10、后台抓取 widget 回归 2、导出 label 1、夹具框架自动纳入新夹具 2；時間割 golden 因新增导出入口按钮更新）；js_checks **51 项全过**（43 基线＋新增等待脚本 W1–W3 共 8 项断言）。版本升至 1.4.9+15。
- 未验/待办（诚实挂账）：①1.4.9 本身尚未真机复测；②**功能页真实结构仍未拿到**——需裴哥在 1.4.9 上从原生お知らせ/時間割页各导出一次（新版导出会先把功能页加载进 main-frame 再快照），导出回来后填充真实夹具、完成解析器对真实 DOM 的最终核对，在此之前不宣称抓取已修好；③过曝、会话保持的真机结论不变（1.4.6 VM 实测已给出）。

## 2026-12-16（第 7 轮：抓取诊断优先，1.4.8+14）
- 触发：裴哥让 Gemini（高思考等级）独立审查抓取问题。Gemini 的诊断被采纳：①第 6 轮「显示未读取空态 ⇒ 失败在解析器之前」的推断有漏洞——解析器找不到节点返回空同样显示未读取，空态根本分不清断点；②解析器从未对登录后真实门户 DOM 核对过，是头号风险；③抓取可能没穿透 iframe、时机可能早于动态渲染、过滤可能把数据全滤掉。本轮不盲改解析器，先按处方把「能一眼定位断点」做实。
- 改法一（四态诊断，扩展第 6 轮 CaptureStatus 不推翻）：新增 lib/models/capture_diagnostics.dart——抓取结果建模为四态 pageNotCaptured（脚本失败/总字节 0/落在登录页）／structureMissing（抓到了但目标容器零命中）／parsedEmpty（命中但最终 0 条，再分 rawParsedCount>0 被过滤掉 filteredOut 与 rawParsedCount==0 解析没产出 parserProducedNothing）／success；诊断带耗时、总 HTML 字节、可访问帧数、跨源帧数、命中容器数、原始行数、原始解析条数、过滤后条数、finishReason 与每帧诊断。CaptureStatus 新增 outcome/diagnostics 两字段（旧构造与旧文案路径兼容）；原生通知/课表页小字带四态时按四态显示纯信息文案（日文、无括号），主页「次の授業」卡片未取得时副标题同步带出四态小字。学期过滤显式化：提取回传的页面已选学期与要抓学期明确不同时，解析条目拒绝入库并记 parsedEmpty/filteredOut（第 6 轮拆门闸后这一步一度可能把错学期数据当本学期入库）。
- 改法二（注入 JS 提取，替换外部轮询抓整页）：新增 lib/services/portal_scripts.dart 的提取脚本，经 callAsyncJavaScript 执行（非 evaluateJavascript）：递归遍历顶层与同源 iframe/frame 文档，按解析器已知的目标表形状（与旧探针同口径，不发明新选择器）找容器；立即命中直接回，未命中用 MutationObserver 监听 DOM 变更，命中后等 150ms 无新增变更再提取（防只抓到第一行），总超时 5000ms 兜底回完整帧诊断；回传命中容器的帧 HTML＋诊断 JSON。学期刚切换时先等第一次 DOM 变更再判命中（waitMutationFirst，承接旧探针 requireRefresh 语义）。Dart 侧解析器、学期过滤口径、数据模型不变，旧探针 _waitForTargetTable 与整页抓取 _capturePageHtml/_captureFullPageHtml 删除，学期切换脚本里给旧探针用的刷新观察器一并移除。jsdom 等价验证中还抓到并修了一个真 bug：学期判定把元素自身文本与父元素文本拼接判定，父级同时含「前期」「後期」时（如学期切换导航）恒判不能——改为先自身、判不出再看父级（旧探针同病，顺带说明第 6 轮探针的学期门闸为何容易超时）。
- 改法三（脱敏 DOM 导出）：マイページ加低调入口「ページ構造を書き出す」，打开门户页后 AppBar 按钮对当前页执行快照脚本（同在 portal_scripts.dart）：递归遍历同源帧，cloneNode 后脱敏——删 script/style/noscript/iframe/frame/link/meta/base 与注释；属性只保留 id/class/name/role/type/colspan/rowspan/headers 与 data-*（值中数字替 0），href/src/action 只留路径；文本保留结构性关键词原样（お知らせ、休講、補講、教室変更、時間割、履修、日付/タイトル等表头词、星期、1限〜7限、前期/後期等），其余按字符类型替换（数字→0、字母→x、汉字假名→文）保留长度特征。导出 JSON（format melos-dom-snapshot-1，frameCount＋每帧 framePath/url/tableCount/html）经新增的 DomSnapshotExporter 保存到应用文档目录（新增依赖 path_provider），对话框显示完整路径并可整段复制取出。
- 夹具回归框架：test/dom_fixture_test.dart 扫描 test/fixtures/dom/*.json，把夹具快照的帧 HTML 拼接喂真实解析器按 expectations 断言；目录内含 README（格式与现状）与一份 synthetic 样本（人工模拟页经真实快照脚本脱敏生成，由 tool/js_checks 生成，只验证流水线、不冒充真实页面）。**真实夹具这次拿不到**（需真登录环境）：待下一次真机/VM 复测时用导出功能各导一次通知页与课表页、人工确认脱敏无残留后填充，届时解析器对真实 DOM 的核对才算开始。
- 验证：flutter analyze 干净；flutter test **229/229 全过**（202 基线＋新增 27：四态判定矩阵与诊断定型 12、快照定型与导出落盘 4、CaptureStatus 四态字段 3、四态小字与主页卡片与マイページ入口的 widget 6、夹具框架 2；另 widget_test 的登出用例因新入口把登出项挤出首屏，补了 ensureVisible 滚动，断言不变）；注入脚本另有 tool/js_checks 的 jsdom 等价验证 43 项全过（iframe 命中、超时兜底、晚到内容、登录页标记、静默期防半行、脱敏规则、帧结构）。新增依赖 path_provider ^2.1.5（快照落盘）。版本升至 1.4.8+14。
- 未验/待办：①1.4.8 真机/VM 复测（登录后看原生通知/课表是否出数据，不出则读四态小字定点）；②真实 DOM 夹具采集（需一次真登录运行，见上）；③过曝 srgb、会话保持的真机结论不变（1.4.6 VM 实测已给出）。

## 2026-12-15（第 6 轮：原生通知/课表抓取专攻，1.4.7+13）
- 触发：1.4.6 的 VM 真机实测中登录、会话跨页、内嵌门户页数据全部正常，但原生「お知らせ」列表仍显示「お知らせはまだ読み込まれていません」、原生「時間割」页仍显示「表示できるポータル情報はありません」，两次从门户读取并返回后仍是空；连累主页「次の授業」卡片在当天有课（周二 1限・2限）时误报「今日は授業がありません」。
- 断点定位（逐级对真代码核查＋由实测现象反推）：抓取链是五级串联硬门闸——认证状态事件 → 深链点击 → 标题精确校验 → 学期切换 → 目标表探针 → 解析器 → 状态回填。实测中原生页显示的是「未读取」空态而**不是**解析错误态（解析失败会置 _scheduleError/_noticesError 并显示错误卡），由此可确定失败发生在解析器之前：抓取或在某级门闸被中止、或探针超时返回 null，而所有失败路径都只汇聚成 WebView 页内一闪而过的 snackbar，页面关闭后不留任何痕迹，原生侧与「从未尝试」不可区分——这正是此前几轮定位不了断点的结构性原因。具体嫌疑（按可能性）：① 深链点击是即时单发判定（恰好 1 个可见元素才点），栏目页 portlet 异步渲染时链接晚到、或菜单与 portlet 各有一份同名链接都会误判失败；② 学期切换脚本找不到控件就整体中止抓取，而该页默认就显示当前学期；③ 探针的学期门闸在页面无已选中标记（判定不能）时恒假、必然超时；④ 探针只认周网格/日期标题表两种启发式形状，真实登录后 DOM 从未核对过。
- 排除项（已核查）：抓取只在认证成功事件后启动，不存在未登录实例上跑或登录前跑完的问题；第 5 轮保活器是独立的 headless WebView，不注册任何 JS handler、不导航、不碰登录锁，与抓取用的可见 WebView 无共享状态，不构成干扰；第 4 轮的休講 fetched 门闸只管差分检查的基线更新，不经过 _readSchedule/_readNotices 的回填路径，挡不住真数据。
- 改法一（拆硬门闸）：① 课表/通知抓取不再以深链「到达」为前置——标题校验误判时也先试抓，解析器有严格结构校验、抓错页只会响亮失败不会填错数据（只读功能内容维持到达后才抓，因通用解析器对栏目页也能成功、会填错）；导航未到达/超时且抓取又失败时，失败原因拼上 navigation_not_arrived / navigation_timeout 前缀。② 学期切换失败（控件缺失/脚本出错）不再中止抓取，记录日志后按未切换继续；只有 WebView 已销毁才中止。③ 探针学期门闸改为仅当明确判定为另一学期时才拦。④ 深链点击改为轮询等待唯一命中（约 6 秒），吸收 portlet 异步渲染时序。⑤ 探针未命中时退回整页抓取交解析器裁决，不再静默返回空。
- 改法二（可观测性）：新增 lib/models/capture_status.dart 的 CaptureStatus（阶段/条数/失败原因代码/时刻）；WebView 侧失败经 onCaptureFailed 上报（target_table_timeout、probe_error、parse_failed: <解析器原文>、navigation_not_arrived+…、interrupted 等稳定代码），解析成败由 _readSchedule/_readNotices 落账；原生课表页与通知页在读取按钮下以小字显示「前回の読み取り：成功（N件）・时刻／失敗（原因）・时刻」；抓取进行中用户中途返回的状态由路由关闭守护落为 interrupted，不再永远显示读取中。功能内容页的解析错误也带上 parse_failed 原因。
- 改法三（主页卡片）：「次の授業」卡片区分未取得与真没课——课表数据为 null（未取得）时显示「時間割はまだ読み込まれていません」，只有已取得且当天真没课才显示「今日は授業がありません」（三语文案同步新增）。
- 未验/待办：真实登录后 DOM 与解析器格式的核对仍未完成（挂账不变）；本轮的价值是下次真机复测时原生页小字会直接写明断点在哪一级（或抓取直接成功），不再需要靠现象反推。过曝 srgb、会话保持的真机结论已由 1.4.6 VM 实测给出（见第 5 轮条目与已知问题），本轮未动这两处。
- 测试增至 202 件（新增 10 件：CaptureStatus 模型 4、抓取状态小字与未取得卡片的 widget 6）；flutter analyze 干净。版本升至 1.4.7+13。

## 2026-12-15（第 5 轮：会话跨页保持专攻，1.4.6+12）
- 触发：用户真机实跑 1.4.5+11 后反馈「每个功能都要重填账号」依旧——点每个功能还是撞门户登录墙，第 4 轮的共享环境方案没修好。
- 代码核查（逐点对真代码，非推测）：全仓 WebView 创建点只有 lib/widgets/portal_web_view.dart 一处，可见 InAppWebView 与 HeadlessInAppWebView 都传同一个 _webViewEnvironment，且 build 前有 _environmentReady 门闸、headless 也在环境解析后才建，不存在漏传/传错/抢跑；InAppWebViewSettings 无 incognito；全仓无 clearCache/clearSessionCache/删 cookie 调用，唯一的 WebViewPortalSessionCleaner 只在登出路径（main.dart _clearCredentials）被调用，且已按共享环境删 cookie。插件源码（flutter_inappwebview_windows 0.6.0）核对：不指定 userDataFolder 时原生侧传 nullptr，与旧版隐式环境同为 WebView2 默认目录，profile 位置无变化；带环境创建 WebView 时用的正是该环境对象。
- 根因定性：门户会话在会话 cookie 里（本仓既有结论「セッションそのものは cookie 側にあり」），会话 cookie 无过期时间、只存于 WebView2 浏览器进程内存，进程退出即丢弃。微软文档（ICoreWebView2Environment5 的 BrowserProcessExited 说明：该事件在「all associated WebViews are closed」等浏览器进程终止时触发）与 WebView2 cookie 指南（"keep an initialized WebView alive while using session cookies. Closing the last WebView can end the underlying browser session and discard those cookies. A custom data directory does not change a cookie's session or persistence settings"）共同证实：最后一个 WebView 关闭 → 浏览器进程可退出 → 会话 cookie 被弃。本应用的页面流恰好制造了这个条件：启动后台静默登录 closeOnAuthentication 成功后 dispose 自己的 headless WebView 并移除 OverlayEntry；手动登录页成功即 pop 自关；每个功能页都是新 push 的 PortalWebViewPage、返回即销毁——任意两次使用之间都有一段时间应用里一个 WebView 都没有。第 4 轮共享环境解决的是 profile（磁盘）共享，管不了会话 cookie 的进程级寿命，故真机仍失败。
- 改法：新增 lib/services/portal_session_keeper.dart 的 PortalSessionKeeper——应用启动即在共享环境里拉起一个 headless WebView（加载门户首页），活到根部件 dispose 才停，登出不清它（登出仍走 CookieManager 删 cookie，会话随 cookie 删除而空，保活器保的只是进程）。这样任意页面切换间隙浏览器进程都不退出，会话 cookie 跨页存活；且即使共享环境创建失败回退为隐式环境，各隐式环境同 UDF 同选项仍归同一浏览器进程，保活器照样有效。接入点：MelosApp 新增 enableSessionKeeper 开关（默认开，@visibleForTesting），_MelosAppState 在 initState 启动、dispose 停止。保活器自身 fail-open：工厂失败/非 Windows 平台静默不运行（留日志），不阻塞启动；启动幂等、stop 后可重启，生命周期逻辑以可注入工厂单测覆盖。
- 顺带修：共享环境创建失败此前被静默吞掉（回退 null 无任何痕迹），真机出问题时无从判断环境到底建成没有；_createSharedEnvironment 改为成败都 debugPrint 留痕（[portal] 前缀，与既有诊断口径一致）。
- 未验/待办：①真机复测（登录一次 → 逐个功能页不再撞墙）仍需用户在自己电脑跑新包或授权 VM 复测，本轮不宣称修好；②门户侧对照实验（真实浏览器登录后新标签直开功能深链是否保持登录）本轮环境无法执行（需可操作浏览器的会话），若真机仍失败，这是定性门户会话机制的决定性实验，须先做再定下一步；③过曝 srgb 的真机效果仍未验（不变）。
- 测试增至 192 件（新增 6 件：保活器启动幂等/并发合一、null 工厂不运行、工厂失败吞没、stop 后可重启、未启动 stop 无操作、生产工厂非 Windows 返回 null）；flutter analyze 干净。版本升至 1.4.6+12。

## 2026-12-15（真机实测反馈修复，1.4.5+11）
- 触发：用户在自己的 Windows 电脑上实跑 1.4.4，两个功能页（履修登録状況照会、事前登録）都撞门户登录墙；字段里学号与密码明明有值，门户却弹红字「ユーザー名またはパスワードを入力してください」（＝门户认为字段为空）；且不管点哪个功能都要重新填一次账号；页面整体过曝发白与此前一致。
- 登录注入重做（lib/services/portal_auth.dart 的 portalLoginSubmitFunctionBody）：①查找范围从主文档扩到主文档＋同源 iframe 文档（门户内容大量住在 iframe 里），同页多张表单时优先可见的那张（字段有布局盒且未被隐藏），避免填错不可见的表单实例；②填充改走完整事件序列 focus → keydown/keypress → 原生 value setter → input → keyup → change → blur（事件对象取自字段所属文档的 window），让只认键盘/失焦事件的页面校验也能感知输入；③回读校验：填完立即回读两字段须与目标完全相等，页面重渲染换掉节点时重新查找活表单再填一次，点击前最后一刻在活节点上再回读一次，值保不住返回 {error: 'values_not_retained'} 并走既有失败处理（横幅＋原因小字），绝不点击空表单；④__melosSilentLogin 在主窗口与表单所在窗口都置位。jsdom 行为模拟 6 个场景共 15 项检查全过（主文档表单、iframe 内表单、隐藏副本在前时选可见表单、change 时表单被重渲染换节点后重填、change 时页面清值则拒绝点击并报 values_not_retained、空凭证拒绝）。模拟中还发现可见性判定须沿祖先链查 display（display 不继承，藏在 display:none 表单里的字段自身 display 仍是 block），已按此加固。
- Windows 共享 WebView 环境（新文件 lib/services/portal_web_view_environment.dart）：Windows 上在任何 WebView 创建前建一个全应用共用的 WebViewEnvironment，传给可见 WebView 与 headless WebView；userDataFolder 不指定（沿用 WebView2 默认目录，既有 profile 不迁移）。收益：同一 profile 下会话 cookie 跨功能页共享（针对「每个功能页都要重填账号」）；环境创建失败时回退插件默认行为，不阻塞页面加载。登出清理同步改走 CookieManager.instance(webViewEnvironment: 共享环境)，删的是登录实际所在的 profile 的 cookie（lib/services/portal_auth.dart）。
- 过曝修复应用：共享环境的 additionalBrowserArguments = '--force-color-profile=srgb'（见「已知问题」更新；实机效果待复测）。
- テスト増至 186 件（新增 6 件：提交脚本跨文档/可见优先/全事件序列/回读校验断言 3、共享环境设置 3）；flutter analyze 干净。版本升至 1.4.5+11。

## 2026-12-15（第四轮：全功能面多角度审查与修复，1.4.4+10）
- 差分基线被未取得的休講数据污染（真 bug）：`_latestKyuko` 初期値は空リスト＋「完全」扱いだったため、休講・補講参照を一度も開かずに時間割を読み直すと、差分チェックが「休講 0 件・完全」として走り、基線快照が空の休講リストで上書きされていた。次に休講・補講参照を開くと、既存の休講・補講がすべて新規変更として誤報され、本地通知まで飛ぶ状態だった。休講データの取得済みフラグを新設し、未取得の間は差分チェックを不完全扱いにする（差分を取らない・基線を更新しない）。判定は純関数 `resolveKyukoComplete` に切り出して真理値表テストを追加。副次効果として、休講データ未取得のセッションで時間割だけ更新した場合はホームに「今回の更新を確認できませんでした」カードが出る（「提醒なし＝変化なし」と誤解させない従来方針どおりの正直な表示）。
- 当日休講の「次の授業」スキップ反映漏れ：基線回（初回など変更通知が出ない回）に含まれる当日の休講が `_cancelledPeriods` へ入らず、次回起動時の水合シードまで「次の授業」カードに休講科目が出続けていた。完了したチェックでは毎回、取得済み休講のうち当日分を反映するよう統一。
- 認証情報読み込みの固まり：`_loadCredentials` が PlatformException / MissingPluginException / FormatException 以外の保存層例外を捕捉しておらず、その場合「認証情報を確認しています…」のまま無限に固まる可能性があった。汎用 Exception の受け皿を追加し、再試行できる復旧画面へ落とす（widget テスト追加）。
- お知らせ解析の先頭行落ち：見出し行が明示されていない表（データ行の形からのみ推測一致する候補）では、先頭行が見出しではなくデータ行そのものでも無条件に読み飛ばされ、1 件目のお知らせが消えていた。先頭行が「日付＋タイトル」の形をしている場合だけデータとして含めるよう修正（回帰テスト 2 件：データ先頭行を含む／非データ先頭行は従来どおり読み飛ばす）。
- 時間割解析の選表を連結 HTML の規約に統一：取得 HTML は主文書＋対象 iframe の連結で対象は後方にあるのに、`CourseScheduleParser` は一致した表の先頭を採っていた。主文書側の週間スケジュール表が構造条件を満たすと取り違える余地があったため、最後の一致表を採るよう変更（お知らせ解析の選表と同規約）。対象表が壊れている場合は従来どおり例外で響く失敗にし、別表へ静かに切り替えない（回帰テスト追加）。
- 文档与代码不一致（指向一致性）：`docs/portal-mapping.md` 的课表解析说明声称解析器接受 `data-schedule` 标记格式，但代码与 fixture 中根本不存在该格式（实际是星期表头＋节次 `th` 的语义识别），且文中「解析失败时清空旧课程」与现行缓存回退行为（保留旧课程并标注时间）相反。已按真实实现订正该节，并补入多表选表规约。
- 審査したが直さなかったもの（核実済み）：首页の今日課程・次の授業に学期フィルタがない件は、番組取得が常に現在の学期だけを読み込む設計と既存テストで固定された表示口径により実害経路がなく、学期境界をまたぐ登録期間（3 月に翌年度前期を読む等）では日付推定学期で絞る方が実害が大きいため不採用。WebView の外部 http/https 遷移許可は外部機能（求人検索等）のための意図的設計で、資格情報キャプチャはポータル URL に限定され漏洩経路にならないことを再確認。通知 ID の hashCode 依存は去重が通知済み ID ストア側で担保されており実害なし。
- 未変更（従来どおり）：過曝 `--force-color-profile=srgb` は真機検証なしに変更しない。休講・お知らせ・時間割の認証後 DOM の実形式確認は真機ログイン検証の回に残る（クラウドブラウザからは PDF しか書き出せず、原始 HTML が取得できないため）。
- テスト増至 180 件（新增 6 件：resolveKyukoComplete 真理値表 2、お知らせ無見出し表 2、時間割多表選択 1、認証読み込み復旧 widget 1）；flutter analyze 干净。版本升至 1.4.4+10。

## 2026-12-15（第三轮：自测报告 §3 隐患清单处理，1.4.3+9）
- 休講・補講日期跨年推断（§3-3）：年省略的「M/D」「M月D日」以前一律用当前年份，12 月抓到的翌年 1 月补讲（如实存的 2027-01-05 补讲）会被读成当年 1 月（过去）而从差分里漏掉。改为在前年/当年/翌年三个候选里取离今天最近的一天（同距离取未来侧），并加回归测试（12 月→翌年 1 月、1 月→前年 12 月、3 月→同年 4 月）。
- 通知解析选表（§3-4）：抓取 HTML 是主文档＋目标 iframe 拼接，旧实现按文档顺序取第一张「日期+标题」结构命中的表，主页面的信息 portlet 表先命中就会抓错表且不报错。改为收集全部候选表：显式日期/标题表头的表优先于仅靠数据行形状推测的表、同级取文档靠后（目标 iframe 侧）的一张，逐个尝试、第一个能完整解析的才采用，全部失败才报错。休講解析的表头表选择做了同样的同类修正（优先完整解析的表）。
- 课表时限表头格式（§3-5）：`CourseScheduleParser` 以前只认「N限」开头，「第N限」「N時限」「第N時限」或全角数字「１限」都会整表解析失败。已放宽表头识别（WebView 侧的目标表探针正则同步放宽）；教室信息仍不解析（真实单元格本就不含教室，维持 room=null 不猜测）。
- 提交脚本时序（§3-7）：点提交按钮前的 30ms 延迟期间若页面重载，旧脚本已先返回 {ok:true}，点击会静默丢失。改为点击真正派发后才 resolve，按钮/表单已脱离文档时返回 {error: 'submit_target_detached'} 走失败处理。改后脚本已在 jsdom 里对真实门户登录页 HTML 复验（填值、标志位、真实按钮点击、脱离报错、空凭证拒绝共 8 项全过）。
- 凭证捕获抢锁（§3-8）：手动提交捕获时互斥锁被另一实例持有，旧代码忽略 `_acquireLoginLock()` 的 false 仍置「手动登录等待」。改为只有抢到锁才进入手动等待追踪；抢不到时置保存专用的未追踪标志（认证成功仍保存凭证、失败仍按手动失败提示，但不碰锁的取得/释放），并留诊断日志。
- 登出清 Web Storage（§3-6）：见「已知问题」新增条目。`WebViewPortalSessionCleaner` 改为全平台尝试 `deleteAllData()` 并容忍未实现（抽出 `tryClearWebStorageData` 并加测试：成功透传、UnimplementedError 吞掉、其他异常照常抛出）。
- 未改：过曝（见已知问题，维持不盲改决定）；休講/通知/课表的真实登录后 DOM 格式仍未验证（本轮环境无法操作云端浏览器抓登录后页面，解析器已按防御式选表与格式放宽处理，真实格式核对仍待真机登录验证轮次）。
- 测试增至 174 个（新增 11 个：休講跨年 3 + 休講多表选择 1、通知选表 2、课表表头格式 1、提交脚本时序断言 1、Web Storage 清理 3）；flutter analyze 干净。版本升至 1.4.3+9。

## 2026-12-15（第二轮：登录修复自验订正，1.4.2+8）
- 订正 1.4.1 的标志名笔误（真 bug）：提交脚本置位的是 window._melosSilentLogin，而凭证捕获监听器与观察者读的是 window.__melosSilentLogin（双下划线），导致每次自动提交都被误捕为「用户在门户页手动提交」——静默登录一旦失败会被误判为手动登录失败（弹错横幅、失败原因记为 login_failed 而非 silent_login_failed），且 _silentLoginInProgress 不复位、该 WebView 生命周期内静默登录被卡死。已统一为 __melosSilentLogin，并加回归测试。证据：用真实门户登录页 DOM 在 jsdom 里跑出货的提交脚本原文，修复前 13 项检查中标志项失败且自动提交被误捕，修复后 13/13 通过。
- 删除无效的 _flowExecutionKey 等待：2026-12-15 对真实门户 DOM 核对，该 hidden 字段在 TopForm 里、不在登录表单内，1.4.1 在登录表单内等它非空恒为空转；且 portal_main.js 的 loadPortletPost 根本不引用该字段。提交脚本现只轮询等登录表单出现（约 10 秒）。上一条 2026-12-15 记录中「等 _flowExecutionKey 被页面填为非空」的表述不实，一并订正。
- 移除门户页 WebView 外层的 IgnorePointer：可见门户页此前完全收不到触摸，登录失败横幅让用户「在门户页确认输入内容、手动重试」却根本点不动，是死路；移除后手动兜底恢复可用。

## 2026-12-15
- 修复门户登录提交：提交 JS 改为模拟真人——轮询等登录表单出现（约 10 秒超时），用原生 value setter 填 userName/password 并派发 input/change 事件，再点击表单内真实的 button[type="submit"]（兜底任意 [type="submit"]，再兜底 form.requestSubmit()），不再拼手工 POST，让页面自己的 send() 流程跑完；旧代码只认 input[type="submit"][name="login"]，真实按钮是无 name、无 id 的 button，永远命不中。
- 静默登录与手动登录共用同一提交脚本（portalLoginSubmitFunctionBody），删除所有对 input[type="submit"][name="login"] 的假设。
- 并发互斥：门户页手动登录进行中时，后台 headless 静默登录不启动/不推进，反之亦然（PortalLoginMutex）。
- 失败可见：登录失败原因除 debugPrint 外存为状态，在门户登录页底部以小字显示最近一次失败原因。
- 测试增至 162 个：新增提交脚本与互斥锁测试 4 个，现有 158 个无倒退；flutter analyze 干净。
- 版本升至 1.4.1+7。

## 2026-12-14

- 休讲・补讲・教室变更差分提醒：每次成功刷新后，把最新休讲・补讲信息和今日课程（科目、节次、教室）与上次缓存快照比对；只针对本人课表，新增休讲、新增补讲、教室变更时，首页顶部出现变动提示卡（科目、日期、变了什么，可逐条关闭，脚注数据更新时间），并在应用打开状态下发一次本地通知（无服务器，同一变动只提醒一次，去重存本地）。
- 防假警报：无变化时连续刷新多次零提醒；首次安装、清缓存、换学期后首次抓取只建基线快照、不把首次数据当变动批量提醒；解析不可靠的字段（任一端缺失教室等）跳过比对、不发假警报；本次刷新抓取或解析不完整时不比对、不更新基线，首页明确显示「本次更新未能确认」，不让用户以为没提醒＝没变动。
- 休講・補講解析：新增 `KyukoEntry` / `parseKyukoHoko`，优先读 `data-kyuko` 结构化表（`data-date` / `data-period` / `data-course` / `data-kind`，`data-room` / `data-teacher` 任意），表头文字（日付/時限/科目/区分）语义回退；无支持结构或缺必填字段时标记不完整、不猜测真实门户 DOM。解析格式详见 `docs/portal-mapping.md` 的「休講・補講の解析形式」一节；格式须在获准的真机登录验证中核对。
- 差分引擎与持久化：新增纯 Dart 差分引擎 `diffScheduleChanges`（快照复用版本化 `PageCache<ScheduleSnapshot>`，损坏即整体丢弃）；基线、已通知 ID、待确认变动存入 `shared_preferences`，水合前刷新只更新数据、不跑差分；本地通知用 `flutter_local_notifications`（仅 Android/iOS、尽力而为，失败静默，Web/桌面不发）；当日休講自动进入 `_cancelledPeriods`，接通第四轮「下一节课」卡片的跳过接入点。
- 测试增至 158 个：新增休講・補講解析测试 8 个、差分引擎测试 13 个（新增休講/補講、教室变更、无变化、去重、首次基线、解析缺失跳过、学期变化、不完整、快照往返与破损丢弃）、持久化与通知测试 4 个（内存/SharedPreferences 往返、损坏 JSON 丢弃、通知记录）、变动卡片 widget 测试 5 个（显示、逐条关闭、未确认、无卡、两卡并存）。
- 版本升至 1.4.0+6。

## 2026-12-14

- 首页新增「下一节课」卡片：显示下一节课的时间（第 n 节 + 时间段）、科目、老师；教室只在解析出可靠值时才显示（课表网格不含教室信息时不显示，绝不拼错）；放学后显示「今天的课程已结束」，周末/无课日显示「今天没有课程」；点按卡片跳到课表页；三语文案（次の授業/下一节课/Next class）。
- 休讲跳过机制已实现并测试：`nextCourse` 新增 `cancelledPeriods` 参数，跳过当日休讲的节次、指向再下一节；应用层已留接入点（`MelosApp` 的 `_cancelledPeriods` 状态与 `initialCancelledPeriods` 测试缝），但休讲数据的真正来源（「休講補講参照」页解析）尚未接入，生产环境跳过集目前为空；本轮不从通知自由文本猜测休讲，休讲数据由下一轮接入。
- 测试增至 128 个：新增 `nextCourse` 休讲跳过模型测试 4 个（08:00 取消 1 限→2 限、1 限进行中取消 2 限→3 限、取消全部→无下一节、2 限进行中仅取消 3 限→无下一节），首页卡片 widget 测试 7 个（上课中、课间、放学后、周末、无课日、跳过休讲、教室显示/隐藏）。
- 版本升至 1.3.0+5。

## 2026-12-14

- 读取失败兜底：刷新失败时保留上次缓存数据继续显示，并在页面顶部横幅标注「这是 {time} 的数据，刷新失败」（日/中/英三语文案，走文案表）；只有完全没有缓存时才显示错误态；课表、通知、功能内容三页各自独立回退，单页失败不连带其他页。
- 新增版本化缓存 PageCache（当前版本 1）：缓存结构升级后旧版本快照安全丢弃、不闪退；tryDecode 对缺失字段、类型错误、损坏内容一律返回 null 不抛异常，为今后持久化恢复留好入口；缓存目前只保留在会话内存中，不落盘。
- 测试增至 117 个：新增缓存模型测试 5 个（版本往返、旧版本丢弃、损坏快照丢弃），读取失败兜底 widget 测试 8 个（通知/课表/功能内容三页的有缓存横幅与无缓存错误态、单页独立性）。
- 版本升至 1.2.1+4。

## 2026-12-14

- 新增「バス」页（底部导航第 3 项）：学校校车（田県神社前駅 ↔ 大学）时刻表 + 下一趟车倒计时，每秒刷新；已过班次置灰；末班后显示次服务日首班；平日 / 補講 / 休日可切换查看。
- 时刻表只用名古屋経済大学官网当前最新官方数据：时刻表 PDF（ダイヤ改正 2025-09-27）逐班转录核对，运行日历为 2026 年度 10～12 月期；太字下線班次标注体育館経由；特別ダイヤ日无对应时刻表列，页面明确提示查官网日历、不编造时间；页面小字标注来源 URL 与生效日期，断网也可查看（静态数据，不伪装实时）。
- 测试增至 104 个：新增校车时刻表数据、运行日历、下一班车与倒计时测试 18 个，BusPage widget 测试 8 个，底部导航可达性测试 1 个；导航栏增至 6 项，课表 golden 截图同步更新。
- 版本升至 1.2.0+3。

## 2026-12-14

- 登录页与设置页新增「记住密码」开关（默认开启，共用同一状态）：开启时凭据存入设备安全存储，启动与会话过期时静默重登；关闭时密码只留内存、不落盘，冷启动与会话过期回到登录页且不报「静默登录失败」横幅；关闭登录或在设置页关掉开关时立即清除已存密码，重新打开且内存中有密码时落盘保存。
- 测试增至 77 个：新增开关关不落盘、开关开落盘、关掉时清除已存密码等覆盖；并补冷启动验收测试（开关关闭且曾有已存凭据时，冷启动停在登录页、密码框为空、清除已存凭据且不报静默登录失败横幅）。
- 修复分析错误：三语文案 rememberPassword 行末多余逗号、新测试误放在 void main() 之外导致解析失败，及一处 PortalCredentials 构造参数名错误（studentId → username）。
- 修复测试失败：凭据断言改为按字段比较；课表 golden 测试注入内存记住密码开关，避免默认真实安全存储读取在测试环境阻塞启动加载。
- 课表 golden 测试固定为 2026-12-13（周日）渲染：新增可注入的 now 参数（默认仍用真实当前日期），课表周日期与“今天”高亮不再随运行日期变化，golden 不再漂移。
- 版本升至 1.1.0+2。

## 2026-12-13

- 修复 iOS CocoaPods 配置：显式使用 trunk CDN 源并设置最低 iOS 版本为 15.0。
- iOS CI 中 `pod repo update` 未刷新依赖解析所用的 trunk specs，导致找不到 `OrderedSet (~> 6.0.3)`；改为在构建前运行 `pod install --repo-update`，以刷新 specs 并供修复后的平台构建重新生成产物。
