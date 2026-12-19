import 'dart:convert';

/// A small native component catalog. Model data never becomes executable UI.
const aiUiInstructions = r'''
呈现规则：用户需要解释、对比、总结、计划、步骤或数据时，默认主动给1–3个有用的原生组件，先一句结论；不要等待用户明确要求卡片。问候、单个事实、用户要求纯文本时自然用文字。不要把同一内容在正文与组件重复一遍。每个组件放在独立的 ```kexi-ui 围栏内，单行紧凑JSON，以 ``` 结束；最多8个，每个有type、title、summary。可用字段示例：
card: {"type":"card","title":"建议","summary":"先复习基础","body":"具体建议","tag":"学习建议"}
metrics: {"type":"metrics","title":"统计","summary":"共2节课程","items":[{"label":"课程","value":"2","detail":"已查询范围"}]}
timeline: {"type":"timeline","title":"学习计划","summary":"分两步复习","items":[{"label":"第一步","title":"复习概念","detail":"20分钟"}]}
table: {"type":"table","title":"比较","summary":"两种方案的差别","columns":["方案","特点"],"rows":[["A","简洁"],["B","详细"]]}
bars: {"type":"bars","title":"时长分布","summary":"数学30分钟，英语20分钟","unit":"分钟","items":[{"label":"数学","value":30},{"label":"英语","value":20}]}
choices: {"type":"choices","title":"继续探索","summary":"可继续细化计划","items":[{"label":"细化计划","prompt":"请把上面的计划细化为具体步骤"}]}
rich: {"type":"rich","title":"抓住重点","summary":"一个核心概念","runs":[{"text":"核心词","style":"accent"},{"text":" 简短解释","style":"body"}]}，runs最多12项；style仅body/strong/accent/positive/warning/muted/code，适度强调。
progress: {"type":"progress","title":"本周进度","summary":"数学完成60%","style":"ring","unit":"","items":[{"label":"数学","value":60,"max":100,"detail":"可选说明"}]}，style=ring环形进度（≤4项最好看）或bar条形进度；max缺省100，value≤max，非负；完成度、目标达成、学期进度用progress。
line/donut沿用bars的items和unit格式：时间趋势用line，占比≤6类用donut，分类比较用bars；line可以负值，其他非负。
checklist: {"type":"checklist","title":"准备清单","summary":"可勾选检查","items":[{"label":"带教材","detail":"确认所需材料"}]}
tabs: {"type":"tabs","title":"换个角度","summary":"切换查看","items":[{"label":"原理","body":"**关键解释**"},{"label":"例子","body":"简短例子"}]}，最多4项。
每组items≤8项，表格≤5列16行。正文和card/tabs的body支持Markdown加粗、斜体、==重点==、行内代码。card可用tone=accent/positive/warning/neutral。图表只用已知值或明确标注的建议值，不虚构统计；没有数值用rich/card/timeline。清单勾选和tabs/图表选择仅为本地阅读状态，不能声称保存课程。choices点击才发送可见追问。课程查询必须先用原有工具，修改仍走工具与审批；组件无保存权限。不输出HTML/脚本/任意颜色/嵌套组件，不讨论内部协议。
完整格式示例（需要解释概念时可以直接这样回答，不必先写一大段重复正文）：
```kexi-ui
{"type":"rich","title":"理解方法","summary":"先抓住核心，再联系例子","runs":[{"text":"核心概念","style":"accent"},{"text":"：用一句话说清楚，再用一个实际例子检验理解。","style":"body"}]}
```
输出前检查：解释、建议、对比、多步任务、统计类回答至少选一个合适组件；没有图表数据时选rich/card，而不是放弃智能UI。只有问候、简单单一事实、追问澄清或用户明确要求文字时才仅用普通文字。不要为了组件扩写答案，不要补造数值。
''';

class AiUiNode {
  const AiUiNode(
    this.type,
    this.title,
    this.summary,
    this.data,
    this.signature,
  );
  final String type, title, summary;
  final String signature;
  final Map<String, dynamic> data;
  String get plainText {
    final parts = <String>[title, summary];
    if (data['body'] case final String body) parts.add(body);
    if (data['runs'] case final List runs) {
      parts.add(runs.map((r) => (r as Map)['text'] as String).join());
    }
    for (final row in (data['items'] as List? ?? const [])) {
      if (row is Map) {
        parts.add(
          row.entries
              .where((e) => e.key != 'prompt')
              .map((e) => '${e.value}')
              .join(' · '),
        );
      }
    }
    if (data['columns'] case final List columns) parts.add(columns.join(' · '));
    for (final row in (data['rows'] as List? ?? const [])) {
      parts.add((row as List).join(' · '));
    }
    return parts.where((s) => s.isNotEmpty).join('\n');
  }
}

AiUiNode? aiParseUiNode(String source) {
  if (source.length > 16000) return null;
  try {
    final m = jsonDecode(source);
    if (m is! Map<String, dynamic>) return null;
    String text(Object? v, int max) {
      if (v is! String || v.trim().isEmpty || v.length > max) {
        throw const FormatException();
      }
      return v.trim();
    }

    String scalar(Object? v, int max) {
      if (v is num && v.isFinite || v is bool) return text('$v', max);
      return text(v, max);
    }

    final type = text(m['type'], 16);
    final title = text(m['title'], 100);
    final summary = text(m['summary'], 600);
    final data = <String, dynamic>{};
    switch (type) {
      case 'card':
        data['body'] = text(m['body'], 2400);
        if (m['tag'] != null) data['tag'] = text(m['tag'], 40);
        if (m['tone'] != null) {
          if (!{'accent', 'positive', 'warning', 'neutral'}.contains(m['tone'])) {
            return null;
          }
          data['tone'] = m['tone'];
        }
      case 'rich':
        if (m['runs'] is! List ||
            (m['runs'] as List).isEmpty ||
            (m['runs'] as List).length > 12) {
          return null;
        }
        data['runs'] = (m['runs'] as List).map((r) {
          if (r is! Map ||
              r['text'] is! String ||
              !{
                'body',
                'strong',
                'accent',
                'positive',
                'warning',
                'muted',
                'code',
              }.contains(r['style'])) {
            throw const FormatException();
          }
          text(r['text'], 600);
          return <String, dynamic>{'text': r['text'], 'style': r['style']};
        }).toList();
      case 'checklist' || 'tabs':
        if (m['items'] is! List) return null;
        final entries = m['items'] as List;
        if (entries.isEmpty || entries.length > (type == 'tabs' ? 4 : 8)) {
          return null;
        }
        data['items'] = entries.map((item) {
          if (item is! Map) throw const FormatException();
          return <String, dynamic>{
            'label': text(item['label'], 100),
            if (type == 'tabs') 'body': text(item['body'], 1600),
            if (type == 'checklist' && item['detail'] != null)
              'detail': text(item['detail'], 800),
          };
        }).toList();
      case 'table':
        if (m['columns'] is! List || m['rows'] is! List) return null;
        final columns = m['columns'] as List, rows = m['rows'] as List;
        if (columns.isEmpty || columns.length > 5 || rows.length > 16) {
          return null;
        }
        data['columns'] = columns.map((c) => text(c, 100)).toList();
        data['rows'] = rows.map((r) {
          if (r is! List || r.length != columns.length) {
            throw const FormatException();
          }
          return r.map((v) => scalar(v, 500)).toList();
        }).toList();
      case 'metrics' || 'timeline' || 'bars' || 'line' || 'donut' || 'choices':
        final items = m['items'];
        if (items is! List || items.isEmpty || items.length > 8) return null;
        if ({'bars', 'line', 'donut'}.contains(type)) {
          data['unit'] = m['unit'] == null ? '' : text(m['unit'], 20);
        }
        data['items'] = items.map((item) {
          if (item is! Map) throw const FormatException();
          final row = <String, dynamic>{'label': text(item['label'], 100)};
          switch (type) {
            case 'metrics':
              row['value'] = scalar(item['value'], 100);
              if (item['detail'] != null) {
                row['detail'] = text(item['detail'], 400);
              }
            case 'timeline':
              row['title'] = text(item['title'], 160);
              if (item['detail'] != null) {
                row['detail'] = text(item['detail'], 800);
              }
            case 'bars' || 'line' || 'donut':
              final v = item['value'];
              if (v is! num ||
                  !v.isFinite ||
                  v < (type == 'line' ? -1e9 : 0) ||
                  v > 1e9) {
                throw const FormatException();
              }
              row['value'] = v;
            case 'choices':
              row['prompt'] = text(item['prompt'], 1200);
          }
          return row;
        }).toList();
      case 'progress':
        final items = m['items'];
        if (items is! List || items.isEmpty || items.length > 8) return null;
        final style = m['style'] ?? 'bar';
        if (style != 'ring' && style != 'bar') return null;
        data['style'] = style;
        data['unit'] = m['unit'] == null || m['unit'] == ''
            ? ''
            : text(m['unit'], 20);
        data['items'] = items.map((item) {
          if (item is! Map) throw const FormatException();
          final v = item['value'], max = item['max'] ?? 100;
          if (v is! num || max is! num || !v.isFinite || !max.isFinite ||
              v < 0 || max <= 0 || max > 1e9) {
            throw const FormatException();
          }
          return <String, dynamic>{
            'label': text(item['label'], 100),
            'value': v > max ? max : v,
            'max': max,
            if (item['detail'] != null) 'detail': text(item['detail'], 400),
          };
        }).toList();
      default:
        return null;
    }
    return AiUiNode(type, title, summary, data, source);
  } catch (_) {
    return null;
  }
}

/// Human-readable copies, notifications and history titles never expose JSON.
String aiUiPlainText(String source) =>
    source.replaceAllMapped(RegExp(r'```kexi-ui\s*\n([\s\S]*?)(?:```|$)'), (m) {
      final node = aiParseUiNode(m[1]!.trim());
      if (node != null) return node.plainText;
      try {
        final value = jsonDecode(m[1]!.trim());
        if (value is Map && value['summary'] is String) {
          return (value['summary'] as String).substring(
            0,
            (value['summary'] as String).length.clamp(0, 600),
          );
        }
      } catch (_) {}
      return '内容未完整生成，可继续回答。';
    });
