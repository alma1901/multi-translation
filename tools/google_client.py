#!/usr/bin/env python3
"""구글에 등록한 앱 번호를 배포본 화면에 넣는다.

  python3 tools/google_client.py <index.html> <android|desktop|web>

번호는 이 폴더 바깥으로 올리지 않는 google/ 폴더에서 읽는다(.gitignore). 파일이 없으면 아무것도 바꾸지 않는다.
  google/desktop.json  구글에서 받은 "데스크톱 앱" 클라이언트 파일 (Mac · Windows)
  google/tv.json       구글에서 받은 "TV 및 입력 제한 기기" 클라이언트 파일 (웹 · iPhone, 구글 서비스가 없는 안드로이드)
  google/android.ok    안드로이드 클라이언트를 등록했다는 표시(앱 서명으로 확인하므로 번호를 넣을 필요가 없다)
"""
import json, sys
from pathlib import Path
out, kind = Path(sys.argv[1]), sys.argv[2]
D = Path(__file__).resolve().parent.parent / 'google'
def load(n):
    f = D / n
    if not f.exists(): return None
    o = json.loads(f.read_text('utf-8')); o = o.get('installed') or o.get('web') or o
    i, s = o.get('client_id', ''), o.get('client_secret', '')
    if not i.endswith('.apps.googleusercontent.com') or not s: sys.exit(f'{f.name}: 구글에서 받은 클라이언트 파일이 아닙니다')
    return {'i': i, 's': s}
c = {}
if kind == 'desktop' and load('desktop.json'): c['d'] = load('desktop.json')
if kind == 'android' and (D / 'android.ok').exists(): c['a'] = 1
if kind in ('android', 'web') and load('tv.json'): c['t'] = load('tv.json')
t = out.read_text('utf-8'); k = 'const GA_C = {};'
if t.count(k) != 1: sys.exit('GA_C 자리를 찾지 못했습니다: ' + str(out))
if c: out.write_text(t.replace(k, 'const GA_C = ' + json.dumps(c) + ';'), 'utf-8')
print('구글 연결 번호:', kind, '·'.join(c) or '없음')
