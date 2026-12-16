/// 抓取结果的四态建模与帧级诊断（第 7 轮）。
///
/// 背景（Gemini 独立审查，2026-12-16 采纳）：第 6 轮由「原生页显示
/// 未读取空态」反推「失败在解析器之前」，这个推断有漏洞——解析器
/// 找不到目标节点返回空时，上层同样显示未读取。也就是说空态根本
/// 分不清断点。本模型把每次抓取的结果显式分成四态，并把判定所需
/// 的全部证据（脚本回传的帧诊断 + 解析器的原始/过滤后条数）随
/// CaptureStatus 一起留存：
///
/// * [CaptureOutcome.pageNotCaptured]：页面没抓到——脚本失败/无
///   回传、总 HTML 字节数为 0、或当前 URL 落在登录页（会话已失效）。
/// * [CaptureOutcome.structureMissing]：抓到了页面，但目标容器
///   （解析器已知的课表/通知表形状）一个都没命中。
/// * [CaptureOutcome.parsedEmpty]：命中了容器但最终 0 条。再分
///   两种：[ParsedEmptyKind.filteredOut]——解析本身产出了条目
///   （rawParsedCount > 0）但被过滤掉（如页面显示的是另一学期，
///   条目不属于要抓的学期，拒绝入库）；[ParsedEmptyKind
///   .parserProducedNothing]——解析本身没产出（rawParsedCount
///   == 0，含解析器抛异常）。
/// * [CaptureOutcome.success]：过滤后条数 > 0。
///
/// 第 8 轮追加 [MainFrameReadiness]：真实快照证明功能页在门户
/// 首页 `#main-frame` portlet 的 iframe 里异步加载，抓取前的
/// 就绪等待结论（ready/超时、就绪帧 URL）随诊断一并留存，
/// 四态之外再细分「iframe 根本没加载出来」这一段断点。
library;

/// 抓取四态。
enum CaptureOutcome {
  pageNotCaptured,
  structureMissing,
  parsedEmpty,
  success,
}

/// [CaptureOutcome.parsedEmpty] 的细分。
enum ParsedEmptyKind { filteredOut, parserProducedNothing }

/// 单个帧（顶层文档或一个 iframe/frame 文档）的抓取诊断。
class FrameDiagnostic {
  const FrameDiagnostic({
    required this.path,
    required this.url,
    required this.crossOrigin,
    required this.htmlBytes,
    required this.tableCount,
    required this.hitCount,
    required this.rowCount,
  });

  factory FrameDiagnostic.fromJson(Map<dynamic, dynamic> json) {
    int asInt(Object? value) => value is num ? value.toInt() : 0;
    return FrameDiagnostic(
      path: json['path']?.toString() ?? '',
      url: json['url']?.toString() ?? '',
      crossOrigin: json['crossOrigin'] == true,
      htmlBytes: asInt(json['htmlBytes']),
      tableCount: asInt(json['tableCount']),
      hitCount: asInt(json['hitCount']),
      rowCount: asInt(json['rowCount']),
    );
  }

  /// 帧路径，如 top、top/iframe[0]、top/iframe[0]/frame[1]。
  final String path;

  /// 去 query 的 URL（跨源帧为 src 的路径部分）。
  final String url;

  /// 跨源不可访问（只有路径与 URL，没有文档内容）。
  final bool crossOrigin;

  /// 该帧文档的 HTML 字节数（JS 字符数）。
  final int htmlBytes;

  /// 该帧内的 table 总数。
  final int tableCount;

  /// 该帧内命中目标形状的容器数。
  final int hitCount;

  /// 命中容器内的总行数（原始行数）。
  final int rowCount;

  Map<String, Object?> toJson() => {
    'path': path,
    'url': url,
    'crossOrigin': crossOrigin,
    'htmlBytes': htmlBytes,
    'tableCount': tableCount,
    'hitCount': hitCount,
    'rowCount': rowCount,
  };
}

/// main-frame 就绪等待的结果（第 8 轮）。
///
/// 2026-12-16 真机导出的真实快照证明功能页住在门户首页
/// `#main-frame` portlet 内的 iframe 里、由门户 JS 异步加载；
/// 抓取前先用等待脚本（services/portal_scripts.dart 的
/// portalMainFrameWaitFunctionBody）确认该 iframe 的文档已换成
/// 功能页且目标形状已出现，结果定型为本模型随诊断留存：
/// [ready] 为 false 时抓取仍会继续走提取（由解析器与四态裁决），
/// 但小字与日志能直接看出卡在「iframe 没加载出来」这一段。
class MainFrameReadiness {
  const MainFrameReadiness({
    required this.ready,
    required this.finishReason,
    required this.elapsedMs,
    required this.framePath,
    required this.frameUrl,
    required this.frames,
  });

  /// 由等待脚本的回传值构造。
  factory MainFrameReadiness.fromScriptResult(Map<dynamic, dynamic> value) {
    int asInt(Object? item) => item is num ? item.toInt() : 0;
    final rawFrames = value['frames'];
    return MainFrameReadiness(
      ready: value['ready'] == true,
      finishReason: value['finishReason']?.toString() ?? 'unknown',
      elapsedMs: asInt(value['elapsedMs']),
      framePath: value['framePath']?.toString(),
      frameUrl: value['frameUrl']?.toString(),
      frames: List.unmodifiable([
        if (rawFrames is List)
          for (final frame in rawFrames)
            if (frame is Map) FrameDiagnostic.fromJson(frame),
      ]),
    );
  }

  /// 双条件是否成立（iframe 文档已变且目标形状已出现，
  /// 或 reload 模式下重载已完成）。
  final bool ready;

  /// ready / ready_after_reload / timeout。
  final String finishReason;

  /// 等待耗时（毫秒）。
  final int elapsedMs;

  /// 就绪帧路径（如 top/iframe[0]）；未就绪时为 null。
  final String? framePath;

  /// 就绪帧 URL（去 query）；未就绪时为 null。
  final String? frameUrl;

  /// 候选帧（main-frame 内 iframe 优先）的等待结束时诊断。
  final List<FrameDiagnostic> frames;
}

/// 一次提取的完整诊断。脚本回传部分在抓取时定型；
/// [rawParsedCount]/[filteredCount]/[emptyKind] 由 Dart 侧解析、
/// 过滤完成后经 [copyWith] 补齐。
/// [mainFrameReady]/[mainFrameUrl] 由抓取前的 main-frame 就绪
/// 等待（第 8 轮）在 Dart 侧经 [copyWith] 补齐。
class CaptureDiagnostics {
  const CaptureDiagnostics({
    required this.finishReason,
    required this.elapsedMs,
    required this.totalHtmlBytes,
    required this.accessibleFrameCount,
    required this.crossOriginFrameCount,
    required this.hitContainerCount,
    required this.rawRowCount,
    required this.onLoginPage,
    required this.pageTerm,
    required this.frames,
    this.rawParsedCount,
    this.filteredCount,
    this.emptyKind,
    this.mainFrameReady,
    this.mainFrameUrl,
  });

  /// 由提取脚本（portal_scripts.dart）的回传值构造。
  factory CaptureDiagnostics.fromScriptResult(Map<dynamic, dynamic> value) {
    int asInt(Object? item) => item is num ? item.toInt() : 0;
    final rawFrames = value['frames'];
    return CaptureDiagnostics(
      finishReason: value['finishReason']?.toString() ?? 'unknown',
      elapsedMs: asInt(value['elapsedMs']),
      totalHtmlBytes: asInt(value['totalHtmlBytes']),
      accessibleFrameCount: asInt(value['accessibleFrameCount']),
      crossOriginFrameCount: asInt(value['crossOriginFrameCount']),
      hitContainerCount: asInt(value['hitContainerCount']),
      rawRowCount: asInt(value['rawRowCount']),
      onLoginPage: value['onLoginPage'] == true,
      pageTerm: value['pageTerm']?.toString(),
      frames: List.unmodifiable([
        if (rawFrames is List)
          for (final frame in rawFrames)
            if (frame is Map) FrameDiagnostic.fromJson(frame),
      ]),
    );
  }

  /// 脚本结束原因：hit / hit_after_mutation / hit_timeout /
  /// timeout / immediate。
  final String finishReason;

  /// 提取耗时（毫秒）。
  final int elapsedMs;

  /// 全部可访问帧的 HTML 字节数合计。
  final int totalHtmlBytes;

  /// 可访问帧数（含顶层文档）。
  final int accessibleFrameCount;

  /// 跨源不可访问帧数。
  final int crossOriginFrameCount;

  /// 命中目标形状的容器总数。
  final int hitContainerCount;

  /// 命中容器内的原始行数合计。
  final int rawRowCount;

  /// 页面上存在门户登录表单（会话失效时抓到的会是登录页）。
  final bool onLoginPage;

  /// 页面当前已选学期：'first' / 'second' / null（判定不能）。
  final String? pageTerm;

  /// 每帧诊断。
  final List<FrameDiagnostic> frames;

  /// 解析器原始产出条数（过滤前）；解析未跑或抛异常时为 0/null。
  final int? rawParsedCount;

  /// 过滤后条数（最终接纳条数）。
  final int? filteredCount;

  /// parsedEmpty 时的细分，其余状态为 null。
  final ParsedEmptyKind? emptyKind;

  /// 抓取前 main-frame 就绪等待的结论（第 8 轮）：true 表示
  /// 功能页 iframe 已加载出目标内容；false 表示等到超时仍未
  /// 就绪（抓取照常继续，靠提取与四态裁决）；等待未跑或脚本
  /// 失败时为 null。
  final bool? mainFrameReady;

  /// 就绪帧的 URL（去 query）；未就绪/未跑时为 null。
  final String? mainFrameUrl;

  CaptureDiagnostics copyWith({
    int? rawParsedCount,
    int? filteredCount,
    ParsedEmptyKind? emptyKind,
    bool? mainFrameReady,
    String? mainFrameUrl,
  }) {
    return CaptureDiagnostics(
      finishReason: finishReason,
      elapsedMs: elapsedMs,
      totalHtmlBytes: totalHtmlBytes,
      accessibleFrameCount: accessibleFrameCount,
      crossOriginFrameCount: crossOriginFrameCount,
      hitContainerCount: hitContainerCount,
      rawRowCount: rawRowCount,
      onLoginPage: onLoginPage,
      pageTerm: pageTerm,
      frames: frames,
      rawParsedCount: rawParsedCount ?? this.rawParsedCount,
      filteredCount: filteredCount ?? this.filteredCount,
      emptyKind: emptyKind ?? this.emptyKind,
      mainFrameReady: mainFrameReady ?? this.mainFrameReady,
      mainFrameUrl: mainFrameUrl ?? this.mainFrameUrl,
    );
  }

  /// 一行式摘要，进 [portal] 诊断日志，与小字文案同口径对照。
  String get summary =>
      'finish=$finishReason elapsed=${elapsedMs}ms bytes=$totalHtmlBytes '
      'frames=$accessibleFrameCount+$crossOriginFrameCount '
      'hits=$hitContainerCount rows=$rawRowCount '
      'raw=${rawParsedCount ?? '-'} filtered=${filteredCount ?? '-'} '
      'term=${pageTerm ?? '-'} login=$onLoginPage '
      'mainFrame=${mainFrameReady ?? '-'}';
}

/// 提取产物：交解析器的 HTML + 诊断。
class CaptureExtraction {
  const CaptureExtraction({required this.html, required this.diagnostics});

  final String html;
  final CaptureDiagnostics diagnostics;
}

/// 四态判定（纯函数，单测覆盖全部组合）。
///
/// 判定顺序即断点顺序：先看页面有没有抓到，再看最终有没有数据，
/// 然后看容器有没有命中，最后才是解析/过滤阶段的问题。
/// [parsedCount] 为解析器产出条数，解析器抛异常时传 null；
/// [filteredCount] 为过滤后接纳条数。
CaptureOutcome classifyCaptureOutcome({
  required CaptureDiagnostics? diagnostics,
  required int? parsedCount,
  required int rawParsedCount,
  required int filteredCount,
}) {
  final evidence = diagnostics;
  if (evidence == null ||
      evidence.totalHtmlBytes == 0 ||
      evidence.onLoginPage) {
    return CaptureOutcome.pageNotCaptured;
  }
  if (filteredCount > 0) return CaptureOutcome.success;
  if (evidence.hitContainerCount == 0) {
    return CaptureOutcome.structureMissing;
  }
  return CaptureOutcome.parsedEmpty;
}

/// parsedEmpty 的细分：原始解析有产出却最终 0 条 = 被过滤掉；
/// 原始解析就是 0 = 解析本身没产出。
ParsedEmptyKind classifyParsedEmptyKind({
  required int rawParsedCount,
  required int filteredCount,
}) {
  return rawParsedCount > 0 && filteredCount == 0
      ? ParsedEmptyKind.filteredOut
      : ParsedEmptyKind.parserProducedNothing;
}
