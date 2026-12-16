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
  check('帧数 2', result.frames.length === 2);
  check('顶层帧未命中', result.frames[0].hitCount === 0);
  check('iframe 帧命中 1', result.frames[1].hitCount === 1);
  check('原始行数 = 表行数 3', result.frames[1].rowCount === 3);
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

function runWait(window, target, mode) {
  // 与 Dart 侧 callAsyncJavaScript 的 arguments 同口径：
  // target/timeoutMs/quietMs/mode 以同名变量注入函数体。
  const prelude =
    `const target = ${JSON.stringify(target)};` +
    'const timeoutMs = 12000;' +
    'const quietMs = 150;' +
    `const mode = ${JSON.stringify(mode)};`;
  return window.eval(`(async () => { ${prelude}\n${portalWaitBody} })()`);
}

async function scenarioMainFrameWait() {
  const server = http.createServer((req, res) => {
    res.setHeader('Content-Type', 'text/html; charset=utf-8');
    if (req.url === '/frame') {
      res.end(frameScheduleHtml);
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
        'W2 帧诊断带命中数',
        result.frames.length === 1 && result.frames[0].hitCount >= 1,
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
        'W1 帧诊断：url=nullblank（与真实快照的表示一致）、零命中',
        result.frames.length === 1 &&
          result.frames[0].url === 'nullblank' &&
          result.frames[0].hitCount === 0,
      );
      dom.window.close();
    }
  } finally {
    server.close();
  }
}

await scenarioExtractionIframeHit();
await scenarioExtractionTimeout();
await scenarioExtractionDynamic();
await scenarioExtractionLoginPage();
await scenarioExtractionQuietPeriod();
await scenarioSnapshotSanitize();
await scenarioSnapshotFrames();
await scenarioMainFrameWait();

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
