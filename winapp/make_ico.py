# PNG 하나로 Windows 아이콘(.ico, 여러 크기 PNG 내장)을 만든다: python3 make_ico.py icon-512.png app.ico
import sys, struct, subprocess, tempfile, os
src, out = sys.argv[1], sys.argv[2]
sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256]
datas = []
with tempfile.TemporaryDirectory() as d:
    for s in sizes:
        p = os.path.join(d, f'{s}.png')
        subprocess.run(['sips', '-z', str(s), str(s), src, '--out', p], check=True, capture_output=True)
        datas.append(open(p, 'rb').read())
head = struct.pack('<HHH', 0, 1, len(sizes))
off = 6 + 16 * len(sizes); ents = b''
for s, b in zip(sizes, datas):
    ents += struct.pack('<BBBBHHII', s % 256, s % 256, 0, 0, 1, 32, len(b), off); off += len(b)
open(out, 'wb').write(head + ents + b''.join(datas))
