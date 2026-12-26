# sums up the lines of near: near.py name=file ...
import sys
print(f"{'':22s} {'circle there':>12s} {'half within':>12s} {'95 of 100':>10s} {'99 of 100':>10s} {'in 0.35 s':>10s} {'wrong place':>12s} {'proven, wrong':>14s} {'wrong player':>13s}")
for a in sys.argv[1:]:
    n,f=a.split('=',1); r=[list(map(float,l.split()[1:])) for l in open(f) if l.startswith('N ')]; q=sorted(x for l in r for x in l[9:]); s=lambda i:sum(l[i] for l in r); P=lambda p:q[min(len(q)-1,int(len(q)*p))]
    print(f"{n:22s} {100*s(4)/s(3):11.1f}% {P(.5):9.0f} ms {P(.95):7.0f} ms {P(.99):7.0f} ms {100*sum(x<=350 for x in q)/len(q):9.1f}% {100*s(5)/s(2):11.2f}% {100*s(6)/s(2):13.2f}% {100*s(7)/s(2):12.3f}%   ({len(r)} scenes, {len(q)} meetings)")
