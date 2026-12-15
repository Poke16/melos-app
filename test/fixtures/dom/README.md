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
- **真实夹具待填充**：需在真登录环境里用 App 的「ページ構造を
  書き出す」各导出一次お知らせ页与時間割页的快照，人工确认脱敏
  无残留后放进本目录（`synthetic` 填 `false` 或省略），
  expectations 按页面实际条数填写。在此之前，解析器对真实 DOM
  的核对仍属未完成（见 CHANGELOG 已知问题）。
