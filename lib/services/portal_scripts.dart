/// 门户页内注入脚本（第 7 轮）。
///
/// 两个脚本都经 `callAsyncJavaScript` 执行（不是 evaluateJavascript）：
/// 参数以同名变量注入函数体，函数体最后 `return` 的值回传 Dart。
///
/// * [portalExtractionFunctionBody]：目标容器提取。替换第 6 轮的
/// 「外部轮询探针＋整页抓取」——脚本在页内遍历顶层与同源帧文档，
/// 按解析器已知的目标表形状找容器；立即命中直接回，未命中用
/// MutationObserver 等内容出现，命中后静默 150ms 再提取（防只
/// 抓到第一行），5000ms 超时兜底回完整帧诊断。回传 JSON 含每帧
/// 诊断（路径/去 query 的 URL/字节数/表数/命中数/行数）、总字节、
/// 命中容器数、登录页标记、页面已选学期——Dart 侧据此做四态判定
/// （见 models/capture_diagnostics.dart），不再靠现象反推断点。
///
/// * [portalSnapshotFunctionBody]：「ページ構造を書き出す」调试导出。
/// 递归遍历同源帧，cloneNode 后脱敏（删 script/style 等、属性
/// 白名单、文本按字符类型替换但保留结构性关键词），回传可直接
/// 落盘的帧结构 JSON，供日后把真实页面结构做成测试夹具。
///
/// * [portalMainFrameWaitFunctionBody]：main-frame 就绪等待
/// （第 8 轮）。2026-12-16 真机导出的真实快照证明：门户首页只是
/// portlet 外壳，功能页不在顶层文档里——功能内容由门户 JS 异步
/// 加载进 `#main-frame` portlet 内部的 iframe，导出那一刻该
/// iframe 还是空白（url 为 nullblank、body 全空）。抓取若在
/// iframe 内容到达前执行、或只读顶层文档，必然抓到空壳。本脚本
/// 在页内等到双条件同时成立才返回：目标 iframe 的文档 URL 已变
/// （不再是空白页）且目标形状的表/容器已出现在该 iframe 文档
/// 内；学期切换后的重载等待用 reload 模式（文档被替换、或变更
/// 出现并静默下来后判命中）。超时兜底回 ready=false 与帧级诊断，
/// 由 Dart 侧决定继续提取还是记失败。
///
/// 目标表形状与既有解析器/旧探针完全同口径（课表：同一行内
/// 月火水木金土 齐全＋时限表头行；通知：首行日期・标题表头，或
/// 数据行「日期＋标题」形），不发明新选择器。文本读取统一走
/// textOf：浏览器用 innerText，jsdom 等无 innerText 的环境退回
/// textContent（tool/js_checks 的等价验证靠此跑通）。
library;

/// 提取脚本。参数：target（'schedule' | 'notices' | 'function'）、
/// timeoutMs、quietMs、waitMutationFirst（学期切换刚触发刷新时为
/// true：先等到第一次 DOM 变更或 1500ms 再开始判命中，防止抓到
/// 切换前的旧学期表）。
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
const isScheduleTable = (table) => {
const rows = Array.from(table.rows);
const hasWeekdays = rows.some((row) => {
const labels = Array.from(row.cells).map((cell) =>
normalize(textOf(cell))
);
return ['月', '火', '水', '木', '金', '土'].every((day) =>
labels.some((label) => label.startsWith(day))
);
});
const hasPeriods = rows.some((row) =>
Array.from(row.querySelectorAll('th')).some((cell) =>
/^第?[1-5]時?限/.test(normalize(textOf(cell)))
)
);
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
const scan = () =>
collectFrames().map((frame) => ({
...frame,
hits: frame.doc? hitsIn(frame.doc): [],
}));
const totalHits = (scanned) =>
scanned.reduce((count, frame) => count + frame.hits.length, 0);
const buildResult = (finishReason) => {
const scanned = scan();
const hasHits = scanned.some((frame) => frame.hits.length > 0);
const docsForHtml = hasHits
? scanned.filter(
(frame) => frame.path === 'top' || frame.hits.length > 0
)
: scanned.filter((frame) => frame.doc);
const seen = new Set();
const htmlParts = [];
for (const frame of docsForHtml) {
if (!frame.doc || seen.has(frame.doc)) continue;
seen.add(frame.doc);
htmlParts.push(
frame.doc.documentElement? frame.doc.documentElement.outerHTML: ''
);
}
const frameDiagnostics = scanned.map((frame) => ({
path: frame.path,
url: frame.url,
crossOrigin: frame.crossOrigin,
htmlBytes:
frame.doc && frame.doc.documentElement
? frame.doc.documentElement.outerHTML.length
: 0,
tableCount: frame.doc
? frame.doc.querySelectorAll('table').length
: 0,
hitCount: frame.hits.length,
rowCount: frame.hits.reduce(
(count, table) => count + (table.rows? table.rows.length: 0),
0
),
}));
const onLoginPage = scanned.some(
(frame) =>
frame.doc &&
frame.doc.querySelector('input[name="userName"]') &&
frame.doc.querySelector('input[name="password"]')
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
html: htmlParts.join('\n'),
totalHtmlBytes: frameDiagnostics.reduce(
(count, frame) => count + frame.htmlBytes,
0
),
accessibleFrameCount: scanned.filter((frame) => frame.doc).length,
crossOriginFrameCount: scanned.filter(
(frame) => frame.crossOrigin
).length,
hitContainerCount: totalHits(scanned),
rawRowCount: frameDiagnostics.reduce(
(count, frame) => count + frame.rowCount,
0
),
onLoginPage,
pageTerm,
frames: frameDiagnostics,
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

/// main-frame 就绪等待脚本（第 8 轮）。参数：target
/// （'schedule' | 'notices'）、timeoutMs、quietMs、mode
/// （'load' | 'reload'）。
///
/// 候选帧：顶层文档里 `#main-frame` portlet 内的 iframe 优先；
/// 没有时退回顶层文档的全部 iframe（快照里 main-frame 的 iframe
/// 是顶层文档的直接 iframe，这与快照的帧路径口径一致）。
/// load 模式的就绪条件（双条件，缺一不可）：某候选帧的文档相对
/// 等待开始时已被替换或 URL 已变、URL 不是空白页、且目标形状
/// 在该帧文档内命中。reload 模式（学期切换后）：目标命中且文档
/// 被替换，或文档内变更出现并静默 quietMs。
/// 回传：ready、finishReason（ready / ready_after_reload /
/// timeout）、elapsedMs、就绪帧的 framePath/frameUrl、每帧诊断
/// （path/url/crossOrigin/htmlBytes/tableCount/hitCount）。
const portalMainFrameWaitFunctionBody = r'''
const TARGET = typeof target === 'string'? target: 'schedule';
const TIMEOUT_MS = typeof timeoutMs === 'number'? timeoutMs: 12000;
const QUIET_MS = typeof quietMs === 'number'? quietMs: 150;
const MODE = typeof mode === 'string'? mode: 'load';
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
const isScheduleTable = (table) => {
const rows = Array.from(table.rows);
const hasWeekdays = rows.some((row) => {
const labels = Array.from(row.cells).map((cell) =>
normalize(textOf(cell))
);
return ['月', '火', '水', '木', '金', '土'].every((day) =>
labels.some((label) => label.startsWith(day))
);
});
const hasPeriods = rows.some((row) =>
Array.from(row.querySelectorAll('th')).some((cell) =>
/^第?[1-5]時?限/.test(normalize(textOf(cell)))
)
);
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
return TARGET === 'notices'
? tables.filter(isNoticeTable)
: tables.filter(isScheduleTable);
};
const candidateFrames = () => {
const all = Array.from(document.querySelectorAll('iframe,frame'));
const mainFrame = document.querySelector('#main-frame');
const inside = mainFrame
? all.filter((element) => mainFrame.contains(element))
: [];
const chosen = inside.length > 0? inside: all;
return chosen.map((element) => {
const index = all.indexOf(element);
let doc = null;
try {
doc = element.contentDocument;
} catch (error) {
doc = null;
}
return {
element,
path: 'top/' + element.tagName.toLowerCase() + '[' + index + ']',
doc,
url: doc? stripQuery(doc.location? doc.location.href: '')
: stripQuery(element.getAttribute('src') || ''),
};
});
};
return await new Promise((resolve) => {
let settled = false;
let mutationSeen = false;
let lastMutationAt = 0;
const observers = [];
const startState = new Map();
const recordStart = () => {
for (const frame of candidateFrames()) {
if (!startState.has(frame.path)) {
startState.set(frame.path, {
doc: frame.doc,
url: frame.url,
hitCount: frame.doc? hitsIn(frame.doc).length: 0,
});
}
}
};
recordStart();
const observeDoc = (doc) => {
if (!doc || !doc.documentElement) return;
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
observeDoc(document);
for (const frame of candidateFrames()) {
if (frame.doc) observeDoc(frame.doc);
}
const finish = (ready, reason, readyFrame) => {
if (settled) return;
settled = true;
observers.forEach((observer) => observer.disconnect());
const frames = candidateFrames().map((frame) => ({
path: frame.path,
url: frame.url,
crossOrigin: !frame.doc,
htmlBytes:
frame.doc && frame.doc.documentElement
? frame.doc.documentElement.outerHTML.length
: 0,
tableCount: frame.doc
? frame.doc.querySelectorAll('table').length
: 0,
hitCount: frame.doc? hitsIn(frame.doc).length: 0,
}));
resolve({
ready,
finishReason: reason,
elapsedMs: Date.now() - startedAt,
framePath: readyFrame? readyFrame.path: null,
frameUrl: readyFrame? readyFrame.url: null,
frames,
});
};
const tick = () => {
if (settled) return;
recordStart();
const elapsed = Date.now() - startedAt;
for (const frame of candidateFrames()) {
if (!frame.doc) continue;
const start = startState.get(frame.path) ||
{doc: null, url: '', hitCount: 0};
const changed =
frame.doc !== start.doc || frame.url !== start.url;
const hits = hitsIn(frame.doc).length;
if (hits === 0) continue;
if (MODE === 'reload') {
const settledAfterMutation =
mutationSeen && Date.now() - lastMutationAt >= QUIET_MS;
if (changed || settledAfterMutation) {
finish(true, 'ready_after_reload', frame);
return;
}
} else if (
!isBlankUrl(frame.url) && (changed || start.hitCount > 0)
) {
// changed：等待期间 iframe 被换成新文档/新 URL（功能页刚
// 加载进来）；start.hitCount > 0：等待开始时内容就已就绪
// （深链点击在等待启动前就完成了加载），稳态接受。
finish(true, 'ready', frame);
return;
}
}
if (elapsed >= TIMEOUT_MS) {
finish(false, 'timeout', null);
return;
}
setTimeout(tick, 100);
};
tick();
});
''';
