// 第 7 轮注入脚本的 jsdom 等价验证。
//
// 脚本本体是 lib/services/portal_scripts.dart 里的两个常量
// （portalExtractionFunctionBody / portalSnapshotFunctionBody），
// 本 harness 把它们从 Dart 源码里原样抽出，套上
// callAsyncJavaScript 的调用约定（参数即同名变量、函数体可
// await、return 值回传），在 jsdom 里跑场景断言。
//
// 用法：
//   npm install   （首次）
//   node run_checks.mjs                  全部场景断言
//   node run_checks.mjs --write-fixture  断言后把 synthetic 夹具
//                                        写到 test/fixtures/dom/
//
// 注意：synthetic 夹具是人工构造的模拟页经真实快照脚本脱敏的
// 产物，只证明「快照→夹具→解析器」流水线通，绝不冒充真实门户
// 页面；真实夹具待一次真登录运行导出后填充（见 fixtures 的
// README）。

import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import http from 'node:http';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { JSDOM } from 'jsdom';

const here = dirname(fileURLToPath(import.meta.url));
const repoRoot = join(here, '..', '..');
const dartSource = readFileSync(
  join(repoRoot, 'lib', 'services', 'portal_scripts.dart'),
  'utf8',
);

function extractBody(constantName) {
  const match = dartSource.match(
    new RegExp(constantName + " = r'''([\\s\\S]*?)''';"),
  );
  if (!match) throw new Error(`script body not found: ${constantName}`);
  return match[1];
}

const extractionBody = extractBody('portalExtractionFunctionBody');
const snapshotBody = extractBody('portalSnapshotFunctionBody');

let failures = 0;
function check(name, condition, detail = '') {
  if (condition) {
    console.log(`  ok - ${name}`);
  } else {
    failures += 1;
    console.log(`  FAIL - ${name} ${detail}`);
  }
}

function makeWindow(html) {
  const dom = new JSDOM(html, {
    url: 'https://melos-s.nagoya-ku.ac.jp/campusweb/campusportal.do',
    runScripts: 'dangerously',
  });
  return dom.window;
}

function setIframeContent(window, html) {
  const iframe = window.document.querySelector('iframe');
  const doc = iframe.contentDocument;
  doc.open();
  doc.write(html);
  doc.close();
  return doc;
}

async function runExtraction(window, args) {
  const prelude =
    `const target = ${JSON.stringify(args.target)};` +
    `const timeoutMs = ${args.timeoutMs ?? 5000};` +
    `const quietMs = ${args.quietMs ?? 150};` +
    `const waitMutationFirst = ${args.waitMutationFirst === true};`;
  return window.eval(`(async () => { ${prelude}\n${extractionBody} })()`);
}

async function runSnapshot(window) {
  return window.eval(`(async () => { ${snapshotBody} })()`);
}

const scheduleTableHtml = `
<table class="schedule">
  <tr><th></th><th>月</th><th>火</th><th>水</th><th>木</th><th>金</th><th>土</th></tr>
  <tr><th>1限</th><td>経済学</td><td></td><td>数学</td><td></td><td></td><td></td></tr>
  <tr><th>2限</th><td></td><td>英語</td><td></td><td></td><td></td><td></td></tr>
</table>`;

const noticeTableHtml = `
<table class="notices">
  <tr><th>日付</th><th>タイトル</th></tr>
  <tr><td>2026/12/15</td><td>テスト通知</td></tr>
</table>`;

async function scenarioExtractionIframeHit() {
  console.log('E1 提取：课表在 iframe 内，立即命中并带帧诊断');
  const window = makeWindow(
    '<html><body><div>ポータル</div><iframe></iframe></body></html>',
  );
  setIframeContent(
    window,
    `<html><body><div class="term"><span>前期</span>` +
      `<span class="active">後期</span></div>${scheduleTableHtml}</body></html>`,
  );
  const result = await runExtraction(window, { target: 'schedule' });
  check('finishReason 是 hit 系', result.finishReason.startsWith('hit'),
    result.finishReason);
  check('命中容器 1 个', result.hitContainerCount === 1);
  check('帧数 2', result.frameDetails.length === 2);
  check('顶层帧未命中', result.frameDetails[0].hitCount === 0);
  check('iframe 帧命中 1', result.frameDetails[1].hitCount === 1);
  check('原始行数 = 表行数 3', result.frameDetails[1].rowCount === 3);
  check('有效帧 2（顶层 + iframe 都非空）', result.accessibleFrames === 2);
  check('片段回传（命中容器即片段）', Array.isArray(result.fragments) &&
    result.fragments.length === 1);
  check('回传 HTML 含课表', result.html.includes('schedule'));
  check('页面已选学期 second', result.pageTerm === 'second');
  check('不在登录页', result.onLoginPage === false);
  check('总字节 > 0', result.totalHtmlBytes > 0);
}

async function scenarioExtractionTimeout() {
  console.log('E2 提取：无目标表 → 超时兜底，整页 HTML 仍回传');
  const window = makeWindow(
    '<html><body><table><tr><td>関係ない表</td></tr></table></body></html>',
  );
  const result = await runExtraction(window, {
    target: 'notices',
    timeoutMs: 700,
  });
  check('finishReason timeout', result.finishReason === 'timeout');
  check('命中 0', result.hitContainerCount === 0);
  check('兜底 HTML 非空', typeof result.html === 'string' &&
    result.html.includes('関係ない表'));
}

async function scenarioExtractionDynamic() {
  console.log('E3 提取：内容晚到（MutationObserver 等到）');
  const window = makeWindow(
    '<html><body><iframe></iframe></body></html>',
  );
  const frameDoc = setIframeContent(window, '<html><body></body></html>');
  const pending = runExtraction(window, {
    target: 'notices',
    timeoutMs: 3000,
  });
  setTimeout(() => {
    frameDoc.body.innerHTML = noticeTableHtml;
  }, 250);
  const result = await pending;
  check('finishReason hit_after_mutation',
    result.finishReason === 'hit_after_mutation', result.finishReason);
  check('命中 1', result.hitContainerCount === 1);
}

async function scenarioExtractionLoginPage() {
  console.log('E4 提取：登录页标记');
  const window = makeWindow(
    '<html><body><form>' +
      '<input name="userName"><input name="password" type="password">' +
      '</form></body></html>',
  );
  const result = await runExtraction(window, {
    target: 'notices',
    timeoutMs: 400,
  });
  check('onLoginPage true', result.onLoginPage === true);
}

async function scenarioExtractionQuietPeriod() {
  console.log('E5 提取：命中后静默期防只抓到第一批行');
  const window = makeWindow('<html><body></body></html>');
  window.document.body.innerHTML = `
    <table class="schedule">
      <tr><th></th><th>月</th><th>火</th><th>水</th><th>木</th><th>金</th><th>土</th></tr>
      <tr><th>1限</th><td>経済学</td><td></td><td></td><td></td><td></td><td></td></tr>
    </table>`;
  const pending = runExtraction(window, {
    target: 'schedule',
    timeoutMs: 3000,
    quietMs: 150,
  });
  setTimeout(() => {
    const table = window.document.querySelector('table.schedule');
    const row = window.document.createElement('tr');
    row.innerHTML =
      '<th>2限</th><td></td><td>英語</td><td></td><td></td><td></td><td></td>';
    table.appendChild(row);
    const row2 = window.document.createElement('tr');
    row2.innerHTML =
      '<th>3限</th><td></td><td></td><td>数学</td><td></td><td></td><td></td>';
    table.appendChild(row2);
  }, 80);
  const result = await pending;
  check('命中 1', result.hitContainerCount === 1);
  check('行数含第二批追加（4 行）', result.rawRowCount === 4,
    `rawRowCount=${result.rawRowCount}`);
  check('HTML 含追加行', result.html.includes('数学'));
}

async function scenarioSnapshotSanitize() {
  console.log('S1 快照：脱敏规则');
  const window = makeWindow(`
    <html><head><title>ポータル</title>
    <style>.x { color: red; }</style>
    <script>var secret = 1;</script></head>
    <body>
      <div id="user123" class="card" onclick="evil()" data-code="98765">
        <p>田中太郎さんの学籍番号は25-6117です</p>
        <p>お知らせ：時間割と休講情報を確認してください。後期の3限は教室変更です</p>
        <a href="/campusweb/list.do?y=2026&term=2">一覧</a>
        <form action="/login.do?mode=1">
          <input type="text" name="userName" value="abc123">
        </form>
      </div>
    </body></html>`);
  const snapshot = await runSnapshot(window);
  check('帧数 1', snapshot.frameCount === 1);
  const html = snapshot.frames[0].html;
  check('script 已删', !html.includes('<script'));
  check('style 已删', !html.includes('<style'));
  check('onclick 已删', !html.includes('onclick'));
  check('姓名不残留', !html.includes('田中') && !html.includes('太郎'));
  check('学号数字不残留', !html.includes('6117'));
  check('数字按位替 0', html.includes('00-0000'));
  check('关键词保留：お知らせ', html.includes('お知らせ'));
  check('关键词保留：時間割', html.includes('時間割'));
  check('关键词保留：休講', html.includes('休講'));
  check('关键词保留：後期', html.includes('後期'));
  check('关键词保留：3限', html.includes('3限'));
  check('关键词保留：教室変更', html.includes('教室変更'));
  check('属性白名单：id 保留且数字替 0', html.includes('id="user000"'));
  check('属性白名单：class 保留', html.includes('class="card"'));
  check('data-* 保留且数字替 0', html.includes('data-code="00000"'));
  check('href 只留路径', html.includes('href="/campusweb/list.do"') &&
    !html.includes('term=2'));
  check('action 只留路径', html.includes('action="/login.do"'));
  check('input name/type 保留', html.includes('name="userName"') &&
    html.includes('type="text"'));
  check('非白名单属性 value 已删', !html.includes('abc123'));
}

async function scenarioSnapshotFrames() {
  console.log('S2 快照：帧结构');
  const window = makeWindow(
    '<html><body><iframe></iframe></body></html>',
  );
  setIframeContent(window, `<html><body>${noticeTableHtml}</body></html>`);
  const snapshot = await runSnapshot(window);
  check('帧数 2', snapshot.frameCount === 2);
  check('子帧路径', snapshot.frames[1].framePath === 'top/iframe[0]');
  check('子帧表数 1', snapshot.frames[1].tableCount === 1);
  check('子帧含脱敏后通知表', snapshot.frames[1].html.includes('タイトル'));
}

async function buildSyntheticFixture() {
  const window = makeWindow(
    '<html><body><div id="header">大学ポータル</div><iframe></iframe></body></html>',
  );
  setIframeContent(
    window,
    `<html><body>
      <div class="term"><span>前期</span><span class="active">後期</span></div>
      <table class="schedule">
        <tr><th></th><th>月</th><th>火</th><th>水</th><th>木</th><th>金</th><th>土</th></tr>
        <tr><th>1限</th><td>12345<br>経済学<br>田中太郎</td><td></td><td>23456<br>数学<br>佐藤花</td><td></td><td></td><td></td></tr>
        <tr><th>2限</th><td></td><td>34567<br>英語<br>鈴木空</td><td></td><td></td><td></td><td></td></tr>
      </table>
      <table class="notices">
        <tr><th>日付</th><th>タイトル</th><th>内容</th></tr>
        <tr><td>2026/12/10</td><td>休講のお知らせ</td><td>経済学は休講です</td></tr>
        <tr><td>2026/12/12</td><td>教室変更について</td><td>数学の教室が変わります</td></tr>
      </table>
    </body></html>`,
  );
  const snapshot = await runSnapshot(window);
  return {
    label: 'synthetic-portal-snapshot',
    synthetic: true,
    note:
      '人工构造的模拟门户页经真实快照脚本脱敏的产物，只验证流水线，' +
      '不冒充真实门户页面。真实夹具待真登录导出后另行填充。',
    snapshot: {
      format: 'melos-dom-snapshot-1',
      frameCount: snapshot.frameCount,
      frames: snapshot.frames,
    },
    expectations: { noticesMin: 2, scheduleMin: 3, scheduleTerm: 'second' },
  };
}

// ---------- 第 8 轮：main-frame 就绪等待脚本 ----------
//
// portalMainFrameWaitFunctionBody 从 Dart 源码原样抽出，套上
// 与 Dart 侧 callAsyncJavaScript 相同的 arguments 注入，在带
// 真实 iframe 加载的 jsdom 里跑（本地 HTTP 服务器喂帧文档，
// 让 URL 变化与 load 事件都是真的）。

const portalWaitBody = extractBody('portalMainFrameWaitFunctionBody');

const frameScheduleHtml = `<!DOCTYPE html><html><body>
  <div><span>前期</span><span class="active">後期</span></div>
  <table><tbody>
    <tr><th></th><th>月</th><th>火</th><th>水</th><th>木</th><th>金</th><th>土</th></tr>
    <tr><th>1限</th><td>00000<br>文文文<br>文文文文</td><td></td><td></td><td></td><td></td><td></td></tr>
  </tbody></table>
</body></html>`;
const frameFirstHtml =
  '<!DOCTYPE html><html><body>' +
  '<div class="term"><span class="active">前期</span><span>後期</span></div>' +
  scheduleTableHtml +
  '</body></html>';

function runWait(window, target, mode, opts = {}) {
  // 与 Dart 侧 callAsyncJavaScript 的 arguments 同口径：
  // target/timeoutMs/quietMs/mode/waitId/baselineId/
  // skipBaselineMark 以同名变量注入函数体。
  const prelude =
    `const target = ${JSON.stringify(target)};` +
    `const timeoutMs = ${opts.timeoutMs ?? 12000};` +
    'const quietMs = 150;' +
    `const mode = ${JSON.stringify(mode)};` +
    `const waitId = ${JSON.stringify(opts.waitId ?? null)};` +
    `const baselineId = ${JSON.stringify(opts.baselineId ?? null)};` +
    `const skipBaselineMark = ${opts.skipBaselineMark === true};`;
  return window.eval(`(async () => { ${prelude}\n${portalWaitBody} })()`);
}

const portalBaselineBody = extractBody('portalBaselineMarkFunctionBody');

function runBaselineMark(window, baselineId) {
  const prelude = `const baselineId = ${JSON.stringify(baselineId)};`;
  return window.eval(`(async () => { ${prelude}\n${portalBaselineBody} })()`);
}

async function scenarioExtractionNestedDedupe() {
  console.log('X1 提取：嵌套同形表去重（外层命中剔除内层）');
  const inner =
    '<table class="schedule">' +
    '<tr><th></th><th>月</th><th>火</th><th>水</th><th>木</th><th>金</th><th>土</th></tr>' +
    '<tr><th>1限</th><td>内側科目</td><td></td><td></td><td></td><td></td><td></td></tr>' +
    '</table>';
  const outer =
    '<table class="schedule">' +
    '<tr><th></th><th>月</th><th>火</th><th>水</th><th>木</th><th>金</th><th>土</th></tr>' +
    `<tr><th>1限</th><td>${inner}</td><td></td><td></td><td></td><td></td><td></td></tr>` +
    '</table>';
  const window = makeWindow(`<html><body>${outer}</body></html>`);
  const result = await runExtraction(window, { target: 'schedule' });
  check('命中容器只计外层 1 个', result.hitContainerCount === 1,
    `hitContainerCount=${result.hitContainerCount}`);
  check('fragments 只回传外层 1 段',
    Array.isArray(result.fragments) && result.fragments.length === 1);
}

async function scenarioExtractionBlankShell() {
  console.log('X2 提取：空壳 #main-frame（iframe 仍 about:blank）不计有效帧');
  const window = makeWindow(
    '<html><body><div id="main-frame"><iframe></iframe></div></body></html>',
  );
  const result = await runExtraction(window, {
    target: 'schedule',
    timeoutMs: 700,
  });
  check('有效帧只计顶层 1', result.accessibleFrames === 1,
    `accessibleFrames=${result.accessibleFrames}`);
  const blank = result.frameDetails.find((f) => f.path === 'top/iframe[0]');
  check('空白帧在明细中标 empty', blank !== undefined && blank.empty === true,
    JSON.stringify(result.frameDetails));
  check('总字节只计顶层帧',
    result.totalHtmlBytes === result.frameDetails[0].htmlBytes,
    `total=${result.totalHtmlBytes}`);
  check('零命中（态 1 可被准确触发）', result.hitContainerCount === 0);
}

async function scenarioExtractionPasswordFallback() {
  console.log('X3 提取：无 #main-frame 时顶层文档密码框兜底');
  const window = makeWindow(
    '<html><body><form><input type="text" name="userName">' +
      '<input type="password" name="password"></form></body></html>',
  );
  const result = await runExtraction(window, {
    target: 'notices',
    timeoutMs: 400,
  });
  check('hasPasswordInput 为真', result.hasPasswordInput === true);
  check('onLoginPage 随之为真', result.onLoginPage === true);
}

async function scenarioExtractionUtf8Bytes() {
  console.log('X4 提取：字节数用 TextEncoder 计 UTF-8 真实字节');
  const window = makeWindow(
    '<html><body><table><tr><td>日本語のテキストです</td></tr></table></body></html>',
  );
  const result = await runExtraction(window, {
    target: 'notices',
    timeoutMs: 400,
  });
  const outer = window.document.documentElement.outerHTML;
  const expected = new TextEncoder().encode(outer).length;
  check('htmlBytes 等于 UTF-8 字节数',
    result.frameDetails[0].htmlBytes === expected,
    `htmlBytes=${result.frameDetails[0].htmlBytes} expected=${expected}`);
  check('字节数大于字符串长度（多字节字符）', expected > outer.length);
}

async function scenarioExtractionSessionTimeout() {
  console.log('X5 提取：会话超时中间页文案 → hasSessionTimeout');
  const window = makeWindow(
    '<html><body><p>セッションがタイムアウトしました。再度ログインしてください。</p></body></html>',
  );
  const result = await runExtraction(window, {
    target: 'schedule',
    timeoutMs: 400,
  });
  check('hasSessionTimeout 为真', result.hasSessionTimeout === true);
  check('无密码框时不冒充登录页', result.hasPasswordInput === false);
}

async function scenarioExtractionFunctionNoFallback() {
  console.log('X6 提取：function 未命中禁止整页兜底（第 10 轮）');
  // 页面只有内联脚本与普通 div、没有任何表格：function 目标
  // 零命中。旧实现会把整页 outerHTML（含脚本源码）当正文回
  // 传——真机出欠页铺满 JS 源码的产物来源；新实现回空串，
  // Dart 侧落 capture_empty 明确失败态。
  const window = makeWindow(
    '<html><body><div class="portlet">出欠状況参照</div>' +
      '<script>function doPage(){ return 1; }</script></body></html>',
  );
  const result = await runExtraction(window, {
    target: 'function',
    timeoutMs: 400,
  });
  check('零命中', result.hitContainerCount === 0);
  check('html 为空（不回整页兜底）', result.html === '',
    `html.length=${(result.html || '').length}`);
  // 对照：同一页用 schedule 目标仍保留整页兜底（第 7 轮已
  // 验证行为不回退，兜底只对 function 关闭）。
  const scheduleResult = await runExtraction(window, {
    target: 'schedule',
    timeoutMs: 400,
  });
  check('schedule 目标仍回整页兜底', (scheduleResult.html || '').length > 0);
}

async function scenarioMainFrameWait() {
  const server = http.createServer((req, res) => {
    res.setHeader('Content-Type', 'text/html; charset=utf-8');
    if (req.url === '/frame') {
      res.end(frameScheduleHtml);
    } else if (req.url === '/frame-first') {
      res.end(frameFirstHtml);
    } else if (req.url === '/frame-blank') {
      res.end('<!DOCTYPE html><html><body><p>blank</p></body></html>');
    } else if (req.url === '/w4-top') {
      // 第 9 轮①：300ms 后整体替换 iframe 元素（模拟门户重写
      // #main-frame 的 innerHTML）。
      res.end(
        '<!DOCTYPE html><html><body>' +
          '<div class="portlet" id="main-frame"><iframe src="/frame-blank"></iframe></div>' +
          '<script>setTimeout(() => {' +
          "  document.getElementById('main-frame').innerHTML =" +
          "    '<iframe src=\"/frame\"></iframe>';" +
          '}, 300);</script>' +
          '</body></html>',
      );
    } else if (req.url === '/w5-top') {
      // 第 9 轮③：300ms 后把内容直接注入 #main-frame 的 div。
      res.end(
        '<!DOCTYPE html><html><body>' +
          '<div class="portlet" id="main-frame"></div>' +
          '<script>setTimeout(() => {' +
          "  document.getElementById('main-frame').innerHTML =" +
          "    '<table><tbody>' +" +
          "    '<tr><th></th><th>月</th><th>火</th><th>水</th><th>木</th><th>金</th><th>土</th></tr>' +" +
          "    '<tr><th>1限</th><td>注入科目</td><td></td><td></td><td></td><td></td><td></td></tr>' +" +
          "    '</tbody></table>';" +
          '}, 300);</script>' +
          '</body></html>',
      );
    } else if (req.url === '/w6-top') {
      res.end(
        '<!DOCTYPE html><html><body>' +
          '<div class="portlet" id="main-frame"><iframe src="/w6-inner"></iframe></div>' +
          '</body></html>',
      );
    } else if (req.url === '/w6-inner') {
      // 第 9 轮③：内层页 300ms 后再套一层 iframe 加载功能页。
      res.end(
        '<!DOCTYPE html><html><body><p>inner</p>' +
          '<script>setTimeout(() => {' +
          "  const f = document.createElement('iframe');" +
          "  f.src = '/frame';" +
          '  document.body.appendChild(f);' +
          '}, 300);</script>' +
          '</body></html>',
      );
    } else if (req.url === '/w7-top') {
      // 第 9 轮④：iframe 在 200ms 时重渲染（学期 second→first），
      // 可见 loading 遮罩到 900ms 才消失。
      res.end(
        '<!DOCTYPE html><html><body>' +
          '<div class="portlet" id="main-frame"><iframe src="/frame"></iframe></div>' +
          '<div class="loading" id="overlay">loading</div>' +
          '<script>' +
          "const frame = document.querySelector('#main-frame iframe');" +
          "frame.addEventListener('load', () => {" +
          '  setTimeout(() => {' +
          '    frame.contentDocument.body.innerHTML =' +
          "      '<div><span class=\"active\">前期</span><span>後期</span></div>' +" +
          "      '<table><tbody>' +" +
          "      '<tr><th></th><th>月</th><th>火</th><th>水</th><th>木</th><th>金</th><th>土</th></tr>' +" +
          "      '<tr><th>2限</th><td></td><td>文文</td><td></td><td></td><td></td><td></td></tr>' +" +
          "      '</tbody></table>';" +
          '  }, 200);' +
          '  setTimeout(() => {' +
          "    document.getElementById('overlay').style.display = 'none';" +
          '  }, 900);' +
          '});' +
          '</script>' +
          '</body></html>',
      );
    } else if (req.url === '/w9-top') {
      // aria-busy 遮罩（无 .loading 类）：iframe 在 200ms 重渲染，
      // 遮罩元素到 900ms 才被移除（由场景脚本驱动移除）。
      res.end(
        '<!DOCTYPE html><html><body>' +
          '<div class="portlet" id="main-frame">' +
          '<div id="w9-overlay" aria-busy="true" style="position:absolute;inset:0;background:#fff">処理中</div>' +
          '<iframe src="/frame"></iframe></div>' +
          '</body></html>',
      );
    } else if (req.url === '/w10-top') {
      // 纯短文本遮罩（无任何已知类名）。
      res.end(
        '<!DOCTYPE html><html><body>' +
          '<div class="portlet" id="main-frame">' +
          '<div id="w10-overlay" style="position:absolute;inset:0;background:#fff">読み込み中…</div>' +
          '<iframe src="/frame"></iframe></div>' +
          '</body></html>',
      );
    } else if (req.url === '/w8-top') {
      // 第 9 轮②：300ms 时往 about:blank 的 iframe 文档里写
      // 目标形状的表格（不得判就绪），900ms 时才导航 src。
      res.end(
        '<!DOCTYPE html><html><body>' +
          '<div class="portlet" id="main-frame"><iframe id="f"></iframe></div>' +
          '<script>' +
          "const frame = document.getElementById('f');" +
          'setTimeout(() => {' +
          '  frame.contentDocument.body.innerHTML =' +
          "    '<table><tbody><tr><td>後期 月曜日 1時限 テスト</td></tr></tbody></table>';" +
          '}, 300);' +
          "setTimeout(() => { frame.src = '/frame'; }, 900);" +
          '</script>' +
          '</body></html>',
      );
    } else if (req.url === '/top-blank') {
      res.end(
        '<!DOCTYPE html><html><body>' +
          '<div class="portlet" id="main-frame"><iframe></iframe></div>' +
          '</body></html>',
      );
    } else {
      res.end(
        '<!DOCTYPE html><html><body>' +
          '<div class="portlet" id="main-frame"><iframe src="/frame"></iframe></div>' +
          '</body></html>',
      );
    }
  });
  await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
  const base = `http://127.0.0.1:${server.address().port}`;
  try {
    // W2：iframe 导航到功能页文档后，load 模式应判就绪。
    {
      const dom = new JSDOM('', {
        url: `${base}/top`,
        runScripts: 'dangerously',
        resources: 'usable',
      });
      const html = await (await fetch(`${base}/top`)).text();
      dom.window.document.write(html);
      dom.window.document.close();
      const iframe = dom.window.document.querySelector('#main-frame iframe');
      await new Promise((resolve, reject) => {
        const timer = setTimeout(
          () => reject(new Error('iframe load timeout')),
          5000,
        );
        iframe.addEventListener('load', () => {
          clearTimeout(timer);
          resolve();
        });
      });
      const result = await runWait(dom.window, 'schedule', 'load');
      check('W2 load 模式：iframe 已加载课表 → ready', result.ready === true);
      check('W2 framePath 指向 main-frame 的 iframe', result.framePath === 'top/iframe[0]');
      check(
        'W2 帧诊断带命中数（第 9 轮起含 #main-frame 伪帧条目，按路径查）',
        result.frames.some(
          (f) => f.path === 'top/iframe[0]' && f.hitCount >= 1,
        ) &&
          result.frames.some((f) => f.path === 'top/#main-frame'),
        JSON.stringify(result.frames.map((f) => f.path)),
      );
      check(
        'W2 等待前后学期都有记录（第 9 轮，均为 second）',
        result.termAtStart === 'second' && result.pageTerm === 'second',
        `termAtStart=${result.termAtStart} pageTerm=${result.pageTerm}`,
      );
      dom.window.close();
    }
    // W3：reload 模式（学期切换）：同文档内重渲染、变化停稳后判就绪。
    {
      const dom = new JSDOM('', {
        url: `${base}/top`,
        runScripts: 'dangerously',
        resources: 'usable',
      });
      const html = await (await fetch(`${base}/top`)).text();
      dom.window.document.write(html);
      dom.window.document.close();
      const iframe = dom.window.document.querySelector('#main-frame iframe');
      await new Promise((resolve, reject) => {
        const timer = setTimeout(
          () => reject(new Error('iframe load timeout')),
          5000,
        );
        iframe.addEventListener('load', () => {
          clearTimeout(timer);
          resolve();
        });
      });
      const pending = runWait(dom.window, 'schedule', 'reload');
      await new Promise((resolve) => setTimeout(resolve, 250));
      // 模拟学期切换后的同文档重渲染：换掉课表内容。
      iframe.contentWindow.document.body.innerHTML =
        '<div><span class="active">前期</span><span>後期</span></div>' +
        '<table><tbody>' +
        '<tr><th></th><th>月</th><th>火</th><th>水</th><th>木</th><th>金</th><th>土</th></tr>' +
        '<tr><th>2限</th><td></td><td>00000<br>文文<br>文文文</td><td></td><td></td><td></td><td></td></tr>' +
        '</tbody></table>';
      const result = await pending;
      check('W3 reload 模式：重渲染停稳 → ready', result.ready === true);
      check(
        'W3 finishReason=ready_after_reload',
        result.finishReason === 'ready_after_reload',
      );
      check(
        'W3 学期前后值记录切换生效（第 9 轮，second → first）',
        result.termAtStart === 'second' && result.pageTerm === 'first',
        `termAtStart=${result.termAtStart} pageTerm=${result.pageTerm}`,
      );
      dom.window.close();
    }
    // W1：iframe 一直空白（真实导出当时的形态）→ 超时且
    // ready=false，帧诊断 url 为 about:blank、零命中。
    // 等待脚本超时固定 12 秒，本场景如实等满。
    {
      const dom = new JSDOM('', {
        url: `${base}/top-blank`,
        runScripts: 'dangerously',
        resources: 'usable',
      });
      const html = await (await fetch(`${base}/top-blank`)).text();
      dom.window.document.write(html);
      dom.window.document.close();
      const result = await runWait(dom.window, 'schedule', 'load');
      check('W1 空白 iframe → ready=false', result.ready === false);
      check('W1 finishReason=timeout', result.finishReason === 'timeout');
      check(
        'W1 帧诊断：iframe 的 url=nullblank（与真实快照的表示一致）、零命中；' +
          '第 9 轮起另有 #main-frame 伪帧条目',
        result.frames.length === 2 &&
          result.frames.some(
            (f) =>
              f.path === 'top/iframe[0]' &&
              f.url === 'nullblank' &&
              f.hitCount === 0,
          ) &&
          result.frames.some((f) => f.path === 'top/#main-frame'),
        JSON.stringify(result.frames.map((f) => `${f.path}:${f.url}`)),
      );
      dom.window.close();
    }
    // W4–W8（第 9 轮）：共用装载辅助。
    async function loadTopPage(path) {
      const dom = new JSDOM('', {
        url: `${base}${path}`,
        runScripts: 'dangerously',
        resources: 'usable',
      });
      const html = await (await fetch(`${base}${path}`)).text();
      dom.window.document.write(html);
      dom.window.document.close();
      return dom;
    }
    async function awaitIframeLoad(dom) {
      const iframe = dom.window.document.querySelector('#main-frame iframe');
      if (!iframe) return null;
      await new Promise((resolve) => {
        const timer = setTimeout(resolve, 2000);
        iframe.addEventListener('load', () => {
          clearTimeout(timer);
          resolve();
        });
      });
      return iframe;
    }
    // W4：等待期间 iframe 元素被整体替换 → 在新 iframe 上判就绪。
    {
      const dom = await loadTopPage('/w4-top');
      await awaitIframeLoad(dom);
      const result = await runWait(dom.window, 'schedule', 'load');
      check('W4 iframe 元素被替换后仍判就绪', result.ready === true,
        JSON.stringify(result));
      check(
        'W4 就绪帧是新 iframe 且 URL 为功能页',
        result.framePath === 'top/iframe[0]' &&
          typeof result.frameUrl === 'string' &&
          result.frameUrl.endsWith('/frame'),
        `framePath=${result.framePath} frameUrl=${result.frameUrl}`,
      );
      dom.window.close();
    }
    // W5：内容直接注入 #main-frame 的 div → 伪帧命中就绪。
    {
      const dom = await loadTopPage('/w5-top');
      const result = await runWait(dom.window, 'schedule', 'load');
      check('W5 内容注入 #main-frame div → ready', result.ready === true,
        JSON.stringify(result));
      check(
        'W5 就绪帧是 #main-frame 伪帧',
        result.framePath === 'top/#main-frame',
        `framePath=${result.framePath}`,
      );
      dom.window.close();
    }
    // W6：iframe 内再套一层 iframe → 递归子帧命中就绪。
    {
      const dom = await loadTopPage('/w6-top');
      await awaitIframeLoad(dom);
      const result = await runWait(dom.window, 'schedule', 'load');
      check('W6 嵌套 iframe → ready', result.ready === true,
        JSON.stringify(result));
      check(
        'W6 就绪帧是嵌套子帧',
        result.framePath === 'top/iframe[0]/iframe[0]',
        `framePath=${result.framePath}`,
      );
      dom.window.close();
    }
    // W7：reload 模式，可见 loading 遮罩未消失时不得判就绪；
    // 遮罩消失后就绪，且学期前后值记录 second → first。
    {
      const dom = await loadTopPage('/w7-top');
      await awaitIframeLoad(dom);
      const result = await runWait(dom.window, 'schedule', 'reload');
      check('W7 遮罩消失后 → ready_after_reload',
        result.ready === true &&
          result.finishReason === 'ready_after_reload',
        JSON.stringify(result));
      check(
        'W7 就绪被遮罩推迟（elapsedMs ≥ 800，变更在约 200ms 已发生）',
        result.elapsedMs >= 800,
        `elapsedMs=${result.elapsedMs}`,
      );
      check(
        'W7 学期前后值 second → first',
        result.termAtStart === 'second' && result.pageTerm === 'first',
        `termAtStart=${result.termAtStart} pageTerm=${result.pageTerm}`,
      );
      dom.window.close();
    }
    // W8：about:blank 中间文档被写入目标表格也不得判就绪；
    // src 导航到真实文档后才就绪。
    {
      const dom = await loadTopPage('/w8-top');
      const result = await runWait(dom.window, 'schedule', 'load');
      check('W8 空白文档不误判、真实导航后 → ready',
        result.ready === true && result.finishReason === 'ready',
        JSON.stringify(result));
      check(
        'W8 就绪帧 URL 是真实文档且耗时 ≥ 800ms（导航在 900ms）',
        typeof result.frameUrl === 'string' &&
          result.frameUrl.endsWith('/frame') &&
          result.elapsedMs >= 800,
        `frameUrl=${result.frameUrl} elapsedMs=${result.elapsedMs}`,
      );
      dom.window.close();
    }
    // W9：aria-busy 遮罩（无 .loading 类）未消失前不得判就绪。
    {
      const dom = await loadTopPage('/w9-top');
      await awaitIframeLoad(dom);
      const startedAt = Date.now();
      const promise = runWait(dom.window, 'schedule', 'reload');
      const iframe = dom.window.document.querySelector('#main-frame iframe');
      setTimeout(() => {
        iframe.contentDocument.body.innerHTML =
          '<div class="term"><span class="active">前期</span><span>後期</span></div>' +
          scheduleTableHtml;
      }, 200);
      setTimeout(() => {
        dom.window.document.getElementById('w9-overlay').remove();
      }, 900);
      const result = await promise;
      check('W9 aria-busy 遮罩消失后 → ready_after_reload',
        result.ready === true &&
          result.finishReason === 'ready_after_reload',
        JSON.stringify(result));
      check('W9 就绪被遮罩推迟（耗时 ≥ 800ms）',
        Date.now() - startedAt >= 800,
        `elapsed=${Date.now() - startedAt}ms`);
      dom.window.close();
    }
    // W10：短文本「読み込み中」遮罩（启发式）未消失前不得判就绪。
    {
      const dom = await loadTopPage('/w10-top');
      await awaitIframeLoad(dom);
      const startedAt = Date.now();
      const promise = runWait(dom.window, 'schedule', 'reload');
      const iframe = dom.window.document.querySelector('#main-frame iframe');
      setTimeout(() => {
        iframe.contentDocument.body.innerHTML =
          '<div class="term"><span class="active">前期</span><span>後期</span></div>' +
          scheduleTableHtml;
      }, 200);
      setTimeout(() => {
        dom.window.document.getElementById('w10-overlay').remove();
      }, 900);
      const result = await promise;
      check('W10 文本遮罩消失后 → ready_after_reload',
        result.ready === true &&
          result.finishReason === 'ready_after_reload',
        JSON.stringify(result));
      check('W10 就绪被遮罩推迟（耗时 ≥ 800ms）',
        Date.now() - startedAt >= 800,
        `elapsed=${Date.now() - startedAt}ms`);
      dom.window.close();
    }
    // A1：双向中止——abort hook 触发后 JS 立刻 resolve 并清理 hook。
    {
      const dom = await loadTopPage('/top-blank');
      const startedAt = Date.now();
      const promise = runWait(dom.window, 'schedule', 'load', {
        waitId: 'w-abort-1',
      });
      setTimeout(() => {
        const hook = dom.window.__melosAbortHooks &&
          dom.window.__melosAbortHooks['w-abort-1'];
        check('A1 abort hook 已注册', typeof hook === 'function');
        hook();
      }, 400);
      const result = await promise;
      check('A1 abort → finishReason aborted 且未就绪',
        result.ready === false && result.finishReason === 'aborted',
        JSON.stringify(result));
      check('A1 快速返回（远小于 12s 超时）',
        Date.now() - startedAt < 5000,
        `elapsed=${Date.now() - startedAt}ms`);
      check('A1 resolve 后 hook 已清理',
        dom.window.__melosAbortHooks['w-abort-1'] === undefined);
      dom.window.close();
    }
    // A2：reload 基线时机——点击前打标记能认新文档；
    // 点击后才打标记会把新文档误标为基线、等待不得判就绪。
    {
      const navigateToFirst = async (dom) => {
        const iframe = dom.window.document.querySelector('#main-frame iframe');
        const loaded = new Promise((resolve) => {
          const timer = setTimeout(resolve, 3000);
          iframe.addEventListener('load', () => {
            clearTimeout(timer);
            resolve();
          });
        });
        iframe.src = `${base}/frame-first`;
        await loaded;
        return iframe;
      };
      const domA = await loadTopPage('/top');
      await awaitIframeLoad(domA);
      await runBaselineMark(domA.window, 'base-a');
      await navigateToFirst(domA);
      const resultA = await runWait(domA.window, 'schedule', 'reload', {
        baselineId: 'base-a',
        skipBaselineMark: true,
        timeoutMs: 4000,
      });
      check('A2(a) 点击前打基线 → ready_after_reload',
        resultA.ready === true &&
          resultA.finishReason === 'ready_after_reload',
        JSON.stringify(resultA));
      domA.window.close();

      const domB = await loadTopPage('/top');
      await awaitIframeLoad(domB);
      await navigateToFirst(domB);
      await runBaselineMark(domB.window, 'base-b');
      const resultB = await runWait(domB.window, 'schedule', 'reload', {
        baselineId: 'base-b',
        skipBaselineMark: true,
        timeoutMs: 2500,
      });
      check('A2(b) 点击后打基线误标新文档 → 超时不判就绪',
        resultB.ready === false && resultB.finishReason === 'timeout',
        JSON.stringify(resultB));
      domB.window.close();
    }
  } finally {
    server.close();
  }
}

// ---------- 第 12 轮：点击优先序 / 到达标题等待 / td 时段 ----------
//
// portalClickTargetFunctionBody / portalTitleWaitFunctionBody
// 与其他脚本同样从 Dart 源码原样抽出。jsdom 无布局，
// getClientRects 恒为空数组——patchVisibility 按 hidden /
// display:none 给等价实现，生产脚本的可见性口径不变。

const clickBody = extractBody('portalClickTargetFunctionBody');
const titleWaitBody = extractBody('portalTitleWaitFunctionBody');

function patchVisibility(window) {
  window.Element.prototype.getClientRects = function () {
    if (this.hidden) return [];
    if (this.style && this.style.display === 'none') return [];
    return [{ x: 0, y: 0, width: 10, height: 10 }];
  };
}

async function runClick(window, target) {
  const prelude = `const target = ${JSON.stringify(target)};`;
  return window.eval(`(async () => { ${prelude}\n${clickBody} })()`);
}

async function runTitleWait(window, title, timeoutMs) {
  const prelude =
    `const title = ${JSON.stringify(title)};` +
    `const timeoutMs = ${timeoutMs};`;
  return window.eval(`(async () => { ${prelude}\n${titleWaitBody} })()`);
}

async function scenarioClickPriority() {
  console.log('C1 点击：同名多处按优先序点主文档菜单容器，count 报总数');
  const window = makeWindow(
    '<html><body>' +
      '<div class="favorite"><a id="side" href="#">履修登録状況照会</a></div>' +
      '<nav class="submenu"><a id="menu" href="#">履修登録状況照会</a></nav>' +
      '<iframe></iframe>' +
      '</body></html>',
  );
  patchVisibility(window);
  const frameDoc = setIframeContent(
    window,
    '<html><body><a id="frame" href="#">履修登録状況照会</a></body></html>',
  );
  patchVisibility(frameDoc.defaultView);
  let clickedId = null;
  const record = (event) => {
    clickedId = event.target.id;
  };
  window.document.getElementById('side').addEventListener('click', record);
  window.document.getElementById('menu').addEventListener('click', record);
  frameDoc.getElementById('frame').addEventListener('click', record);
  const result = await runClick(window, '履修登録状況照会');
  check('clicked=true', result.clicked === true);
  check('count=3（命中总数进诊断）', result.count === 3,
    `count=${result.count}`);
  check('点的是主文档菜单容器里的链接（压过先出现的侧栏与 iframe）',
    clickedId === 'menu', `clicked=${clickedId}`);
}

async function scenarioClickWrapperDedupe() {
  console.log('C2 点击：祖先包装去重，点内层元素');
  const window = makeWindow(
    '<html><body><div id="wrap" onclick="void(0)">' +
      '<a id="inner" href="#">事前登録照会</a></div></body></html>',
  );
  patchVisibility(window);
  let clickedId = null;
  window.document.addEventListener('click', (event) => {
    clickedId = event.target.id;
  });
  const result = await runClick(window, '事前登録照会');
  check('clicked=true', result.clicked === true);
  check('count=2（外层 div 与内层 a 都算命中）', result.count === 2,
    `count=${result.count}`);
  check('实际点的是内层 a', clickedId === 'inner',
    `clicked=${clickedId}`);
}

async function scenarioClickNoMatch() {
  console.log('C3 点击：无同名元素 → clicked=false、count=0');
  const window = makeWindow(
    '<html><body><a href="#">別の機能</a></body></html>',
  );
  patchVisibility(window);
  const result = await runClick(window, '履修登録状況照会');
  check('clicked=false', result.clicked === false);
  check('count=0', result.count === 0);
}

async function scenarioTitleSuffix() {
  console.log('T1 标题等待：iframe title 带 [CampusSquare] 后缀 → 到达');
  const window = makeWindow(
    '<html><head><title>ポータル</title></head>' +
      '<body><iframe></iframe></body></html>',
  );
  patchVisibility(window);
  const frameDoc = setIframeContent(
    window,
    '<html><head><title>履修登録状況照会 [CampusSquare]</title></head>' +
      '<body><p>機能ページ本文</p></body></html>',
  );
  patchVisibility(frameDoc.defaultView);
  const ok = await runTitleWait(window, '履修登録状況照会', 1000);
  check('后缀剥掉后精确命中 → true', ok === true);
}

async function scenarioTitleStaticBar() {
  console.log('T2 标题等待：iframe 内静态标题栏（非标题标签）→ 到达');
  const window = makeWindow(
    '<html><head><title>ポータル</title></head>' +
      '<body><iframe></iframe></body></html>',
  );
  patchVisibility(window);
  const frameDoc = setIframeContent(
    window,
    '<html><head><title>機能ページ</title></head><body>' +
      '<div class="portlet-header-x">履修登録状況照会</div>' +
      '<p>ほかの本文テキストがここに入ります</p></body></html>',
  );
  patchVisibility(frameDoc.defaultView);
  const ok = await runTitleWait(window, '履修登録状況照会', 1000);
  check('静态标题栏命中 → true', ok === true);
}

async function scenarioTitleLinkOnly() {
  console.log('T3 标题等待：只有同名链接（含其包装层）→ 不误判到达');
  const window = makeWindow(
    '<html><head><title>ポータル</title></head><body>' +
      '<ul><li><a href="#">履修登録状況照会</a></li></ul>' +
      '</body></html>',
  );
  patchVisibility(window);
  const ok = await runTitleWait(window, '履修登録状況照会', 600);
  check('链接与其包装层都不算标题 → false', ok === false);
}

async function scenarioExtractionTdPeriods() {
  console.log('E6 提取：时段格为 td、星期为全称的课表 → 命中');
  const window = makeWindow(
    '<html><body><div>ポータル</div><iframe></iframe></body></html>',
  );
  setIframeContent(
    window,
    '<html><body><table class="schedule">' +
      '<tr><td></td><td>月曜日</td><td>火曜日</td><td>水曜日</td>' +
      '<td>木曜日</td><td>金曜日</td><td>土曜日</td></tr>' +
      '<tr><td>1限</td><td>経済学</td><td></td><td></td><td></td>' +
      '<td></td><td></td></tr>' +
      '</table></body></html>',
  );
  const result = await runExtraction(window, { target: 'schedule' });
  check('命中容器 1 个', result.hitContainerCount === 1,
    `hitContainerCount=${result.hitContainerCount}`);
  check('回传 HTML 含课表', result.html.includes('経済学'));
}

await scenarioExtractionIframeHit();
await scenarioExtractionTimeout();
await scenarioExtractionDynamic();
await scenarioExtractionLoginPage();
await scenarioExtractionQuietPeriod();
await scenarioExtractionNestedDedupe();
await scenarioExtractionBlankShell();
await scenarioExtractionPasswordFallback();
await scenarioExtractionUtf8Bytes();
await scenarioExtractionSessionTimeout();
await scenarioExtractionFunctionNoFallback();
await scenarioSnapshotSanitize();
await scenarioSnapshotFrames();
await scenarioMainFrameWait();
await scenarioClickPriority();
await scenarioClickWrapperDedupe();
await scenarioClickNoMatch();
await scenarioTitleSuffix();
await scenarioTitleStaticBar();
await scenarioTitleLinkOnly();
await scenarioExtractionTdPeriods();

if (process.argv.includes('--write-fixture')) {
  const fixture = await buildSyntheticFixture();
  const dir = join(repoRoot, 'test', 'fixtures', 'dom');
  mkdirSync(dir, { recursive: true });
  writeFileSync(
    join(dir, 'synthetic-portal-snapshot.json'),
    JSON.stringify(fixture, null, 2) + '\n',
  );
  console.log('synthetic 夹具已写入 test/fixtures/dom/');
}

if (failures > 0) {
  console.log(`\n${failures} 项检查失败`);
  process.exit(1);
}
console.log('\n全部 jsdom 检查通过');
