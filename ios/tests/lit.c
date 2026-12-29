// Lit rooms. Works in real light levels (lux, candela, cd/m2) with the camera's own exposure, so that a flash is as small and as weak against white walls, windows and lamps
// as it is on a real iPhone, and says for every missing circle why it is missing.
// Usage: lit <first> <last> <step>. Rooms by id % 5: 0 lit room, 1 window behind or beside them, 2 lamps in view, 3 outside by day, 4 dark room, to compare with.
// Scenes 0 to 199 are for tuning, 200 to 399 are set aside. DAY=1 the third way is on in lit rooms, as in the app by day. LEVEL=0.2 the flash, LITLEVEL=0.2 the flash in lit rooms, KNOWN=1 phones know their flash delay in lit rooms too. lit.sh runs it.
#include "beacon.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifndef BC_AIM_NEW
#define bc_size(b, who, t, r) (r)
#endif
enum { W = 720, H = 1280, w = W / 4, h = H / 4, MAXK = 80, PW = 640, PH = 420 };      // the panorama has one cell for every 0.25 degrees
static unsigned long long seed; static double R(void) { seed = seed * 6364136223846793005ULL + 1442695040888963407ULL; return (seed >> 33) / 2147483648.0; }
static double rnd(double a, double b) { return a + (b - a) * R(); }
static double lrnd(double a, double b) { return a * pow(b / a, R()); }
static double gauss(void) { return sqrt(-2 * log(R() + 1e-9)) * cos(6.2831853 * R()); }
static double env(const char *n, double d) { const char *s = getenv(n); return s ? atof(s) : d; }
static float pano[PW * PH], cell[w * h], extra[W * H]; static uint8_t px[W * H], curve[4097]; static signed char grain[w * h + 8192]; static const double F = 1000;
static void look(double yaw, double pitch, double *m) { double a = yaw / 57.29578, p = pitch / 57.29578; m[0] = cos(a); m[1] = sin(a); m[2] = 0; m[3] = sin(p) * sin(a); m[4] = -sin(p) * cos(a); m[5] = cos(p); m[6] = -sin(a) * cos(p); m[7] = cos(a) * cos(p); m[8] = sin(p); }
// Paints on the panorama, in degrees. mode 0 replaces, 1 adds, 2 multiplies.
static void paint(double az, double el, double bw, double bh, double L, double soft, int mode) {
  double x = (az + 80) * 4, y = (52.5 - el) * 4, a = bw * 2, c = bh * 2; soft = soft * 4 + 1e-3;
  for (int j = fmax(0, y - c - soft); j < PH && j < y + c + soft; j++) for (int i = fmax(0, x - a - soft); i < PW && i < x + a + soft; i++) { double e = fmin(fmin(i + .5 - x + a, x + a - i - .5), fmin(j + .5 - y + c, y + c - j - .5)) / soft + .5; e = e < 0 ? 0 : e > 1 ? 1 : e; float *q = &pano[j * PW + i]; if (mode == 0) *q = *q * (1 - e) + L * e; else if (mode == 1) *q += L * e; else *q *= 1 + (L - 1) * e; } }
// Where the picture is on the panorama is worked out for every 6th cell and drawn straight in between: the same to a hundredth of a cell.
static void project(const double *m) {
  enum { S = 6, A = w / S + 1, B = h / S + 2 }; static float gx[A * B], gy[A * B];
  for (int j = 0; j < B; j++) { float c = -((j * S + .5f) * 4 - H * .5f) / F; for (int i = 0; i < A; i++) { float a = ((i * S + .5f) * 4 - W * .5f) / F, dx = m[6] + m[0] * a + m[3] * c, dy = m[7] + m[1] * a + m[4] * c, dz = m[8] + m[2] * a + m[5] * c; gx[j * A + i] = (atan2f(-dx, dy) * 57.29578f + 80) * 4 - .5f; gy[j * A + i] = (52.5f - atan2f(dz, sqrtf(dx * dx + dy * dy)) * 57.29578f) * 4 - .5f; } }
  for (int j = 0; j < h; j++) { int J = j / S; float v0 = (j % S) / (float)S; for (int I = 0; I < w / S; I++) { const float *X = &gx[J * A + I], *Y = &gy[J * A + I]; float x0 = X[0] + (X[A] - X[0]) * v0, x1 = X[1] + (X[A + 1] - X[1]) * v0, y0 = Y[0] + (Y[A] - Y[0]) * v0, y1 = Y[1] + (Y[A + 1] - Y[1]) * v0; x1 = (x1 - x0) / S; y1 = (y1 - y0) / S;
    for (int i = 0; i < S; i++) { float x = x0 + x1 * i, y = y0 + y1 * i; x = x < 0 ? 0 : x > PW - 1.01f ? PW - 1.01f : x; y = y < 0 ? 0 : y > PH - 1.01f ? PH - 1.01f : y; int u = x, v = y; float fx = x - u, fy = y - v; const float *q = &pano[v * PW + u]; cell[j * w + I * S + i] = (q[0] * (1 - fx) + q[1] * fx) * (1 - fy) + (q[PW] * (1 - fx) + q[PW + 1] * fx) * fy; } } }
}
#define PUT(A, E, X, Y) { double a_ = (A) / 57.29578, e_ = (E) / 57.29578, d[3] = {-sin(a_) * cos(e_), cos(a_) * cos(e_), sin(e_)}, z = d[0] * m[6] + d[1] * m[7] + d[2] * m[8]; X = z < .1 ? -9999 : W * .5 + F * (d[0] * m[0] + d[1] * m[1] + d[2] * m[2]) / z; Y = z < .1 ? -9999 : H * .5 - F * (d[0] * m[3] + d[1] * m[4] + d[2] * m[5]) / z; }
typedef struct { double x, y, r, flux, dx, dy; } Dot;       // flux: lux at the camera
// A point of light as a phone's camera draws it: a sharp core and 8% of the light in a wide halo. Adds cd/m2 to `extra`, returns the area touched.
static void shine(const Dot *q, double white, int *box) {
  double total = q->flux * F * F, len = hypot(q->dx, q->dy), a = 6, s = sqrt(1.1 + q->r * q->r * .5), least = white * .01, reach = fmin(420, fmax(5 * s, pow(total * .08 * a / 6.2832 / least, 1 / 3.))); int n = 1 + fmin(11, len / 2.5);
  int x0 = fmax(0, q->x - reach - fabs(q->dx) / 2), x1 = fmin(W - 1, q->x + reach + fabs(q->dx) / 2), y0 = fmax(0, q->y - reach - fabs(q->dy) / 2), y1 = fmin(H - 1, q->y + reach + fabs(q->dy) / 2);
  if (x0 < box[0]) box[0] = x0; if (x1 > box[1]) box[1] = x1; if (y0 < box[2]) box[2] = y0; if (y1 > box[3]) box[3] = y1; float core = total * .92 / (6.2832 * s * s) / n, halo = total * .08 * a / 6.2832 / n, k = -.5f / (s * s), aa = a * a, far = 30 * s * s;
  for (int g = 0; g < n; g++) { float cx = q->x + (n > 1 ? ((double)g / (n - 1) - .5) * q->dx : 0), cy = q->y + (n > 1 ? ((double)g / (n - 1) - .5) * q->dy : 0); for (int j = y0; j <= y1; j++) for (int i = x0; i <= x1; i++) { float u = i + .5f - cx, v = j + .5f - cy, d = u * u + v * v, z = d + aa; extra[j * W + i] += halo / (z * sqrtf(z)) + (d < far ? core * expf(k * d) : 0); } }
}
int main(int c, char **v) {
  int a0 = c > 1 ? atoi(v[1]) : 0, z0 = c > 2 ? atoi(v[2]) : 199, step = c > 3 ? atoi(v[3]) : 1, KNOWN = env("KNOWN", 0); for (int i = 0; i <= 4096; i++) curve[i] = 255 * pow(i / 4096., 1 / 2.2);
  for (int id = a0; id <= z0; id += step) {
    seed = 330017ULL + id * 9173ULL; for (int i = 0; i < 8; i++) R(); int kind = id % 5, dark = kind == 4; double level = env("LEVEL", .2); if (!dark) level = env("LITLEVEL", level); for (int i = 0; i < w * h + 8192; i++) { double q = gauss() * (dark ? 4 : 1.6); grain[i] = q > 14 ? 14 : q < -14 ? -14 : q; }
    // ---- the room
    double lux = kind == 0 ? lrnd(80, 600) : kind == 1 ? lrnd(60, 500) : kind == 2 ? lrnd(60, 400) : kind == 3 ? lrnd(2000, 40000) : lrnd(.2, 2), base = lux / 3.14159, wall = rnd(.35, .88);
    double gx = rnd(-1, 1), gy = rnd(-.6, 1), gp = rnd(0, 6); for (int j = 0; j < PH; j++) for (int i = 0; i < PW; i++) { double az = i / 4. - 80, el = 52.5 - j / 4.; pano[j * PW + i] = base * (el < -9 ? wall * .45 : wall) * exp(.9 * gx * sin(az / 38 + gp) + .5 * gy * el / 30) * (1 + .05 * sin(az * 3.1 + gp) * sin(el * 2.3)); }
    if (kind == 3) paint(0, 40, 200, 74 - rnd(0, 16), lux / 3.14159 * rnd(.8, 2), 1, 0);      // the sky
    for (int i = 0, k = 3 + (int)(R() * 9); i < k; i++) paint(rnd(-60, 60), rnd(-25, 25), rnd(3, 26), rnd(3, 30), base * (R() < .4 ? rnd(.6, .92) : rnd(.04, .5)) * lrnd(.5, 1.8), .3, 0);      // doors, furniture, pictures
    int n = R() < .6 ? 2 : R() < .6 ? 3 : 4; double metres[4], az[4], el[4], power[4]; for (int p = 1; p < n; p++) { metres[p] = kind == 3 ? lrnd(1.5, 12) : lrnd(.8, 7); az[p] = (p - n / 2.0) * 12 + rnd(-3, 3); el[p] = rnd(-4, 4); double off = fabs(gauss()) * 18; power[p] = lrnd(.6, 1.6) * exp(-off * off / 1700); }      // nobody points their flash exactly at you
    if (kind == 1) for (int i = 0, k = 1 + (R() < .5); i < k; i++) { double x = i ? rnd(-40, 40) : az[1] + rnd(-12, 12), y = rnd(-2, 14), bw = rnd(8, 34), bh = rnd(10, 30), L = lrnd(400, 9000); int bars = R() < .6 ? 1 + (int)(R() * 4) : 0; paint(x, y, bw + 1.6, bh + 1.6, base * .8, .2, 0); paint(x, y, bw, bh, L, .2, 0); paint(x, y - bh * .25, bw, bh * .5, L * rnd(.3, .9), .3, 0); for (int q = 1; q <= bars; q++) paint(x - bw / 2 + bw * q / (bars + 1), y, .7, bh, base * .7, .2, 0); }
    if (kind != 4) for (int i = 0, k = R() * 4; i < k; i++) paint(rnd(-40, 40), rnd(-28, 10), rnd(.3, 5), rnd(.2, 2), base * lrnd(2, 12), .4, 0);      // light on something shiny
    Dot lamp[6]; double la[6], le[6]; int lamps = kind == 2 ? 1 + (int)(R() * 5) : kind == 3 ? 0 : R() < .2; double lampFlux[6], lampR[6]; for (int i = 0; i < lamps; i++) { la[i] = rnd(-32, 32); le[i] = rnd(3, 26); double m = rnd(2, 5); lampR[i] = rnd(2, 60) / m * .5; lampFlux[i] = (dark ? .02 : 1) * lrnd(15, 200) / (m * m); }
    // Each player: a body in front of what is behind them, and a phone that hides the wall close around its flash.
    for (int p = n - 1; p > 0; p--) { double k = 57.3 / metres[p], body = base * (R() < .35 ? rnd(.6, .9) : rnd(.03, .45)) * lrnd(.4, 1.3), phone = base * (R() < .4 ? rnd(.5, .85) : rnd(.03, .3)) * lrnd(.5, 1.3); paint(az[p] + .05 * k, el[p] - .42 * k, .46 * k, .7 * k, body, .05 * k, 0); paint(az[p] + .03 * k, el[p] + .1 * k, .2 * k, .26 * k, base * .3, .06 * k, 0); paint(az[p] + .022 * k, el[p] - .06 * k, .074 * k, .15 * k, phone, 0, 0); }
    // ---- flashes and messages, as in the game
    int path = R() * 5, badnet = R() < .1; double SECS = 4500, shake = lrnd(.12, 1.1), lagOff = rnd(3, 30), lagOn = rnd(8, 65), jit = rnd(2, 6), speed = rnd(.6, 1.4), fps = 60, clock = rnd(-6, 6), ph = rnd(0, 6); int known = R() < .9 && (dark || KNOWN);
    Beacon *b = bc_new(); bc_reset(b, n); bc_mine(b, 0); bc_day(b, !dark && env("DAY", 0)); double start = rnd(-1500, -900); static double real[4][MAXK], cmd[4][MAXK], arrive[4][MAXK]; static int told[4][MAXK]; memset(told, 0, sizeof told); int K = (SECS + 1500) / 175 + 6; double lags[4][2];
    for (int p = 0; p < n; p++) { lags[p][0] = p ? lagOff : rnd(3, 30); lags[p][1] = p ? lagOn : rnd(8, 65); for (int k = 0; k < K; k++) { cmd[p][k] = bc_due(p, start, k) + rnd(0, 6) - (known ? lags[p][k & 1] : 0); if (k && cmd[p][k] < cmd[p][k - 1] + 40) cmd[p][k] = cmd[p][k - 1] + 40; real[p][k] = cmd[p][k] + lags[p][k & 1] + gauss() * jit * .6; double net = badnet ? rnd(20, 160) : rnd(6, 40); while (R() < (badnet ? .2 : .02)) net += 50; arrive[p][k] = p ? cmd[p][k] + net : cmd[p][k]; } if (known) bc_prior(b, p, fmax(1, lags[p][0] + rnd(-6, 6)), fmax(1, lags[p][1] + rnd(-6, 6))); }
    double white = 0, bias = 1, goal = 1, t = rnd(0, 16), pose = -200, gyro = 0, since[4], seen = 0, shown = 0, wrong = 0, sure = 0, swap = 0, worst = 0, gap[4] = {0}, late[64], frames = 0; int lates = 0, had[4] = {0}, first = 1; for (int p = 0; p < 4; p++) since[p] = -1; long why[6] = {0}; double bright = 0, nextShot = rnd(700, 1100); int shots = 0, landed = 0, tries = 0, falseHits = 0, crowds = 0, other = 0; struct { double born, t; int p, who, on[4]; } wait[8]; int waits = 0;
    while (t < SECS) { t += 1000 / fps;
#define YAW(q) ((path == 1 ? 22 * sin((q) / 1000 * 4 * speed + ph) : path == 2 ? 45 * pow(sin((q) / 1000 * 1.1 * speed + ph), 2) : path == 3 ? 9 * sin((q) / 1000 * 2 * speed + ph) : 0) + shake * (sin((q) / 160 + ph) + .5 * sin((q) / 61)))
#define PIT(q) ((path == 3 ? 5 * sin((q) / 1000 * 1.3 + ph) : 0) + shake * (cos((q) / 190 + ph) + .4 * sin((q) / 47)))
      double m[9]; for (; pose <= t + 4; pose += 10) { gyro += gauss() * .01; look(YAW(pose) + gauss() * .05 + gyro, PIT(pose) + gauss() * .05, m); bc_pose(b, pose, m); } look(YAW(t), PIT(t), m); project(m);
      // ---- the camera: aims for a middle grey, 0.7 stops darker, and follows slowly. white: what comes out as pure white, in cd/m2.
      double sum = 0; for (int i = 0; i < w * h; i += 3) sum += first ? cell[i] : fmin(cell[i], white); double mean = sum / (w * h / 3 + 1); if (first) white = mean / .11, first = 0; { double now = mean / white, need = now / .11; white *= pow(need, .06); } white = fmax(2.5, white); bias += (goal - bias) * .12; double full = white / bias, open = fmin(16, fmax(.2, 307. / (50 * full) * 1000));       // open: exposure time in ms
      double sx = (YAW(t + 1) - YAW(t - 1)) * .5 * open * F / 57.3, sy = (PIT(t + 1) - PIT(t - 1)) * .5 * open * F / 57.3; int lit[4], box[4] = {W, 0, H, 0}; for (int p = 0; p < n; p++) { int k = 0; while (k < K && real[p][k] <= t) k++; lit[p] = k ? (k - 1) % 2 != 0 : 1; }
      { int g0 = R() * 8192; double e = 4096 / full; for (int j = 0; j < h; j++) { uint8_t *q = px + j * 4 * W; for (int i = 0; i < w; i++) { double L = cell[j * w + i] * e; int u = L >= 4096 ? 255 : curve[(int)L] + grain[g0 + j * w + i]; memset(q + i * 4, u < 0 ? 0 : u > 255 ? 255 : u, 4); } memcpy(q + W, q, W); memcpy(q + 2 * W, q, W); memcpy(q + 3 * W, q, W); } }
      double tx[4], ty[4], glow[4]; int see[4] = {0}; for (int i = 0; i < lamps; i++) { Dot q = {0, 0, lampR[i], lampFlux[i], sx, sy}; PUT(la[i], le[i], q.x, q.y); if (q.x > -200 && q.x < W + 200 && q.y > -200 && q.y < H + 200) shine(&q, full, box); }
      for (int p = 1; p < n; p++) { double a = az[p]; (void)a; PUT(az[p], el[p], tx[p], ty[p]); see[p] = tx[p] > 26 && tx[p] < W - 26 && ty[p] > 26 && ty[p] < H - 26; Dot q = {tx[p], ty[p], 3.0 / metres[p] * .5, 45 * level * power[p] / (metres[p] * metres[p]), sx, sy}; glow[p] = q.flux; if (lit[p] && tx[p] > -200 && tx[p] < W + 200 && ty[p] > -200 && ty[p] < H + 200) shine(&q, full, box); }
      for (int j = box[2]; j <= box[3]; j++) for (int i = box[0]; i <= box[1]; i++) { float *q = &extra[j * W + i]; if (*q > full * .002f) { double L = (cell[(j / 4) * w + i / 4] + *q) / full * 4096; px[j * W + i] = L >= 4096 ? 255 : curve[(int)L]; } *q = 0; }
      if (getenv("DRAW") && t >= atof(getenv("DRAW")) && t < atof(getenv("DRAW")) + 17) { char f[200]; snprintf(f, 200, "%s/lit-%d-%s.pgm", getenv("DIR"), id, getenv("DRAW")); FILE *o = fopen(f, "wb"); fprintf(o, "P5\n%d %d\n255\n", W, H); fwrite(px, 1, W * H, o); fclose(o); }
      double now = t + rnd(18, 32); for (int p = 0; p < n; p++) for (int k = 0; k < K; k++) if (!told[p][k] && arrive[p][k] <= now) { told[p][k] = 1; bc_edge(b, p, k, cmd[p][k] + (p ? clock : 0), k & 1); for (int q = k + 1; q < K && q <= k + 5; q++) bc_plan(b, p, q, bc_due(p, start, q) + 3 + (p ? clock : 0) - (known ? lags[p][q & 1] : 0), q & 1); }
      BCLight L[BC_LIGHTS]; int q = bc_find(px, W, H, W, L), found = q; q = bc_check(b, t, L, q, W, H, F); bc_frame(b, t, L, q, W, H, F); goal = bc_glare(b, px, W, H, W); bright += bc_brightness(px, W, H, W); BCTarget T[2 * BC_LIGHTS]; int z = bc_targets(b, t, T), has[4] = {0}; frames++;
#ifdef DEBUG
      if (env("SHOW", 1e9) <= t && t < env("SHOW", 1e9) + env("FOR", 400)) { void bc_show(Beacon *, double); printf("--- %.0f lights", t); for (int i = 0; i < q; i++) printf(" %.0f,%.0f r%.0f/%d", L[i].x, L[i].y, L[i].r, L[i].big); for (int p = 1; p < n; p++) printf(" | %d %s at %.0f,%.0f px %d", p, lit[p] ? "LIT" : "dark", tx[p], ty[p], see[p] ? px[(int)ty[p] * W + (int)tx[p]] : -1); puts(""); bc_show(b, t); }
#endif
#define WIDE(P) fmax(64, 26 / metres[P] * 1.6)
      for (int i = 0; i < z; i++) { int p = T[i].who; if (p < 1 || p >= n || T[i].twin) continue; if (hypot(T[i].x - tx[p], T[i].y - ty[p]) < WIDE(p)) { has[p] = 1; continue; } int any = 0; for (int o = 1; o < n; o++) if (hypot(T[i].x - tx[o], T[i].y - ty[o]) < WIDE(o)) any = o; if (any && T[i].state == 1) { has[any] = 1; continue; } wrong++; if (T[i].state == 2) { sure++; if (any) swap++; } if (getenv("WHY")) printf("   scene %d %.0f ms: %s circle for %d at %.0f,%.0f, they are at %.0f,%.0f\n", id, t, T[i].state == 2 ? "PROVEN" : "early", p, T[i].x, T[i].y, tx[p], ty[p]); }
      for (int p = 1; p < n; p++) if (see[p]) { seen++; shown += has[p]; if (since[p] < 0) since[p] = t, had[p] = 0; if (has[p]) { if (!had[p]) { if (lates < 64) late[lates++] = now + 8 - since[p]; had[p] = 1; } gap[p] = 0; } else { gap[p] += 1000 / fps; if (gap[p] > worst) worst = gap[p];
          // Why is there no circle? Looked at only while the flash is lit and after the time any circle needs.
          if (lit[p] && t - since[p] > 350) { int near = 0; for (int i = 0; i < found; i++) if (hypot(L[i].x - tx[p], L[i].y - ty[p]) < 14 + L[i].r) near = L[i].r > 60 ? 2 : 1; int cx = tx[p], cy = ty[p], top = 0; for (int j = -2; j <= 2; j++) for (int i = -2; i <= 2; i++) if (px[(cy + j) * W + cx + i] > top) top = px[(cy + j) * W + cx + i]; double back = curve[(int)fmin(4096, cell[(cy / 4) * w + cx / 4] / full * 4096)]; why[near == 1 ? 0 : near == 2 ? 1 : back >= 250 ? 2 : top < 200 ? 3 : 4]++; } } } else { if (since[p] >= 0 && !had[p] && t - since[p] > 700 && lates < 64) late[lates++] = 9999; since[p] = -1; gap[p] = 0; }
      // ---- shots, as in the game: the nearest circle, unproven ones are settled by the next change
#define RAD(i) fmax(BC_AIM * W, fmin(W * .28, bc_size(b, T[i].who, t, T[i].r) * 1.7))
      for (int i = 0; i < waits; i++) { int done = t - wait[i].t > 1300; for (int j = 0; j < z; j++) if (T[j].born == wait[i].born && T[j].state == 2 && T[j].who > 0) { done = 1; if (wait[i].who > 0 && wait[i].who != T[j].who) continue; if (T[j].who == wait[i].p || wait[i].on[T[j].who & 3]) landed++; else other++; } if (done) wait[i--] = wait[--waits]; }
      if (t > nextShot) { nextShot = t + rnd(180, 420); int p = 1 + (int)(R() * (n - 1)); if (see[p] && t - since[p] > 300) { int aim = R() < .7; double x = tx[p], y = ty[p], hand = 13;
          if (aim) { x += gauss() * hand; y += gauss() * hand; shots++; } else { double a = rnd(0, 6.283), d = BC_AIM * W + rnd(40, 200); x += cos(a) * d; y += sin(a) * d; int close = 0; for (int o = 1; o < n; o++) if (hypot(x - tx[o], y - ty[o]) < fmax(BC_AIM * W, 26 / metres[o] * 1.7) + 36) close = 1; if (close) continue; tries++; }
          int best = -1; double bd = 1e9; for (int i = 0; i < z; i++) { double d = hypot(T[i].x - x, T[i].y - y); if (d < RAD(i) && d < bd && T[i].who != 0) bd = d, best = i; }
          if (best >= 0) { if (T[best].state == 2 && T[best].who > 0) { int u = T[best].who; if (!aim) falseHits++; else if (u == p || hypot(x - tx[u], y - ty[u]) < WIDE(u)) landed++; else other++; } else if (aim && T[best].crowd) shots--, crowds++; else if (aim && waits < 8) { for (int o = 1; o < 4; o++) wait[waits].on[o] = o < n && hypot(x - tx[o], y - ty[o]) < WIDE(o); wait[waits].born = T[best].born; wait[waits].t = t; wait[waits].who = T[best].who < 0 ? T[best].hint : T[best].who; wait[waits++].p = p; } } } }
    }
    for (int p = 1; p < n; p++) if (since[p] >= 0 && !had[p] && t - since[p] > 700 && lates < 64) late[lates++] = 9999;
    printf("L %d %d %d %.0f %.0f %.0f %.0f %.0f %.0f %.0f %d %d %d %d %d %d %ld %ld %ld %ld %ld %.0f %.0f %.2f %d", id, kind, n, frames, seen, shown, wrong, sure, swap, worst, shots, landed, other, tries, falseHits, crowds, why[0], why[1], why[2], why[3], why[4], bright / frames, lux, metres[1], path); for (int i = 0; i < lates; i++) printf(" %.0f", late[i]); puts(""); fflush(stdout); bc_free(b);
  }
  return 0;
}
