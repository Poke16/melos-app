---
mode: agent
---

# melos-app 第一版骨架搭建
空仓库，只有 .gitignore 和 LICENSE。从零搭建 Flutter 应用第一版骨架，完成后提交并推送到 main。git 提交邮箱已设为 noreply 地址，不要改动。提交信息一律用中文。

## 0 环境
先检查 Flutter 是否已安装（此前 flutter 命令不存在）。如未安装，在 Codespace 安装 Flutter 稳定版 SDK，例如克隆官方仓库到 $HOME/flutter 并加入 PATH，然后 flutter doctor 确认可用。
## 1 建项目
在工作区根目录执行 flutter create . 生成项目，项目名 melos_app。保留现有 .gitignore 和 LICENSE，不要覆盖 LICENSE。如 .gitignore 被覆盖，把 GitHub 的 Flutter 模板内容合并回来。
## 2 依赖
pubspec.yaml 加入 tdesign_flutter，用 pub.dev 现行最新稳定版。现行版本类名是单 T 前缀，如 TButton、TCell、TNavBar，不要用旧版 TD 前缀。动手前先查 TDesign Flutter 官方文档确认组件名和用法。

## 3 应用骨架，默认日文界面
底部导航五栏：ホーム、時間割、お知らせ、すべて、マイページ。首页：今日课程卡片列，虚构示例数据，课程名、时限、教室、老师各占一行分行展示，绝不挤在一行；休讲补讲提醒条，示例一条；未读通知数徽标。课表页：一周网格骨架，虚构示例数据。通知页、全部功能页、我的页：先做空壳页，标题加占位说明开发中。
## 4 三语骨架
在マイページ放语言切换项：日本語、中文、English。切换后至少导航栏与各页标题文案跟着变，用示例文案表实现，默认日文。
## 5 文档（已由人工写好，不要重写）
README.md、DESIGN.md、.github/copilot-instructions.md 已由人工写好放在工作区，不要重写，只在发现与实现不一致时做最小修正。README 是公开仓门面：日文打头，含开发动机、功能一览、低频收纳与写操作走原页面的说明、技术栈、三语支持、开发状态与路线图、本地运行步骤、截图占位区、贡献与反馈、License MIT，文末附中文、英文各一节。DESIGN.md 是 9 节设计规范，copilot-instructions.md 是写码规矩。

## 6 验证与提交
跑 flutter pub get 和 flutter analyze，有报错就修到通过，或如实记录修不好的原因。示例数据一律虚构，不许出现真实姓名、真实账号、真实课表。分两次提交并推送到 main：先提交除 DESIGN.md 外的全部改动，提交信息第一版骨架：五栏导航与首页示例；再单独提交 DESIGN.md，提交信息加 DESIGN.md 设计规范。完成后报告：做了什么、哪些没做成及原因。
