import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:melos_app/models/portal_nav.dart';

void main() {
  test(
    'portal URL validation accepts session path parameters only on portal',
    () {
      expect(
        isPortalUrl(
          Uri.parse(
            'https://melos-s.nagoya-ku.ac.jp/campusweb/campusportal.do;jsessionid=fictional?page=main',
          ),
        ),
        isTrue,
      );
      expect(
        isPortalUrl(
          Uri.parse('https://example.test/campusweb/campusportal.do'),
        ),
        isFalse,
      );
    },
  );

  // 第 10 轮：栏目切换先在门户外壳内按栏目名点原生菜单。
  // portalSectionNameForTab 必须给出日文栏目名（门户菜单是
  // 日文的）；同时钉死课表深链的子目标是日文
  // 「履修登録状況照会」——全链路没有任何英文 'timetable'
  // 关键字匹配（Gemini 曾怀疑英文关键字对日文菜单永远落
  // 空，代码核查结论是不成立，见 FIX-ROUND10 报告）。
  test('section names for in-shell menu clicks are the Japanese labels', () {
    expect(portalSectionNameForTab('rs'), '履修');
    expect(portalSectionNameForTab('gk'), '学生情報');
    expect(portalSectionNameForTab('unknown-tab'), isNull);
    final schedule = portalFunctions.firstWhere(
      (f) => f.name == '履修登録状況照会',
    );
    expect(schedule.tabId, 'rs');
    expect(schedule.childTarget, '履修登録状況照会');
    expect(schedule.childTarget, isNot(contains('timetable')));
  });

  test('功能总数与映射表一致（36 条）', () {
    expect(portalFunctions.length, 36);
  });

  test('按栏目统计与映射表一致', () {
    int count(String tabId) =>
        portalFunctions.where((f) => f.tabId == tabId).length;
    expect(count('gk'), 2);
    expect(count('rs'), 10);
    expect(count('aa'), 1);
    expect(count('si'), 2);
    expect(count('kh'), 3);
    expect(count('sb'), 1);
    expect(count('en'), 1);
    expect(count('kj'), 3);
    expect(count('re'), 6);
    expect(count('my'), 2);
    expect(count('ot'), 5);
  });

  test('无权限功能共 2 条', () {
    final restricted = portalFunctions
        .where((f) => f.access == AccessType.noPermission)
        .toList();
    expect(restricted.length, 2);
    expect(restricted.map((f) => f.name).toSet(), {
      '教職・資格関連科目修得状況確認',
      '自己評価シート入力',
    });
  });

  test('mapped read-only entries are explicitly native-rendered', () {
    final readOnly = portalFunctions.where((function) => function.isReadOnly);

    expect(readOnly.map((function) => function.name).toSet(), {
      '学生カルテ',
      '履修登録状況照会',
      '授業ポートフォリオ',
      '事前登録照会',
      '自己判定',
      '資格自己判定',
      '出欠状況参照',
      '期末試験時間割照会',
      '単位修得状況照会',
      '休講補講参照',
      '施設利用状況参照',
      'シラバス参照',
      '新着掲示',
      '掲示板',
      '行事予定',
      '企業照会',
      '卒業生照会',
      '面談予約参照',
      'ダウンロードセンター',
      'FAQ',
    });
  });

  test('直达功能（jsClick）生成 3 步导航', () {
    final fn = findFunction('休講補講参照');
    expect(fn, isNotNull);
    expect(fn!.tabId, 'kh');
    expect(fn.access, AccessType.jsClick);
    final steps = navSteps(fn);
    expect(steps.length, 3);
    expect(steps[0].description, contains('tabId=kh'));
    expect(steps[0].description, contains(portalBaseUrl));
    expect(steps[1].description, contains('休講補講参照'));
    expect(steps[2].description, contains('休講補講参照'));
  });

  test('无权限功能生成 1 步提示', () {
    final fn = findFunction('教職・資格関連科目修得状況確認');
    expect(fn, isNotNull);
    expect(fn!.tabId, 'rs');
    expect(fn.access, AccessType.noPermission);
    final steps = navSteps(fn);
    expect(steps.length, 1);
    expect(steps[0].description, contains('无权限'));
  });

  test('补录的两条履修功能在表内', () {
    final a = findFunction('自己判定');
    final b = findFunction('資格自己判定');
    expect(a, isNotNull);
    expect(a!.tabId, 'rs');
    expect(a.access, AccessType.jsClick);
    expect(b, isNotNull);
    expect(b!.tabId, 'rs');
    expect(b.access, AccessType.jsClick);
  });

  test('查不到的功能返回 null', () {
    expect(findFunction('不存在的功能'), isNull);
  });

  test('映射中的外部功能通过门户栏目和子项到达', () {
    const fn = PortalFunction(
      tabId: 're',
      sectionName: '就職',
      name: '求人検索',
      access: AccessType.external,
    );
    final steps = navSteps(fn);
    expect(steps.length, 3);
    expect(steps[0].description, contains('tabId=re'));
    expect(steps[1].description, contains('求人検索'));
    expect(steps[2].description, contains('外部'));
  });

  test('外部功能提供地址时生成 1 步', () {
    const fn = PortalFunction(
      tabId: 're',
      sectionName: '就職',
      name: '求人検索',
      access: AccessType.external,
      externalUrl: 'https://example.invalid/jobs',
    );
    final steps = navSteps(fn);
    expect(steps.length, 1);
    expect(steps[0].description, contains('https://example.invalid/jobs'));
  });

  test('所有条目字段完整且 tabId 在已知栏目内', () {
    const knownTabIds = {
      'gk',
      'rs',
      'aa',
      'si',
      'kh',
      'sb',
      'en',
      'kj',
      're',
      'my',
      'ot',
    };
    for (final fn in portalFunctions) {
      expect(
        knownTabIds.contains(fn.tabId),
        isTrue,
        reason: '未知 tabId：${fn.tabId}（${fn.name}）',
      );
      expect(fn.sectionName, isNotEmpty);
      expect(fn.name, isNotEmpty);
      expect(fn.childTarget, isNotEmpty);
      expect(fn.arrivalTitle, isNotEmpty);
    }
    final names = portalFunctions.map((f) => f.name).toList();
    expect(names.toSet().length, names.length);
  });

  test('portal mapping rows stay aligned with the documentation', () {
    final document = File('docs/portal-mapping.md').readAsStringSync();
    final documentedRows = document
        .split('\n')
        .where(
          (line) => RegExp(
            r'^\| [^|]+ \| (gk|rs|aa|si|kh|sb|en|kj|re|my|ot) \|',
          ).hasMatch(line),
        )
        .toList();
    expect(documentedRows.length, portalFunctions.length);
    for (final fn in portalFunctions) {
      expect(
        document,
        contains(
          '| ${fn.sectionName} | ${fn.tabId} | ${fn.childTarget} | '
          '${fn.arrivalTitle} |',
        ),
        reason: 'Missing mapping documentation for ${fn.name}',
      );
    }
    expect(externalPortalFunctions.map((fn) => fn.name), contains('求人検索'));
  });
}
