// Three and four players: may a shot at one player ever count for another? Seven kinds of rooms, each with wrong clocks, wrongly known flash delays and lost pictures.
// Tapped the way Game.swift does it: half the distance between two circles at most, first the circles, then the reflections, unproven ones wait, and a circle gone in the last 0.3 s waits too.
// Wrong here is strict: the dot is on somebody's lamp (40 points), and the hit counts for someone whose own lamp is further away.
// cc -O3 -DHAS_ONLY -I../WinkDuel/Core -o /tmp/whose whose.c ../WinkDuel/Core/beacon.c -lm. Usage: whose <first> <last> [kind]. RULE=0 Game.swift of Build 24, 1 the rule of the first round, 2 (default) also: nobody else's light may be nearer to the dot. PLAYERS=3 or 4. WHY=1
#define main scenes_main
#include "scenes.c"
#undef main
enum { KINDS = 7, MAXW = 400 };
static const char *NAME[KINDS] = {"C close, large circles", "A mirrors and panes, turning", "A blinking lamps, turning", "B from light into the dark", "B knocked out and up again", "D swapping and crossing", "everything at once"};
typedef struct { int seen, on, proven, taps, hit, bad, now, inv, late, beside, besideHit, badCircle, close, scenes, badScenes; } Sum;
static Sum sums[KINDS]; static long why_[12];
typedef struct { double born, t, x, y; int who, aim, bad, p; double d[3]; } Wait;
static void aim3(const double *m, double x, double y, double *d) { double a = (x - W * .5) / 1000, c = -(y - H * .5) / 1000, l = 0; for (int i = 0; i < 3; i++) d[i] = m[6 + i] + m[i] * a + m[3 + i] * c, l += d[i] * d[i]; l = sqrt(l); for (int i = 0; i < 3; i++) d[i] /= l; }
static double apart(const double *a, const double *b) { return acos(fmin(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2])) * 57.3; }
#ifndef HAS_ONLY
#define bc_only(b, t, x, y, o, u, v, s) 1
#endif
static void one(int id, int kind, Sum *S) {
  static int rule = -1; if (rule < 0) rule = getenv("RULE") ? atoi(getenv("RULE")) : 2; int bad0 = S->bad;
  seed = 5200003ULL + id * 15485863ULL + kind * 32452843ULL; for (int i = 0; i < 8; i++) R(); backGain = -1;
  int all = kind == 6, n = getenv("PLAYERS") ? atoi(getenv("PLAYERS")) : R() < .5 ? 3 : 4; const double F = 1000, SECS = 8000;
#define ANY(k, pr) (kind == (k) || (all && R() < (pr)))
  int close = ANY(0, .4), glass = ANY(1, .5), blink = ANY(2, .4), dusk = ANY(3, .3), out = ANY(4, .4), swap = ANY(5, .4), turn = glass || blink || R() < .3, rough = R() < .5, known = R() < .85, badnet = R() < .2, measured = R() < .85;
  double ambient = dusk ? rnd(.15, .5) : lrnd(.01, .4), metres = close ? rnd(.7, 2.5) : lrnd(1, 6), lagOff = rnd(3, 30), lagOn = rnd(8, 65), jit = rnd(2, 8), fps = R() < .08 ? 30 : 60, shake = lrnd(.1, .8), ph = rnd(0, 6), start = rnd(-1500, -900), poseLate = rough ? rnd(-20, 20) : 0, wrongLag = R() < .15 ? 35 : rough ? 14 : 6, stop = 0, dark = rnd(2000, 5000), after = rnd(.02, .15), swing = rnd(12, 32), pace = rnd(1.5, 4.5);
  Beacon *b = bc_new(); bc_reset(b, n); static double real[4][MAXK], cmd[4][MAXK], arrive[4][MAXK]; int told[4][MAXK]; memset(told, 0, sizeof told); int K = (SECS + 1500) / 175 + 6; if (K > MAXK) K = MAXK;
  double off[4], on_[4], clock[4], koA[4][2], koB[4][2]; int goneTold[4][2] = {{0}}; for (int p = 0; p < n; p++) { off[p] = fmax(1, lagOff + rnd(-8, 8)), on_[p] = fmax(1, lagOn + rnd(-10, 10)), clock[p] = p ? rnd(-9, 9) : 0; double a = 1000 + rnd(0, 2500); for (int i = 0; i < 2; i++) { koA[p][i] = out && R() < .75 ? a : 1e9; koB[p][i] = koA[p][i] + 3900; if (R() < .4) koB[p][i] = koA[p][i] + rnd(1200, 3900); a = fmin(1e8, koB[p][i] + rnd(300, 2500)); if (koA[p][i] > 1e8) a = 1e9; } }
#define OUT(p, q) (((q) > koA[p][0] && (q) < koB[p][0]) || ((q) > koA[p][1] && (q) < koB[p][1]))
  for (int p = 0; p < n; p++) for (int k = 0; k < K; k++) { cmd[p][k] = bc_due(p, start, k) + rnd(0, 6) - (known ? k & 1 ? on_[p] : off[p] : 0); double lag = (k & 1 ? on_[p] : off[p]) + gauss() * jit * .6;
    for (int i = 0; i < 2; i++) if (cmd[p][k] > koA[p][i] && cmd[p][k] < koB[p][i]) { if (k & 1 ? k + 1 >= K || bc_due(p, start, k + 1) > koB[p][i] : 0) cmd[p][k] = koB[p][i]; else cmd[p][k] = -1e9; }          // out: no flash. Up again: it lights at that moment
    real[p][k] = cmd[p][k] < -1e8 ? -1e9 : cmd[p][k] + lag; double net = badnet ? rnd(20, 160) : rnd(6, 40); while (R() < (badnet ? .2 : .02)) net += 50; arrive[p][k] = cmd[p][k] < -1e8 ? 1e12 : p ? cmd[p][k] + net : cmd[p][k]; }
  if (known) for (int p = 1; p < n; p++) bc_prior(b, p, fmax(1, off[p] + rnd(-wrongLag, wrongLag)), fmax(1, on_[p] + rnd(-wrongLag, wrongLag)));
  bc_mine(b, 0); if (known) bc_prior(b, 0, off[0], on_[0]);
  double az0[4], el0[4], far[4], w1[4], w2[4], amp[4], sp = rnd(.7, 1.6), gap = close ? rnd(3, 12) : rnd(5, 14), sw = rnd(700, 2200), quick = rnd(120, 600);
  for (int p = 1; p < n; p++) az0[p] = (p - n / 2.0) * gap + rnd(-1.5, 1.5), el0[p] = rnd(-3, 3), far[p] = metres * rnd(.75, 1.3), w1[p] = rnd(.5, 2.2), w2[p] = rnd(0, 6), amp[p] = close || swap ? rnd(1, gap) : rnd(.3, 3);
  struct { double az, el, m, r; int of, soft; } G[8]; int gs = glass ? 2 + (int)(R() * 6) : 0; for (int i = 0; i < gs; i++) { G[i].az = rnd(-28, 28); G[i].el = rnd(-6, 6); G[i].m = lrnd(.1, .9); G[i].r = rnd(.5, 1); G[i].of = R() < .35 ? 0 : 1 + (int)(R() * (n - 1)); G[i].soft = R() < .4; }      // a pane shows one player's flash; when that player moves, the image moves a little too
  struct { double az, el, P, f, duty, r, L; } B[6]; int bs = blink ? 1 + (int)(R() * 4) : 0; for (int i = 0; i < bs; i++) { double h = R(); B[i].P = 350 * rnd(.93, 1.07) * (h < .7 ? 1 : h < .85 ? .5 : 2); B[i].az = R() < .5 ? az0[1 + (int)(R() * (n - 1))] + rnd(-6, 6) : rnd(-28, 28); B[i].el = rnd(-6, 6); B[i].f = R(); B[i].duty = rnd(.3, .7); B[i].r = rnd(3, 9); B[i].L = lrnd(.8, 8); }
  struct { double az, el, r, L; } Z[6]; int zs = (int)(R() * 5); for (int i = 0; i < zs; i++) { Z[i].az = rnd(-35, 35); Z[i].el = rnd(-14, 14); Z[i].r = lrnd(2, 12); Z[i].L = lrnd(1, 10); }
  double t = rnd(0, 16), pose = -200, gy = 0, gain = 1, goal = 1, k_[4] = {1, 1, 1, 1}, kt[4] = {-1e9, -1e9, -1e9, -1e9}; Wait w[MAXW]; int waits = 0; struct { BCTarget T; double r, t; } fade[64]; int fades = 0;
  while (t < SECS) {
    t += 1000 / fps; if (t > stop && R() < (rough ? .006 : .0005)) stop = t + rnd(60, 400); double T_ = t / 1000; if (t < stop || (rough && R() < .02)) continue;
    double amb = ambient * (dusk && t > dark ? after : 1); int lamps = !(dusk && t > dark);
#define YAW3(q) ((turn ? swing * sin((q) / 1000 * pace + ph) : 4 * sin((q) / 1000 * 1.1 * sp + ph)) + (dusk && (q) > dark - 500 ? 25 * (1 - exp(-((q) - dark + 500) / 400)) : 0) + shake * (sin((q) / 160 + ph) + .5 * sin((q) / 61)))
#define PIT3(q) (2 * sin((q) / 1000 * 1.3 + ph) + shake * (cos((q) / 190 + ph) + .4 * sin((q) / 47)))
    double m[9]; for (; pose <= t + 4; pose += 10) { gy += gauss() * .01; look(YAW3(pose + poseLate) + gauss() * .05 + gy, PIT3(pose + poseLate) + gauss() * .05, m); bc_pose(b, pose, m); }
    look(YAW3(t), PIT3(t), m); double sx = (YAW3(t + 1) - YAW3(t - 1)) * .5 * 8 * gain * F / 57.3, sy = (PIT3(t + 1) - PIT3(t - 1)) * .5 * 8 * gain * F / 57.3; gain += (goal - gain) * .1;
    double bg = amb * gain; if (fabs(bg - backGain) > .01 * ambient) { backGain = bg; for (int i = 0; i < W * H + 4096; i++) back[i] = tone(bg * room[i] * (1 + .3 * (((i * 2654435761u) >> 24) / 255. - .5))); }
    memcpy(px, back + (int)(R() * 4096), W * H);
    double a[4], e[4], x[4], y[4]; int vis[4] = {0}, lit[4];
    for (int p = 0; p < n; p++) { lit[p] = SHINES(p); if (OUT(p, t - off[p])) lit[p] = 0; }
    for (int p = 1; p < n; p++) { a[p] = az0[p] + amp[p] * sin(T_ * w1[p] * sp + w2[p]); e[p] = el0[p] + .6 * sin(T_ * w2[p] * .3); vis[p] = 1; }
    if (swap) { double c = (az0[1] + az0[2]) / 2, u = fmod(t, sw) / quick, v = u > 1 ? 1 : u * u * (3 - 2 * u); if ((long)(t / sw) & 1) v = 1 - v; a[1] = c - gap / 2 + gap * v; a[2] = c + gap / 2 - gap * v; }
    for (int p = 1; p < n; p++) for (int q = 1; q < n; q++) if (q != p && far[q] < far[p] && fabs(a[p] - a[q]) < 9 / far[q] * .25 && fabs(e[p] - e[q]) < 4) vis[p] = 0;          // somebody nearer stands in front
    for (int p = 1; p < n; p++) if (getenv("NOBLOCK")) vis[p] = 1;
    double X, Y; for (int i = 0; i < zs && lamps; i++) { PUT(Z[i].az, Z[i].el, X, Y); spot(X, Y, Z[i].r, 4, Z[i].L * gain, sx, sy); }
    for (int i = 0; i < bs; i++) if (fmod(t / B[i].P + B[i].f, 1) < B[i].duty) { PUT(B[i].az, B[i].el, X, Y); spot(X, Y, B[i].r, 5, B[i].L * gain, sx, sy); }
#define RAD3(p) (13 / far[p] * sqrt(BC_LEVEL / .35))
#define LUM(p) (fmin(60, 200 / far[p]) * BC_LEVEL / .35 * gain)
    for (int i = 0; i < gs; i++) if (lit[G[i].of]) { int p = G[i].of; PUT(G[i].az + (p ? .3 * (a[p] - az0[p]) : 0), G[i].el, X, Y); if (X < -300 || X > W + 300) continue; if (G[i].soft) sheen(X, Y, 14 + fabs(sx) / 2, 40 + fabs(sy) / 2, 2.5 * G[i].m * gain * 2); else spot(X, Y, (p ? RAD3(p) : 8) * G[i].r, 6, (p ? LUM(p) : 40 * gain) * G[i].m, sx, sy); }
    for (int p = 1; p < n; p++) { PUT(a[p], e[p], x[p], y[p]); if (lit[p] && vis[p]) spot(x[p], y[p], RAD3(p), fmax(1.5, 16 / far[p]), LUM(p), sx, sy); }
    double now = t + rnd(18, 32); for (int p = 0; p < n; p++) { for (int i = 0; i < 2; i++) if (!goneTold[p][i] && now > koA[p][i] + 40) { goneTold[p][i] = 1; if (p) bc_gone(b, p); }
      for (int k = 0; k < K; k++) if (!told[p][k] && arrive[p][k] <= now) { told[p][k] = 1; if (OUT(p, now - 40) && cmd[p][k] < now - 100) continue; bc_edge(b, p, k, cmd[p][k] + clock[p], k & 1); for (int q = k + 1; q < K && q <= k + 5; q++) { double due = bc_due(p, start, q) + 3 - (known ? q & 1 ? on_[p] : off[p] : 0); bc_plan(b, p, q, due + clock[p], q & 1); } } }
    BCLight L[BC_LIGHTS]; int q = bc_find(px, W, H, W, L); q = bc_check(b, t, L, q, W, H, F); bc_frame(b, t, L, q, W, H, F); goal = bc_glare(b, px, W, H, W);
    BCTarget T[2 * BC_LIGHTS]; int z = bc_targets(b, t, T); for (int i = 0; i < z; i++) { int o = T[i].twin ? T[i].twin - 1 : T[i].who; if (o >= 0 && OUT(o, now - 40)) T[i--] = T[--z]; } if (t < 1000) continue;      // the game shows no circle on someone who is out
#define WHO(i) (T[i].twin ? T[i].twin - 1 : T[i].who)
#define ROUND 40.3
    double rad[2 * BC_LIGHTS]; for (int i = 0; i < z; i++) if (T[i].who >= 0 && !T[i].twin) { int o = T[i].who; double want = T[i].state == 2 && !T[i].crowd && rule < 2 ? bc_grow(measured ? far[o] * (1 + .05 * sin(T_ + o)) : 0, T[i].r) : 1, dt = 16, k = 1; if (t - kt[o] < 1500) k = k_[o], dt = fmax(0, fmin(200, t - kt[o])); k_[o] = k + (want - k) * (1 - exp(-dt / (want > k ? 90 : 180))); kt[o] = t; }
    for (int i = 0; i < z; i++) rad[i] = ROUND * (T[i].who >= 0 && !T[i].twin ? k_[T[i].who] : 1); for (int i = 0; i < z; i++) for (int j = 0; j < z; j++) if (i != j && T[i].who != T[j].who && T[j].who >= 0) { double most = fmax(ROUND, hypot(T[i].x - T[j].x, T[i].y - T[j].y) / 2); if (rad[i] > most) rad[i] = most; }
    for (int i = fades - 1; i >= 0; i--) if (t - fade[i].t > 300) fade[i] = fade[--fades];
#define SEEN(p) (vis[p] && !OUT(p, t) && IN(x[p], y[p]))
    for (int p = 1; p < n; p++) if (SEEN(p)) { S->seen++; int g = 0; for (int i = 0; i < z; i++) if (!T[i].twin && T[i].who == p && hypot(T[i].x - x[p], T[i].y - y[p]) < 64) g = T[i].state; S->on += g > 0; S->proven += g > 1; }
    // Is a hit for o wrong with the dot here? Somebody else's lamp is under the dot, and theirs is further away.
#define FARTHER(o, X, Y, qd) (hypot((X) - x[o], (Y) - y[o]) > fmax(40, (qd) + 10))
    for (int i = 0; i < z; i++) if (T[i].state == 2 && T[i].who > 0) for (int p = 1; p < n; p++) if (p != T[i].who && SEEN(p)) { double d = hypot(T[i].x - x[p], T[i].y - y[p]); if (d < 32 && FARTHER(T[i].who, T[i].x, T[i].y, d)) { S->badCircle++; break; } }
    for (int i = 0; i < waits; i++) { int j = -1; for (int k = 0; k < z && j < 0; k++) if (WHO(k) >= 0 && T[k].born == w[i].born) j = k; if (j < 0) for (int k = 0; k < z && j < 0; k++) if (w[i].who >= 0 && WHO(k) == w[i].who && t - w[i].t < (rule ? 600 : 700)) j = k;
      if (j >= 0 && T[j].state == 2) { int p = WHO(j), ok = !(w[i].who >= 0 && w[i].who != p) && !(rule > 1 && w[i].who < 0); double d[3]; aim3(m, T[j].x, T[j].y, d); if (ok && rule && apart(d, w[i].d) >= rad[j] / 1000 * 57.3 + 1) ok = 0, why_[4] += w[i].aim;
        if (ok && rule > 1) { double dx = w[i].d[0], dy = w[i].d[1], dz = w[i].d[2], c = dx * m[6] + dy * m[7] + dz * m[8], X2 = W * .5 + 1000 * (dx * m[0] + dy * m[1] + dz * m[2]) / c, Y2 = H * .5 - 1000 * (dx * m[3] + dy * m[4] + dz * m[5]) / c; if (c < .3 || !bc_only(b, t, X2, Y2, p, T[j].x, T[j].y, w[i].t)) ok = 0, why_[5] += w[i].aim; }
        if (ok) { if (w[i].aim) S->hit++; else S->besideHit++; if (w[i].bad >> p & 1) { S->bad++; S->late++; if (getenv("WHY")) printf("   scene %d kind %d n%d %.0f ms  WAITED %.0f ms: dot at %.0f,%.0f on %d, counts for %d (circle said %d)\n", id, kind, n, t, t - w[i].t, w[i].x, w[i].y, w[i].p, p, w[i].who); } } w[i--] = w[--waits]; continue; }
      if (t - w[i].t > (rule ? getenv("GT") ? atof(getenv("GT")) : rule > 1 ? 450 : 600 : 1300)) why_[w[i].who < 0 ? 7 : 6] += w[i].aim, w[i--] = w[--waits]; }
    if (R() < .2) for (int p = 1; p <= n; p++) { double X, Y; int aim = p < n; if (aim) { if (!SEEN(p)) continue; double s = R() < .3 ? 2 : 12; X = x[p] + gauss() * s; Y = y[p] + gauss() * s; S->taps++; } else { int o = 1 + (int)(R() * (n - 1)); double g = rnd(0, 6.283), d = rnd(30, 200); X = x[o] + cos(g) * d; Y = y[o] + sin(g) * d; if (!IN(X, Y)) continue; S->beside++; }
      int bad = 0, on = 0; for (int o = 1; o < n; o++) for (int v = 1; v < n; v++) if (v != o && SEEN(v)) { double d = hypot(X - x[v], Y - y[v]); if (d < 40 && FARTHER(o, X, Y, d)) bad |= 1 << o, on = v; }
      int best = -1, faint = 0; BCTarget Q = {0}; double bd = 1e9; for (int pass = 0; pass < 2 && best < 0; pass++) for (int i = 0; i < z; i++) { if (WHO(i) < 0 || (T[i].twin > 0) != pass) continue; double d = hypot(T[i].x - X, T[i].y - Y); if (d < rad[i] && d < bd) bd = d, best = i; }
      int who = -1; double born = 0; if (best >= 0) Q = T[best];
      if (best >= 0) { int o = WHO(best), only = rule < 2 || bc_only(b, t, X, Y, Q.state < 2 ? o | 8 : o, Q.x, Q.y, t); if (!only) { S->close++; why_[Q.state] += aim; continue; } if (Q.state == 2) { if (aim) S->hit++; else S->besideHit++; if (bad >> o & 1) { S->bad++; if (Q.twin) S->inv++; else S->now++; if (getenv("WHY")) printf("   scene %d kind %d n%d %.0f ms  %s: dot at %.0f,%.0f on %d, counts for %d at %.0f,%.0f vis %d, circle %.0f,%.0f r%.0f\n", id, kind, n, t, Q.twin ? "INVISIBLE" : "CIRCLE", X, Y, on, o, x[o], y[o], vis[o], Q.x, Q.y, rad[best]); } continue; } if (Q.crowd) { why_[3] += aim; continue; } who = o; born = Q.born; }
      else { int near = -1; double nd = ROUND; for (int i = 0; i < z; i++) if (WHO(i) < 0) { double d = hypot(T[i].x - X, T[i].y - Y); if (d < nd) nd = d, near = i; } if (near >= 0) { if (T[near].crowd) continue; who = T[near].hint; born = T[near].born; } else { for (int i = 0; i < fades && !faint; i++) if (rule && !fade[i].T.crowd && hypot(fade[i].T.x - X, fade[i].T.y - Y) < fade[i].r) faint = 1, who = WHO(0) >= 0 ? fade[i].T.who : fade[i].T.who, born = fade[i].T.born; if (!faint) { why_[0] += aim; continue; } } }
      if (waits < MAXW) { w[waits] = (Wait){born, t, X, Y, who, aim, bad, on}; aim3(m, X, Y, w[waits++].d); } }
    for (int i = 0; i < z && fades < 64; i++) if (T[i].who >= 0 && !T[i].twin) fade[fades].T = T[i], fade[fades].r = rad[i], fade[fades++].t = t;
  }
  bc_free(b); S->scenes++; S->badScenes += S->bad > bad0;
}
int main(int argc, char **argv) {
  px = malloc(W * H); back = malloc(W * H + 4096); room = malloc((W * H + 4096) * sizeof *room); for (int i = 0; i < 4096; i++) curve[i] = 255 * pow(i / 4095., 1 / 2.2); for (int i = 0; i < W * H + 4096; i++) room[i] = 1 + .25 * sin(i / 90.) + .25 * sin(i / (W * 170.));
  int a = argc > 1 ? atoi(argv[1]) : 0, z = argc > 2 ? atoi(argv[2]) : 11, only = argc > 3 ? atoi(argv[3]) : -1, fail = 0; (void)up; (void)scene; Sum A = {0};
  for (int k = 0; k <= KINDS; k++) { Sum *S = k < KINDS ? &sums[k] : &A; if (k < KINDS) { if (only >= 0 && k != only) continue; for (int i = a; i <= z; i++) one(i, k, S); for (int j = 0; j < (int)(sizeof *S / 4); j++) ((int *)&A)[j] += ((int *)S)[j]; } fail |= S->bad > 0;
    printf("%s %-29s wrong %4d in %d of %d scenes (circle %d, invisible %d, waited %d) of %d taps + %d beside | circle %.1f%% proven %.1f%% taps that hit %.1f%% too close %d | proven frames on somebody else %d\n", S->bad ? "FAIL" : "PASS", k < KINDS ? NAME[k] : "ALL", S->bad, S->badScenes, S->scenes, S->now, S->inv, S->late, S->taps, S->beside, 100. * S->on / fmax(1, S->seen), 100. * S->proven / fmax(1, S->seen), 100. * S->hit / fmax(1, S->taps), S->close, S->badCircle); fflush(stdout); }
  if (getenv("LOST")) fprintf(stderr, "LOST no circle %ld, too close at a dashed one %ld, at a proven one %ld, crowd %ld, settle: place %ld, close %ld, timeout with a name %ld, without %ld\n", why_[0], why_[1], why_[2], why_[3], why_[4], why_[5], why_[6], why_[7]); return fail;
}
