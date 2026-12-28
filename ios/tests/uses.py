"""Two logs of one match with the Lab's new moves on: do both phones tell the same story, and does every hit follow from the rules?
Usage: python3 uses.py log-a.txt log-b.txt"""
import json, sys

heads = [json.loads(open(p, encoding='utf-8').readline()) for p in sys.argv[1:3]]
mine, bad, pairs, ends = {h['slot']: h for h in heads}, [], 0, {}
if len(mine) != 2: sys.exit('FAIL both logs are from the same phone')
for me, h in mine.items():
    other = mine[next(s for s in mine if s != me)]
    for u in h['uses']:
        if u['what'] == 'shot heard':
            m, s = u.get('metres'), u['step']
            if (m is None) != (s == 0) or m is not None and not {1: m < 3.5, 2: 2.5 < m < 7.5, 3: m > 6.5}[s]: bad.append(f"a shot from {m} metres sounded like step {s}")
            continue
        if u['by'] == me:          # thrown here: the other phone has to know of it, unless the match ended first
            if u['long'] > 3000 and not any(v['what'] == u['what'] and v['by'] == me and abs(v['at'] - u['at']) < 300 for v in other['uses']): bad.append(f"player {me}'s {u['what']} is missing in the other log")
            continue
        ends[u['what'] + ': ' + (u['end'] or 'cut off')] = ends.get(u['what'] + ': ' + (u['end'] or 'cut off'), 0) + 1
        if u['what'] != 'copycat': continue
        t = [v for v in other['uses'] if v['what'] == 'copycat' and v['by'] == u['by'] and abs(v['at'] - u['at']) < 60]
        if u['end'] in ('put out', 'heard too late', ''): continue
        if len(t) != 1: bad.append(f"a Copycat of player {u['by']} has {len(t)} matching notes"); continue
        if u['end'] not in ('white', 'life', 'bullets', 'other way'): continue
        pairs += 1
        if t[0]['mine'] != u['theirs']: bad.append('the phones disagree about how it was held')
        want = ('other way',) if u['mine'] != u['theirs'] else ('white',) if u['mine'] == 1 else ('life', 'bullets')
        if u['end'] not in want: bad.append(f"held {u['mine']} against {u['theirs']}, and the end was {u['end']}")
for b in bad: print('FAIL', b)
print(f'CHECK {pairs} Copycats were decided, the same in both logs. ' + ', '.join(f'{n} x {e}' for e, n in sorted(ends.items())))
if not pairs: print('NOTE too few to say anything: the players were out or safe each time. The story on one phone checks every case')
sys.exit(1 if bad else 0)
