# Sums up the lines of lit.c by kind of room. lit.py name=file ...
import sys
KIND = ['lit room', 'window behind', 'lamps in view', 'outside, day', 'dark room']
WHY = ['found, not matched', 'merged into a big one', 'white behind it', 'too dim', 'not found']
print(f"{'':30s} {'circle there':>12s} {'half in':>8s} {'95 of 100':>10s} {'in .35 s':>9s} {'wrong':>7s} {'proven':>7s} {'player':>7s} {'aimed landed':>13s} {'beside':>7s}  why circles were missing")
for a in sys.argv[1:]:
    name, f = a.rsplit('=', 1); rows = [list(map(float, l.split()[1:])) for l in open(f) if l.startswith('L ')]
    for k in [None, 0, 1, 2, 3, 4]:
        r = [x for x in rows if (x[1] == k if k is not None else x[1] < 4)]
        if not r: continue
        s = lambda i: sum(x[i] for x in r); q = sorted(v for x in r for v in x[26 - 1:]) or [0]; P = lambda p: q[min(len(q) - 1, int(len(q) * p))]; w = [s(16 + i) for i in range(5)]; t = max(1, sum(w))
        print(f"{name + ' ' + (KIND[k] if k is not None else 'ALL LIT'):30s} {100 * s(5) / max(1, s(4)):11.1f}% {P(.5):8.0f} {P(.95):10.0f} {100 * sum(v <= 350 for v in q) / len(q):8.1f}% {100 * s(6) / s(3):6.2f}% {100 * s(7) / s(3):6.2f}% {100 * s(8) / s(3):6.3f}% {100 * s(11) / max(1, s(10)):8.1f}%/{s(10):4.0f} {100 * s(14) / max(1, s(13)):6.1f}%  " + ', '.join(f'{WHY[i]} {100 * w[i] / t:.0f}%' for i in range(5) if w[i] / t > .03))
