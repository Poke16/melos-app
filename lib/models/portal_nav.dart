// 门户直达导航表（里程碑 2「登录与内嵌页」的导航数据源）。
// 原稿来自 ChatGPT 外援，已实跑验证（见 test/portal_nav_test.dart）。
// 功能数与 docs/portal-mapping.md 的映射表一致（36 条）。
// 注意：原稿自带的 main() 自测存在空安全编译错误，
// 已改写为 test 框架断言测试，不再保留 main()。

enum AccessType { jsClick, external, noPermission }

class PortalFunction {
  final String tabId;
  final String sectionName;
  final String name;
  final String childTarget;
  final String arrivalTitle;
  final AccessType access;
  final String? externalUrl;
  final bool isReadOnly;

  const PortalFunction({
    required this.tabId,
    required this.sectionName,
    required this.name,
    String? childTarget,
    String? arrivalTitle,
    required this.access,
    this.externalUrl,
    this.isReadOnly = false,
  }) : childTarget = childTarget ?? name,
       arrivalTitle = arrivalTitle ?? name;
}

/// 校园门户主页
const String portalBaseUrl =
    'https://melos-s.nagoya-ku.ac.jp/campusweb/campusportal.do';

String portalSectionUrl(String tabId) =>
    '$portalBaseUrl?page=main&tabId=$tabId';

/// tabId → 门户壳页顶部菜单的栏目名（第 10 轮）。
///
/// 导航口径变更：栏目切换优先在门户外壳内点原生菜单（保留
/// 门户自己的 POST/flow 状态），loadSection 先按这个名字在
/// 页内找可点击元素点它（第 12 轮起同名多个时按确定性优先
/// 序点第一个，不再要求唯一命中）；只有找不到菜单元素时
/// 才退回 [portalSectionUrl]（门户自己公布的栏目地址，非
/// 拼造深链）。数据来自下方导航表本身，不另立一份名单。
String? portalSectionNameForTab(String tabId) {
  for (final function in portalFunctions) {
    if (function.tabId == tabId) return function.sectionName;
  }
  return null;
}

bool isPortalUrl(Uri url) {
  final pathWithoutParameters = url.path.split(';').first;
  return url.scheme == 'https' &&
      url.host == 'melos-s.nagoya-ku.ac.jp' &&
      pathWithoutParameters.endsWith('/campusportal.do');
}

/// 校园门户功能导航表
const List<PortalFunction> portalFunctions = [
  // 学生情報 gk
  PortalFunction(
    tabId: 'gk',
    sectionName: '学生情報',
    name: '学生カルテ',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),
  PortalFunction(
    tabId: 'gk',
    sectionName: '学生情報',
    name: '保護者メールアドレス登録',
    access: AccessType.jsClick,
  ),

  // 履修 rs
  PortalFunction(
    tabId: 'rs',
    sectionName: '履修',
    name: '履修登録状況照会',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),
  PortalFunction(
    tabId: 'rs',
    sectionName: '履修',
    name: '授業ポートフォリオ',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),
  PortalFunction(
    tabId: 'rs',
    sectionName: '履修',
    name: '事前登録',
    access: AccessType.jsClick,
  ),
  PortalFunction(
    tabId: 'rs',
    sectionName: '履修',
    name: '事前登録照会',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),
  PortalFunction(
    tabId: 'rs',
    sectionName: '履修',
    name: 'レポート提出・提出レポート参照',
    access: AccessType.jsClick,
  ),
  PortalFunction(
    tabId: 'rs',
    sectionName: '履修',
    name: '取得予定教職・資格免許状申請',
    access: AccessType.jsClick,
  ),
  PortalFunction(
    tabId: 'rs',
    sectionName: '履修',
    name: '教職・資格関連科目修得状況確認',
    access: AccessType.noPermission,
  ),
  PortalFunction(
    tabId: 'rs',
    sectionName: '履修',
    name: '自己評価シート入力',
    access: AccessType.noPermission,
  ),

  // 补：原稿漏掉的两条（与映射表一致）
  PortalFunction(
    tabId: 'rs',
    sectionName: '履修',
    name: '自己判定',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),
  PortalFunction(
    tabId: 'rs',
    sectionName: '履修',
    name: '資格自己判定',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),

  // 出欠 aa
  PortalFunction(
    tabId: 'aa',
    sectionName: '出欠',
    name: '出欠状況参照',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),

  // 試験・成績 si
  PortalFunction(
    tabId: 'si',
    sectionName: '試験・成績',
    name: '期末試験時間割照会',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),
  PortalFunction(
    tabId: 'si',
    sectionName: '試験・成績',
    name: '単位修得状況照会',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),

  // 休補 kh
  PortalFunction(
    tabId: 'kh',
    sectionName: '休補・スケジュール',
    name: 'スケジュール管理',
    access: AccessType.jsClick,
  ),
  PortalFunction(
    tabId: 'kh',
    sectionName: '休補・スケジュール',
    name: '休講補講参照',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),
  PortalFunction(
    tabId: 'kh',
    sectionName: '休補・スケジュール',
    name: '施設利用状況参照',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),

  // シラバス sb
  PortalFunction(
    tabId: 'sb',
    sectionName: 'シラバス',
    name: 'シラバス参照',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),

  // アンケート en
  PortalFunction(
    tabId: 'en',
    sectionName: 'アンケート',
    name: 'アンケート回答・集計結果照会',
    access: AccessType.jsClick,
  ),

  // 掲示板 kj
  PortalFunction(
    tabId: 'kj',
    sectionName: '掲示板',
    name: '新着掲示',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),
  PortalFunction(
    tabId: 'kj',
    sectionName: '掲示板',
    name: '掲示板',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),
  PortalFunction(
    tabId: 'kj',
    sectionName: '掲示板',
    name: '行事予定',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),

  // 就職 re
  PortalFunction(
    tabId: 're',
    sectionName: '就職',
    name: 'インターンシップ状況報告',
    access: AccessType.jsClick,
  ),
  PortalFunction(
    tabId: 're',
    sectionName: '就職',
    name: '企業照会',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),
  PortalFunction(
    tabId: 're',
    sectionName: '就職',
    name: '卒業生照会',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),
  PortalFunction(
    tabId: 're',
    sectionName: '就職',
    name: '進路希望入力',
    access: AccessType.jsClick,
  ),
  PortalFunction(
    tabId: 're',
    sectionName: '就職',
    name: '進路決定入力',
    access: AccessType.jsClick,
  ),
  PortalFunction(
    tabId: 're',
    sectionName: '就職',
    name: '就職活動入力',
    access: AccessType.jsClick,
  ),

  // 面談予約 my
  PortalFunction(
    tabId: 'my',
    sectionName: '面談予約',
    name: '面談予約登録',
    access: AccessType.jsClick,
  ),
  PortalFunction(
    tabId: 'my',
    sectionName: '面談予約',
    name: '面談予約参照',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),

  // お役立ち機能 ot
  PortalFunction(
    tabId: 'ot',
    sectionName: 'お役立ち機能',
    name: '各種申請',
    access: AccessType.jsClick,
  ),
  PortalFunction(
    tabId: 'ot',
    sectionName: 'お役立ち機能',
    name: 'ダウンロードセンター',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),
  PortalFunction(
    tabId: 'ot',
    sectionName: 'お役立ち機能',
    name: 'リンク登録',
    access: AccessType.jsClick,
  ),
  PortalFunction(
    tabId: 'ot',
    sectionName: 'お役立ち機能',
    name: 'FAQ',
    access: AccessType.jsClick,
    isReadOnly: true,
  ),
  PortalFunction(
    tabId: 'ot',
    sectionName: 'お役立ち機能',
    name: 'パスワード変更',
    access: AccessType.jsClick,
  ),
];

/// 门户内点击后会离开门户域名的功能；目标 URL 由门户自身提供。
const List<PortalFunction> externalPortalFunctions = [
  PortalFunction(
    tabId: 're',
    sectionName: '就職',
    name: '求人検索',
    access: AccessType.external,
  ),
];

/// 导航步骤
class Step {
  final String description;

  const Step(this.description);

  @override
  String toString() => description;
}

/// 根据功能类型生成导航步骤
List<Step> navSteps(PortalFunction fn) {
  switch (fn.access) {
    case AccessType.jsClick:
      return [
        Step('打开栏目地址：${portalSectionUrl(fn.tabId)}'),
        Step('在页面内点击子功能：${fn.childTarget}'),
        Step('校验页面标题等于：${fn.arrivalTitle}'),
      ];

    case AccessType.external:
      final url = fn.externalUrl;
      if (url != null && url.isNotEmpty) {
        return [Step('打开外部地址：$url')];
      }
      return [
        Step('打开栏目地址：${portalSectionUrl(fn.tabId)}'),
        Step('点击门户中的外部功能：${fn.childTarget}'),
        Step('标识外部网站：${fn.name}'),
      ];

    case AccessType.noPermission:
      return [Step('提示无权限：${fn.name}')];
  }
}

/// 按功能名称查找
PortalFunction? findFunction(String name) {
  for (final fn in [...portalFunctions, ...externalPortalFunctions]) {
    if (fn.name == name) {
      return fn;
    }
  }
  return null;
}
