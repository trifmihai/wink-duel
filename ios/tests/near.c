// Close fights, as recordings of real matches show them: 0.5 to 2.5 metres apart, everyone moving, the opponent's flash a glare over a large part of the picture,
// your own flash on their pale phone, shirt and the wall behind them, and other players' flashes on the walls. Compares recognisers and flash patterns.
// SLOW=1: the connection stops for half a second now and then.
// Usage: near <first> <last> <step>. One line per scene. Scenes 0 to 299 are for tuning, 300 to 499 are set aside. near.sh runs it.
#include "beacon.h"
#ifdef OLD                      // a recogniser from before build 20, to compare with
#define bc_plan(...)
#define hint who
#define crowd who * 0
#endif
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
enum { W = 720, H = 1280, w = W / 4, h = H / 4, MAXK = 90 };      // drawn at a quarter of the size and enlarged: the recogniser looks at 8 x 8 blocks
static unsigned long long seed; static double R(void) { seed = seed * 6364136223846793005ULL + 1442695040888963407ULL; return (seed >> 33) / 2147483648.0; }
static double rnd(double a, double b) { return a + (b - a) * R(); }
static double lrnd(double a, double b) { return a * pow(b / a, R()); }
static double gauss(void) { return sqrt(-2 * log(R() + 1e-9)) * cos(6.2831853 * R()); }
static float room[w * h]; static uint8_t px[W * H], grain[w * h + 4096], curve[4097]; static const double F = 1000;
static void look(double yaw, double pitch, double *m) { double a = yaw / 57.29578, p = pitch / 57.29578; m[0] = cos(a); m[1] = sin(a); m[2] = 0; m[3] = sin(p) * sin(a); m[4] = -sin(p) * cos(a); m[5] = cos(p); m[6] = -sin(a) * cos(p); m[7] = cos(a) * cos(p); m[8] = sin(p); }
static void box(double x, double y, double bw, double bh, double L, int cover) { x /= 4, y /= 4, bw /= 4, bh /= 4; for (int j = fmax(0, y - bh / 2); j < h && j < y + bh / 2; j++) for (int i = fmax(0, x - bw / 2); i < w && i < x + bw / 2; i++) { if (cover) room[j * w + i] = L; else room[j * w + i] += L; } }
// The flash: burnt out in the middle, a glare around it, and a veil over the whole picture.
static void flash(double x, double y, double r, double L, double veil, double dx, double dy) {
  x /= 4, y /= 4, r /= 4, dx /= 4, dy /= 4; int n = 1 + fmin(6, hypot(dx, dy) / fmax(1, r) * 2);
  for (int j = 0; j < h; j++) for (int i = 0; i < w; i++) { double v = 0; for (int q = 0; q < n; q++) { double s = n > 1 ? (double)q / (n - 1) - .5 : 0, d = hypot(i - x - s * dx, j - y - s * dy) / r; v += d < 1 ? L : L / (d * d * d); } room[j * w + i] += v / n + veil / (1 + hypot(i - x, j - y) / 45); }
}
typedef struct { double az, el, bw, bh, paint; int by; } Wall;
int main(int c, char **v) {
  int a0 = c > 1 ? atoi(v[1]) : 0, z0 = c > 2 ? atoi(v[2]) : 299, step = c > 3 ? atoi(v[3]) : 1; for (int i = 0; i <= 4096; i++) curve[i] = 255 * pow(i / 4096., 1 / 2.2);
  int ahead = getenv("AHEAD") != 0;      // every message also says when the next five changes will be
  int slow = getenv("SLOW") != 0;      // the connection stops for half a second now and then
  for (int id = a0; id <= z0; id += step) {
    seed = 550007ULL + id * 6151ULL; for (int i = 0; i < 8; i++) R(); for (int i = 0; i < w * h + 4096; i++) grain[i] = R() * 14;
    int n = R() < .3 ? 2 : R() < .75 ? 3 : 4; double SECS = 5000, dark = lrnd(.002, .06), mine = rnd(.5, 1.3), gain = 1, goal = 1, ae = 1;
    double m0[4], ma[4], az[4], el[4], sway[4], sp[4], ph[4], shirt[4], phone[4], power[4]; for (int p = 1; p < n; p++) { m0[p] = p == 1 ? lrnd(.6, 2.2) : lrnd(.8, 4.5); ma[p] = rnd(0, .45); az[p] = p == 1 ? rnd(-5, 5) : rnd(-34, 34); el[p] = rnd(-4, 5); sway[p] = rnd(0, .5); sp[p] = rnd(.8, 3.2); ph[p] = rnd(0, 6); shirt[p] = R() < .5 ? rnd(.5, .9) : rnd(.03, .3); phone[p] = R() < .5 ? rnd(.6, .95) : rnd(.04, .3); power[p] = rnd(.6, 1.5); }
    Wall wall[8]; int walls = (int)rnd(1, 6); for (int i = 0; i < walls; i++) wall[i] = (Wall){rnd(-32, 32), rnd(-10, 26), rnd(6, 40), rnd(8, 60), rnd(.2, .95), R() < .5 ? 0 : (int)rnd(1, n)};      // by: whose flash shines on it, besides your own
    double swing = R() < .5 ? rnd(4, 22) : rnd(0, 4), fast = rnd(1.5, 6), shake = lrnd(.15, 1.3), myPh = rnd(0, 6), fps = 60, lag0 = rnd(3, 25), lag1 = rnd(8, 45), jit = rnd(1, 5), bad = R() < .15;
    Beacon *b = bc_new(); bc_reset(b, n); bc_mine(b, 0); double start = rnd(-1500, -900); static double real[4][MAXK], cmd[4][MAXK], arrive[4][MAXK]; static int told[4][MAXK]; memset(told, 0, sizeof told); int K = 74;
    for (int p = 0; p < n; p++) { bc_prior(b, p, fmax(1, lag0 + rnd(-6, 6)), fmax(1, lag1 + rnd(-6, 6))); for (int k = 0; k < K; k++) { cmd[p][k] = bc_due(p, start, k) + rnd(0, 6) - (k & 1 ? lag1 : lag0); real[p][k] = cmd[p][k] + (k & 1 ? lag1 : lag0) + gauss() * jit * .6; double net = bad ? rnd(20, 160) : rnd(6, 45); if (slow && fmod(cmd[p][k] + p * 700, 1800) < 550) net += 550 - fmod(cmd[p][k] + p * 700, 1800); while (R() < (bad ? .2 : .02)) net += 50; arrive[p][k] = p ? cmd[p][k] + net : cmd[p][k]; } }
    double t = rnd(0, 16), pose = -200, gy = 0, since[4], seen = 0, shown = 0, wrong = 0, wrongSure = 0, swap = 0, frames = 0, late[64], gap[4] = {0}, worst = 0; int lates = 0, had[4] = {0}; for (int p = 0; p < 4; p++) since[p] = -1; int plan[4] = {-1, -1, -1, -1};
    while (t < SECS) { t += 1000 / fps;
#define YAW(q) (swing * sin((q) / 1000 * fast + myPh) + shake * (sin((q) / 160 + myPh) + .5 * sin((q) / 61)))
#define PIT(q) (swing * .3 * sin((q) / 1000 * fast * .7 + 1) + shake * (cos((q) / 190 + myPh) + .4 * sin((q) / 47)))
      double m[9]; for (; pose <= t + 4; pose += 10) { gy += gauss() * .01; look(YAW(pose) + gauss() * .05 + gy, PIT(pose) + gauss() * .05, m); bc_pose(b, pose, m); } look(YAW(t), PIT(t), m);
      double open = 10 * gain, sx = (YAW(t + 1) - YAW(t - 1)) * .5 * open * F / 57.3, sy = (PIT(t + 1) - PIT(t - 1)) * .5 * open * F / 57.3; int lit[4]; for (int p = 0; p < n; p++) { int k = 0; while (k < K && real[p][k] <= t) k++; lit[p] = k ? (k - 1) % 2 != 0 : 1; }
      gain += (goal - gain) * .1; for (int i = 0; i < w * h; i++) room[i] = dark; double x, y, tx[4], ty[4], r[4]; int see[4] = {0};
#define PUT(A, E, X, Y) { double a_ = (A) / 57.29578, e_ = (E) / 57.29578, d[3] = {-sin(a_) * cos(e_), cos(a_) * cos(e_), sin(e_)}, z = d[0] * m[6] + d[1] * m[7] + d[2] * m[8]; X = z < .1 ? -9999 : W * .5 + F * (d[0] * m[0] + d[1] * m[1] + d[2] * m[2]) / z; Y = z < .1 ? -9999 : H * .5 - F * (d[0] * m[3] + d[1] * m[4] + d[2] * m[5]) / z; }
      for (int i = 0; i < walls; i++) { Wall *q = &wall[i]; PUT(q->az, q->el, x, y); box(x, y, q->bw * 17.45, q->bh * 17.45, q->paint * (dark + (lit[0] ? mine * .16 : 0) + (q->by && lit[q->by] ? .35 * power[q->by] : 0)), 1); }
      for (int p = n - 1; p > 0; p--) { double me = m0[p] * (1 + ma[p] * sin(t / 1000 * sp[p] + ph[p])), side = az[p] + sway[p] / me * 57.3 * sin(t / 1000 * sp[p] * 1.3 + ph[p]), own = lit[0] ? mine / (me * me) : 0; PUT(side, el[p], tx[p], ty[p]); r[p] = 15 / me + 2; if (tx[p] < -900 || tx[p] > W + 900) continue;
        box(tx[p] - 40 / me, ty[p] + 330 / me, 430 / me, 560 / me, shirt[p] * (dark + own + (lit[p] ? .02 : 0)), 1); box(tx[p] + 22 / me, ty[p] + 55 / me, 78 / me, 160 / me, phone[p] * (dark + own), 1); }
      for (int p = 1; p < n; p++) { see[p] = tx[p] > 26 && tx[p] < W - 26 && ty[p] > 26 && ty[p] < H - 26; double me = 15 / (r[p] - 2); if (lit[p] && tx[p] > -300 && tx[p] < W + 300) flash(tx[p], ty[p], r[p], 34 * power[p] / sqrt(me), .16 * power[p] / me, sx, sy); }
      double sum = 0; for (int i = 0; i < w * h; i++) sum += fmin(1, room[i] * gain * ae); sum /= w * h; ae *= 1 + (sum > .3 ? -.04 : sum < .12 ? .03 : 0); ae = fmin(1.6, fmax(.45, ae));      // the camera's own exposure
      { int g0 = R() * 4096; for (int j = 0; j < h; j++) { uint8_t *q = px + j * 4 * W; for (int i = 0; i < w; i++) { double L = room[j * w + i] * gain * ae; int e = curve[(int)(fmin(1, L) * 4096)] + grain[g0 + j * w + i] - 7; uint8_t u = L >= 1.1 ? 255 : e < 0 ? 0 : e > 255 ? 255 : e; memset(q + i * 4, u, 4); } memcpy(q + W, q, W); memcpy(q + 2 * W, q, W); memcpy(q + 3 * W, q, W); } }
      double now = t + rnd(18, 32); for (int p = 0; p < n; p++) for (int k = 0; k < K; k++) if (!told[p][k] && arrive[p][k] <= now) { told[p][k] = 1; bc_edge(b, p, k, cmd[p][k], k & 1); if (ahead) for (int q = k + 1; q < K && q <= k + 5; q++) if (!told[p][q]) { bc_plan(b, p, q, bc_due(p, start, q) + 3 - (q & 1 ? lag1 : lag0), q & 1); } }
      BCLight L[BC_LIGHTS]; int q = bc_find(px, W, H, W, L); q = bc_check(b, t, L, q, W, H, F); bc_frame(b, t, L, q, W, H, F); goal = bc_glare(b, px, W, H, W); BCTarget T[2 * BC_LIGHTS]; int z = bc_targets(b, t, T), has[4] = {0}; frames++;
      for (int i = 0; i < z; i++) { int p = T[i].who; if (p < 1 || p >= n || T[i].twin) continue;
#define OFF(P) (hypot(T[i].x - tx[P], T[i].y - ty[P]) / fmax(64, r[P] * 4))
        if (OFF(p) < 1) { has[p] = 1; continue; } if (OFF(p) < 1.4 || !see[p] && OFF(p) < 2) continue; wrong++; if (T[i].state == 2) { wrongSure++; for (int o = 1; o < n; o++) if (o != p && OFF(o) < 1) swap++; } if (getenv("WHY")) printf("   scene %d %.0f ms: %s circle for %d at %.0f,%.0f, they are at %.0f,%.0f\n", id, t, T[i].state == 2 ? "PROVEN" : "early", p, T[i].x, T[i].y, tx[p], ty[p]); }
      if (getenv("DRAW") && t >= atof(getenv("DRAW")) && t < atof(getenv("DRAW")) + 17) { char f[80]; snprintf(f, 80, "%s/near-%d-%s.pgm", getenv("DIR"), id, getenv("DRAW")); FILE *o = fopen(f, "wb"); fprintf(o, "P5\n%d %d\n255\n", W, H); fwrite(px, 1, W * H, o); fclose(o); }
      for (int p = 1; p < n; p++) if (see[p]) { seen++; shown += has[p]; if (since[p] < 0) since[p] = t, had[p] = 0; if (has[p]) { if (!had[p]) { if (lates < 64) late[lates++] = now + 8 - since[p]; had[p] = 1; } gap[p] = 0; } else { gap[p] += 1000 / fps; if (gap[p] > worst) worst = gap[p]; } } else { if (since[p] >= 0 && !had[p] && t - since[p] > 700 && lates < 64) late[lates++] = 9999; since[p] = -1; gap[p] = 0; }
    }
    for (int p = 1; p < n; p++) if (since[p] >= 0 && !had[p] && t - since[p] > 700 && lates < 64) late[lates++] = 9999;
    printf("N %d %d %.0f %.0f %.0f %.0f %.0f %.0f %.0f", id, n, frames, seen, shown, wrong, wrongSure, swap, worst); for (int i = 0; i < lates; i++) printf(" %.0f", late[i]); puts(""); bc_free(b);
  }
  return 0;
}
