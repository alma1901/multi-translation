#!/usr/bin/env python3
"""성경 구절 근거 번역 자료 만들기 (bible/webot.js, bible/webnt.js)

World English Bible(WEB, 공유 저작물 — ebible.org eng-web_usfm.zip)의 구절 본문을
히브리어 성경(OSHB/WLC)·헬라어 신약(SBLGNT) 구절에 이어 붙인다.

  python3 tools/build_web.py <eng-web usfm 폴더> <morphhb 폴더> <sblgnt 폴더> bible

- 구약: 히브리어 성경과 영어 성경은 장절 번호가 다른 곳이 많다(시편 표제, 말 4장 등). WEB 파일에 붙은 Strong 번호는
  히브리어 장절을 따라 붙어 있어 쓸 수 없다. 그래서 원어 낱말의 KJV 번역어(Strong 사전)와 영어 구절 낱말이 겹치는 정도로
  책마다 구절 순서를 맞춘다(동적 계획법). 짝이 없는 영어 구절(시편 표제 등)은 다음 원어 구절에 붙인다.
- 신약: SBLGNT와 WEB은 장절이 거의 같으므로 같은 장절끼리 잇는다.

자료 꼴 (한 줄에 한 구절, 탭으로 나눔): 원어 장절 \t 영어 장절(같으면 비움) \t WEB 본문 \t 낱말 짝(원어 낱말마다 영어 낱말 번호)
구절 찾기는 앱에 이미 있는 원문 자료(he.js·grc.js)의 findPassage가 한다.
"""
import json, re, sys, unicodedata
from pathlib import Path

USFM = {'GEN': 'Gen', 'EXO': 'Exod', 'LEV': 'Lev', 'NUM': 'Num', 'DEU': 'Deut', 'JOS': 'Josh', 'JDG': 'Judg', 'RUT': 'Ruth',
        '1SA': '1Sam', '2SA': '2Sam', '1KI': '1Kgs', '2KI': '2Kgs', '1CH': '1Chr', '2CH': '2Chr', 'EZR': 'Ezra', 'NEH': 'Neh',
        'EST': 'Esth', 'JOB': 'Job', 'PSA': 'Ps', 'PRO': 'Prov', 'ECC': 'Eccl', 'SNG': 'Song', 'ISA': 'Isa', 'JER': 'Jer',
        'LAM': 'Lam', 'EZK': 'Ezek', 'DAN': 'Dan', 'HOS': 'Hos', 'JOL': 'Joel', 'AMO': 'Amos', 'OBA': 'Obad', 'JON': 'Jonah',
        'MIC': 'Mic', 'NAM': 'Nah', 'HAB': 'Hab', 'ZEP': 'Zeph', 'HAG': 'Hag', 'ZEC': 'Zech', 'MAL': 'Mal',
        'MAT': 'Matt', 'MRK': 'Mark', 'LUK': 'Luke', 'JHN': 'John', 'ACT': 'Acts', 'ROM': 'Rom', '1CO': '1Cor', '2CO': '2Cor',
        'GAL': 'Gal', 'EPH': 'Eph', 'PHP': 'Phil', 'COL': 'Col', '1TH': '1Thess', '2TH': '2Thess', '1TI': '1Tim', '2TI': '2Tim',
        'TIT': 'Titus', 'PHM': 'Phlm', 'HEB': 'Heb', 'JAS': 'Jas', '1PE': '1Pet', '2PE': '2Pet', '1JN': '1John', '2JN': '2John',
        '3JN': '3John', 'JUD': 'Jude', 'REV': 'Rev'}
NT_FILES = {'61': 'Matt', '62': 'Mark', '63': 'Luke', '64': 'John', '65': 'Acts', '66': 'Rom', '67': '1Cor', '68': '2Cor', '69': 'Gal',
            '70': 'Eph', '71': 'Phil', '72': 'Col', '73': '1Thess', '74': '2Thess', '75': '1Tim', '76': '2Tim', '77': 'Titus',
            '78': 'Phlm', '79': 'Heb', '80': 'Jas', '81': '1Pet', '82': '2Pet', '83': '1John', '84': '2John', '85': '3John',
            '86': 'Jude', '87': 'Rev'}


def norm_he(t):  # 앱의 normHe와 같아야 한다
    t = re.sub(r'[֑-ׇ]', '', t.replace('־', ' ').replace('/', ''))
    t = re.sub(r'[^א-ת ]+', ' ', t)
    return re.sub(r' +', ' ', t).strip()


def norm_gr(t):  # 앱의 normGr와 같아야 한다
    t = unicodedata.normalize('NFD', t.lower())
    t = re.sub(r'[̀-ͯ]', '', t).replace('ς', 'σ')
    t = re.sub(r'[^α-ω ]+', ' ', t)
    return re.sub(r' +', ' ', t).strip()


def read_web(folder):
    """USFM → {OSIS 장절: (본문, Strong 번호 집합)}"""
    verses = {}
    for f in sorted(Path(folder).glob('*.usfm')):
        code = f.name.split('-')[1][:3]
        bk = USFM.get(code)
        if not bk:
            continue
        s = f.read_text(encoding='utf-8')
        s = re.sub(r'\\f .*?\\f\*', ' ', s, flags=re.S)       # 각주
        s = re.sub(r'\\x .*?\\x\*', ' ', s, flags=re.S)       # 관주
        s = re.sub(r'^\\d\b', r'\\v 0', s, flags=re.M)  # 시편 표제 → 0절(히브리어 성경은 표제가 1절)
        s = re.sub(r'^\\(?:s\d?|ms\d?|mr|r|sp|qa|cl|h|toc\d|mt\d?|ide|id|rem|sr)\b.*$', ' ', s, flags=re.M)  # 표제·소제목 줄
        c = v = None
        for tok in re.split(r'(\\c \d+|\\v \d+[a-z]?(?:-\d+)?)', s):
            m = re.match(r'\\c (\d+)', tok)
            if m:
                c, v = int(m.group(1)), None
                continue
            m = re.match(r'\\v (\d+)', tok)
            if m:
                v = int(m.group(1))
                verses[f'{bk}.{c}.{v}'] = ['', set()]
                continue
            if c is None or v is None:
                continue
            key = f'{bk}.{c}.{v}'
            strongs = set(re.findall(r'strong="([HG]\d+)', tok))
            # 낱말마다 Strong 번호를 ⟦H1234⟧ 표지로 붙여 두었다가 나중에 낱말 짝짓기에 쓴다
            txt = re.sub(r'\\\+?w ([^|\\]*)\|[^\\]*?strong="([HG]\d+)[^\\]*\\\+?w\*', lambda m: ' '.join(x + '⟦' + m.group(2) + '⟧' for x in m.group(1).split()), tok)
            txt = re.sub(r'\\\+?w ([^|\\]*)\|[^\\]*\\\+?w\*', r'\1', txt)
            txt = re.sub(r'\\\+?[a-z0-9]+\*?', ' ', txt)
            verses[key][0] += ' ' + txt
            verses[key][1] |= strongs
    out = {}
    for k, (t, st) in verses.items():
        t = re.sub(r'\s+', ' ', t).strip()
        # 표지가 낱말 사이에 떨어져 있으면(예: "word⟦G1⟧ ,") 그대로 둔다 — 낱말 단위로 나눈 뒤 표지를 떼어 낸다
        toks, tags = [], []
        for w in t.split(' '):
            tg = re.findall(r'⟦([HG]\d+)⟧', w)
            w = re.sub(r'⟦[HG]\d+⟧', '', w)
            if not w:
                continue
            toks.append(w)
            tags.append(tg[0] if tg else '')
        if toks:
            out[k] = (' '.join(toks), st, tags)
    return out


def read_oshb(folder):
    """OSHB → [(장절, 원문 꼴, Strong 번호 집합)] (성경 순서)"""
    order = ['Gen', 'Exod', 'Lev', 'Num', 'Deut', 'Josh', 'Judg', 'Ruth', '1Sam', '2Sam', '1Kgs', '2Kgs', '1Chr', '2Chr', 'Ezra', 'Neh',
             'Esth', 'Job', 'Ps', 'Prov', 'Eccl', 'Song', 'Isa', 'Jer', 'Lam', 'Ezek', 'Dan', 'Hos', 'Joel', 'Amos', 'Obad', 'Jonah',
             'Mic', 'Nah', 'Hab', 'Zeph', 'Hag', 'Zech', 'Mal']
    out = []
    for bk in order:
        s = (Path(folder) / f'{bk}.xml').read_text(encoding='utf-8')
        for m in re.finditer(r'<verse osisID="([^"]+)">(.*?)</verse>', s, re.S):
            body = re.sub(r'<note.*?</note>', ' ', m.group(2), flags=re.S)  # 크레(읽기) 대신 케티브(쓰인 글자)
            words, st = [], set()
            for w in re.finditer(r'<w ([^>]*)>(.*?)</w>', body, re.S):
                words.append(re.sub(r'<[^>]+>', '', w.group(2)))
                lm = re.search(r'lemma="([^"]*)"', w.group(1))
                if lm:
                    st |= {'H' + n for n in re.findall(r'(\d+)', lm.group(1))}
            out.append((m.group(1), norm_he(' '.join(words)), st))
    return out


def read_sblgnt(folder):
    out, cur, words = [], None, []
    for f in sorted(Path(folder).glob('*.txt')):
        bk = NT_FILES[f.name[:2]]
        for line in f.read_text(encoding='utf-8').splitlines():
            p = line.split(' ')
            if len(p) < 4:
                continue
            ref = f'{bk}.{int(p[0][2:4])}.{int(p[0][4:6])}'
            if ref != cur:
                if cur:
                    out.append((cur, norm_gr(' '.join(words)), set()))
                cur, words = ref, []
            words.append(p[3])
    if cur:
        out.append((cur, norm_gr(' '.join(words)), set()))
    return out


STOP = set('the and of to in that for is was he it with as his be on by at this are not from or have but they you all were which shall will him them their there your thy thee thou unto upon also then when out what into who over said say saying one man men come came made make day let because even before after these those so up again'.split())


def stems(text):
    return {w[:5] for w in re.findall(r"[a-z]+", text.lower()) if len(w) > 2 and w not in STOP}


def load_glosses(path):
    s = Path(path).read_text(encoding='utf-8')
    d = json.loads(s[s.index('{', s.index('var ')):s.rindex('}') + 1])
    g = {}
    for k, v in d.items():
        t = re.sub(r'\[[^\]]*\]', ' ', (v.get('kjv_def') or '') + ' ' + (v.get('strongs_def') or ''))
        g[k] = stems(t)
    return g


def sim(lemmas, est, G):
    """원어 낱말 뜻(KJV 번역어)과 영어 구절 낱말이 얼마나 겹치나 (0~1)"""
    hs = [G[x] for x in lemmas if G.get(x)]
    if not hs or not est:
        return 0.0
    rec = sum(1 for g in hs if g & est) / len(hs)
    allg = set().union(*hs)
    prec = len(est & allg) / len(est)
    return 0.0 if rec + prec == 0 else 2 * rec * prec / (rec + prec)


def link_ot(he, web, G):
    """책마다 원어 구절과 영어 구절을 순서대로 맞춘다(동적 계획법). 시편 표제·장 경계 차이를 뜻으로 찾는다.
    돌려주는 값: {원어 장절: [영어 장절, ...]}"""
    def order(k):
        b, c, v = k.split('.')
        return int(c), int(v)
    ebook = {}
    for k in web:
        ebook.setdefault(k.split('.')[0], []).append(k)
    hbook = {}
    for r, _, st in he:
        hbook.setdefault(r.split('.')[0], []).append((r, st))
    links, weak = {}, 0
    for bk, H in hbook.items():
        E = sorted(ebook.get(bk, []), key=order)
        if not E:
            continue
        est = [stems(web[k][0]) for k in E]
        n, m = len(H), len(E)
        NEG = -1e9
        f = [dict() for _ in range(n)]
        back = [dict() for _ in range(n)]
        lo = lambda i: max(0, i - 200)
        hi = lambda i: min(m, i + 40)
        cache = {}

        def S(i, j):
            key = (i, j)
            if key not in cache:
                cache[key] = sim(H[i][1], est[j], G)
            return cache[key]
        for j in range(lo(0), min(hi(0), 3)):
            f[0][j] = S(0, j) - 0.3 * j
        for i in range(1, n):
            for j in range(lo(i), hi(i)):
                best, bj = NEG, None
                for step, pen in ((1, 0.0), (0, 0.35), (2, 0.25), (3, 0.6)):
                    pj = j - step
                    if pj in f[i - 1] and f[i - 1][pj] - pen > best:
                        best, bj = f[i - 1][pj] - pen, pj
                if bj is not None:
                    f[i][j] = best + S(i, j)
                    back[i][j] = bj
        j = max(f[n - 1], key=f[n - 1].get)
        path = [0] * n
        for i in range(n - 1, -1, -1):
            path[i] = j
            if i:
                j = back[i][j]
        spans = []
        for i in range(n):
            spans.append([] if i and path[i - 1] == path[i] else [path[i]])  # 영어 한 절이 원어 여러 절에 걸치면 첫 절에만 둔다
        used = set(path)
        for k in range(m):  # 짝 없이 남은 영어 구절: 표제(0절)는 다음 원어 구절 앞에, 나머지는 앞 원어 구절 뒤에 붙인다
            if k in used:
                continue
            if E[k].endswith('.0'):
                i = next((i for i in range(n) if path[i] > k), n - 1)
                spans[i].insert(0, k)
            else:
                i = max((i for i in range(n) if path[i] < k), default=0)
                spans[i].append(k)
            spans[i].sort()
        for i, (r, st) in enumerate(H):
            if spans[i] and S(i, path[i]) < 0.12 and len([x for x in st if G.get(x)]) >= 3:
                weak += 1
                continue
            links[r] = [E[k] for k in spans[i]]
    return links, weak


# ── 낱말 짝짓기: 구절 일부만 입력했을 때 영어 구절에서 그 부분만 잘라 쓰도록 ──
B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
B64I = {c: i for i, c in enumerate(B64)}
EN_FUNC = set("""a an the of to in into on onto at by for from with without as than that which who whom whose what is are was were be been
being am have has had do does did will shall would should can could may might must it its this these those he him his she her hers
they them their theirs we us our ours you your yours i me my mine thou thee thy thine ye o and or but nor so then also even not no
yet if though although because while when where there here up out over under about upon unto among""".split())


def load_orig(path):
    """앱의 원문 자료(he.js·grc.js)를 앱과 똑같이 풀어 구절마다 낱말 [(Strong 번호 집합, 내용어인가)]를 만든다."""
    s = Path(path).read_text(encoding='utf-8')
    d = {m.group(1): json.loads(m.group(2)) for m in re.finditer(r'(?:^|[{\n])(\w+): ("(?:[^"\\]|\\.)*")', s)}
    is_he = '.he =' in s[:400]
    forms = [ln.split('\t') for ln in d['forms'].split('\n') if '\t' in ln]
    an = [f[1].split(';') for f in forms]
    lexnum = {}
    if not is_he:
        for ln in d['lex'].split('\n'):
            a = ln.split('\t')
            if len(a) > 1 and a[1]:
                lexnum[a[0]] = 'G' + a[1]

    def info(fi, ai):
        a = an[fi][ai].split('|')
        if is_he:
            lemma, morph = a[1], a[2]
            st = {'H' + n for n in re.findall(r'\d+', lemma)}
            segs = morph[1:].split('/')   # 첫 글자는 언어(H 히브리어·A 아람어), 끝의 S…는 대명 접미사
            core = [x for x in segs if x and x[0] != 'S']
            return st, bool(core) and core[-1][0] in 'NVA'
        lemma, pos = a[0], a[1]
        st = {lexnum[lemma]} if lemma in lexnum else set()
        return st, pos[:1] in 'NVA' or pos == 'D-'
    out, book, ch = {}, '', ''
    for line in d['v'].split('\n'):
        if line[:1] == '#':
            book = line[1:]; continue
        if line[:1] == '@':
            ch = line[1:]; continue
        sp = line.index(' ')
        ref, i, toks = f'{book}.{ch}.{line[:sp]}', sp + 1, []
        while i < len(line):
            a = 0
            if line[i] == '~':
                a = B64I[line[i + 1]]; i += 2
            fi = (B64I[line[i]] << 12) | (B64I[line[i + 1]] << 6) | B64I[line[i + 2]]; i += 3
            toks.append(info(fi, a))
        out[ref] = toks
    return out


EN_STOP2 = set("""a an the of to in into on onto at by for from with as than that which who whom whose it its this these those he him his
she her they them their we us our you your i me my thou thee thy ye and or but nor so then if""".split())


def gkey(w):
    return w[:4] if len(w) >= 4 else w


def load_gloss_keys(path):
    """Strong 번호 → KJV 번역어·짧은 뜻의 낱말 머리(4글자) 집합"""
    s = Path(path).read_text(encoding='utf-8')
    d = json.loads(s[s.index('{', s.index('var ')):s.rindex('}') + 1])
    out = {}
    for k, v in d.items():
        t = re.sub(r'\[[^\]]*\]|\([^)]*\)', ' ', (v.get('kjv_def') or '') + ' ' + (v.get('strongs_def') or ''))
        out[k] = {gkey(w) for w in re.findall(r'[a-z]+', t.lower()) if w not in EN_STOP2 and len(w) > 1}
    return out


def align(orig, etags, etoks, GK):
    """원어 낱말 i → 그 낱말을 옮긴 영어 낱말 번호들.
    후보: 영어 낱말의 Strong 번호가 같은 원어 내용어(명사·동사·형용사·부사) — 없으면 사전 뜻(KJV 번역어)과 낱말 머리가 같은 영어 낱말.
    기능어(관사·전치사·접속사·대명사)는 WEB 태그가 부정확해서 쓰지 않는다.
    1) 후보가 하나뿐이고 그 영어 낱말도 다른 원어 낱말의 후보가 아니면 확정.
    2) 나머지는 확정된 앞뒤 짝 사이의 예상 위치에 가장 가까운 후보(같은 낱말이 절에 두 번 나오는 경우를 바르게 가른다)."""
    n, m = len(orig), len(etoks)
    low = [re.sub(r'[^a-z]', '', w.lower()) for w in etoks]
    gk = [set().union(*[GK.get(x, set()) for x in st]) if st else set() for st, _ in orig]
    cands = [[] for _ in range(n)]
    for i, (st, content) in enumerate(orig):
        if not content:
            continue
        tag = []
        for j, tg in enumerate(etags):
            if not tg or tg not in st or low[j] in EN_FUNC:
                continue
            k = gkey(low[j])
            # 태그가 틀린 경우 거르기: 그 원어 낱말의 사전 뜻이 아니고 같은 절의 다른 원어 낱말의 뜻이면 버린다
            if k not in GK.get(tg, set()) and any(k in gk[x] for x in range(n) if tg not in orig[x][0]):
                continue
            tag.append(j)
        cands[i] = tag or [j for j in range(m) if low[j] and low[j] not in EN_STOP2 and gkey(low[j]) in gk[i]]
    owners = {}
    for i, c in enumerate(cands):
        for j in c:
            owners.setdefault(j, set()).add(i)
    link = [-1] * n
    for i, c in enumerate(cands):
        if len(c) == 1 and owners[c[0]] == {i}:
            link[i] = c[0]
    fixed = [i for i in range(n) if link[i] >= 0]
    used = {link[i] for i in fixed}
    for i in range(n):
        if link[i] >= 0 or not cands[i]:
            continue
        L = max((x for x in fixed if x < i), default=None)
        R = min((x for x in fixed if x > i), default=None)
        if L is not None and R is not None:
            e = link[L] + (link[R] - link[L]) * (i - L) / (R - L)
        elif L is not None:
            e = link[L] + (i - L) * m / max(n, 1)
        elif R is not None:
            e = link[R] - (R - i) * m / max(n, 1)
        else:
            e = i * m / max(n, 1)
        pool = [j for j in cands[i] if j not in used] or cands[i]
        j = min(pool, key=lambda j: abs(j - e))
        if abs(j - e) <= max(6, 0.35 * m):
            link[i] = j
            used.add(j)
    return [[j] if j >= 0 else [] for j in link]


def enc_align(res, orig):
    """원어 낱말마다 한 글자: 짝 영어 낱말 번호(가장 앞, 0~62는 한 글자, 63 이상은 '!'+두 글자),
    짝이 없으면 내용어는 '_', 기능어는 '.'"""
    out = []
    for js, (_, content) in zip(res, orig):
        if not js:
            out.append('_' if content else '.'); continue
        j = min(js)
        out.append(B64[j] if j < 63 else '!' + B64[j >> 6] + B64[j & 63])
    return ''.join(out)


def write(path, key, rows, eng, note, orig, GK):
    lines = []
    for r, es in rows:
        toks = ' '.join(eng[e][0] for e in es).split(' ')
        tags = [t for e in es for t in eng[e][2]]
        al = enc_align(align(orig[r], tags, toks, GK), orig[r]) if r in orig and len(tags) == len(toks) else ''
        lines.append(f'{r}\t{"" if es == [r] else ",".join(es)}\t{" ".join(toks)}\t{al}')
    lines = '\n'.join(lines)
    js = f'/* {note} */\n(window.MT_BIBLE = window.MT_BIBLE || {{}}).{key} = {json.dumps(lines, ensure_ascii=False)};\n'
    Path(path).write_text(js, encoding='utf-8')
    return len(js.encode())


def main():
    webdir, hbdir, gntdir, outdir = sys.argv[1:5]
    web = read_web(webdir)
    he = read_oshb(hbdir)
    G = load_glosses(Path(hbdir).parent / 'strongs' / 'heb.js')
    links, none = link_ot(he, web, G)
    rows = [(r, links[r]) for r, _, _ in he if r in links]
    note = 'World English Bible (공유 저작물, ebible.org) 구절 본문 — 히브리어 성경(WLC, Open Scriptures Hebrew Bible) 장절에 Strong 번호로 짝지음'
    n1 = write(Path(outdir) / 'webot.js', 'webot', rows, web, note, load_orig(Path(outdir) / 'he.js'), load_gloss_keys(Path(hbdir).parent / 'strongs' / 'heb.js'))
    diff = sum(1 for r, e in rows if e != [r])
    print(f'구약: 히브리어 {len(he)}절 중 {len(rows)}절 연결(장절이 다른 곳 {diff}), 짝 없음 {none} → webot.js {n1 / 1e6:.2f} MB')
    gr = read_sblgnt(gntdir)
    rows = [(r, [r]) for r, _, _ in gr if r in web]
    note = 'World English Bible (공유 저작물, ebible.org) 구절 본문 — 헬라어 신약(SBLGNT) 장절'
    n2 = write(Path(outdir) / 'webnt.js', 'webnt', rows, web, note, load_orig(Path(outdir) / 'grc.js'), load_gloss_keys(Path(hbdir).parent / 'strongs' / 'grk.js'))
    print(f'신약: 헬라어 {len(gr)}절 중 {len(rows)}절 연결 → webnt.js {n2 / 1e6:.2f} MB')
    for k in ('Ps.23.1', 'Ps.23.2', 'Ps.3.1', 'Ps.3.2', 'Ps.51.1', 'Ps.51.2', 'Ps.51.3', 'Ps.51.21', 'Mal.3.19', 'Joel.3.1', 'Joel.4.1', 'Gen.32.1', 'Gen.32.2', 'Num.17.1', 'Dan.6.1', 'Isa.9.1', 'Gen.1.1', 'Rev.1.1'):
        e = links.get(k)
        print(' ', k, '→', e, (' '.join(web[x][0] for x in e)[:90] if e else ''))


if __name__ == '__main__':
    main()
