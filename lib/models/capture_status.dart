/// 门户抓取链路的可观测状态（第 6 轮新增）。
///
/// 背景：1.4.6 真机实测中，原生「お知らせ」「時間割」在门户页里
/// 明明有真实数据却始终显示「未読み込み」的空态，而整条抓取链路
/// （深链导航 → 学期切换 → 目标表探针 → 解析器 → 状态回填）的每一
/// 级失败都只汇聚成 WebView 页内一闪而过的 snackbar，页面关掉后
/// 无影无踪，原生侧状态与「从未尝试过」无法区分。本模型把每次
/// 抓取的结果（抓了哪个页、解析出几条、失败原因代码）留成应用
/// 状态，渲染到原生页面的空态小字里，下一轮真机复测可以直接
/// 读出断点在哪一级，不再靠猜。
///
/// [failureReason] 是稳定的短代码（如 target_table_timeout、
/// parse_failed: ...、navigation_not_arrived），不是给最终用户
/// 的文案；渲染层会在它外面包上本地化的「上次读取失败」字样，
/// 代码本身保持原样以便对照日志（[portal] 前缀的 debugPrint）。
library;

import 'capture_diagnostics.dart';

enum CapturePhase { notStarted, running, succeeded, failed }

class CaptureStatus {
  const CaptureStatus({
    required this.phase,
    this.itemCount,
    this.failureReason,
    this.updatedAt,
    this.outcome,
    this.diagnostics,
  });

  const CaptureStatus.notStarted()
    : phase = CapturePhase.notStarted,
      itemCount = null,
      failureReason = null,
      updatedAt = null,
      outcome = null,
      diagnostics = null;

  final CapturePhase phase;

  /// 解析成功时的条数（课表 = 课程数，通知 = 通知数）。
  final int? itemCount;

  /// 失败原因代码，仅 [CapturePhase.failed] 时有值。
  final String? failureReason;

  /// 本状态被写入的时刻（设备本地时间）。
  final DateTime? updatedAt;

  /// 四态判定结果（第 7 轮）。第 6 轮路径（导航级失败等）写入的
  /// 状态可能没有 outcome，此时小字回退到原因代码文案；带
  /// outcome 的失败按四态显示对应的纯信息文案。
  final CaptureOutcome? outcome;

  /// 本次抓取的帧级诊断（第 7 轮），供小字细分与日志对照。
  final CaptureDiagnostics? diagnostics;

  bool get hasRun => phase != CapturePhase.notStarted;

  CaptureStatus running({DateTime? at}) => CaptureStatus(
    phase: CapturePhase.running,
    itemCount: itemCount,
    updatedAt: at ?? updatedAt,
  );

  CaptureStatus succeeded({
    required int count,
    required DateTime at,
    CaptureDiagnostics? diagnostics,
  }) => CaptureStatus(
    phase: CapturePhase.succeeded,
    itemCount: count,
    updatedAt: at,
    outcome: CaptureOutcome.success,
    diagnostics: diagnostics,
  );

  CaptureStatus failed({
    required String reason,
    required DateTime at,
    CaptureOutcome? outcome,
    CaptureDiagnostics? diagnostics,
  }) => CaptureStatus(
    phase: CapturePhase.failed,
    failureReason: reason,
    updatedAt: at,
    outcome: outcome,
    diagnostics: diagnostics,
  );
}
