# 门户页面结构夹具（DOM fixtures）

本目录存放「ページ構造を書き出す」（第 7 轮）导出的脱敏页面结构，
供解析器回归测试使用（框架：`test/dom_fixture_test.dart`）。

## 夹具格式

每个 `*.json` 一个夹具：

```json
{
  "label": "名称",
  "synthetic": false,
  "snapshot": { "format": "melos-dom-snapshot-1", "frameCount": 2, "frames": [ ... ] },
  "expectations": { "noticesMin": 2, "scheduleMin": 3, "scheduleTerm": "second" }
}
```

- `snapshot`：导出 JSON 本体（帧的脱敏 HTML 拼接后喂解析器）。
- `expectations`：可选。`noticesMin`/`scheduleMin` 为解析条数下限，
  `scheduleTerm` 为课表解析时指定的学期（`first`/`second`）。
- `synthetic: true` 表示人工构造的模拟页产物，**不是真实门户页面**，
  只证明「快照 → 夹具 → 解析器」流水线通。

## 现状

- `synthetic-portal-snapshot.json`：synthetic 样本，由
  `tool/js_checks/run_checks.mjs --write-fixture` 生成。
- `portal-home-shell-unloaded.json` / `portal-home-shell-loaded.json`
  （第 8 轮）：按 2026-12-16 真机导出的**真实门户首页快照的
  结构特征**人工构造的两阶段夹具，**不是快照原文**。真实快照
  给出的决定性事实：首页是 portlet 外壳（campusportal.do），
  功能页不在顶层文档里，内容由门户 JS 异步加载进 `#main-frame`
  portlet 内的 iframe；导出那一刻 iframe 还是空白（url 为
  nullblank、tableCount 0、body 全空），顶层 4 张表全是布局表/
  月历 portlet 表/菜单表。unloaded 复刻第一阶段（外壳 + 空
  iframe），loaded 复刻第二阶段（iframe 内已有履修登録状況
  照会的学期标记与课表表）。回归断言在
  `test/main_frame_fixture_test.dart`：未加载时两解析器都失败、
  四态落 structureMissing（不误判 success）；加载后从 iframe
  帧文档能解析出课表。
- **真实夹具待填充**：需在真登录环境里用 App 的「ページ構造を
  書き出す」各导出一次お知らせ页与時間割页的快照，人工确认脱敏
  无残留后放进本目录（`synthetic` 填 `false` 或省略），
  expectations 按页面实际条数填写。在此之前，解析器对真实 DOM
  的核对仍属未完成（见 CHANGELOG 已知问题）。第 8 轮起导出会
  先把目标功能页加载进 main-frame 等就绪再快照，导出的应是
  功能页本身的结构，不再是首页外壳。
