import 'caption_evidence.dart';
import 'caption_pairs.dart';
import 'caption_rank_weights.dart';
import 'caption_shapes.dart';
import 'caption_review_weights.dart';

/// Rank actual OCR hypotheses. Never construct a phrase by mixing candidates.
abstract final class CaptionProof {
  // Search sorted, packed pairs in place, avoiding a dictionary allocation
  // on the UI isolate when the first disagreement arrives.
  static int _weight(int target) {
    for (var i = captionPairs.length - 1; i >= 0; i--) {
      final pairs = captionPairs[i];
      var low = 0, high = pairs.length ~/ 2;
      while (low < high) {
        final mid = (low + high) ~/ 2;
        final key = _key(pairs, mid * 2);
        if (key == target) return i + 1;
        if (key < target) {
          low = mid + 1;
        } else {
          high = mid;
        }
      }
    }
    return 0;
  }

  static int _key(String s, int i) =>
      (s.codeUnitAt(i) << 16) | s.codeUnitAt(i + 1);

  static const _domain = {
    '字幕',
    '快餐店',
    '測試',
    '测试',
    '等待',
    '快樂',
    '快乐',
    '游戏',
    '遊戲',
    '辨識',
    '识别',
    '識別',
    '朗讀',
    '朗读',
    '直播',
    '功能',
    '用戶',
    '用户',
    '這裡',
    '這裏',
    '这里',
    '影片',
    '視頻',
    '视频',
    '畫面',
    '画面',
    '大亂鬥',
    '大乱斗',
    '智能體大軍',
    '智能体大军',
    '軟體',
    '软件',
    '語音',
    '语音',
    '重複',
    '重复',
  };

  static int _context(String text, int i) {
    var score = 0;
    for (var start = i - 1; start <= i; start++) {
      if (start < 0 || start + 1 >= text.length) continue;
      score += _weight(_key(text, start));
    }
    for (final phrase in _domain) {
      for (var start = i - phrase.length + 1; start <= i; start++) {
        if (start >= 0 && text.startsWith(phrase, start)) return score + 4;
      }
    }
    return score;
  }

  // Stroke neighbors at subtitle scale. Outside strong phrase contexts
  // require a second complete observation. Never replace a digit or quantity.
  // Require an actual 配合 hypothesis and a clear verb context.
  static final _cooperate = RegExp(
    r'(?:互相|相互|默契|密切|全力|積極|积极|請|请|需要你|需要大家|謝謝|谢谢|感謝|感谢)配合(?:一下|我|你|他|她|它|得|好|[啊呀了吧呢，。！？,.!? ]|$)',
  );
  // A folder can be mistaken for an arriving document. Require a file
  // operation or a second hypothesis, never replace 文件来 in isolation.
  static final _folderAction = RegExp(
    r'((?:打开|打開|新建|建立|创建|創建|切换|切換|选择|選擇|进入|進入|重命名|删除|刪除|指定|选中|選中|移到|存到|保存到|另存到|返回|更改|更換|更换)(?:这个|這個|那个|那個|一个|一個|新的|目标|目標)?文件)[来來夫央失](?=[吗嗎呢吧了，。？！!?、,\s]|$)',
  );
  static final _folderSwitch = RegExp(
    r'(文件)[来來夫央失](?=\s*(?:了[吗嗎]|[吗嗎呢])?\s*[？?，,。！!]?\s*[换換搀攙掺摻挽焕]一下)',
  );
  static final _switchAction = RegExp(
    r'((?:文件[夹夾]|資料夾|目录|目錄|路径|路徑|账号|帳號|头像|頭像|密码|密碼|壁纸|桌布|背景|字体|字體|设备|設備|浏览器|瀏覽器|语音|語音|输入法|輸入法)(?:了[吗嗎]|[吗嗎呢])?\s*[？?，,。！!]?\s*)[搀攙掺摻挽焕]一下(?=[吧啊呀呢，。！？,.!?\s]|$)',
  );
  static final _traditional = RegExp('[來夾攙摻換這個見嗎開選擇錄檔徑輸語]');
  static final _switchGlyph = RegExp('[搀攙掺摻挽焕]');
  static String _fixActions(String text) {
    if (text.contains('文件')) {
      String folder(Match m) =>
          '${m[1]}${_traditional.hasMatch(text) ? '夾' : '夹'}';
      text = text
          .replaceAllMapped(_folderAction, folder)
          .replaceAllMapped(_folderSwitch, folder);
    }
    if (text.contains('一下') && _switchGlyph.hasMatch(text)) {
      text = text.replaceAllMapped(
        _switchAction,
        (m) => '${m[1]}${_traditional.hasMatch(text) ? '換' : '换'}一下',
      );
    }
    return text;
  }

  static final _folderCue = RegExp(
    r'(?:[看瞧][见見]|找到|打开|打開|[选選]擇?|建|入|存到|切[换換]|[这這那][个個])(?:[这這那一][个個])?$',
  );

  static bool _supports(String observed, String alternative, int i) {
    final glyph = observed[i];
    switch (alternative[i]) {
      case '夹':
      case '夾':
        return i >= 2 &&
            observed.substring(i - 2, i) == '文件' &&
            '来來夫央失'.contains(glyph) &&
            _folderCue.hasMatch(observed.substring(0, i - 2)) &&
            !observed.startsWith('来源', i) &&
            !observed.startsWith('來源', i) &&
            !observed.startsWith('失效', i) &&
            !observed.startsWith('失踪', i) &&
            !observed.startsWith('失敗', i) &&
            !observed.startsWith('失败', i);
      case '合':
        if (i < 1 ||
            observed[i - 1] != '配' ||
            (i >= 2 && '分搭匹支调調适適装裝选選'.contains(observed[i - 2])) ||
            !'台含舍谷各'.contains(glyph))
          return false;
        return _cooperate
            .allMatches(alternative)
            .any(
              (m) =>
                  m.start <= i &&
                  m.end > i &&
                  alternative.indexOf('配合', m.start) == i - 1,
            );
      case '西':
        return glyph == '酉' &&
            i > 0 &&
            '東东'.contains(observed[i - 1]) &&
            (i < 2 || !'山房股京廣广浦中'.contains(observed[i - 2]));
      case '白':
        return '自曰日目'.contains(glyph) && observed.startsWith('死', i + 1);
      case '干':
        return '于午'.contains(glyph) &&
            observed.startsWith('活', i + 1) &&
            i > 0 &&
            '在去想要'.contains(observed[i - 1]);
    }
    return false;
  }

  // Only compare two observed glyphs. The sorted table is generated
  // offline, with no font rendering or pair allocation during playback.
  static bool _shapePair(int a, int b) {
    final target = a < b ? (a << 16) | b : (b << 16) | a;
    var low = 0, high = captionShapes.length ~/ 2;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      final key = _key(captionShapes, mid * 2);
      if (key == target) return true;
      if (key < target) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return false;
  }

  // Check both directions: conflicting evidence leaves the Vision vote intact.
  static bool _triple(String table, int from, int to, int neighbor) {
    var lo = 0, hi = table.length ~/ 3;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      final start = mid * 3;
      var cmp = table.codeUnitAt(start) - from;
      if (cmp == 0) cmp = table.codeUnitAt(start + 1) - to;
      if (cmp == 0) cmp = table.codeUnitAt(start + 2) - neighbor;
      if (cmp == 0) return true;
      if (cmp < 0) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return false;
  }

  static bool _seen(String a, String b, int i) {
    final from = a.codeUnitAt(i), to = b.codeUnitAt(i);
    return (i > 0 && _triple(leftEvidence, from, to, a.codeUnitAt(i - 1))) ||
        (i + 1 < a.length &&
            _triple(rightEvidence, from, to, a.codeUnitAt(i + 1)));
  }

  // Positive means b has stronger support.
  static int advantage(String a, String b) {
    if (a.length < 2 || a.length != b.length || a.length > 120 || a == b)
      return 0;
    for (var i = 0; i < a.length; i++) {
      if (a[i] == b[i]) continue;
      if (a.substring(i + 1) != b.substring(i + 1)) return 0;
      // Outside a known context require the complete alternative from OCR.
      if (_supports(a, b, i)) return 3;
      if (_supports(b, a, i)) return -3;
      final known = captionConfusions.any(
        (g) => g.contains(a[i]) && g.contains(b[i]),
      );
      if (!known && a.length < 4) return 0;
      if (!known) {
        final favorB = _seen(a, b, i), favorA = _seen(b, a, i);
        // Only break a close tie. Keep both readings if support conflicts.
        if (favorA != favorB) return favorB ? 1 : -1;
        if (favorA || !_shapePair(a.codeUnitAt(i), b.codeUnitAt(i))) return 0;
      }
      final first = _context(a, i), second = _context(b, i);
      // If both are known words, let Vision or the next frame decide.
      if (first > 0 && second > 0) return 0;
      // New shape-only evidence must never suppress a turn. At most
      // break a close confidence tie for a well-supported phrase.
      if (!known) {
        if (first < 2 && second < 2) return 0;
        return second > first ? 1 : -1;
      }
      return second - first;
    }
    return 0;
  }

  // Secondary reads may disagree at more than one position. Compare only
  // against the spoken anchor and require visual evidence at every edit.
  static bool visualRevision(String a, String b) {
    if (a.length != b.length || a.length < 3 || a.length > 120) return false;
    final limit = a.length >= 15
        ? 3
        : a.length >= 7
        ? 2
        : 1;
    var edits = 0;
    for (var i = 0; i < a.length; i++) {
      if (a[i] == b[i]) continue;
      if (++edits > limit ||
          !_han.hasMatch(a[i]) ||
          !_han.hasMatch(b[i]) ||
          _protected.hasMatch(a[i]) ||
          _protected.hasMatch(b[i]))
        return false;
      if (!_shapePair(a.codeUnitAt(i), b.codeUnitAt(i)) &&
          !_seen(a, b, i) &&
          !_seen(b, a, i) &&
          !_supports(a, b, i) &&
          !_supports(b, a, i))
        return false;
    }
    return edits > 0;
  }

  static final _han = RegExp(r'[\u3400-\u9fff]');
  static final _protected = RegExp(
    r'[不沒没無无未非別别否零〇一二两兩三四五六七八九十百千万萬亿億你我他她它们們是否上下左右前後后去来來]',
  );

  static bool variant(String a, String b) => advantage(a, b).abs() >= 2;

  // A third packed code unit stores the quantized log count, A = zero.
  static int _association(String table, int a, int b) {
    var lo = 0, hi = table.length ~/ 3;
    final target = (a << 16) | b;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      final key = _key(table, 3 * mid);
      if (key == target) return table.codeUnitAt(3 * mid + 2) - 65;
      if (key < target) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return 0;
  }

  // Secondary coefficients from tool/train_caption_vote.py. Only compare
  // real alternatives after the existing lexical checks have abstained.
  static const _vote = [59, 51, 1, 27, 0, -182, 236];
  static int _rank(String s, int i, [List<int> weights = rankWeights]) {
    final c = s.codeUnitAt(i);
    final l = i > 0 ? _association(nearPairs, s.codeUnitAt(i - 1), c) : 0;
    final r = i + 1 < s.length
        ? _association(nearPairs, c, s.codeUnitAt(i + 1))
        : 0;
    if (l == 0 && r == 0 && weights.length == 5) return 0;
    final u = i > 1 ? _association(farPairs, s.codeUnitAt(i - 2), c) : 0;
    final v = i + 2 < s.length
        ? _association(farPairs, c, s.codeUnitAt(i + 2))
        : 0;
    return weights[0] * l +
        weights[1] * r +
        weights[2] * (l < r ? l : r) +
        weights[3] * u +
        weights[4] * v +
        (weights.length == 5
            ? 0
            : '旳昀朐眗魇魘䬸'.contains(s[i])
            ? weights[5]
            : '的着著'.contains(s[i])
            ? weights[6]
            : 0);
  }

  // Prefer an observed attributive 的 in a close vote. Never insert it
  // from scratch or use this ranking hint to merge different turns.
  static final _deContext = RegExp(
    r'(?:[员員师師者车車场場]|[会會][动動]|不停|漏看|[推打拉][开開]|出[来來])$',
  );
  static bool _hasParticle(String full, String short) {
    if (short.length < 4 ||
        full.length > 120 ||
        full.length != short.length + 1)
      return false;
    var i = 0;
    while (i < short.length && full[i] == short[i]) {
      i++;
    }
    if (i < 2 ||
        i >= short.length ||
        full[i] != '的' ||
        short.substring(i) != full.substring(i + 1) ||
        !_han.hasMatch(short[i]) ||
        '确確士话話'.contains(short[i]))
      return false;
    return _deContext.hasMatch(short.substring(0, i));
  }

  // Only rank two observed readings, never manufacture a replacement
  // or relax a speaker, negation, or number boundary.
  static int _reviewed(String a, String b) {
    if (a == b || a.length > 120 || b.length > 120) return 0;
    a = a.replaceAll(_reviewSpaces, '');
    b = b.replaceAll(_reviewSpaces, '');
    if (a.length < 4 || a.length != b.length) return 0;
    for (var i = 0; i < a.length; i++) {
      if (a[i] == b[i]) continue;
      if (!reviewedPairs.contains(a[i] + b[i]) &&
          !reviewedPairs.contains(b[i] + a[i]))
        return 0;
      if (_protected.hasMatch(a[i]) ||
          _protected.hasMatch(b[i]) ||
          a.substring(i + 1) != b.substring(i + 1))
        return 0;
      var delta = 0, hits = 0;
      for (final offset in const [-2, -1, 1, 2]) {
        final j = i + offset;
        if (j < 0 || j >= a.length) continue;
        final left = contextWeights['$offset${a[i]}${a[j]}'] ?? 0;
        final right = contextWeights['$offset${b[i]}${b[j]}'] ?? 0;
        if (left * right < 0) hits++;
        delta += right - left;
      }
      return hits >= 2 && delta.abs() >= 100 ? delta.sign : 0;
    }
    return 0;
  }

  static final _reviewSpaces = RegExp(r'\s+');

  static int _votePreference(String a, String b) {
    if (a.length < 5 ||
        a.length > 120 ||
        a.length != b.length ||
        RegExp(r'\s').hasMatch(a) ||
        RegExp(r'\s').hasMatch(b))
      return 0;
    for (var i = 0; i < a.length; i++) {
      if (a[i] == b[i]) continue;
      if (!_han.hasMatch(a[i]) ||
          !_han.hasMatch(b[i]) ||
          _protected.hasMatch(a[i]) ||
          _protected.hasMatch(b[i]) ||
          a.substring(i + 1) != b.substring(i + 1))
        return 0;
      final pair = a[i] + b[i];
      final particle = _dePair.hasMatch(pair);
      if (!particle && !_shapePair(a.codeUnitAt(i), b.codeUnitAt(i))) return 0;
      if (pair.contains('看') &&
          (pair.contains('着') || pair.contains('著')) &&
          (i == 0 || !'摆擺藏标標铺鋪沿亮点點列贴貼画畫'.contains(a[i - 1])))
        return 0;
      final delta = _rank(b, i, _vote) - _rank(a, i, _vote);
      return delta.abs() < 180 ? 0 : delta.sign;
    }
    return 0;
  }

  // Do not feed learned preferences into turn detection or duplicate checks.
  static int preference(String a, String b) {
    if (_hasParticle(b, a)) return 1;
    if (_hasParticle(a, b)) return -1;
    final prior = advantage(a, b);
    if (prior != 0 || a.length < 4 || a.length > 120 || a.length != b.length)
      return prior;
    final reviewed = _reviewed(a, b);
    if (reviewed != 0) return reviewed;
    for (var i = 0; i < a.length; i++) {
      if (a[i] == b[i]) continue;
      if (!_shapePair(a.codeUnitAt(i), b.codeUnitAt(i)))
        return _votePreference(a, b);
      if (_protected.hasMatch(a[i]) ||
          _protected.hasMatch(b[i]) ||
          a.substring(i + 1) != b.substring(i + 1))
        return 0;
      final first = _rank(a, i), second = _rank(b, i);
      if (first > 0 && second > 0 || (second - first).abs() < 500)
        return _votePreference(a, b);
      return second > first ? 1 : -1;
    }
    return 0;
  }

  static String choose(
    String first,
    num score,
    String other,
    num otherScore,
    String fallback,
  ) {
    // On tied low scores, only compare actual alternatives.
    if (score == .5 && otherScore == .5) {
      if (_hasParticle(first, other)) return first;
      if (_hasParticle(other, first)) return other;
      final local = _reviewed(first, other);
      final vote = local != 0 ? local : _votePreference(first, other);
      if (vote != 0 && advantage(first, other) == 0)
        return vote > 0 ? other : first;
    }
    if (score < .55 || otherScore < .55 || (score - otherScore).abs() > .14)
      return fallback;
    final diff = preference(first, other);
    if (diff.abs() >= 2 || (diff != 0 && (score - otherScore).abs() <= .05)) {
      return diff > 0 ? other : first;
    }
    return fallback;
  }

  // Only unambiguous whole-phrase errors are repaired without a competing
  // observation. Keep this deliberately much narrower than the pair model.
  static const _errors = {
    '似昀，': '似的，',
    '几于没': '几乎没',
    '几子没': '几乎没',
    '往口快进': '往回快进',
    '信不试了': '信不过了',
    '都信不试': '都信不过',
    '到底在帮嘛': '到底在干嘛',
    '做到这一步前呢': '做到这一步的呢',
    '北亰': '北京',
    '快䬸店': '快餐店',
    '快餮店': '快餐店',
    '快賓店': '快餐店',
    '用尸名': '用户名',
    '用尸端': '用户端',
    '用尸很蠢': '用户很蠢',
    '語音工能': '語音功能',
    '语音工能': '语音功能',
    '字暮朗讀': '字幕朗讀',
    '字暮朗读': '字幕朗读',
    '視訊畫靣': '視訊畫面',
    '视频画靣': '视频画面',
    '大乱活': '大乱斗',
    '大亂活': '大亂鬥',
    '你到底想做不啥': '你到底想做个啥',
    '先给你业张地图': '先给你一张地图',
    '先給你業張地圖': '先給你一張地圖',
    '智能體大窖': '智能體大軍',
    '智能体大窖': '智能体大军',
    '辨識準確卒': '辨識準確率',
    '识别准确卒': '识别准确率',
    '互聯綱': '互聯網',
    '互联冈': '互联网',
    '螢慕': '螢幕',
    '屏慕': '屏幕',
    '屏暮': '屏幕',
    '伺服噐': '伺服器',
    '服务噐': '服务器',
  };
  static final _typos = RegExp(_errors.keys.join('|'));
  // Observed UI fragments are only noise next to their matching dialogue.
  // Preserve real English speech, names and standalone game prompts.
  static final _gamePrefix = RegExp(
    r'^(?:wk\s*(?=看啊[，, ]*[游遊][戏戲]一[开開]始)|'
    r'Choose\s*agre\s*(?=先[給给]你[一业業][张張]地[图圖])|'
    r'Choose\s*a\s*(?=去[問问][號号]碰碰[運运][氣气]))',
    caseSensitive: false,
  );
  static final _wolves = RegExp(
    r'^(?:「?nsi\s*)?(上[来來]就打三[头頭]狼[？?]?)\s*(?:Wi-cky)?$',
    caseSensitive: false,
  );
  static final _speaker = RegExp(
    r'^Thari[ag](?=\s*[:：]\s*(?:我和\s*Lauren\b|我[觉覺]得\s*Lauren|'
    r'我[刚剛]才旁[听聽]|提[个個]建[议議]|越做越泄[气氣]|你懂吧))',
  );

  // A pronoun and an action boundary distinguish 它在于活 from 在于活动.
  // Fix this before voting even if every frame repeats the same mistake.
  static final _working = RegExp(
    r'([你我他她它][们們]?(?:正)?在)\s*[于於乾幹干]\s*活(?=[啊呀呢吗嗎吧嘛了着著儿兒，。！？、,.!?\s]|$)',
  );
  // The 480p footage shows straight strokes in 干, a closed outer box
  // in 西 and a short top stroke in 白. Use tightly bounded contexts for
  // single-pass correction. 千, 四 and 十 can denote real quantities.
  static final _workGlyph = RegExp(r'[于午千]');
  static final _doWork = RegExp(r'(多)\s*于(?=\s*一?[点點](?![數数擊击陣阵]))');
  static final _asked = RegExp(
    r'((?:[没沒]有?|不是)[让讓叫]你[们們]?)\s*(?:于(?=的|[啊呢吧呀，。！？、,.!?]|$)|[千午](?=的事))',
  );
  static final _pairedWork = RegExp(
    r'([让讓]你干的事[，, ]*多)\s*[千午](?=[点點](?:[！!。]|$))',
  );
  static final _taskbar = RegExp(
    r'^(?:Search|ENG US)\s+(?=[“「]?[\u3400-\u9fff]{5})|(?<=[\u3400-\u9fff])\s+(?:Search|ENG US)$',
  );
  static final _letWork = RegExp(
    r'((?:放手|放心|放开手|放開手)去|因[为為](?=[于千午]完你))\s*[于千午](?=完|[!！。]|$)',
  );
  static final _thing = RegExp(
    r'(^|[这這个個那啥些种種件堆买買吃找拿抢搶丢丟捡撿新]|[問问]的|什么|什麼|一点|一點)\s*([东東])\s*酉(?=[啊呢吧呀吗嗎嘛了的都真很也就，。！？、,.!?」”"\s]|$)',
  );
  static final _inVain = RegExp(
    r'([没沒]有?|[别別又]|不能|不要|不想)\s*[曰日自目]\s*死(?=[啊呢吧呀吗嗎嘛了的，。！？、,.!?\s]|$)',
  );

  static final _strayOverlay = RegExp(r'(我感[觉覺]不到它在干活)\s+[團团]$');

  // Vision may append an earlier, comma-delimited clause after a space.
  // Remove it before voting so it cannot later become a rolling suffix.
  static final _repeatedTail = RegExp(r'\s+([\u3400-\u9fff]{4,12})[，,]$');
  static final _comma = RegExp(r'[，,]');
  static final _shot = RegExp(r'(?<=镜头是|画面是|现场|实景|全部是|都是)买拍(?=[的旳昀]|$)');
  static final _even = RegExp(r'甚全(?=更|还|還|有|会|會|连|連|是)');
  static final _variety = RegExp(r'各柙(?=奇|物|各|不|新|用|形|颜|顏)');
  static final _decades = RegExp(r'(?<=[几幾])才(?=年[来來前后後])');
  static final _hidden = RegExp(r'臧看(?=[一两兩几幾][堆排个個件把本只隻])');
  // Restore unambiguous grammatical uses only; leave verbs like 看看,
  // 觀看 and constructions like 每當看見 untouched.
  static final _rememberParticle = RegExp(
    r'(?:^|(?<=[，。！？：；,!?;着著必会會要得需仍还還须須都牢]))([记記])看(?=[这這那](?:些|句[话話]|件事)|每[一件个個]|[这這那][个個](?:教[训訓]|道理))',
  );
  static final _facingParticle = RegExp(
    r'(^|[，。！？：；,!?;]|[要就非得敢能可])[當当]看(?=[你我他她它](?:[们們])?的?面(?:[，。！？：；,!?;]|$))',
  );
  static final _stateTraditional = RegExp(r'[鋪點陳燈軟牆氣]');
  static final _dePair = RegExp(r'^(?:的[旳昀朐眗]|[旳昀朐眗]的)$');
  static final _step = RegExp(
    r'([楼樓])(?:棉|祥|挮)(?=间|間|口|上|下|前|后|後|旁|靠|通|扶|台|拐|转|轉|[，。！？、,!?]|$)|([阶階])[棉样樣様](?=教室|式|座位|形|教學|教学)',
  );
  static final _meal = RegExp(r'(?<!饕)[餮䬸](?=桌|厅|廳)');
  static final _state = RegExp(
    r'(沿(?=看(?:走廊|道路|河|路|街|墙|牆|海岸|山|小径|小徑))|[铺鋪](?=看(?:软|軟|地毯|垫|墊|一[层層]|厚))|亮(?=看(?:灯|燈|光|红灯|紅燈))|[点點](?=看(?:煤[气氣]|蜡烛|蠟燭|油灯|油燈))|[陈陳]列(?=看(?:各|许|許|一[排件套]|多)))看',
  );
  static final _attribute = RegExp(
    r'(分明|真正|常[见見]|刺眼|巨大|[庞龐]大|教授|[学學]生|[电電]影|[活运運][动動]|生活|[窗牆墙]外|[楼樓]高|[楼樓]梯下|[里裡]面|[他她它][们們]|[制製]片[厂廠]|[挂掛][着著]|[起出][来來]|[实實]拍|拍|各忙各|[买買]得到|穿|[里裡]头)[昀旳眗朐](?=[一-鿿]|[，。！？,!?]|$)',
  );
  // Protect legitimate compounds such as 樓樣板間 and 大樓樣式.
  static final _stairs = RegExp(r'([楼樓])[样樣様](?![式板品貌本圖图子房張张例稿機机態态])');
  static final _particleGlyph = RegExp(
    r'(操[纵縱]|出[来來]|[现現][场場]|[会會][动動]|看[过過]|用|吃|[点點]亮)[旳昀眗朐](?=零食|食物|[灯燈]|就是|可是|[机機模設设道物工剧劇人画畫裝装]|[，。！？,!?]|$)',
  );
  static final _opening = RegExp(r'([推打拉][开開])钓(?=明明|就是|却|卻|是)');

  // Keep nightmare compounds and ordinary 看 verbs intact. Limit 看→着
  // to placement/label verbs with evidence of a following object.
  static final _magic = RegExp(r'(?<![梦夢])[魇魘](?=杖|法)');
  static final _placement = RegExp(
    r'((?<![衣裙下钟鐘摇搖])[摆擺]|(?<![收西宝寶库庫躲私珍雪])藏|(?<![指目商光达達投图圖路风風手鼠游遊坐競竞])[标標])看(?!一[下眼看遍次]|新[闻聞]|日[出落]|大小)(?=\s*(?:[0-9０-９]|[一二两兩三四五六七八九十百千万萬几幾多大小各每那这這许許整]|[金银銀新旧舊红紅白黑蓝藍绿綠魔价價名日字时時数數地颜顏重长長]))',
  );
  static final _traditionalCue = RegExp(r'[擺標裡這還處個幾兩臺牆櫃書寶舊銀紅藍綠價時數顏長萬]');
  static final _curtain = RegExp(r'(套|副|幅|安[装裝]|更[换換]|拉[开開]|[挂掛]上)[面商]([帘簾])');
  static final _placeParticle = RegExp(
    r'([里裡裏外前后後上下面][头頭边邊面])[钓釣](?=每|各|所有|那些|这些|這些)',
  );
  static final _describe = RegExp(r'(以|法|能|好|来|來|去|怎么|怎麼|如何)形谷');

  static final _team = RegExp(r'(?<=[个整组建])國队(?=管理|的|合作|成员|建设|精神|协作)');
  static final _badParticle = RegExp(
    r'(们)飽(?=潜力|能力|工作|意见)|([疯瘋]狂)[钓釣约約](?=[。！？!?，,]|$)',
  );

  static String clean(String s) {
    var line = _fixActions(s.trim().replaceFirst(_gamePrefix, ''));
    if (line.length >= 16 && line.length <= 160) {
      final match = _repeatedTail.firstMatch(line);
      if (match != null) {
        final prefix = line.substring(0, match.start);
        final parts = prefix.split(_comma);
        if (parts.length >= 3 &&
            parts.last.length >= 6 &&
            parts.take(parts.length - 1).any((p) => p.trim() == match[1])) {
          line = prefix;
        }
      }
    }
    line = line
        .replaceAll(_magic, '魔')
        .replaceAll(_shot, '实拍')
        .replaceAll(_even, '甚至')
        .replaceAll(_variety, '各种')
        .replaceAll(_decades, '十');

    line = line.replaceAllMapped(_step, (m) => '${m[1] ?? m[2]}梯');
    line = line
        .replaceAll(_meal, '餐')
        .replaceAllMapped(_attribute, (m) => '${m[1]}的');
    if (line.contains('看')) {
      line = line.replaceAllMapped(
        _rememberParticle,
        (m) => m[1] == '記' ? '記著' : '记着',
      );
      line = line.replaceAllMapped(_facingParticle, (m) {
        final traditional = m[0]!.endsWith('當看');
        return '${m[1]}${traditional ? "當著" : "当着"}';
      });
      line = line.replaceAll(_hidden, '藏看');
      line = line.replaceAllMapped(
        _state,
        (m) =>
            '${m[1]}${_traditionalCue.hasMatch(line) || _stateTraditional.hasMatch(line) ? "著" : "着"}',
      );
      line = line.replaceAllMapped(_placement, (m) {
        final traditional = m[1] == '藏'
            ? _traditionalCue.hasMatch(line)
            : '擺標'.contains(m[1]!);
        return '${m[1]}${traditional ? "著" : "着"}';
      });
    }
    line = line.replaceAllMapped(_curtain, (m) => '${m[1]}窗${m[2]}');
    line = line.replaceAllMapped(_placeParticle, (m) => '${m[1]}的');
    line = line.replaceAllMapped(_describe, (m) => '${m[1]}形容');
    line = line.replaceAllMapped(_stairs, (m) => '${m[1]}梯');
    line = line.replaceAllMapped(_particleGlyph, (m) => '${m[1]}的');
    line = line.replaceAllMapped(_opening, (m) => '${m[1]}的');
    line = line.replaceFirstMapped(_wolves, (m) => m[1]!);
    line = line.replaceFirst(_speaker, 'Thariq');
    if (line.contains('Search') || line.contains('ENG US')) {
      line = line.replaceAll(_taskbar, '');
    }
    line = line.replaceAllMapped(_working, (m) => '${m[1]}干活');
    if (_workGlyph.hasMatch(line)) {
      line = line.replaceAllMapped(_asked, (m) => '${m[1]}干');
      line = line.replaceAllMapped(_pairedWork, (m) => '${m[1]}干');
      line = line.replaceAllMapped(_doWork, (m) => '${m[1]}干');
      line = line.replaceAllMapped(_letWork, (m) => '${m[1]}干');
    }
    if (line.contains('东') || line.contains('東')) {
      line = line.replaceAllMapped(_thing, (m) => '${m[1]}${m[2]}西');
    }
    if (line.contains('死')) {
      line = line.replaceAllMapped(_inVain, (m) => '${m[1]}白死');
    }
    line = line
        .replaceAll(_team, '团队')
        .replaceAllMapped(_badParticle, (m) => '${m[1] ?? m[2]}的');
    line = line.replaceFirstMapped(_strayOverlay, (m) => m[1]!);
    return line.replaceAllMapped(_typos, (m) => _errors[m[0]]!);
  }

  // zh-CN pronunciation hints only for synthesis. Never put phonetic spellings
  // into the vote, echo history, visible subtitles or CC output.
  static const _readings = {
    '重新': '崇新',
    '重複': '崇复',
    '重复': '崇复',
    '重試': '崇试',
    '重试': '崇试',
    '重播': '崇播',
    '重啟': '崇启',
    '重启': '崇启',
    '銀行': '银航',
    '银行': '银航',
    '行業': '航业',
    '行业': '航业',
    '音樂': '音月',
    '音乐': '音月',
    '樂器': '月器',
    '乐器': '月器',
    '角色': '决色',
    '主角': '主决',
    '配角': '配决',
    '配合': '配盒',
    '長大成人': '掌大成人',
    '长大成人': '掌大成人',
    '還款': '环款',
    '还款': '环款',
    '歸還': '归环',
    '归还': '归环',
  };
  static final _sounds = RegExp(_readings.keys.join('|'));
  static String pronunciation(String text) => text.replaceAllMapped(_sounds, (
    m,
  ) {
    final word = m[0]!;
    final before = m.start == 0 ? '' : text[m.start - 1];
    final after = m.end == text.length ? '' : text[m.end];
    if (word == '配合' && before.isNotEmpty && '分搭匹支调調适適装裝选選'.contains(before))
      return word;
    if ((word.startsWith('重') &&
            const {
              '尊',
              '著',
              '注',
              '看',
              '嚴',
              '严',
              '慎',
              '體',
              '体',
              '鄭',
              '郑',
              '加',
            }.contains(before)) ||
        (word.endsWith('角') && const {'度', '落', '形'}.contains(after)) ||
        (word == '角色' && before == '三') ||
        ((word == '行業' || word == '行业') &&
            const {
              '執',
              '执',
              '進',
              '进',
              '運',
              '运',
              '發',
              '发',
              '銀',
              '银',
            }.contains(before)))
      return word;
    return _readings[word]!;
  });
}
