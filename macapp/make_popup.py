# index.html의 언어 이름 표(GL)를 popup.html에 넣어 완성된 팝업 화면을 만든다 (Mac·Windows 공용)
# 사용: python3 make_popup.py ../index.html popup.html 결과.html
import sys, re
src = open(sys.argv[1], encoding='utf-8').read()
a = src.index('const GL = {'); b = src.index('\n};', a) + 3
keep = src[a:b].split('\n')  # 언어 이름은 화면 언어로 보여 준다(표에 없는 화면 언어는 브라우저가 아는 이름 → 영어)
# 성경 구절 근거 번역(구절 찾기·영어 성경 자료 읽기)도 전체 화면과 같은 코드를 그대로 넣는다
c = src.index('/*BIBCORE{*/'); d = src.index('/*}BIBCORE*/') + len('/*}BIBCORE*/')
# 예문·패턴 모듈도 같은 코드를 넣는다
e = src.index('/*EXCORE{*/'); f = src.index('/*}EXCORE*/') + len('/*}EXCORE*/')
# 빠른 보관함·하루 알림 모듈도 같은 코드를 넣는다
g = src.index('/*FASTCORE{*/'); h = src.index('/*}FASTCORE*/') + len('/*}FASTCORE*/')
# 화면 문구 표(tools/gen_strings.py가 만든다)
import os
ns = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'popup_strings.json'), encoding='utf-8').read()
page = open(sys.argv[2], encoding='utf-8').read().replace('/*GL*/', '\n'.join(keep)).replace('/*BIBCORE*/', src[c:d]).replace('/*NS*/', ns).replace('/*EXCORE*/', src[e:f]).replace('/*FASTCORE*/', src[g:h])
open(sys.argv[3], 'w', encoding='utf-8').write(page)
