# 작은 번역 창·Mac 앱·Windows 앱의 화면 문구 표(tools/native_strings.json)를 각 플랫폼 코드로 만든다
#   → macapp/popup_strings.json (팝업, make_popup.py가 넣는다) · macapp/src/Strings.swift · winapp/src/Strings.cs
# 사용: python3 tools/gen_strings.py   (문구를 고친 뒤 다시 돌리고 앱을 빌드한다)
import json, os, sys
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(R, 'tools')); from s2t import s2t
d = json.load(open(os.path.join(R, 'tools/native_strings.json'), encoding='utf-8'))
order = d['_order']; zi = order.index('zh')
LANGS = order[:zi + 1] + ['zh-TW'] + order[zi + 1:]
T = {}
for k, v in d.items():
    if k.startswith('_'): continue
    assert len(v) == len(order), k
    T[k] = v[:zi + 1] + [s2t(v[zi])] + v[zi + 1:]
json.dump({'langs': LANGS, 's': {k: v for k, v in T.items() if k.startswith('p_')}}, open(os.path.join(R, 'macapp/popup_strings.json'), 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
q = lambda s: json.dumps(s, ensure_ascii=False)
mac = {k: v for k, v in T.items() if k[:2] in ('n_', 'm_')}
win = {k: v for k, v in T.items() if k[:2] in ('n_', 'w_')}
sw = ['// 자동 생성: tools/gen_strings.py (직접 고치지 말고 tools/native_strings.json을 고친다)', 'import Foundation', '',
      'let UI_LANGS: [String] = [' + ', '.join(q(x) for x in LANGS) + ']',
      'let UI_NAMES: [String] = ["English", "한국어", "日本語", "简体中文", "繁體中文", "Français", "Deutsch", "Русский", "Кыргызча", "Bahasa Indonesia"]',
      'let STR: [String: [String]] = [']
sw += ['    %s: [%s],' % (q(k), ', '.join(q(x) for x in v)) for k, v in mac.items()]
sw += [']']
open(os.path.join(R, 'macapp/src/Strings.swift'), 'w', encoding='utf-8').write('\n'.join(sw) + '\n')
cs = ['// 자동 생성: tools/gen_strings.py (직접 고치지 말고 tools/native_strings.json을 고친다)', 'using System.Collections.Generic;', '', 'namespace MultiTran', '{', '    static partial class L', '    {',
      '        public static readonly string[] Langs = { ' + ', '.join(q(x) for x in LANGS) + ' };',
      '        public static readonly string[] Names = { "English", "한국어", "日本語", "简体中文", "繁體中文", "Français", "Deutsch", "Русский", "Кыргызча", "Bahasa Indonesia" };',
      '        static readonly Dictionary<string, string[]> S = new Dictionary<string, string[]>', '        {']
cs += ['            [%s] = new[] { %s },' % (q(k), ', '.join(q(x) for x in v)) for k, v in win.items()]
cs += ['        };', '    }', '}']
open(os.path.join(R, 'winapp/src/Strings.cs'), 'w', encoding='utf-8').write('\n'.join(cs) + '\n')
print('langs', len(LANGS), 'popup', sum(k.startswith('p_') for k in T), 'mac', len(mac), 'win', len(win))
