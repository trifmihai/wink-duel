// Draws what an iPhone camera would see at 60 pictures a second, frame by frame, and checks every circle against the truth.
// Build and run: clang -O2 -o /tmp/beacon ios/tests/beacon.c ios/WinkDuel/Core/beacon.c -lm && /tmp/beacon [part of a case name]
#include "../WinkDuel/Core/beacon.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
enum { W = 720, H = 1280, ROOM = 3 };
static unsigned long long seed; static double R(void) { seed = seed * 6364136223846793005ULL + 1442695040888963407ULL; return (seed >> 33) / 2147483648.0; }
static double rnd(double a, double b) { return a + (b - a) * R(); }
static double gauss(void) { return sqrt(-2 * log(R() + 1e-9)) * cos(6.2831853 * R()); }
typedef struct { const char *name; int players; double r, glow, bg, shake; double lagOff, lagOn, jit, stall; double netA, netB, lost; int lamps, buzz, steady; double fps, dropped, clock, gyro; int path, noprior, mirror, down, blinker, walker, wall; double weak; double need, needFirst; } Case;
#define BASE .players = 2, .r = 5, .glow = 6, .bg = 60, .shake = .25, .lagOff = 14, .lagOn = 26, .jit = 5, .netA = 8, .netB = 45, .fps = 60, .gyro = .15, .need = .9, .needFirst = 255
static const Case cases[] = {
  {BASE, .name = "2 players"}, {BASE, .name = "2 players, flash delay not measured", .noprior = 1, .needFirst = 300}, {BASE, .name = "3 players", .players = 3, .need = .85, .needFirst = 450}, {BASE, .name = "4 players", .players = 4, .need = .85, .needFirst = 450},
  {BASE, .name = "far away, tiny light", .r = 1.2, .glow = 1.5}, {BASE, .name = "daylight, bright room", .bg = 170}, {BASE, .name = "very shaky hands", .shake = 1.2},
  {BASE, .name = "1 metre", .r = 42, .glow = 70}, {BASE, .name = "half a metre", .r = 80, .glow = 120}, {BASE, .name = "1 metre, your flash on their shirt", .r = 40, .glow = 60, .wall = 1},
  {BASE, .name = "slow, uneven flash", .lagOff = 30, .lagOn = 70, .jit = 16, .needFirst = 300}, {BASE, .name = "flash sometimes stalls for 0.2 s", .stall = .06, .need = .8, .needFirst = 300}, {BASE, .name = "bad connection", .netA = 20, .netB = 160, .lost = .2, .need = .85, .needFirst = 420}, {BASE, .name = "clock 8 ms wrong", .clock = 8},
  {BASE, .name = "30 pictures a second", .fps = 30, .needFirst = 290}, {BASE, .name = "10% of pictures lost", .dropped = .1, .need = .85, .needFirst = 280},
  {BASE, .name = "3 steady lamps", .lamps = 3}, {BASE, .name = "6 lamps, shaky", .lamps = 6, .shake = .6}, {BASE, .name = "buzzing lamps", .lamps = 3, .buzz = 1, .need = .85, .needFirst = 280}, {BASE, .name = "a lamp blinking like a flash", .lamps = 1, .blinker = 1, .need = .85, .needFirst = 600},
  {BASE, .name = "fast swings", .path = 1, .need = .85}, {BASE, .name = "fast swings, lamps", .path = 1, .lamps = 4, .need = .8, .needFirst = 260}, {BASE, .name = "turning away and back", .path = 2, .need = .8}, {BASE, .name = "turning away, lamps", .path = 2, .lamps = 4, .need = .75, .needFirst = 260},
  {BASE, .name = "opponent runs sideways", .path = 3, .need = .85}, {BASE, .name = "3 players crossing", .path = 4, .players = 3, .need = .8, .needFirst = 500}, {BASE, .name = "someone walks between", .walker = 1, .need = .7, .needFirst = 450}, {BASE, .name = "mirror beside them", .mirror = 1, .need = .85}, {BASE, .name = "they get back up", .down = 1, .need = .85}, {BASE, .name = "they get up, flash slow to start", .down = 150, .noprior = 1, .need = .75, .needFirst = 450}, {BASE, .name = "flash without any delay", .lagOff = 0, .lagOn = 0, .jit = 2, .noprior = 1, .needFirst = 290},
  {BASE, .name = "no opponent, only lamps", .players = 1, .lamps = 5, .shake = .8, .need = 0, .needFirst = 1e9}, {BASE, .name = "no opponent, blinking lamps", .players = 1, .lamps = 4, .buzz = 1, .blinker = 1, .shake = .8, .need = 0, .needFirst = 1e9},
  {BASE, .name = "weak flash on a bright wall", .bg = 185, .r = 14, .weak = 206, .need = .8, .needFirst = 1200}
};
static uint8_t *px, *back;
static void spot(double x, double y, double r, double g, double top) { double m = r + g; for (int j = fmax(0, y - m); j < H && j <= y + m; j++) for (int i = fmax(0, x - m); i < W && i <= x + m; i++) { double d = hypot(i - x, j - y), v = d < r ? top : top * (1 - (d - r) / g); if (v > px[j * W + i]) px[j * W + i] = v; } }
static void look(double yaw, double pitch, double *m) { double a = yaw / 57.29578, p = pitch / 57.29578; m[0] = cos(a); m[1] = sin(a); m[2] = 0; m[3] = -sin(p) * -sin(a); m[4] = -sin(p) * cos(a); m[5] = cos(p); m[6] = -sin(a) * cos(p); m[7] = cos(a) * cos(p); m[8] = sin(p); }
typedef struct { double shown, seen, wrong, wrongSure, frames, first[4000]; int firsts; double react[4000]; int reacts; int busiest; } Score;
static int up(const void *a, const void *b) { double x = *(double *)a - *(double *)b; return x < 0 ? -1 : x > 0; }
static double pct(double *v, int n, double p) { if (!n) return 0; qsort(v, n, 8, up); return v[(int)fmin(n - 1, n * p)]; }
// One phone filming `players - 1` opponents for `secs` seconds.
static void run(const Case *c, double secs, Score *S) {
  const double F = 1000; Beacon *b = bc_new(); int ghost = c->players == 1; int n = ghost ? 2 : c->players; bc_reset(b, n);
  static int ahead = -1; if (ahead < 0) ahead = !getenv("AHEAD") || atoi(getenv("AHEAD"));      // as the app does: every message also says when the next five changes should be. AHEAD=0: without
  enum { MAXK = 400 }; static double real[4][MAXK], cmd[4][MAXK], arrive[4][MAXK]; int K = secs * 1000 / BC_HALF + 12; if (K > MAXK) K = MAXK;
  double start = rnd(-1500, -900);      // the flashes were already going
  for (int p = 1; p < n; p++) { double late = 0; for (int k = 0; k < K; k++) {
    double due = bc_due(p, start, k); cmd[p][k] = due + rnd(0, 6); if (c->stall && R() < c->stall) late = rnd(80, 200); else late = 0; if (k && cmd[p][k] + late < cmd[p][k - 1] + 40) cmd[p][k] = cmd[p][k - 1] + 40; cmd[p][k] += late;      // the phone reports the moment the switch really finished
    real[p][k] = cmd[p][k] + (k & 1 ? c->lagOn : c->lagOff) + gauss() * c->jit * .6; double net = rnd(c->netA, c->netB); while (R() < c->lost) net += 50; arrive[p][k] = cmd[p][k] + net; } }
  // Player 1 is out from 2 to 4.5 s: dark, no news. Then their flash lights up, which is announced too, and carries on at their usual moments.
  double downA = 2000, downB = 4500, litAt = 1e12; if (c->down) { int q = 0; while (q < K && (q % 2 || cmd[1][q] < downB + 60)) q++; for (int k = 0; k < q; k++) if (cmd[1][k] >= downA) arrive[1][k] = 1e12; q--; cmd[1][q] = downB; litAt = real[1][q] = fmin(downB + c->lagOn + c->down, real[1][q + 1] - 5); arrive[1][q] = downB + rnd(c->netA, c->netB); } int wiped = 0;
  if (!c->noprior) for (int p = 1; p < n; p++) bc_prior(b, p, fmax(1, c->lagOff + rnd(-6, 6)), fmax(1, c->lagOn + rnd(-6, 6)));
  double az[4], el[4]; for (int p = 1; p < n; p++) az[p] = (p - n / 2.0) * 9, el[p] = rnd(-2, 2);
  double la[8], le[8], lr[8]; for (int i = 0; i < c->lamps; i++) { la[i] = rnd(-30, 30); le[i] = rnd(4, 26) * (R() < .3 ? -1 : 1); lr[i] = rnd(2, 12); }
  double ph = rnd(0, 6), t = rnd(0, 16), pose = -200, dead = rnd(-1, 1), since[4] = {0}, vis[4]; for (int p = 0; p < 4; p++) vis[p] = -1; int told[4][MAXK]; memset(told, 0, sizeof told); double gy = 0;
  while (t < secs * 1000) {
    t += 1000 / c->fps; if (R() < c->dropped) continue;
#define YAW(q) (c->path == 1 ? 26 * sin((q) / 1000 * 5.2 + ph) : c->path == 2 ? 62 * pow(sin((q) / 1000 * 1.1 + ph), 2) : 0) + c->shake * (sin((q) / 160 + ph) + .5 * sin((q) / 61))
#define PIT(q) c->shake * (cos((q) / 190 + ph) + .4 * sin((q) / 47))
    double m[9]; for (; pose <= t + 4; pose += 10) { gy += gauss() * .01; look(YAW(pose) + gauss() * c->gyro * .3 + gy, PIT(pose) + gauss() * c->gyro * .3, m); bc_pose(b, pose, m); }
    look(YAW(t), PIT(t), m); double speed = fabs((YAW(t + 1)) - (YAW(t - 1))) * 500;       // degrees a second
    memcpy(px, back + (int)(R() * 4096), W * H);
    double tx[4], ty[4]; int see[4] = {0}, hide = 0;
#define PUT(A, E, X, Y) { double a_ = (A) / 57.29578, e_ = (E) / 57.29578, d[3] = {-sin(a_) * cos(e_), cos(a_) * cos(e_), sin(e_)}; double z = d[0] * m[6] + d[1] * m[7] + d[2] * m[8]; X = z < .1 ? -9999 : W * .5 + F * (d[0] * m[0] + d[1] * m[1] + d[2] * m[2]) / z; Y = z < .1 ? -9999 : H * .5 - F * (d[0] * m[3] + d[1] * m[4] + d[2] * m[5]) / z; }
    if (c->wall && fmod(t - start + 7000, 350) > 175) { double x, y; PUT(az[1], el[1], x, y); for (int j = fmax(0, y - 260); j < H && j < y + 330; j++) for (int i = fmax(0, x - 170); i < W && i < x + 170; i++) { double v = 238 - hypot(i - x, j - y) * .1; if (v > px[j * W + i]) px[j * W + i] = v; } }
    double dim = 1 / (1 + speed * .012 / fmax(1, c->r)); if (dim < .8) dim = .8;       // smeared by the swing
    for (int i = 0; i < c->lamps; i++) { double x, y, v = 255; PUT(la[i], le[i], x, y); if (c->buzz) v = 150 + 105 * (.5 + .5 * sin(t * .6283 * 1.013 + i)); if (c->blinker && !i && fmod(t, 430) < 200) continue; spot(x, y, lr[i], 3, v); }
    for (int p = 1; p < n && !ghost; p++) {
      double a = az[p], e = el[p]; if (c->path == 3) a += 22 * sin(t / 1000 * 1.9 + ph); if (c->path == 4) a = 16 * sin(t / 1000 * .9 + p * 3.14159 + ph), e += p * 1.5; PUT(a, e, tx[p], ty[p]);
      int k = 0; while (k < K && real[p][k] <= t) k++; int on = !k || !((k - 1) % 2 == 0); hide = (c->walker && fmod(t + ph * 300, 3000) < 650) || (c->down && t >= downA && t < litAt);
      see[p] = tx[p] > 26 && tx[p] < W - 26 && ty[p] > 26 && ty[p] < H - 26 && !hide;
      if (on && !hide) { spot(tx[p], ty[p], c->r, c->glow, (c->weak ? c->weak : 255) * dim); if (c->mirror) spot(tx[p] + 150, ty[p] + 12, c->r * .6, c->glow * .6, 250 * dim); }
      if (see[p] && vis[p] < 0) vis[p] = t, since[p] = t; if (!see[p]) { if (since[p] > 0 && t - since[p] > 700) S->first[S->firsts++] = t - since[p], S->firsts %= 4000; vis[p] = -1; since[p] = 0; }
    }
    double now = t + rnd(18, 32);       // the picture is handled this much later
    if (c->down && !wiped && now > downA + 40) { wiped = 1; bc_gone(b, 1); }
    for (int p = 1; p < n; p++) for (int k = 0; k < K; k++) if (!told[p][k] && arrive[p][k] <= now) { told[p][k] = 1; bc_edge(b, p, k, cmd[p][k] + c->clock, k & 1); if (ahead) for (int q = k + 1; q < K && q <= k + 5; q++) bc_plan(b, p, q, bc_due(p, start, q) + 3 + c->clock, q & 1); }
    BCLight L[BC_LIGHTS]; int q = bc_find(px, W, H, W, L); q = bc_check(b, t, L, q, W, H, F); bc_frame(b, t, L, q, W, H, F);
    BCTarget T[2 * BC_LIGHTS]; int z = bc_targets(b, t, T); int has[4] = {0}; S->frames++;
    for (int i = 0; i < z; i++) if (T[i].who >= 0) { int p = T[i].who; double off = ghost || p == 0 || p >= n ? 1e9 : hypot(T[i].x - tx[p], T[i].y - ty[p]); if (off < fmax(64, c->r * 1.3)      /* the ring's own size, as in the web game's test */) has[p] = 1; else if (T[i].state == 1 && ((n > 2 && !ghost && hypot(T[i].x - tx[3 - p], T[i].y - ty[3 - p]) < 64))) has[p] = 1;      // on an opponent, name not certain yet: the game shows no name and waits
      else if (!(hide && off < 160)) { S->wrong++; if (T[i].state == 2) S->wrongSure++; if (getenv("WHY")) printf("    %.0f ms: %s circle for %d, %.0f px away, lamp? %.0f,%.0f\n", t, T[i].state == 2 ? "PROVEN" : "early", p, off, T[i].x, T[i].y); } }
    for (int p = 1; p < n && !ghost; p++) if (see[p]) { S->seen++; S->shown += has[p]; if (has[p] && since[p] > 0) { if (S->firsts < 4000) S->first[S->firsts++] = now + 8 - since[p]; since[p] = 0; } }
  }
  for (int p = 1; p < n && secs < 2; p++) if (since[p] > 0 && secs * 1000 - since[p] > 500 && S->firsts < 4000) S->first[S->firsts++] = 9999;      // never came in a short look
  (void)dead; bc_free(b);
}
int main(int argc, char **argv) {
  px = malloc(W * H); back = malloc(W * H + 4096); int bad = 0, all = 0, part = 0, parts = 1; const char *only = argc > 1 ? argv[1] : ""; if (sscanf(only, "%d/%d", &part, &parts) == 2) only = ""; else part = 0;
  for (int i = 0; i < (int)(sizeof cases / sizeof *cases); i++) {
    const Case *c = &cases[i]; if (!strstr(c->name, only) || i % parts != part) continue; seed = 77 + i * 1000; for (int j = 0; j < W * H + 4096; j++) back[j] = fmin(235, c->bg + (c->bg > 100 ? 34 : 22) * (R() - .3) + 14 * sin(j / 90.));
    static Score S; memset(&S, 0, sizeof S); int runs = getenv("RUNS") ? atoi(getenv("RUNS")) : 24; for (int r = 0; r < runs; r++) run(c, c->path == 2 ? 12 : 6, &S);
    // How soon the first circle comes depends on the moment you look, so 24 looks are too few to judge the slowest 5%: many short ones.
    static Score Q; memset(&Q, 0, sizeof Q); for (int r = 0; r < runs * 10; r++) run(c, 1.1, &Q);
    const Score *J = S.firsts <= Q.firsts / 10. * 1.05 ? &Q : &S;      // where players come back into view later on, only the long looks show that
    double mid = pct(J->first, J->firsts, .5), late = pct(J->first, J->firsts, .95), shown = S.seen ? S.shown / S.seen : 0; int ok = shown >= c->need && late <= c->needFirst && S.wrongSure <= S.frames * .0005 && S.wrong <= S.frames * .01; all++; bad += !ok;
    printf("%s %-36s circle after %4.0f ms, 95%% within %4.0f | shown %3.0f%% | wrong early %.2f%%, wrong proven %.2f%%\n", ok ? "PASS" : "FAIL", c->name, mid, late, shown * 100, 100 * (S.wrong - S.wrongSure) / S.frames, 100 * S.wrongSure / S.frames); fflush(stdout);
  }
  printf("%d of %d passed\n", all - bad, all); return bad > 0;
}
