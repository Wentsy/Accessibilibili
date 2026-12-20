"""Fit the edge-noise model with numpy and scikit-learn.
Input: private JSON array of [OCR, verified subtitle] pairs aligned by frame.
Resolve internal Han substitutions separately before extracting edge features.
Do not publish the input. Only aggregate coefficients leave the trainer.
"""
import json
import re
import sys
from pathlib import Path

import numpy as np
from sklearn.linear_model import LogisticRegression

# Diverse UI fragments and legitimate speech for regularization. The model
# sees orthographic features only, not the strings or their character ngrams.
noise = ['_ ~','| —','==', '_', '—_', '>>', '~  =', '||','Select ite', 'Click he', 'Press an', 'Play agai', 'Settings me',
         'Open fi', 'Options pa', 'Start ga', 'Close wi', 'Cancel ac',
         'fr', 'rty', 'cl', 'trl', 'pn', 'hj', 'xt', 'nv', 'pr', 'df',
         'in-g', 'th-is', 'ct-rl', 'x-try', 'Selecta', 'Pressa', 'Clicka']
speech = ['...', '!', '??', '“', '”','（', '…', '。', '？', '！', '「', '」','Alice', 'David', 'Michael', 'Lauren', 'Maria', 'Simon', 'Jim',
          'Kate', 'May', 'John', 'Amy', 'Max', 'Tom', 'Mark', 'Chris',
          'AI', 'GPU', 'USB', 'ABC', 'PC', 'OK', 'API', 'iOS', 'MacBook',
          'Google', 'Apple', 'Python', 'Linux', 'Steam', 'YouTube', 'Android',
          'hello', 'yes', 'no', 'hi', 'go', 'me', 'it', 'you', 'we', 'to',
          'my', 'in', 'he', 'do', 'is', 'an', 'of', 'on', 'us', 'the',
          'New York', 'Mary Jane', 'Jack Ma', 'Wi-Fi', 'Open AI', 'VS Code',
          'thank you', 'good night', 'let us', 'wait here', 'play now']

def features(edge):
    words = re.findall('[a-zA-Z]+',edge)
    s = ''.join(words)
    return [s.islower(), len(s)<=3, not re.search('[aeiou]',s.lower()),
            len(words)>1, '-' in edge, sum(c.isupper() for c in s)>=2,
            s[:1].isupper() and s[1:].islower(), len(s)>=7,
            len(words)>1 and words[0][0].isupper() and words[-1].islower(),
            bool(re.match('(?:choose|press|select|click|open|cancel|close|start|search|settings)[a-z]+$',s.lower())),
            bool(re.search(r'[_|=~<>]',edge)), not s]

def verified(path):
    samples = set()
    for raw, truth in json.loads(Path(path).read_text()):
        if not truth or truth not in raw:
            raise ValueError('Check frame alignment')
        left, _, right = raw.partition(truth)
        for edge in (left,right):
            if edge.strip():
                samples.add((edge,1))
        for token in re.findall('[a-zA-Z]+',truth):
            samples.add((token,0))
    return sorted(samples)

def fit(data):
    rows = [(x,1) for x in noise] + [(x,0) for x in speech] + data
    x = np.array([features(s) for s,_ in rows],dtype=float)
    y = [label for _,label in rows]
    model = LogisticRegression(C=2, max_iter=500)
    model.fit(x,y,sample_weight=[1]*(len(rows)-len(data))+[4]*len(data))
    return np.rint(np.r_[model.intercept_,model.coef_[0]]*100).astype(int)

data = verified(sys.argv[1])
w = fit(data)
print('verified edge labels:',len(data),'synthetic:',len(noise)+len(speech))
print('synthetic only:',fit([]),'with real:',w)
for s,y in data:
    print(y, w[0]+features(s)@w[1:], 'held out:', (np.array([1]+features(s))@fit([v for v in data if v[0]!=s])))
Path('lib/plugin/pl_player/utils/caption_edge_weights.dart').write_text(
    '// Generated with tool/train_caption_edges.py. Logits scaled by 100.\n'
    'const edgeWeights = <int>[\n'+''.join(f'  {v},\n' for v in w)+'];\n')
