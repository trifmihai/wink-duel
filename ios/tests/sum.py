"""Adds up the results of scenes.c. Usage: sum.py before=file after=file"""
import sys
def pct(v, p): v = sorted(v); return v[min(len(v) - 1, int(len(v) * p))] if v else 0
rows = {}
for a in sys.argv[1:]:
    name, f = a.split('=', 1); S = [[float(x) for x in l.split()[1:]] for l in open(f) if l.startswith('S ')]
    # id frames wrongFrames red sure white first shown shots landed other tries falseHits players light mirror blinkers panes, then every appearance
    fr = sum(s[1] for s in S); see = [s for s in S if s[6] >= 0]; a_ = [x for s in S for x in s[18:]]; sh = sum(s[8] for s in S); tr = sum(s[11] for s in S)
    r = rows.setdefault(name, {}); r['scenes'] = len(S)
    r['scenes with a wrong circle, red or white'] = sum(s[2] > 0 for s in S); r['scenes with a wrong red circle'] = sum(s[3] > 0 for s in S); r['scenes with a wrong proven circle'] = sum(s[4] > 0 for s in S)
    r['pictures with a wrong circle'] = '%.2f%%' % (100 * sum(s[2] for s in S) / fr)
    r['first circle within 0.25 s, of scenes'] = '%.1f%%' % (100 * sum(s[6] <= 250 for s in see) / max(1, len(see))); r['first circle: middle, 95%'] = '%.0f, %.0f ms' % (pct([s[6] for s in see], .5), pct([s[6] for s in see], .95)); r['every appearance: middle, 95%'] = '%.0f, %.0f ms' % (pct(a_, .5), pct(a_, .95))
    r['opponent never found, scenes'] = sum(s[6] >= 9999 for s in see); r['circle on while in view'] = '%.1f%%' % (100 * sum(s[7] for s in see) / max(1, len(see)))
    A = [[int(x) for x in l.split()[1:]] for l in open(f) if l.startswith('A ')]
    r['scenes with one far from any opponent'] = sum(a[1] > 0 for a in A)
    r['aimed at a circle that showed: landed'] = '%.1f%% of %d' % (100 * sum(a[3] for a in A) / max(1, sum(a[2] for a in A)), sum(a[2] for a in A))
    r['aimed shots landed'] = '%.1f%% of %d' % (100 * sum(s[9] for s in S) / max(1, sh), sh); r['shots beside that counted'] = '%.1f%% of %d' % (100 * sum(s[12] for s in S) / max(1, tr), tr); r['hits on the wrong player'] = int(sum(s[10] for s in S))
names = list(rows); print('%-42s' % '' + ''.join('%18s' % n for n in names))
for k in rows[names[0]]: print('%-42s' % k + ''.join('%18s' % rows[n].get(k, '') for n in names))
