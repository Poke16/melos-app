/// 门户页内注入脚本（第 7 轮；第 9 轮按 Gemini 整合设计重做
/// 提取与等待）。
///
/// 脚本都经 `callAsyncJavaScript` 执行（不是 evaluateJavascript）：
/// 参数以同名变量注入函数体，函数体最后 `return` 的值回传 Dart。
///
/// * [portalExtractionFunctionBody]：片段提取（第 9 轮按
/// extractFragmentsScript 设计替换第 7 轮版）。遍历顶层与同源
/// 帧文档，按解析器已知的目标表形状找容器，命中容器以片段
/// （fragments）回传：嵌套命中去重（外层命中剔除被其包含的
/// 内层命中，防条目翻倍）；空白文档（about:blank/空 body）
/// 不计有效帧、不计字节（空壳过滤——#main-frame 里只有空白
/// iframe 时等同没抓到页，四态 1 可被准确触发）；字节数用
/// TextEncoder 算 UTF-8 真实字节；登录页信号双通道
/// （hasPasswordInput 全局密码框扫描 + URL 含 login）；
/// 会话超时中间页的日文文案（セッションがタイムアウト 等）
/// 经 hasSessionTimeout 单独回传，与密码框合并为过期信号、
/// 不被误判成态 2。第 7 轮的 MutationObserver 等待（未命中
/// 等内容出现、命中后静默 150ms 再提取、超时兜底回全页 HTML
/// 供解析器）是已验证行为，新设计未覆盖，本轮保留不丢（见
/// 第 9 轮报告的对账说明）。回传字段与整合服务类的
/// extractPayload 对齐：totalHtmlBytes / accessibleFrames /
/// crossOriginFrames / hasPasswordInput / hasSessionTimeout /
/// fragments / frameDetails，另带 html（片段拼接或兜底全页）、
/// pageTerm / pageUrl / pageTitle 供四态判定（见
/// models/capture_diagnostics.dart）。
///
/// * [portalSnapshotFunctionBody]：「ページ構造を書き出す」调试导出。
/// 递归遍历同源帧，cloneNode 后脱敏（删 script/style 等、属性
/// 白名单、文本按字符类型替换但保留结构性关键词），回传可直接
/// 落盘的帧结构 JSON，供日后把真实页面结构做成测试夹具。
///
/// * [portalMainFrameWaitFunctionBody]：main-frame 就绪等待
/// （第 8 轮；第 9 轮按双向可中止设计重做）。2026-12-16 真机
/// 导出的真实快照证明：门户首页只是 portlet 外壳，功能页由
/// 门户 JS 异步加载进 `#main-frame` portlet 内部的 iframe。
/// 第 9 轮要点：唯一 waitId + window.__melosAbortHooks[waitId]
/// 双向中止（Dart 侧任务取消时触发钩子，JS 立刻断开全部
/// MutationObserver 与定时器并以 aborted 结论 resolve；Dart
/// 侧同时用 Future.any 与 token 竞速脱身，不死等 IPC）；
/// 每次检查从 #main-frame 重新查询、不缓存 iframe 引用，同扫
/// #main-frame 自身子树与递归子帧；reload 模式防旧文档冒充：
/// 等待开始时（或调用方提前经 [portalBaselineMarkFunctionBody]
/// 在触发动作前）给现存 Document 打基线标记，只有未打标记的
/// 新文档、或原文档真变更且静默 150ms 才算就绪；过滤
/// about:blank、未 complete 文档与可见 loading 遮罩（选择器
/// 含 aria-busy/.loading/.spinner/.blockUI/#loading/
/// .now-loading 及短文本「読み込み中|処理中|Loading」启发式；
/// CampusSquare 特有类名待真实功能页快照回来再补）。非门闸
/// 不变：超时未就绪不抛异常，帧诊断随结论回传、提取照常。
///
/// * [portalBaselineMarkFunctionBody]：给当前全部文档打基线
/// 标记（第 9 轮）。点击深链/切换学期之前先注入，之后的
/// reload 等待以 skipBaselineMark 模式启动，杜绝「等待启动
/// 时新文档已被误标为基线」的时序竞态（整合设计衔接点①）。
///
/// * [portalClickTargetFunctionBody]：深链子功能点击（第 12
/// 轮从 portal_web_view 内联体抽出）。同名元素多个时按确定
/// 性优先序点第一个（主文档 > iframe、菜单容器优先、祖先
/// 包装去重），回传命中总数供诊断——旧「命中恰为 1 才点」
/// 在真实门户恒有 2 个同名入口时永远点不动。
///
/// * [portalTitleWaitFunctionBody]：到达标题等待（第 12 轮
/// 从 portal_web_view 内联体抽出）。title 先剥尾部方括号
/// 后缀再比（真实门户带「 [CampusSquare]」）；250ms 轮询
/// 每轮重新收集文档集，MutationObserver 只作加速；iframe
/// 内静态标题栏（非可点击元素文本精确相等）也算到达。
///
/// 目标表形状与既有解析器/旧探针完全同口径（课表：同一行内
/// 月火水木金土 齐全＋时限表头行；通知：首行日期・标题表头，或
/// 数据行「日期＋标题」形），不发明新选择器。文本读取统一走
/// textOf：浏览器用 innerText，jsdom 等无 innerText 的环境退回
/// textContent（tool/js_checks 的等价验证靠此跑通）。
library;

/// 片段提取脚本（第 9 轮按 extractFragmentsScript 设计重写）。
/// 参数：target（'schedule' | 'notices' | 'function'）、
/// timeoutMs、quietMs、waitMutationFirst（学期切换刚触发刷新时为
/// true：先等到第一次 DOM 变更或 1500ms 再开始判命中，防止抓到
/// 切换前的旧学期表）。回传字段见文件头说明。
const portalExtractionFunctionBody = r'''
const TARGET = typeof target === 'string'? target: 'function';
const TIMEOUT_MS = typeof timeoutMs === 'number'? timeoutMs: 5000;
const QUIET_MS = typeof quietMs === 'number'? quietMs: 150;
const WAIT_MUTATION_FIRST =
typeof waitMutationFirst!== 'undefined' && waitMutationFirst === true;
const startedAt = Date.now();
const normalize = (value) =>
String(value || '').replace(/\s+/g, '').replace(/　/g, '');
const textOf = (element) =>
element.innerText!== undefined && element.innerText!== null
? element.innerText
: (element.textContent || '');
const stripQuery = (raw) => {
if (!raw) return '';
try {
const parsed = new URL(raw, location.href);
return parsed.origin + parsed.pathname;
} catch (error) {
return String(raw).split('?')[0].split('#')[0];
}
};
// UTF-8 真实字节数（整合设计④）：outerHTML.length 是 UTF-16
// 码元数，日文一字只算 1，与真实字节数（3 字节）差 3 倍，
// 四态的「抓到多少字节」会系统性偏小。TextEncoder 不可用时
// （个别 jsdom 环境）退回 encodeURIComponent 计数。
const utf8ByteLength = (value) => {
try {
return new TextEncoder().encode(value).length;
} catch (error) {
return unescape(encodeURIComponent(value)).length;
}
};
const isBlankUrl = (url) =>
!url || url === 'about:blank' || url.endsWith('/nullblank') ||
url === 'nullblank';
const collectFrames = () => {
const frames = [];
const visit = (doc, path) => {
frames.push({
path,
doc,
crossOrigin: false,
url: stripQuery(doc.location? doc.location.href: ''),
});
const elements = Array.from(doc.querySelectorAll('iframe,frame'));
elements.forEach((element, index) => {
const childPath =
path + '/' + element.tagName.toLowerCase() + '[' + index + ']';
let childDoc = null;
try {
childDoc = element.contentDocument;
} catch (error) {
childDoc = null;
}
if (childDoc) {
visit(childDoc, childPath);
} else {
frames.push({
path: childPath,
doc: null,
crossOrigin: true,
url: stripQuery(element.getAttribute('src') || ''),
});
}
});
};
visit(document, 'top');
return frames;
};
// 空壳判定（整合设计②）：body 不存在、或内容根无子元素且
// 无文本的文档是空白文档（about:blank 中间文档、还没被门户
// 填充的 #main-frame iframe）。空白文档不计有效帧、不计
// 字节、不进兜底 HTML——否则外壳页的 iframe 占位会让
// 「页面没抓到」（态 1）永远触发不了。
const isEmptyDoc = (doc, url) => {
if (!doc || !doc.body) return true;
if (doc.body.childElementCount === 0 &&
normalize(textOf(doc.body)) === '') {
return true;
}
if (isBlankUrl(url) && doc.body.childElementCount === 0) return true;
return false;
};
// 课表形状（第 12 轮放宽，与等待脚本、Dart 解析器三处同口径）：
// 星期表头改整格精确匹配（月/月曜/月曜日 等），防「月末」类
// 前缀误命中；时段检测接受行首第一格（th/td 不问，真实门户
// 的时段格在无障碍树里是普通 cell、疑似 td，旧口径只认 th
// 会整表不命中），同时保留「行内任一 th 匹配」的旧口径兼容。
const isScheduleTable = (table) => {
const rows = Array.from(table.rows);
const hasWeekdays = rows.some((row) => {
const labels = Array.from(row.cells).map((cell) =>
normalize(textOf(cell))
);
return ['月', '火', '水', '木', '金', '土'].every((day) =>
labels.some((label) =>
label === day || label === day + '曜' || label === day + '曜日'
)
);
});
const hasPeriods = rows.some((row) => {
const cells = Array.from(row.cells);
if (cells.length > 0 &&
/^第?[1-5]時?限/.test(normalize(textOf(cells[0])))) {
return true;
}
return Array.from(row.querySelectorAll('th')).some((cell) =>
/^第?[1-5]時?限/.test(normalize(textOf(cell)))
);
});
return hasWeekdays && hasPeriods;
};
const isNoticeTable = (table) => {
const row = table.rows[0];
if (!row) return false;
const headers = Array.from(row.cells).map((cell) =>
normalize(textOf(cell))
);
const hasDate = headers.some((header) =>
['日付', '掲載日', '公開日', '掲示日', '投稿日'].some((label) =>
header.includes(label)
)
);
const hasTitle = headers.some((header) =>
['タイトル', '件名', '表題', '標題'].some((label) =>
header.includes(label)
)
);
const hasDateTitleRow = Array.from(table.rows).slice(1).some(
(dataRow) =>
dataRow.cells.length >= 2 &&
/^\d{4}[/-]\d{1,2}[/-]\d{1,2}/.test(
normalize(textOf(dataRow.cells[0]))
) &&
normalize(textOf(dataRow.cells[1])).length > 0
);
return (hasDate && hasTitle) || hasDateTitleRow;
};
const hitsIn = (doc) => {
const tables = Array.from(doc.querySelectorAll('table'));
if (TARGET === 'schedule') return tables.filter(isScheduleTable);
if (TARGET === 'notices') return tables.filter(isNoticeTable);
return tables;
};
// 嵌套命中去重（整合设计①）：课表单元格里再嵌一张同形状的
// 子表时，外层与内层会同时命中；片段两个都收会让解析条目
// 翻倍。外层命中包含内层命中时，只保留外层。
const dedupeHits = (tables) =>
tables.filter(
(table) =>
!tables.some((other) => other !== table && other.contains(table))
);
const termFromText = (value) => {
const text = normalize(value);
const first = text.includes('前期');
const second = text.includes('後期');
if (first === second) return null;
return first? 'first': 'second';
};
const selectedTermIn = (doc) => {
for (const element of doc.querySelectorAll(
'input:checked,option:checked,[aria-selected="true"],' +
'[aria-pressed="true"],.active,.selected'
)) {
const labels = element.labels
? Array.from(element.labels).map((label) => textOf(label))
: [];
// 先看元素自身（文本/value/label），判不出再看父元素：
// 父元素常同时含「前期」「後期」两个词（如学期切换导航），
// 一上来就拼父文本会把自身的明确标记冲成判定不能。
const ownText = [textOf(element), element.value || '',...labels]
.join(' ');
const ownTerm = termFromText(ownText);
if (ownTerm) return ownTerm;
if (element.parentElement) {
const parentTerm = termFromText(textOf(element.parentElement));
if (parentTerm) return parentTerm;
}
}
return null;
};
// 会话超时中间页文案（第 9 轮补充⑦①）：门户会话过期时不跳
// 登录页、原位渲染超时提示页的情况，密码框检测覆盖不到；
// 这类页面若按普通「表未命中」处理会被判成态 2、跳过自动
// 续期。与密码框合并为过期信号，服务层据此走续期重试。
const SESSION_TIMEOUT_PATTERN =
/セッションがタイムアウト|有効期限が切れ|再度ログイン|ログインし直して/;
const scan = () =>
collectFrames().map((frame) => {
if (!frame.doc) return {...frame, empty: true, hits: []};
const empty = isEmptyDoc(frame.doc, frame.url);
return {
...frame,
empty,
hits: empty? []: dedupeHits(hitsIn(frame.doc)),
};
});
const totalHits = (scanned) =>
scanned.reduce((count, frame) => count + frame.hits.length, 0);
const buildResult = (finishReason) => {
const scanned = scan();
const usable = scanned.filter((frame) => frame.doc && !frame.empty);
const fragments = [];
for (const frame of usable) {
for (const table of frame.hits) fragments.push(table.outerHTML);
}
// 兜底 HTML（第 7 轮已验证行为）：命中时片段即产物；未命中
// 时回全部有效帧文档的整页 HTML 交解析器做最后判定，诊断
// 的 hitContainerCount=0 保证态 2 不被兜底掩盖。
// 例外（第 10 轮）：target=function 未命中时禁止整页兜底——
// 整页 HTML 含门户壳的全部内联脚本，旧兜底正是「出欠状況
// 参照」把 JS 源码铺满屏的产物来源（诊断症状 5）；未命中
// 直接回空，Dart 侧落 capture_empty 的明确失败态。
const html =
fragments.length > 0
? fragments.join('\n')
: TARGET === 'function'
? ''
: usable
.map((frame) =>
frame.doc.documentElement
? frame.doc.documentElement.outerHTML
: ''
)
.join('\n');
const frameDetails = scanned.map((frame) => ({
path: frame.path,
url: frame.url,
crossOrigin: frame.crossOrigin,
empty: frame.empty,
htmlBytes:
frame.doc && !frame.empty && frame.doc.documentElement
? utf8ByteLength(frame.doc.documentElement.outerHTML)
: 0,
tableCount:
frame.doc && !frame.empty
? frame.doc.querySelectorAll('table').length
: 0,
hitCount: frame.hits.length,
rowCount: frame.hits.reduce(
(count, table) => count + (table.rows? table.rows.length: 0),
0
),
}));
// 全局密码框兜底（整合设计③）：逐帧扫 input[type=password]，
// 不依赖 #main-frame 是否存在——原位渲染登录表单时顶层文档
// 就带密码框。URL 含 login 是另一路信号（整合设计③的双
// 识别在脚本侧合并回 onLoginPage，Dart 模型字段不变）。
const hasPasswordInput = scanned.some(
(frame) =>
frame.doc &&
frame.doc.querySelector('input[type="password"]') !== null
);
const hasLoginUrl = scanned.some((frame) =>
(frame.url || '').toLowerCase().includes('login')
);
const hasSessionTimeout = scanned.some(
(frame) =>
frame.doc &&
SESSION_TIMEOUT_PATTERN.test(
frame.doc.body? textOf(frame.doc.body): ''
)
);
let pageTerm = null;
for (const frame of scanned) {
if (!frame.doc) continue;
const term = selectedTermIn(frame.doc);
if (term) {
pageTerm = term;
break;
}
}
return {
finishReason,
elapsedMs: Date.now() - startedAt,
pageUrl: stripQuery(location.href),
pageTitle: document.title || '',
html,
fragments,
totalHtmlBytes: frameDetails.reduce(
(count, frame) => count + frame.htmlBytes,
0
),
accessibleFrames: usable.length,
crossOriginFrames: scanned.filter(
(frame) => frame.crossOrigin
).length,
hitContainerCount: totalHits(scanned),
rawRowCount: frameDetails.reduce(
(count, frame) => count + frame.rowCount,
0
),
hasPasswordInput,
hasSessionTimeout,
onLoginPage: hasPasswordInput || hasLoginUrl,
pageTerm,
frameDetails,
};
};
if (TARGET === 'function') {
return buildResult('immediate');
}
return await new Promise((resolve) => {
let settled = false;
let mutationSeen = false;
let lastMutationAt = 0;
const observers = new Map();
const finish = (reason) => {
if (settled) return;
settled = true;
observers.forEach((observer) => observer.disconnect());
resolve(buildResult(reason));
};
const observeAll = () => {
for (const frame of collectFrames()) {
if (!frame.doc || observers.has(frame.doc)) continue;
try {
const observer = new MutationObserver(() => {
mutationSeen = true;
lastMutationAt = Date.now();
observeAll();
});
observer.observe(frame.doc.documentElement, {
childList: true,
subtree: true,
characterData: true,
});
observers.set(frame.doc, observer);
} catch (error) {
// 观察失败不阻塞提取，靠超时兜底。
}
}
};
observeAll();
const tick = () => {
if (settled) return;
const elapsed = Date.now() - startedAt;
const hits = totalHits(scan());
const quietFor =
lastMutationAt === 0? elapsed: Date.now() - lastMutationAt;
const mutationGatePassed =
!WAIT_MUTATION_FIRST || mutationSeen || elapsed >= 1500;
if (
hits > 0 &&
mutationGatePassed &&
quietFor >= QUIET_MS &&
elapsed >= QUIET_MS
) {
finish(mutationSeen? 'hit_after_mutation': 'hit');
return;
}
if (elapsed >= TIMEOUT_MS) {
finish(hits > 0? 'hit_timeout': 'timeout');
return;
}
setTimeout(tick, 100);
};
tick();
});
''';

/// 页面结构快照脚本（脱敏导出）。无参数。
/// 脱敏规则：删 script/style/noscript/iframe/frame/link/meta/base 与
/// 注释节点；属性只保留 id/class/name/role/type/colspan/rowspan/
/// headers 与 data-*（值中数字替 0），href/src/action 只留路径；
/// 文本节点保留结构性关键词原样，其余按字符类型替换（数字→0、
/// 字母→x、其余文字→文，空白与常用标点保留），保留长度特征。
const portalSnapshotFunctionBody = r'''
const KEYWORDS = [
'お知らせ', '休講', '補講', '教室変更', '時間割',
'履修登録状況照会', '履修登録', '履修', '前期', '後期',
'日付', '掲載日', '公開日', '掲示日', '投稿日',
'タイトル', '件名', '表題', '標題',
'星期', '曜日', '時限',
'１限', '２限', '３限', '４限', '５限', '６限', '７限',
'1限', '2限', '3限', '4限', '5限', '6限', '7限',
'月', '火', '水', '木', '金', '土', '日',
].sort((a, b) => b.length - a.length);
const KEEP_ATTRIBUTES = new Set([
'id', 'class', 'name', 'role', 'type', 'colspan', 'rowspan', 'headers',
]);
const stripQuery = (raw) => {
if (!raw) return '';
try {
const parsed = new URL(raw, location.href);
return parsed.origin + parsed.pathname;
} catch (error) {
return String(raw).split('?')[0].split('#')[0];
}
};
const pathOnly = (raw) => {
if (!raw) return '';
try {
return new URL(raw, location.href).pathname;
} catch (error) {
return '';
}
};
const collectFrames = () => {
const frames = [];
const visit = (doc, path) => {
frames.push({
path,
doc,
url: stripQuery(doc.location? doc.location.href: ''),
});
const elements = Array.from(doc.querySelectorAll('iframe,frame'));
elements.forEach((element, index) => {
const childPath =
path + '/' + element.tagName.toLowerCase() + '[' + index + ']';
let childDoc = null;
try {
childDoc = element.contentDocument;
} catch (error) {
childDoc = null;
}
if (childDoc) {
visit(childDoc, childPath);
} else {
frames.push({
path: childPath,
doc: null,
url: stripQuery(element.getAttribute('src') || ''),
});
}
});
};
visit(document, 'top');
return frames;
};
const sanitizeText = (text) => {
let output = '';
let index = 0;
while (index < text.length) {
let matched = null;
for (const keyword of KEYWORDS) {
if (text.startsWith(keyword, index)) {
matched = keyword;
break;
}
}
if (matched) {
output += matched;
index += matched.length;
continue;
}
const character = text[index];
if (/[0-9０-９]/.test(character)) {
output += '0';
} else if (/[a-zA-Zａ-ｚＡ-Ｚ]/.test(character)) {
output += 'x';
} else if (/\s/.test(character)) {
output += character;
} else if ('、。・：；！？％%／/（）「」【】-:：ー'.includes(character)) {
output += character;
} else {
output += '文';
}
index += 1;
}
return output;
};
const removeComments = (node) => {
for (const child of Array.from(node.childNodes)) {
if (child.nodeType === 8) {
child.remove();
} else if (child.nodeType === 1) {
removeComments(child);
}
}
};
const sanitizeDocument = (doc) => {
const clone = doc.documentElement.cloneNode(true);
clone
.querySelectorAll('script,style,noscript,iframe,frame,link,meta,base')
.forEach((node) => node.remove());
removeComments(clone);
const elements = [clone,...Array.from(clone.querySelectorAll('*'))];
for (const element of elements) {
for (const attribute of Array.from(element.attributes || [])) {
const name = attribute.name.toLowerCase();
if (KEEP_ATTRIBUTES.has(name) || name.startsWith('data-')) {
element.setAttribute(
name,
attribute.value.replace(/[0-9０-９]/g, '0')
);
} else if (
name === 'href' ||
name === 'src' ||
name === 'action'
) {
element.setAttribute(name, pathOnly(attribute.value));
} else {
element.removeAttribute(attribute.name);
}
}
}
const walker = doc.createTreeWalker(clone, NodeFilter.SHOW_TEXT);
const textNodes = [];
while (walker.nextNode()) textNodes.push(walker.currentNode);
for (const node of textNodes) {
node.nodeValue = sanitizeText(node.nodeValue || '');
}
return clone;
};
const frames = collectFrames();
return {
frameCount: frames.length,
frames: frames.map((frame) => ({
framePath: frame.path,
url: frame.url,
tableCount: frame.doc
? frame.doc.querySelectorAll('table').length
: 0,
html: frame.doc? sanitizeDocument(frame.doc).outerHTML: '',
})),
};
''';

/// main-frame 就绪等待脚本（第 8 轮；第 9 轮双向可中止重做）。
/// 参数：target（'schedule' | 'notices'）、timeoutMs、quietMs、
/// mode（'load' | 'reload'）、waitId（双向中止钩子的唯一键）、
/// baselineId / skipBaselineMark（reload 基线：调用方已提前
/// 用 [portalBaselineMarkFunctionBody] 打过标记时为 true，
/// 本脚本只认不打）。
///
/// 候选（第 9 轮扩展）：`#main-frame` 元素自身（路径
/// 'top/#main-frame'，命中只看其子树——门户可能不用 iframe、
/// 直接把内容注入这个 div）、`#main-frame` 内的 iframe/frame
/// 文档、以及这些文档的递归子帧（iframe 内再套 frameset 时
/// 目标表在孙文档里）；页面没有 `#main-frame` 时退回全部帧。
/// 候选每轮（100ms）重新查询，门户重写 #main-frame 的
/// innerHTML 把 iframe 元素整个换掉也跟得上（第 9 轮①）；
/// 起始状态按文档对象本身记（不是按路径下标），元素换位、
/// 路径错位不影响「文档被替换」的判定；MutationObserver
/// 随等待中新出现的文档补挂，不只盯起始那批文档。
///
/// 就绪条件（load/reload 通用，第 9 轮②④）：候选文档 URL 非
/// 空白、内容根（#main-frame 候选为该元素，其余为 body）有
/// 子元素、readyState 为 complete，或 interactive 且 DOM 已
/// 静默停稳（防导航过渡期的半成品文档被误判就绪）；候选范围
/// 内无可见的加载遮罩（.loading/.spinner/.blockUI/#loading/
/// .now-loading/[aria-busy=true] 选择器集与「読み込み中」等
/// 短文本启发式；真实快照里门户每个 portlet 与 #main-frame
/// 本身都带 class=loading 的加载指示，遮罩没消失时 DOM 静默
/// 不算停稳）。在此之上：load 模式要求文档相对等待开始已被
/// 替换、或开始时目标已在（稳态接受）、或变更停稳后目标在；
/// reload 模式（学期切换后）要求文档无基线标记（导航产生的
/// 新文档）或带基线标记的原文档变更停稳，不接受旧学期
/// 「在且安静」冒充切换完成。
/// 回传：ready、finishReason（ready / ready_after_reload /
/// timeout）、elapsedMs、就绪帧的 framePath/frameUrl、等待
/// 开始与结束时的页面已选学期 termAtStart/pageTerm（第 9 轮
/// ④：reload 后学期到底切没切过去，诊断里直接对照）、每帧
/// 诊断（path/url/crossOrigin/htmlBytes/tableCount/hitCount）。
const portalMainFrameWaitFunctionBody = r'''
const TARGET = typeof target === 'string'? target: 'schedule';
const TIMEOUT_MS = typeof timeoutMs === 'number'? timeoutMs: 12000;
const QUIET_MS = typeof quietMs === 'number'? quietMs: 150;
const MODE = typeof mode === 'string'? mode: 'load';
const WAIT_ID =
typeof waitId === 'string' && waitId? waitId: null;
const SKIP_BASELINE_MARK =
typeof skipBaselineMark!== 'undefined' && skipBaselineMark === true;
const BASELINE_ID =
typeof baselineId === 'string' && baselineId
? baselineId
: WAIT_ID || 'melos-wait';
const startedAt = Date.now();
const normalize = (value) =>
String(value || '').replace(/\s+/g, '').replace(/　/g, '');
const textOf = (element) =>
element.innerText!== undefined && element.innerText!== null
? element.innerText
: (element.textContent || '');
const stripQuery = (raw) => {
if (!raw) return '';
try {
const parsed = new URL(raw, location.href);
return parsed.origin + parsed.pathname;
} catch (error) {
return String(raw).split('?')[0].split('#')[0];
}
};
const isBlankUrl = (url) =>
!url || url === 'about:blank' || url.endsWith('/nullblank') ||
url === 'nullblank';
// 课表形状与提取脚本同口径（第 12 轮：星期整格精确匹配；
// 时段接受行首第一格 th/td，保留行内 th 旧口径）。
const isScheduleTable = (table) => {
const rows = Array.from(table.rows);
const hasWeekdays = rows.some((row) => {
const labels = Array.from(row.cells).map((cell) =>
normalize(textOf(cell))
);
return ['月', '火', '水', '木', '金', '土'].every((day) =>
labels.some((label) =>
label === day || label === day + '曜' || label === day + '曜日'
)
);
});
const hasPeriods = rows.some((row) => {
const cells = Array.from(row.cells);
if (cells.length > 0 &&
/^第?[1-5]時?限/.test(normalize(textOf(cells[0])))) {
return true;
}
return Array.from(row.querySelectorAll('th')).some((cell) =>
/^第?[1-5]時?限/.test(normalize(textOf(cell)))
);
});
return hasWeekdays && hasPeriods;
};
const isNoticeTable = (table) => {
const row = table.rows[0];
if (!row) return false;
const headers = Array.from(row.cells).map((cell) =>
normalize(textOf(cell))
);
const hasDate = headers.some((header) =>
['日付', '掲載日', '公開日', '掲示日', '投稿日'].some((label) =>
header.includes(label)
)
);
const hasTitle = headers.some((header) =>
['タイトル', '件名', '表題', '標題'].some((label) =>
header.includes(label)
)
);
const hasDateTitleRow = Array.from(table.rows).slice(1).some(
(dataRow) =>
dataRow.cells.length >= 2 &&
/^\d{4}[/-]\d{1,2}[/-]\d{1,2}/.test(
normalize(textOf(dataRow.cells[0]))
) &&
normalize(textOf(dataRow.cells[1])).length > 0
);
return (hasDate && hasTitle) || hasDateTitleRow;
};
const isTargetTable = (table) =>
TARGET === 'notices'? isNoticeTable(table): isScheduleTable(table);
// 候选帧每轮重新查询（第 9 轮①）：门户重写 #main-frame 的
// innerHTML 会销毁旧 iframe 元素、建新元素，缓存元素引用只会
// 盯住脱离文档的死节点。这里每次都从当前文档重新收集：
// #main-frame 元素自身（内容可能直接注入 div、不经 iframe）、
// 其内 iframe、以及递归子帧（frameset 嵌套）。
const collectCandidates = () => {
const mainFrame = document.querySelector('#main-frame');
const candidates = [];
if (mainFrame) {
candidates.push({
path: 'top/#main-frame',
doc: document,
scopeEl: mainFrame,
url: stripQuery(document.location? document.location.href: ''),
insideMain: true,
});
}
const visit = (doc, path, insideMain) => {
const elements = Array.from(doc.querySelectorAll('iframe,frame'));
elements.forEach((element, index) => {
const childPath =
path + '/' + element.tagName.toLowerCase() + '[' + index + ']';
const childInsideMain =
insideMain || (mainFrame? mainFrame.contains(element): false);
let childDoc = null;
try {
childDoc = element.contentDocument;
} catch (error) {
childDoc = null;
}
candidates.push({
path: childPath,
doc: childDoc,
scopeEl: null,
url: childDoc
? stripQuery(childDoc.location? childDoc.location.href: '')
: stripQuery(element.getAttribute('src') || ''),
insideMain: childInsideMain,
});
if (childDoc) visit(childDoc, childPath, childInsideMain);
});
};
visit(document, 'top', false);
if (mainFrame) {
const scoped = candidates.filter((candidate) => candidate.insideMain);
return scoped.length > 0? scoped: candidates;
}
return candidates;
};
const tablesIn = (candidate) => {
const root = candidate.scopeEl || candidate.doc;
if (!root) return [];
return Array.from(root.querySelectorAll('table'));
};
const hitsIn = (candidate) => tablesIn(candidate).filter(isTargetTable);
// 可见 loading 判定（第 9 轮④）：真实快照里门户每个 portlet
// 与 #main-frame 本身都带 class=loading 的加载指示元素，门户
// 用显示/隐藏切换它。只按计算样式判可见（不看布局盒：无头
// 视口与 jsdom 都没有可靠布局），遮罩还在就不算停稳。
const LOADING_SELECTORS =
'.loading, .spinner, .blockUI, #loading, .now-loading, ' +
'[aria-busy="true"]';
const LOADING_TEXT_PATTERN = /^(読み込み中|処理中|Loading)/;
const isVisibleElement = (element) => {
const view = element.ownerDocument.defaultView;
if (!view) return false;
const style = view.getComputedStyle(element);
return style.display !== 'none' && style.visibility !== 'hidden';
};
const hasVisibleLoading = (candidate) => {
const root = candidate.scopeEl || candidate.doc;
if (!root) return false;
if (
Array.from(root.querySelectorAll(LOADING_SELECTORS)).some(
isVisibleElement
)
) {
return true;
}
// 短文本启发式（第 9 轮补充②④）：无类名的加载提示元素
// （只有「読み込み中…」几个字）也要算遮罩。只认叶子元素
// 且文本短，避免把含该词的正文段落误判成遮罩。
return Array.from(root.querySelectorAll('div, span, p')).some(
(element) => {
if (element.children.length > 0) return false;
const text = (element.textContent || '').trim();
return (
text.length > 0 &&
text.length <= 20 &&
LOADING_TEXT_PATTERN.test(text) &&
isVisibleElement(element)
);
}
);
};
const termFromText = (value) => {
const text = normalize(value);
const first = text.includes('前期');
const second = text.includes('後期');
if (first === second) return null;
return first? 'first': 'second';
};
const selectedTermIn = (doc) => {
for (const element of doc.querySelectorAll(
'input:checked,option:checked,[aria-selected="true"],' +
'[aria-pressed="true"],.active,.selected'
)) {
const labels = element.labels
? Array.from(element.labels).map((label) => textOf(label))
: [];
const ownText = [textOf(element), element.value || '',...labels]
.join(' ');
const ownTerm = termFromText(ownText);
if (ownTerm) return ownTerm;
if (element.parentElement) {
const parentTerm = termFromText(textOf(element.parentElement));
if (parentTerm) return parentTerm;
}
}
return null;
};
const pageTermIn = (candidates) => {
for (const candidate of candidates) {
if (!candidate.doc) continue;
const term = selectedTermIn(candidate.doc);
if (term) return term;
}
return null;
};
return await new Promise((resolve) => {
let settled = false;
let mutationSeen = false;
let lastMutationAt = 0;
let tickTimer = null;
const observers = [];
const observedDocs = new Set();
// reload 基线（第 9 轮补充②③）：等待开始时给现存文档打上
// 基线标记（调用方已提前注入时 skip，只认不打），旧文档
// 冒充新内容就无处遁形——带标记的文档必须真变更并停稳，
// 未带标记的才是导航产生的新文档。标记是 Document 对象
// 上的属性，同文档重渲染不丢、新文档天然没有。
const markBaseline = () => {
const docs = new Set([document]);
for (const candidate of collectCandidates()) {
if (candidate.doc) docs.add(candidate.doc);
}
for (const doc of docs) {
try {
doc.__melosBaselineId = BASELINE_ID;
} catch (error) {
// 只读文档打不上标记时退回起始状态判定，不阻塞等待。
}
}
};
if (MODE === 'reload' && !SKIP_BASELINE_MARK) markBaseline();
const isBaselineDoc = (doc) => {
try {
return doc.__melosBaselineId === BASELINE_ID;
} catch (error) {
return false;
}
};
// 起始状态按文档对象记（第 9 轮①）：路径下标在 iframe 被
// 换掉/增删时会错位，文档对象不会。等待开始后才第一次出现
// 的文档一律算「已被替换」。
const startByDoc = new Map();
const recordStart = (initial) => {
for (const candidate of collectCandidates()) {
if (!candidate.doc || startByDoc.has(candidate.doc)) continue;
startByDoc.set(candidate.doc, {
url: candidate.url,
hitCount: hitsIn(candidate).length,
initial,
});
}
};
recordStart(true);
const termAtStart = pageTermIn(collectCandidates());
const observeDoc = (doc) => {
if (!doc || !doc.documentElement || observedDocs.has(doc)) return;
observedDocs.add(doc);
try {
const observer = new MutationObserver(() => {
mutationSeen = true;
lastMutationAt = Date.now();
});
observer.observe(doc.documentElement, {
childList: true,
subtree: true,
characterData: true,
});
observers.push(observer);
} catch (error) {
// 观察失败不阻塞等待，靠轮询兜底。
}
};
// 观察器随新文档补挂（第 9 轮①）：起始那批文档被换掉后，
// 新文档的变更也要能进 mutationSeen，否则 reload 模式的
// 「变更停稳」判定永远等不到。
const observeCandidates = () => {
observeDoc(document);
for (const candidate of collectCandidates()) {
if (candidate.doc) observeDoc(candidate.doc);
}
};
observeCandidates();
const mutationSettled = () =>
mutationSeen && Date.now() - lastMutationAt >= QUIET_MS;
// 文档就绪（第 9 轮②）：URL 非空白、内容根有子元素、
// readyState 已完成，或交互态但 DOM 已静默停稳——导航过渡
// 期的 about:blank 中间文档与半成品文档都进不来。
const docReady = (candidate, elapsed) => {
const doc = candidate.doc;
if (!doc || isBlankUrl(candidate.url)) return false;
const root = candidate.scopeEl || doc.body;
if (!root || root.childElementCount === 0) return false;
if (doc.readyState === 'complete') return true;
if (doc.readyState === 'interactive') {
return mutationSeen? mutationSettled(): elapsed >= QUIET_MS;
}
return false;
};
const finish = (ready, reason, readyFrame) => {
if (settled) return;
settled = true;
if (tickTimer !== null) {
clearTimeout(tickTimer);
tickTimer = null;
}
observers.forEach((observer) => observer.disconnect());
if (WAIT_ID && typeof window !== 'undefined') {
const hooks = window.__melosAbortHooks;
if (hooks && hooks[WAIT_ID] === abortFn) delete hooks[WAIT_ID];
}
const candidates = collectCandidates();
const frames = candidates.map((candidate) => ({
path: candidate.path,
url: candidate.url,
crossOrigin: !candidate.doc,
htmlBytes: candidate.doc
? (candidate.scopeEl
? candidate.scopeEl.innerHTML.length
: candidate.doc.documentElement
? candidate.doc.documentElement.outerHTML.length
: 0)
: 0,
tableCount: candidate.doc? tablesIn(candidate).length: 0,
hitCount: candidate.doc? hitsIn(candidate).length: 0,
}));
resolve({
ready,
finishReason: reason,
elapsedMs: Date.now() - startedAt,
framePath: readyFrame? readyFrame.path: null,
frameUrl: readyFrame? readyFrame.url: null,
pageTerm: pageTermIn(
readyFrame? [readyFrame,...candidates]: candidates
),
termAtStart,
frames,
});
};
const tick = () => {
if (settled) return;
recordStart(false);
observeCandidates();
const elapsed = Date.now() - startedAt;
// 壳页顶层文档的可见遮罩对全部候选生效（第 9 轮 W7 修正）：
// 遮罩多是 #main-frame 的兄弟节点，逐候选按各自作用域查
// 会漏掉它、把半成品误判停稳。
const topLoading = hasVisibleLoading({ scopeEl: null, doc: document });
for (const candidate of collectCandidates()) {
if (!candidate.doc) continue;
const start = startByDoc.get(candidate.doc);
const changed =
!start || !start.initial || start.url !== candidate.url ||
(MODE === 'reload' && !isBaselineDoc(candidate.doc));
const hits = hitsIn(candidate).length;
if (hits === 0) continue;
if (!docReady(candidate, elapsed)) continue;
if (topLoading) continue;
if (hasVisibleLoading(candidate)) continue;
if (MODE === 'reload') {
if (changed || mutationSettled()) {
finish(true, 'ready_after_reload', candidate);
return;
}
} else if (
changed || (start && start.hitCount > 0) || mutationSettled()
) {
// changed：等待期间文档被替换/URL 已变（功能页刚加载
// 进来）；start.hitCount > 0：等待开始时内容就已就绪
// （深链点击在等待启动前就完成了加载），稳态接受；
// mutationSettled：内容由页内脚本在本页文档里注入
// （如直接写进 #main-frame 的 div）后停稳。
finish(true, 'ready', candidate);
return;
}
}
if (elapsed >= TIMEOUT_MS) {
finish(false, 'timeout', null);
return;
}
tickTimer = setTimeout(tick, 100);
};
// 双向中止钩子（第 9 轮补充②①）：Dart 侧任务取消时经
// evaluateJavascript 调 window.__melosAbortHooks[waitId]()，
// 这里立刻断开全部观察器、清掉定时器并以 aborted 结论
// resolve，Dart 侧不必等满脚本超时或 IPC 往返。
const abortFn = () => finish(false, 'aborted', null);
if (WAIT_ID && typeof window !== 'undefined') {
window.__melosAbortHooks = window.__melosAbortHooks || {};
window.__melosAbortHooks[WAIT_ID] = abortFn;
}
tick();
});
''';

/// reload 基线标记脚本（第 9 轮）。参数：baselineId。
///
/// 在点击深链/切换学期之前注入：给当前顶层文档与全部同源
/// 子帧文档打上 `__melosBaselineId` 标记。之后的 reload 等待
/// 以 skipBaselineMark=true + 同一 baselineId 启动，带标记的
/// 是「动作前就存在的旧文档」、未带标记的是动作后导航产生
/// 的新文档——顺序固定为 打基线 → 触发动作 → 轮询观察，
/// 杜绝等待启动慢半拍把新文档误标成基线的竞态。
const portalBaselineMarkFunctionBody = r'''
const BASELINE_ID =
typeof baselineId === 'string'? baselineId: '';
const visit = (doc) => {
try {
doc.__melosBaselineId = BASELINE_ID;
} catch (error) {
// 只读文档打不上标记时跳过，等待侧退回起始状态判定。
}
for (const element of doc.querySelectorAll('iframe,frame')) {
try {
if (element.contentDocument) visit(element.contentDocument);
} catch (error) {
// 跨源帧进不去，跳过。
}
}
};
visit(document);
return true;
''';

/// 子功能点击脚本（第 12 轮从 portal_web_view 内联体抽出并
/// 改口径）。参数：target（要点的菜单/链接文本）。回传
/// {clicked, count}：count 是本次命中的可见同名元素总数
/// （进诊断日志，Dart 侧存 lastClickMatchCount）。
///
/// 第 12 轮口径变更：旧实现要求命中恰为 1 才点——真实门户
/// 「履修登録状況照会」恒有 2 个同名可点击元素（绿色子菜单
/// ＋左侧「よく使うメニュー」），深链因此永远点不动。改为
/// 确定性优先序点第一个：主文档优先于 iframe 文档；同文档
/// 内优先位于菜单/导航容器（header/nav/[class*=menu]/
/// [id*=menu] 祖先）的元素；祖先包装去重（外层包含内层
/// 命中时只留内层，点真正承载动作的内层）。命中判定不变：
/// normalize(innerText) 与目标精确相等且元素可见。
const portalClickTargetFunctionBody = r'''
const TARGET = typeof target === 'string'? target: '';
const normalize = (value) =>
String(value || '').replace(/\s+/g, ' ').trim();
const textOf = (element) =>
element.innerText!== undefined && element.innerText!== null
? element.innerText
: (element.textContent || '');
const collectDocs = () => [
document,
...Array.from(document.querySelectorAll('iframe,frame'))
.map((frame) => frame.contentDocument)
.filter((frameDocument) => frameDocument !== null)
];
const CLICKABLE =
'a,button,[role="button"],[role="menuitem"],[onclick],' +
'input[type="button"],input[type="submit"]';
const inMenuContainer = (element) =>
element.closest('header,nav,[class*="menu" i],[id*="menu" i]') !==
null;
const found = [];
collectDocs().forEach((doc, docIndex) => {
for (const element of doc.querySelectorAll(CLICKABLE)) {
if (element.getClientRects().length === 0) continue;
const label = textOf(element) || element.value || '';
if (normalize(label) !== normalize(TARGET)) continue;
found.push({element, docIndex, menu: inMenuContainer(element)});
}
});
const rawCount = found.length;
const deduped = found.filter((candidate) =>
!found.some((other) =>
other.element !== candidate.element &&
candidate.element.contains(other.element)
)
);
deduped.sort((a, b) =>
a.docIndex - b.docIndex || (a.menu === b.menu? 0: a.menu? -1: 1)
);
if (deduped.length === 0) return {clicked: false, count: rawCount};
deduped[0].element.click();
return {clicked: true, count: rawCount};
''';

/// 到达标题等待脚本（第 12 轮从 portal_web_view 内联体抽出
/// 并改口径）。参数：title、timeoutMs（默认 8000）。回传
/// bool（是否判定到达）。
///
/// 第 12 轮口径变更：①文档 title 比较前先剥尾部方括号后缀
/// ——真实门户是「履修登録状況照会 [CampusSquare]」，旧实现
/// 精确比对永远失败；②改轮询式检查（250ms 一轮、每轮重新
/// collect 文档集），MutationObserver 只作加速且随文档集
/// 变化补挂——旧实现把 observer 挂在等待开始时的文档上，
/// iframe 导航换文档后 observer 随旧文档一起失效；③到达
/// 补充信号：任一文档中存在非可点击元素（不匹配点击选择
/// 器、且不在任何可点击祖先内，即 iframe 内的静态标题栏，
/// 其 tag/class 未知、非 h1-h3）文本与目标精确相等也算到达。
const portalTitleWaitFunctionBody = r'''
const TITLE = typeof title === 'string'? title: '';
const TIMEOUT_MS = typeof timeoutMs === 'number'? timeoutMs: 8000;
const normalize = (value) =>
String(value || '').replace(/\s+/g, ' ').trim();
const stripBracketSuffix = (value) =>
normalize(value).replace(/(\s*(\[[^\]]*\]|【[^】]*】)\s*)+$/, '');
const expected = normalize(TITLE);
const textOf = (element) =>
element.innerText!== undefined && element.innerText!== null
? element.innerText
: (element.textContent || '');
const CLICKABLE =
'a,button,[role="button"],[role="menuitem"],[onclick],' +
'input[type="button"],input[type="submit"]';
const collectDocs = () => [
document,
...Array.from(document.querySelectorAll('iframe,frame'))
.map((frame) => frame.contentDocument)
.filter((frameDocument) => frameDocument !== null)
];
const matchesIn = (doc) => {
if (stripBracketSuffix(doc.title || '') === expected) return true;
for (const element of doc.querySelectorAll(
'h1,h2,h3,[role="heading"],.portlet-title,.page-title'
)) {
if (normalize(textOf(element)) === expected) return true;
}
// 同名可点击元素（子菜单链接等）：静态扫描要排除「包着
// 它的祖先元素」——li/div 包装层的全文会恰等于目标文本，
// 不排除会在根本没导航时误判到达。
const twins = Array.from(doc.querySelectorAll(CLICKABLE))
.filter((element) =>
normalize(textOf(element) || element.value || '') === expected
);
for (const element of doc.querySelectorAll('*')) {
if (element.getClientRects().length === 0) continue;
if (element.closest(CLICKABLE) !== null) continue;
const raw = textOf(element);
if (raw.length > expected.length + 64) continue;
if (normalize(raw) !== expected) continue;
if (twins.some((twin) => element.contains(twin))) continue;
return true;
}
return false;
};
const matches = () => collectDocs().some(matchesIn);
if (matches()) return true;
return await new Promise((resolve) => {
let settled = false;
const observers = new Map();
const finish = (value) => {
if (settled) return;
settled = true;
observers.forEach((observer) => observer.disconnect());
clearInterval(timer);
resolve(value);
};
const observeAll = () => {
for (const doc of collectDocs()) {
if (observers.has(doc)) continue;
try {
const observer = new MutationObserver(() => {
if (matches()) finish(true);
});
observer.observe(doc.documentElement, {
childList: true,
subtree: true,
characterData: true
});
observers.set(doc, observer);
} catch (error) {
// 观察失败不阻塞等待，靠轮询兜底。
}
}
};
observeAll();
const startedAt = Date.now();
const timer = setInterval(() => {
observeAll();
if (matches()) {
finish(true);
return;
}
if (Date.now() - startedAt >= TIMEOUT_MS) finish(false);
}, 250);
});
''';
