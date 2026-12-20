# 성경 히브리어·헬라어 낱말 자료 만들기 (한 번만 돌리면 된다)
#   python3 tools/build_bible_data.py <원자료 폴더> bible
# 원자료 (모두 무료 공개 자료):
#   morphhb/*.xml        Open Scriptures Hebrew Bible (WLC + 형태 분석, CC BY 4.0)  github.com/openscriptures/morphhb
#   LexicalIndex.xml     Open Scriptures HebrewLexicon (BDB 기반 짧은 뜻·어근)        github.com/openscriptures/HebrewLexicon
#   strongs/heb.js, grk.js  Strong's 사전 (공용, Open Scriptures JSON)              github.com/openscriptures/strongs
#   sblgnt/*.txt         MorphGNT SBLGNT (형태 분석 CC BY-SA)                       github.com/morphgnt/sblgnt
#   dodson.xml           Dodson 헬라어 사전 (공용)                                  github.com/biblicalhumanities/Dodson-Greek-Lexicon
# 결과: bible/he.js, bible/grc.js  (window.MT_BIBLE.he / .grc 에 문자열로 담긴다)
#   forms: 낱말 꼴 → 분석들(빈도순)   lex: 사전   v: 본문 전체(절마다 낱말 꼴 번호 + 그 자리의 분석 번호) — 입력한 구절을 찾아 문맥에 맞는 분석을 쓴다
#   ko: 자주 나오는 낱말의 한국어 뜻(개역개정 어휘 기준으로 다듬은 것, tools/ko_*.tsv)
import sys, os, re, json, glob, unicodedata
from collections import Counter, defaultdict

src, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)
clean = lambda s: re.sub(r'\s+', ' ', (s or '').replace('|', '/').replace('\t', ' ').replace('\n', ' ')).strip()

def ko_tsv(k):
    # 한국어 뜻(손질한 것): tools/ko_he.tsv 는 'H번호(+동음어 글자)\t뜻', tools/ko_grc.tsv 는 '기본형\t뜻'
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), f'ko_{k}.tsv')
    if not os.path.exists(p): return ''
    rows = [l.rstrip('\n').split('\t') for l in open(p, encoding='utf-8') if '\t' in l]
    return '\n'.join(unicodedata.normalize('NFC', a.strip()).replace('H', '', 1) + '\t' + clean(b) for a, b in rows if b.strip())

def load_js(p):
    s = open(p, encoding='utf-8').read()
    return json.loads(s[s.index('{'):s.rindex('}') + 1])

# ── 히브리어 ──
# 악센트(칸틸레이션)·메텍·라페·파섹 등은 지우고, 모음 기호·다게쉬·쉰/신 점은 남긴다
HE_ACC = re.compile('[֑-ֽֿ֯׀׃-׆]')
def he_key(s):
    s = unicodedata.normalize('NFD', s)
    s = HE_ACC.sub('', s).replace('־', '')
    return unicodedata.normalize('NFC', s)

forms = defaultdict(Counter)   # 낱말 → (나눈 꼴, 기본형, 형태) 빈도
used = set()
B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
enc3 = lambda n: B64[n >> 12] + B64[(n >> 6) & 63] + B64[n & 63]
HE_BOOKS = 'Gen Exod Lev Num Deut Josh Judg Ruth 1Sam 2Sam 1Kgs 2Kgs 1Chr 2Chr Ezra Neh Esth Job Ps Prov Eccl Song Isa Jer Lam Ezek Dan Hos Joel Amos Obad Jonah Mic Nah Hab Zeph Hag Zech Mal'.split()
he_text = []   # (책, 장, 절, [(낱말, 분석)])
W = re.compile(r'<w ([^>]*)>(.*?)</w>', re.S)   # 낱말 속에 <seg type="x-large">ע</seg> 같은 꾸밈 표시가 들어 있기도 하다(신 6:4)
A = re.compile(r'(\w+)="([^"]*)"')
VERSE = re.compile(r'<verse osisID="([^"]+)">(.*?)</verse>', re.S)
for bk in HE_BOOKS:
    for vid, body in VERSE.findall(open(os.path.join(src, 'morphhb', bk + '.xml'), encoding='utf-8').read()):
      _, ch, vs = vid.split('.')
      toks = []
      for attrs, word in W.findall(body):   # 케티브와 케레를 둘 다 차례대로 넣는다(어느 쪽으로 입력해도 찾도록)
        a = dict(A.findall(attrs))
        lemma, morph = a.get('lemma', ''), a.get('morph', '')
        if not morph: continue
        split = he_key(re.sub(r'<[^>]+>', '', word))
        key = split.replace('/', '')
        if not key: continue
        an = (split if '/' in split else '', lemma, morph)
        forms[key][an] += 1
        toks.append((key, an))
        for l in lemma.split('/'):
            m = re.match(r'(\d+)\s*([a-z]?)', l.strip())
            if m: used.add(m.group(1) + m.group(2))
      he_text.append((bk, ch, vs, toks))
def pack_text(text, forms, rank):
    # 낱말 꼴 번호(3글자) — 그 자리의 분석이 빈도 1위가 아니면 앞에 '~'+분석 번호
    idx = {k: i for i, k in enumerate(sorted(forms))}
    out, last = [], (None, None)
    for bk, ch, vs, toks in text:
        if bk != last[0]: out.append('#' + bk)
        if (bk, ch) != last: out.append('@' + ch)
        last = (bk, ch)
        t = ''
        for key, an in toks:
            j = rank[key].index(an)
            t += ('~' + B64[j] if j else '') + enc3(idx[key])
        out.append(vs + ' ' + t)
    return '\n'.join(out)
lines, he_rank = [], {}
for k, c in forms.items():
    # 아람어(다니엘·에스라 일부)는 구약의 1%뿐이라 같은 철자면 히브리어 분석을 앞에 둔다
    ranked = sorted(c.items(), key=lambda kv: -kv[1] * (1 if kv[0][2].startswith('H') else 0.25))
    he_rank[k] = [a for a, _ in ranked]
    an = [f'{s}|{l}|{m}|{n}' for (s, l, m), n in ranked]
    lines.append(k + '\t' + ';'.join(an))
he_forms = '\n'.join(sorted(lines))
he_v = pack_text(he_text, forms, he_rank)

# 짧은 뜻(BDB)·어근: LexicalIndex
li = open(os.path.join(src, 'LexicalIndex.xml'), encoding='utf-8').read()
short = {}
ent_by_id = {}
for e in re.finditer(r'<entry id="([^"]+)">(.*?)</entry>', li, re.S):
    eid, body = e.group(1), e.group(2)
    w = re.search(r'<w(?: xlit="([^"]*)")?>([^<]*)</w>', body)
    d = re.search(r'<def>([^<]*)</def>', body)
    ent_by_id[eid] = (w.group(2) if w else '', d.group(1) if d else '')
    for x in re.finditer(r'<xref [^>]*strong="(\d+)"(?: aug="([a-z])")?', body):
        k = x.group(1) + (x.group(2) or '')
        if d and k not in short: short[k] = clean(d.group(1))
heb = load_js(os.path.join(src, 'strongs', 'heb.js'))
lex = []
for num in sorted({int(re.match(r'\d+', u).group()) for u in used}):
    e = heb.get('H' + str(num))
    if not e: continue
    glosses = {k: v for k, v in short.items() if re.fullmatch(str(num) + '[a-z]?', k)}
    g = short.get(str(num)) or (list(glosses.values())[0] if glosses else '')
    aug = ','.join(f'{k[len(str(num)):]}={v}' for k, v in sorted(glosses.items()) if k != str(num))
    lex.append('\t'.join([str(num), clean(e.get('lemma')), clean(e.get('xlit')), clean(g), aug,
                          clean(e.get('strongs_def')), clean(e.get('kjv_def')), clean(e.get('derivation'))]))
he_lex = '\n'.join(lex)
with open(os.path.join(out, 'he.js'), 'w', encoding='utf-8') as fo:
    fo.write('/* 성경 히브리어 낱말 자료: Open Scriptures Hebrew Bible (WLC, 형태 분석 CC BY 4.0), HebrewLexicon(BDB 짧은 뜻), Strong\'s 사전(공용) */\n')
    fo.write('(window.MT_BIBLE = window.MT_BIBLE || {}).he = {forms: ' + json.dumps(he_forms, ensure_ascii=False) + ',\nlex: ' + json.dumps(he_lex, ensure_ascii=False)
             + ',\nko: ' + json.dumps(ko_tsv('he'), ensure_ascii=False) + ',\nv: ' + json.dumps(he_v, ensure_ascii=False) + '};\n')
print('he forms', len(lines), 'lex', len(lex), 'bytes', os.path.getsize(os.path.join(out, 'he.js')))

# ── 헬라어 (신약) ──
gforms = defaultdict(Counter)
lemmas = set()
GR_BOOKS = 'Matt Mark Luke John Acts Rom 1Cor 2Cor Gal Eph Phil Col 1Thess 2Thess 1Tim 2Tim Titus Phlm Heb Jas 1Pet 2Pet 1John 2John 3John Jude Rev'.split()
gr_text, cur = [], None
for f in sorted(glob.glob(os.path.join(src, 'sblgnt', '*.txt'))):
    for line in open(f, encoding='utf-8'):
        p = line.split()
        if len(p) < 7: continue
        ref, pos, parse, word, norm, lemma = p[0], p[1], p[2], p[4], p[5], p[6]
        # 정규형의 움직이는 ν·ς 표기 'ἠγάπησε(ν)' → 본문 낱말에 실제로 있는 대로 'ἠγάπησεν' / 'ἠγάπησε'
        has = lambda ch: unicodedata.normalize('NFD', word).rstrip('\u0300\u0301\u0342').endswith(ch)
        norm = re.sub(r'\((.)\)$', lambda m: m.group(1) if has(m.group(1)) else '', norm)
        k = unicodedata.normalize('NFC', norm)
        an = (unicodedata.normalize('NFC', lemma), pos, parse)
        gforms[k][an] += 1
        lemmas.add(lemma)
        vkey = (GR_BOOKS[int(ref[:2]) - 1], str(int(ref[2:4])), str(int(ref[4:6])))
        if cur is None or cur[:3] != vkey: cur = vkey + ([],); gr_text.append(cur)
        cur[3].append((k, an))
glines, gr_rank = [], {}
for k, c in gforms.items():
    gr_rank[k] = [a for a, _ in c.most_common()]
    glines.append(k + '\t' + ';'.join(f'{l}|{p}|{m}|{n}' for (l, p, m), n in c.most_common()))
g_forms = '\n'.join(sorted(glines))
g_v = pack_text(gr_text, gforms, gr_rank)

dod = open(os.path.join(src, 'dodson.xml'), encoding='utf-8').read()
dodson = {}
for e in re.finditer(r'<entry n="([^"|]+)\|\s*(\d+)">(.*?)</entry>', dod, re.S):
    lem, num, body = unicodedata.normalize('NFC', e.group(1).strip()), int(e.group(2)), e.group(3)
    b = re.search(r'<def role="brief">(.*?)</def>', body, re.S)
    fu = re.search(r'<def role="full">(.*?)</def>', body, re.S)
    dodson.setdefault(lem, (num, clean(b.group(1) if b else ''), clean(fu.group(1) if fu else '')))
grk = load_js(os.path.join(src, 'strongs', 'grk.js'))
strip = lambda s: ''.join(ch for ch in unicodedata.normalize('NFD', s) if not unicodedata.combining(ch)).lower().replace('ς', 'σ')
by_plain = defaultdict(list)
for k, e in grk.items(): by_plain[strip(e.get('lemma', ''))].append(int(k[1:]))
glex = []
miss = 0
for lem in sorted(lemmas):
    n = unicodedata.normalize('NFC', lem)
    num, brief, full = dodson.get(n, (0, '', ''))
    if not num:
        for cand in (n, re.sub(r'\((.)\)', r'\1', n), re.sub(r'\(.\)', '', n)):
            if cand in dodson: num, brief, full = dodson[cand]; break
            c = by_plain.get(strip(cand)) or []
            if c: num = c[0]; break
    e = grk.get('G' + str(num), {}) if num else {}
    if not num: miss += 1
    glex.append('\t'.join([n, str(num or ''), clean(e.get('translit')), clean(brief), clean(full),
                           clean(e.get('strongs_def')), clean(e.get('kjv_def')), clean(e.get('derivation'))]))
g_lex = '\n'.join(glex)
# 어원 설명에 나오는 G 번호 → 표제어(어디서 왔는지 보여 줄 때 쓴다)
refs = {}
for k, e in grk.items(): refs[k[1:]] = clean(e.get('lemma'))
with open(os.path.join(out, 'grc.js'), 'w', encoding='utf-8') as fo:
    fo.write('/* 성경 헬라어 낱말 자료: MorphGNT SBLGNT (형태 분석 CC BY-SA), Dodson 헬라어 사전(공용), Strong\'s 사전(공용) */\n')
    fo.write('(window.MT_BIBLE = window.MT_BIBLE || {}).grc = {forms: ' + json.dumps(g_forms, ensure_ascii=False) + ',\nlex: ' + json.dumps(g_lex, ensure_ascii=False)
             + ',\nrefs: ' + json.dumps('\n'.join(f'{k}\t{v}' for k, v in sorted(refs.items(), key=lambda x: int(x[0]))), ensure_ascii=False)
             + ',\nko: ' + json.dumps(ko_tsv('grc'), ensure_ascii=False) + ',\nv: ' + json.dumps(g_v, ensure_ascii=False) + '};\n')
print('grc forms', len(glines), 'lemmas', len(glex), 'no strong', miss, 'bytes', os.path.getsize(os.path.join(out, 'grc.js')))
