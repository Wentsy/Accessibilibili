"""Build from a local pycorrector checkout (Apache-2.0, shibing624).
python tool/build_caption_context.py /path/to/pycorrector/pycorrector/data
Source revision fc8aa56c336276fbd8cdd3a49eef505dc67b8a6e.
Requires numpy, Pillow and Noto Sans CJK. No videos or fonts are bundled.
"""
from collections import Counter
from hashlib import sha256
from itertools import combinations
from pathlib import Path
import re
import sys

import numpy as np
from PIL import ImageFont

root = Path('lib/plugin/pl_player/utils')
source = Path(sys.argv[1])

def lines(filename, digest):
    data = (source / filename).read_bytes()
    if sha256(data).hexdigest() != digest:
        raise ValueError(f'Unexpected revision: {filename}')
    return data.decode('utf8').splitlines()

groups = lines('same_stroke.txt','c9e31dac045484b16f7f0704af1bd93d2cf841023e2e3a18a1181b413ec62d43')
words = lines('word_freq.txt','b16011275c42955ccd81fc1adecc93a59dbb7926af69d93fc95d4943d40f6aad')
blocked = set('不沒没無无未非別别否零〇一二两兩三四五六七八九十百千万萬亿億你我他她它们們是否上下左右前後后去来來')
freq = Counter()
seen = set()
for line in words:
    fields = line.split()
    if len(fields)!=3 or not re.fullmatch('[一-鿿]{2}',fields[0]):
        continue
    word, n, tag = fields
    seen.add(word)
    if not tag.startswith(('nr','ns','nt','nz','m')):
        freq[word] = max(freq[word],int(n))

pairs = set()
for group in groups:
    letters = sorted({c for c in group.split() if re.fullmatch('[一-鿿]',c)} - blocked)
    pairs.update(combinations(letters,2))
letters = sorted(set(c for pair in pairs for c in pair))
scores = Counter()
for weight in ('Regular','Bold'):
    for size in (19,20):
        font = ImageFont.truetype(f'/usr/share/fonts/opentype/noto/NotoSansCJK-{weight}.ttc',size,index=2)
        glyph = {}
        for c in letters:
            mask = font.getmask(c,mode='L')
            w,h = mask.size
            x,y = (24-w)//2,(24-h)//2
            a = np.zeros((24,24),dtype=np.float32)
            a[y:y+h,x:x+w] = np.asarray(mask).reshape(h,w)
            glyph[c] = a / max(1,np.linalg.norm(a))
        for a,b in pairs:
            scores[a,b] += float((glyph[a]*glyph[b]).sum()) / 4

# A shared component alone is insufficient. For each alternate letter,
# require a frequent word and reject even rare recorded rival words.
neighbors = {}
for (a,b),score in scores.items():
    if score >= .765:
        neighbors.setdefault(a,set()).add(b)
        neighbors.setdefault(b,set()).add(a)
entries = [set(),set()]
for word,n in freq.items():
    if n < 700: continue
    for pos,c in enumerate(word):
        for wrong in neighbors.get(c,()):
            if word[:pos]+wrong+word[pos+1:] not in seen:
                entries[pos].add(wrong+c+word[1-pos])
out = root / 'caption_evidence.dart'
with out.open('w',encoding='utf8') as f:
    print('// Derived from pycorrector same_stroke.txt and word_freq.txt (Apache-2.0).',file=f)
    print('// Filtered and transformed by tool/build_caption_context.py.',file=f)
    print('// Sorted triples: observed, alternative, neighbor. See caption_notice.dart.',file=f)
    for name,values in zip(('rightEvidence','leftEvidence'),entries):
        print(f'const {name} =',file=f)
        data = ''.join(sorted(values))
        for i in range(0,len(data),48):
            print("    '"+data[i:i+48]+"'"+(';' if i+48>=len(data) else ''),file=f)
print(len(pairs),len({k[:2] for k in set.union(*entries)}),[len(e) for e in entries])
