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
