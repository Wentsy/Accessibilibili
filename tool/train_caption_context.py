"""Fit local pairwise preferences. Input: reviewed OCR<TAB>corrected per line.
Print sparse Dart weights only. Keep logs and review files local.
"""
import sys
from pathlib import Path
from sklearn.feature_extraction import DictVectorizer
from sklearn.linear_model import LogisticRegression


def features(line, i):
    return {str(d)+line[i]+line[i+d]: 1 for d in (-2,-1,1,2)
            if 0 <= i+d < len(line) and '\u3400' <= line[i+d] <= '\u9fff'}


def fit(path):
    pairs = set()
    for row in Path(path).read_text(encoding='utf-8-sig').splitlines():
        a,b = (''.join(x.split()) for x in row.split('\t'))
        if len(a) != len(b):
            raise ValueError('Align single glyph substitutions first')
        i, = [j for j in range(len(a)) if a[j] != b[j]]
        pairs.add((a[i], b[i], tuple(sorted(features(a,i))), tuple(sorted(features(b,i)))))
    vec = DictVectorizer()
    data = []
    for _,_,bad,good in sorted(pairs):
        diff = {key:1 for key in good}
        diff.update({key:-1 for key in bad})
        data.extend([diff, {k:-v for k,v in diff.items()}])
    model = LogisticRegression(fit_intercept=False,C=1).fit(vec.fit_transform(data), [1,0]*len(pairs))
    print('const reviewedPairs = {')
    for a,b in sorted({(a,b) for a,b,_,_ in pairs}):
        print("  '%s%s',"% (a,b))
    print('};\nconst contextWeights = {')
    for k,v in zip(vec.get_feature_names_out(),model.coef_[0]):
        if round(v*100):
            print("  '%s': %d,"%(k,round(v*100)))
    print('};')


if __name__ == '__main__':
    fit(sys.argv[1])
