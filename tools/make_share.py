# 공유용 한 파일(Multi_Tran.html) 만들기: index.html 에 성경 원어 자료를 그대로 넣는다(파일 하나만 옮겨도 동작)
#   python3 tools/make_share.py index.html bible 공유용/Multi_Tran.html
import sys
src, bib, out = sys.argv[1:4]
s = open(src, encoding='utf-8').read()
data = ''.join('<script>\n' + open(f'{bib}/{k}.js', encoding='utf-8').read().replace('</script', '<\\/script') + '</script>\n' for k in ('he', 'grc', 'webot', 'webnt'))
i = s.rindex('</body>')
open(out, 'w', encoding='utf-8').write(s[:i] + data + s[i:])
print('made', out)
