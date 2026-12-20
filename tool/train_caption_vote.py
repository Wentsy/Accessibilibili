"""Fit a tie-breaker from a local caption-log-v1 file. Requires scikit-learn.
The modal reading is a weak label, not ground truth. Emit coefficients only.
"""
import json, re, sys
from collections import Counter, defaultdict
from pathlib import Path
from sklearn.linear_model import LogisticRegression

source = Path('lib/plugin/pl_player/utils/caption_rank_weights.dart').read_text()
def table(name):
    packed = ''.join(re.findall("'([^']*)'", source.split('const '+name+' =')[1].split(';')[0]))
    return {packed[i:i+2]: ord(packed[i+2])-65 for i in range(0,len(packed),3)}

near, far = table('nearPairs'), table('farPairs')
def features(s, i):
    def weight(delta, pairs):
        j = i + delta
        if not 0 <= j < len(s):
            return 0
        return pairs.get(s[min(i,j)]+s[max(i,j)],0)
    l, r = weight(-1,near), weight(1,near)
    return (l,r,min(l,r),weight(-2,far),weight(2,far),int(s[i] in '旳昀朐眗魇魘䬸'),int(s[i] in '的着著'))

# Mask the changing position. Count each video timestamp once, including replays.
groups = defaultdict(dict)
for raw in Path(sys.argv[1]).read_text(encoding='utf-8-sig').splitlines():
    row = json.loads(raw)
    if row.get('event') != 'ocr':
        continue
    s = re.sub(r'\s+', '', row['raw'])
    if not 5 <= len(s) <= 120 or len(re.findall('[一-鿿]',s)) < 5:
        continue
    for i,c in enumerate(s):
        if '一' <= c <= '鿿' and c not in '不没沒有無未别別禁止一二三四五六七八九十百千万萬两兩零':
            groups[i,s[:i],s[i+1:]].setdefault(row['ms'],s)

# Optional local TSV: full modal line, zero-based index, reviewed character.
review = {}
if len(sys.argv) > 2:
    for line in Path(sys.argv[2]).read_text().splitlines():
        text,index,char = line.split('\t')
        review[text,int(index)] = char
train, valid = [], []
for (i,_,_), frames in groups.items():
    choices = Counter(frames.values()).most_common()
    if len(choices)<2 or choices[0][1]<2 or choices[0][1]<=choices[1][1]:
        continue
    if min(frames)<500000<=max(frames):
        continue
    modal = choices[0][0]
    char = review.get((modal,i), modal[i])
    best = modal[:i]+char+modal[i+1:]
    winner = features(best,i)
    for other,_ in choices:
        if other == best:
            continue
        diff = [a-b for a,b in zip(winner,features(other,i))]
        (train if max(frames)<500000 else valid).append(diff)

model = LogisticRegression(fit_intercept=False,C=1).fit(
    train + [[-v for v in x] for x in train], [1]*len(train)+[0]*len(train))
weights = [round(v*100) for v in model.coef_[0]]
print(weights)
for name, rows in [('train',train),('holdout',valid)]:
    scores = [sum(a*b for a,b in zip(weights,x)) for x in rows]
    print(name,len(rows),sum(s>=180 for s in scores),sum(s<=-180 for s in scores))
