import 'package:flutter/material.dart';

/// A2.5 R10 design tokens that are not colours (colours live in P2Palette).
class R11Tokens {
  const R11Tokens._();
  static const pageHorizontal = 20.0;
  static const pageHorizontalNarrow = 15.0;
  static const sectionGap = 24.0;
  static const cardPadding = 18.0;
  static const radiusCard = 23.0;
  static const radiusGroup = 22.0;
  static const radiusHero = 29.0;
  static const radiusRowIcon = 12.0;
  static const radiusButton = 17.0;

  // Dock A (expanded) / B (compact).
  static const dockHeightA = 66.0;
  static const dockHeightB = 52.0;
  static const dockIcon = 26.0;
  static const dockLabel = 11.0;
  static const orbA = 50.0;
  static const orbB = 44.0;
  static const orbTarget = 48.0;
  static const dockSide = 16.0;
  static const dockBottom = 10.0;
  static const orbGap = 10.0;

  static const pressMs = 150;
  static const morphMs = 360;
  static const overlayMs = 260;

  static double horizontal(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 360
      ? pageHorizontalNarrow
      : pageHorizontal;
}

/// Subject icon library (R12d: 20 -> 84 icons in 9 groups, plus automatic
/// matching from the course name). One family only: Material Symbols
/// "rounded" glyphs, which ship with Flutter (tree-shaken, no new asset, one
/// stroke weight and corner radius everywhere). Keys are persisted on
/// Course.iconKey (schema v6), so existing keys never change meaning; an
/// unknown or missing key falls back to [guess] on the course name, then to
/// the generic book.
class R11SubjectIcons {
  const R11SubjectIcons._();
  static const fallbackKey = 'book';

  /// Picker groups, in display order.
  static const groups = <(String, List<String>)>[
    (
      '通用',
      [
        'book',
        'reading',
        'library',
        'lecture',
        'morning',
        'selfstudy',
        'exam',
        'seminar',
        'notebook',
        'school',
      ],
    ),
    (
      '理学',
      [
        'calculator',
        'geometry',
        'stats',
        'atom',
        'flask',
        'leaf',
        'microscope',
        'dna',
        'astronomy',
        'earth',
      ],
    ),
    (
      '工程与计算机',
      [
        'code',
        'computer',
        'ai',
        'database',
        'network',
        'chip',
        'circuit',
        'signal',
        'gear',
        'control',
        'construction',
        'architecture',
        'material',
        'energy',
        'car',
        'robot',
      ],
    ),
    (
      '经管',
      [
        'chart',
        'finance',
        'accounting',
        'briefcase',
        'marketing',
        'logistics',
        'trade',
        'hotel',
        'tourism',
      ],
    ),
    (
      '人文社科',
      [
        'landmark',
        'globe',
        'language',
        'chinese',
        'literature',
        'writing',
        'philosophy',
        'politics',
        'scale',
        'news',
        'sociology',
        'education',
      ],
    ),
    (
      '医学与健康',
      [
        'medical',
        'pharmacy',
        'nursing',
        'brain',
        'safety',
        'food',
        'agriculture',
        'environment',
      ],
    ),
    (
      '艺术',
      [
        'palette',
        'brush',
        'music',
        'piano',
        'dance',
        'film',
        'camera',
        'theater',
        'game',
      ],
    ),
    (
      '体育',
      [
        'dumbbell',
        'basketball',
        'football',
        'volleyball',
        'badminton',
        'tabletennis',
        'swim',
        'run',
        'martial',
        'yoga',
      ],
    ),
    ('实践', ['lab', 'practice', 'military', 'startup', 'career', 'volunteer']),
  ];

  static const entries = <String, (IconData, String)>{
    // R11 keys (persisted; meanings unchanged)
    'book': (Icons.menu_book_rounded, '通用'),
    'calculator': (Icons.functions_rounded, '数学'),
    'language': (Icons.translate_rounded, '外语'),
    'atom': (Icons.blur_circular_rounded, '物理'),
    'flask': (Icons.science_rounded, '化学'),
    'leaf': (Icons.eco_rounded, '生物'),
    'code': (Icons.code_rounded, '编程'),
    'computer': (Icons.computer_rounded, '计算机'),
    'palette': (Icons.palette_rounded, '设计'),
    'landmark': (Icons.account_balance_rounded, '历史'),
    'globe': (Icons.public_rounded, '地理'),
    'chart': (Icons.bar_chart_rounded, '经济'),
    'brain': (Icons.psychology_rounded, '心理'),
    'music': (Icons.music_note_rounded, '音乐'),
    'dumbbell': (Icons.fitness_center_rounded, '体育'),
    'microscope': (Icons.biotech_rounded, '实验'),
    'geometry': (Icons.category_rounded, '几何'),
    'scale': (Icons.gavel_rounded, '法律'),
    'briefcase': (Icons.work_rounded, '管理'),
    'film': (Icons.movie_rounded, '影视'),
    // 通用
    'reading': (Icons.auto_stories_rounded, '阅读'),
    'library': (Icons.local_library_rounded, '图书馆'),
    'lecture': (Icons.co_present_rounded, '讲座'),
    'morning': (Icons.wb_twilight_rounded, '早读'),
    'selfstudy': (Icons.edit_calendar_rounded, '自习'),
    'exam': (Icons.fact_check_rounded, '考试'),
    'seminar': (Icons.forum_rounded, '研讨'),
    'notebook': (Icons.sticky_note_2_rounded, '笔记'),
    'school': (Icons.school_rounded, '学业'),
    // 理学
    'stats': (Icons.query_stats_rounded, '统计'),
    'dna': (Icons.coronavirus_rounded, '生命科学'),
    'astronomy': (Icons.nights_stay_rounded, '天文'),
    'earth': (Icons.terrain_rounded, '地学'),
    // 工程与计算机
    'ai': (Icons.smart_toy_rounded, '人工智能'),
    'database': (Icons.storage_rounded, '数据库'),
    'network': (Icons.lan_rounded, '网络'),
    'chip': (Icons.memory_rounded, '芯片/系统'),
    'circuit': (Icons.electrical_services_rounded, '电路'),
    'signal': (Icons.graphic_eq_rounded, '信号'),
    'gear': (Icons.settings_suggest_rounded, '机械'),
    'control': (Icons.tune_rounded, '自动化'),
    'construction': (Icons.construction_rounded, '土木'),
    'architecture': (Icons.architecture_rounded, '建筑'),
    'material': (Icons.layers_rounded, '材料'),
    'energy': (Icons.bolt_rounded, '能源'),
    'car': (Icons.directions_car_rounded, '交通'),
    'robot': (Icons.precision_manufacturing_rounded, '制造'),
    // 经管
    'finance': (Icons.payments_rounded, '金融'),
    'accounting': (Icons.receipt_long_rounded, '会计'),
    'marketing': (Icons.campaign_rounded, '营销'),
    'logistics': (Icons.local_shipping_rounded, '物流'),
    'trade': (Icons.currency_exchange_rounded, '贸易'),
    'hotel': (Icons.hotel_rounded, '酒店'),
    'tourism': (Icons.luggage_rounded, '旅游'),
    // 人文社科
    'chinese': (Icons.history_edu_rounded, '语文'),
    'literature': (Icons.import_contacts_rounded, '文学'),
    'writing': (Icons.edit_note_rounded, '写作'),
    'philosophy': (Icons.lightbulb_rounded, '哲学'),
    'politics': (Icons.flag_rounded, '思政'),
    'news': (Icons.newspaper_rounded, '新闻'),
    'sociology': (Icons.groups_rounded, '社会'),
    'education': (Icons.cast_for_education_rounded, '教育'),
    // 医学与健康
    'medical': (Icons.medical_services_rounded, '医学'),
    'pharmacy': (Icons.medication_rounded, '药学'),
    'nursing': (Icons.healing_rounded, '护理'),
    'safety': (Icons.health_and_safety_rounded, '安全'),
    'food': (Icons.restaurant_rounded, '食品'),
    'agriculture': (Icons.agriculture_rounded, '农学'),
    'environment': (Icons.forest_rounded, '环境'),
    // 艺术
    'brush': (Icons.brush_rounded, '美术'),
    'piano': (Icons.piano_rounded, '器乐'),
    'dance': (Icons.nightlife_rounded, '舞蹈'),
    'camera': (Icons.photo_camera_rounded, '摄影'),
    'theater': (Icons.theater_comedy_rounded, '戏剧'),
    'game': (Icons.sports_esports_rounded, '游戏'),
    // 体育
    'basketball': (Icons.sports_basketball_rounded, '篮球'),
    'football': (Icons.sports_soccer_rounded, '足球'),
    'volleyball': (Icons.sports_volleyball_rounded, '排球'),
    'badminton': (Icons.sports_tennis_rounded, '羽毛球/网球'),
    'tabletennis': (Icons.sports_handball_rounded, '乒乓球'),
    'swim': (Icons.pool_rounded, '游泳'),
    'run': (Icons.directions_run_rounded, '田径'),
    'martial': (Icons.sports_martial_arts_rounded, '武术'),
    'yoga': (Icons.self_improvement_rounded, '瑜伽'),
    // 实践
    'lab': (Icons.biotech_rounded, '实验课'),
    'practice': (Icons.handyman_rounded, '实训'),
    'military': (Icons.shield_rounded, '军事'),
    'startup': (Icons.rocket_launch_rounded, '创新创业'),
    'career': (Icons.badge_rounded, '职业规划'),
    'volunteer': (Icons.volunteer_activism_rounded, '志愿'),
  };

  /// Course-name keywords, most specific first (sports before 体育, 英语 before
  /// 语). Matching is substring on the name with spaces removed, lowercase.
  static const _rules = <(String, List<String>)>[
    ('basketball', ['篮球']),
    ('football', ['足球']),
    ('volleyball', ['排球']),
    ('badminton', ['羽毛球', '网球']),
    ('tabletennis', ['乒乓']),
    ('swim', ['游泳']),
    ('run', ['田径', '跑步', '长跑']),
    ('martial', ['武术', '太极', '跆拳道', '散打']),
    ('yoga', ['瑜伽', '健美操', '形体']),
    ('dance', ['舞蹈', '舞']),
    ('military', ['军事', '军训', '国防']),
    (
      'politics',
      [
        '形势与政策',
        '思想政治',
        '思政',
        '马克思',
        '毛泽东',
        '中国特色',
        '近现代史纲要',
        '习近平',
        '思想道德',
        '党史',
      ],
    ),
    (
      'language',
      [
        '英语',
        '日语',
        '法语',
        '德语',
        '俄语',
        '韩语',
        '西班牙语',
        '外语',
        '口语',
        '听力',
        '翻译',
        'english',
      ],
    ),
    ('scale', ['法学', '法律', '法理', '宪法', '民法', '刑法', '经济法', '商法', '诉讼']),
    ('safety', ['安全教育', '安全']),
    ('career', ['职业生涯', '就业', '职业规划', '职业发展']),
    ('startup', ['创新', '创业']),
    ('brain', ['心理']),
    ('ai', ['人工智能', '机器学习', '深度学习', '神经网络', 'ai']),
    ('database', ['数据库']),
    ('network', ['计算机网络', '网络']),
    ('chip', ['操作系统', '组成原理', '体系结构', '嵌入式', '单片机', '微机']),
    (
      'code',
      [
        '程序',
        '编程',
        'c语言',
        'c++',
        'java',
        'python',
        '软件',
        '数据结构',
        '算法',
        '前端',
        'web',
      ],
    ),
    ('computer', ['计算机', '信息技术', '大学计算机', '办公']),
    ('signal', ['信号', '通信', '数字信号']),
    ('circuit', ['电路', '电子', '电工', '模电', '数电']),
    ('control', ['自动控制', '控制', '自动化']),
    ('gear', ['机械', '工程制图', '制图', '力学']),
    ('construction', ['土木', '结构', '施工', '测量']),
    ('architecture', ['建筑', '城市规划', '园林']),
    ('material', ['材料']),
    ('energy', ['能源', '电力', '新能源']),
    ('car', ['交通', '车辆', '汽车']),
    ('robot', ['制造', '机器人', '工业']),
    ('stats', ['统计', '概率', '计量']),
    ('geometry', ['几何', '拓扑']),
    ('calculator', ['数学', '微积分', '高数', '高等数学', '线性代数', '线代', '数值', '离散', '运筹']),
    ('astronomy', ['天文']),
    ('atom', ['物理', '量子', '光学']),
    ('flask', ['化学']),
    ('dna', ['遗传', '分子', '细胞', '生命科学', '基因']),
    ('leaf', ['生物', '植物', '动物', '生态']),
    ('earth', ['地质', '地球科学', '气象', '海洋']),
    ('environment', ['环境', '环保']),
    ('agriculture', ['农学', '农业', '作物', '园艺']),
    ('food', ['食品', '营养', '烹饪']),
    ('pharmacy', ['药']),
    ('nursing', ['护理']),
    ('medical', ['医学', '解剖', '病理', '生理', '诊断', '临床', '医']),
    ('accounting', ['会计', '审计', '财务']),
    ('finance', ['金融', '投资', '证券', '银行', '保险', '货币']),
    ('trade', ['国际贸易', '贸易', '国贸']),
    ('marketing', ['营销', '市场', '广告']),
    ('logistics', ['物流', '供应链']),
    ('hotel', ['酒店']),
    ('tourism', ['旅游']),
    ('chart', ['经济', '经济学', '商务']),
    ('briefcase', ['管理', '人力资源', '行政', '公共']),
    ('news', ['新闻', '传播', '媒体']),
    ('sociology', ['社会', '人类学', '民族']),
    ('education', ['教育', '教学']),
    ('philosophy', ['哲学', '伦理', '逻辑']),
    ('landmark', ['历史', '史']),
    ('globe', ['地理']),
    ('writing', ['写作', '应用文']),
    ('literature', ['文学', '诗', '小说']),
    ('chinese', ['语文', '汉语', '国学', '书法', '古代汉语', '中文']),
    ('piano', ['钢琴', '器乐', '声乐', '合唱']),
    ('music', ['音乐']),
    ('brush', ['美术', '素描', '绘画', '色彩', '国画']),
    ('camera', ['摄影']),
    ('film', ['影视', '电影', '视听']),
    ('theater', ['戏剧', '表演', '话剧', '播音']),
    ('game', ['游戏']),
    ('palette', ['设计', '艺术']),
    ('dumbbell', ['体育', '健身']),
    ('lab', ['实验']),
    ('practice', ['实训', '实习', '实践', '课程设计', '毕业设计', '毕设']),
    ('volunteer', ['志愿', '劳动']),
    ('exam', ['考试', '测验', '复习']),
    ('lecture', ['讲座', '报告']),
    ('seminar', ['研讨', '讨论']),
    ('morning', ['早读', '晨读', '早自习']),
    ('selfstudy', ['晚自习', '自习']),
    ('reading', ['阅读', '读书']),
  ];

  /// Best icon key for a course name, or [fallbackKey].
  static String guess(String? name) {
    if (name == null) return fallbackKey;
    final n = name.replaceAll(RegExp(r'\s'), '').toLowerCase();
    if (n.isEmpty) return fallbackKey;
    for (final (key, words) in _rules) {
      for (final w in words) {
        if (n.contains(w)) return key;
      }
    }
    return fallbackKey;
  }

  /// The key a course shows: its chosen icon, else a guess from its name.
  static String keyFor(String? iconKey, String? name) =>
      entries.containsKey(iconKey) ? iconKey! : guess(name);

  static IconData of(String? key, [String? name]) =>
      entries[keyFor(key, name)]!.$1;
  static String labelOf(String? key) =>
      (entries[key] ?? entries[fallbackKey]!).$2;
}
