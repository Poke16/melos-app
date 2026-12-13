# 更新日志

## 2026-12-13

- 修复 iOS CocoaPods 配置：显式使用 trunk CDN 源并设置最低 iOS 版本为 15.0。
- iOS CI 中 `pod repo update` 未刷新依赖解析所用的 trunk specs，导致找不到 `OrderedSet (~> 6.0.3)`；改为在构建前运行 `pod install --repo-update`，以刷新 specs 并供修复后的平台构建重新生成产物。
