// 1,000 different scenes, drawn picture by picture as an iPhone camera would see them, to count circles on anything that is not an opponent's flash.
// Scenes 0 to 799 are for tuning. Scenes 800 to 999 are set aside: run them once, at the end. Use tests/scenes.sh, which compares two versions.
// GLOSS=1 adds what recordings of real matches showed: each flash also lights up a shiny door, frame or floor. A circle there is wrong.
// Usage: scenes <first> <last> <step>. One line per scene; WHY=1 explains every wrong circle, DRAW=ms saves the picture taken then.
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
enum { W = 720, H = 1280, MAXK = 80 };
#ifdef DEBUG
void bc_show(Beacon *, double);
#endif
#ifndef BC_LEVEL
#define BC_LEVEL .35            // how bright the flash is
#endif
#ifndef BC_AIM
#define BC_AIM .09              // circle radius / picture width
#define BC_WHITE_SHOWN 1        // white circles on lights that may be a player
#endif
#ifdef BC_TWIN
#define SAME 1                  // the game only counts a shot at an unproven circle if it turns out to be that same player
#else
#define SAME 0
#endif
static unsigned long long seed; static double R(void) { seed = seed * 6364136223846793005ULL + 1442695040888963407ULL; return (seed >> 33) / 2147483648.0; }
static unsigned long long seed2; static double G(double a, double b) { seed2 = seed2 * 6364136223846793005ULL + 1442695040888963407ULL; return a + (b - a) * ((seed2 >> 33) / 2147483648.0); }      // its own dice, so that the other scenes stay exactly the same
static double rnd(double a, double b) { return a + (b - a) * R(); }
static double lrnd(double a, double b) { return a * pow(b / a, R()); }
static double gauss(void) { return sqrt(-2 * log(R() + 1e-9)) * cos(6.2831853 * R()); }
static uint8_t *px, *back, curve[4096]; static double backGain = -1; static float *room;
// Light is counted in multiples of what the camera shows as pure white at its usual setting.
static int tone(double L) { return L >= 1 ? 255 : L <= 0 ? 0 : curve[(int)(L * 4095)]; }
static void dot_(int x, int y, int v) { uint8_t *p = &px[y * W + x]; if (v > *p) *p = v; }
// A small light: full strength within r, then a glow that fades. dx, dy: how far it moved while the picture was taken.
static void spot(double x, double y, double r, double glow, double L, double dx, double dy) {
  double len = hypot(dx, dy); L *= 2 * r / (2 * r + len); double reach = r + glow * log(fmax(1.01, L / .15)); int ax = fmax(0, x - reach - fabs(dx)), bx = fmin(W - 1, x + reach + fabs(dx)), ay = fmax(0, y - reach - fabs(dy)), by = fmin(H - 1, y + reach + fabs(dy));
  for (int j = ay; j <= by; j++) for (int i = ax; i <= bx; i++) { double u = i - x, v = j - y; if (len > 1) { double s = fmax(-.5, fmin(.5, (u * dx + v * dy) / (len * len))); u -= s * dx; v -= s * dy; } double d = sqrt(u * u + v * v); if (d > reach) continue; dot_(i, j, tone(d < r ? L : L * exp(-(d - r) / glow))); }
}
static void patch(double x, double y, double w, double h, double L, double soft) {
  for (int j = fmax(0, y - h / 2); j < H && j < y + h / 2; j++) for (int i = fmax(0, x - w / 2); i < W && i < x + w / 2; i++) { double e = fmin(fmin(i - x + w / 2, x + w / 2 - i) / soft, fmin(j - y + h / 2, y + h / 2 - j) / soft); dot_(i, j, tone(L * fmin(1, e))); }
}
// A flash reflected by something shiny: bright in the middle, and fading over a wide area.
static void sheen(double x, double y, double w, double h, double L) { double r = sqrt(2 * log(fmax(1.01, L / .1))); for (int j = fmax(0, y - h * r); j < H && j < y + h * r; j++) for (int i = fmax(0, x - w * r); i < W && i < x + w * r; i++) { double u = (i - x) / w, v = (j - y) / h; dot_(i, j, tone(L * exp(-.5 * (u * u + v * v)))); } }
static void look(double yaw, double pitch, double *m) { double a = yaw / 57.29578, p = pitch / 57.29578; m[0] = cos(a); m[1] = sin(a); m[2] = 0; m[3] = sin(p) * sin(a); m[4] = -sin(p) * cos(a); m[5] = cos(p); m[6] = -sin(a) * cos(p); m[7] = cos(a) * cos(p); m[8] = sin(p); }
typedef struct { double az, el, r, glow, L, period, duty, phase; int kind; } Lamp;                 // kind 0 steady, 1 blinking, 2 buzzing
typedef struct { double az, el, w, h, L; int bars, screen; double cut; } Pane;
static int up(const void *a, const void *b) { double x = *(double *)a - *(double *)b; return x < 0 ? -1 : x > 0; }

static void scene(int id) {
  seed = 90001ULL + id * 7919ULL; for (int i = 0; i < 8; i++) R(); backGain = -1;
  int photo = id % 100 == 0, players = photo ? 2 : R() < .7 ? 2 : R() < .6 ? 3 : 4, alone = !photo && R() < .1, n = players;      // alone: the opponents are somewhere else, so every circle is wrong
  int light = photo ? 2 : (int)rnd(0, 4);                                                // 0 dark, 1 indoor, 2 daylight, 3 facing a lamp or the sun
  double ambient = light == 0 ? rnd(.01, .04) : light == 1 ? rnd(.05, .16) : light == 2 ? rnd(.15, .45) : rnd(.05, .3), noise = light == 0 ? .5 : .25;
  Lamp lamp[20]; int lamps = 0, blinkers = 0, buzz = 0; Pane pane[12]; int panes = 0;
  int count = R() < .25 ? 0 : (int)rnd(1, 13); for (int i = 0; i < count; i++) { Lamp *l = &lamp[lamps++]; *l = (Lamp){rnd(-35, 35), rnd(2, 28) * (R() < .3 ? -1 : 1), lrnd(1, 14), rnd(2, 7), lrnd(1, 20), 0, 0, 0, 0}; double q = R(); if (q < .12) { l->kind = 1; l->period = lrnd(100, 2000); l->duty = rnd(.2, .8); l->phase = R(); blinkers++; } else if (q < .27) { l->kind = 2; l->phase = rnd(0, 6); l->period = R() < .5 ? 10.0 : 8.333; buzz++; } }
  if (light == 3) lamp[lamps++] = (Lamp){rnd(-10, 10), rnd(2, 20), rnd(16, 45), rnd(15, 45), lrnd(5, 60), 0, 0, 0, 0};
  if (photo || (light >= 2 && R() < .7) || R() < .1) for (int i = 0, k = photo ? 2 : 1 + (R() < .4); i < k; i++) pane[panes++] = (Pane){photo ? (i ? 3 : 4) : rnd(-20, 20), photo ? (i ? 22 : -1) : rnd(-3, 14), photo ? (i ? 42 : 36) : rnd(8, 36), photo ? (i ? 24 : 15) : rnd(6, 26), lrnd(.7, 6), photo ? (i ? 4 : 8) : R() < .6 ? (int)rnd(1, 10) : 0, 0, 0};      // windows, some split by railings
  if (photo || R() < .3) for (int i = 0, k = 1 + (int)rnd(0, 3); i < k; i++) pane[panes++] = (Pane){rnd(-20, 20), rnd(-26, -10), rnd(2, 14), rnd(1, 9), rnd(.3, 1.3), 0, 0, 0};       // light on a shiny floor
  if (photo || R() < .2) pane[panes++] = (Pane){rnd(-20, 20), rnd(-6, 8), rnd(5, 14), rnd(4, 9), rnd(.3, 1.4), 0, 1, lrnd(180, 1500)};                                              // a TV that changes picture
  double metres = lrnd(1, 10), rr = 13 / metres * sqrt(BC_LEVEL / .35), glow = fmax(1.5, 16 / metres), torch = fmin(60, 200 / metres) * BC_LEVEL / .35;
  int path = (int)rnd(0, 6), mirror = R() < .25 ? 1 + (int)rnd(0, 3) : 0, walker = R() < .1, stall = R() < .1, badnet = R() < .15, known = R() < .85, wall = metres < 2.2 && R() < .5; if (photo) path = 0;
  double shake = lrnd(.1, 1.2), lagOff = rnd(3, 30), lagOn = rnd(8, 65), jit = rnd(2, 8), speed = rnd(.6, 1.4), fps = R() < .06 ? 30 : 60, lost = R() < .1 ? rnd(0, .1) : 0, clock = rnd(-7, 7);
  // mirror 1: their light twice. 2: also your own flash in the mirror. 3: only their reflection and your own flash.
  double mx = rnd(5, 14) * (R() < .5 ? 1 : -1), my = rnd(-2, 2), ox = rnd(-8, 8), oy = rnd(-4, 6);
  Pane shine[4]; int gloss = getenv("GLOSS") != 0; if (gloss) { mirror = 0; seed2 = id * 104729ULL + 77; for (int i = 0; i < 8; i++) G(0, 1); for (int p = 0; p < 4; p++) { int tall = G(0, 1) < .5; double s = p ? 1 : -1; shine[p] = (Pane){G(3, 14) * (G(0, 1) < .5 ? -1 : 1), p ? G(-3, 14) : s * G(10, 26), tall ? G(1, 4) : G(4, 16), tall ? G(5, 18) : G(.7, 4), exp(G(log(.5), log(4))), 0, 0, 0}; } }
  const double F = 1000, SECS = 4500; Beacon *b = bc_new();
#ifdef BC_STRICT
  if (getenv("FPS")) fps = atof(getenv("FPS"));                      // the "Pictures a second" option
  if (getenv("STRICT")) bc_strict(b, atoi(getenv("STRICT")));      // the "Proof" option in the app
#endif
  bc_reset(b, n);
  static int ahead = -1; if (ahead < 0) ahead = !getenv("AHEAD") || atoi(getenv("AHEAD"));      // as the app does: every message also says when the next five changes should be. AHEAD=0: without
  static double real[4][MAXK], cmd[4][MAXK], arrive[4][MAXK]; int told[4][MAXK]; memset(told, 0, sizeof told); double start = rnd(-1500, -900); int K = (SECS + 1500) / 175 + 6;
  double myOff = rnd(3, 30), myOn = rnd(8, 65);
  for (int p = 0; p < n; p++) for (int k = 0; k < K; k++) { double late = stall && R() < .05 ? rnd(80, 200) : 0; cmd[p][k] = bc_due(p, start, k) + rnd(0, 6) + late;
#ifdef BC_EARLY
    if (known) cmd[p][k] -= k & 1 ? (p ? lagOn : myOn) : (p ? lagOff : myOff);
#endif
    if (k && cmd[p][k] < cmd[p][k - 1] + 40) cmd[p][k] = cmd[p][k - 1] + 40;
    real[p][k] = cmd[p][k] + (k & 1 ? (p ? lagOn : myOn) : (p ? lagOff : myOff)) + gauss() * jit * .6; double net = badnet ? rnd(20, 160) : rnd(6, 40); while (R() < (badnet ? .2 : .02)) net += 50; arrive[p][k] = p ? cmd[p][k] + net : cmd[p][k]; }
  if (known) for (int p = 1; p < n; p++) bc_prior(b, p, fmax(1, lagOff + rnd(-6, 6)), fmax(1, lagOn + rnd(-6, 6)));
#ifdef BC_OWN_LIGHT
  bc_mine(b, 0); if (known) bc_prior(b, 0, myOff, myOn);
#endif
  double az[4], el[4]; for (int p = 1; p < n; p++) az[p] = (p - n / 2.0) * 9 + rnd(-2, 2), el[p] = rnd(-3, 3);
  double ph = rnd(0, 6), t = rnd(0, 16), pose = -200, gy = 0, since[4] = {0}, first = -1, gain = 1, goal = 1, all[64]; int alls = 0, seen0 = 0;
  int farOff = 0, seenShots = 0, seenHits = 0; int red = 0, white = 0, sure = 0, frames = 0, wrongFrames = 0, shots = 0, landed = 0, other = 0, tries = 0, falseHits = 0; double inView = 0, shown = 0, nextShot = rnd(700, 1100); struct { double born, t; int p, had, who, on[8]; } wait[8]; int waits = 0, crowds = 0; char why[160] = "";
  while (t < SECS) {
    t += 1000 / fps; if (R() < lost) continue;
#define YAW(q) (path == 1 ? 24 * sin((q) / 1000 * 4.6 * speed + ph) : path == 2 ? 60 * pow(sin((q) / 1000 * 1.1 * speed + ph), 2) : path == 3 ? 9 * sin((q) / 1000 * 2 * speed + ph) : 0) + shake * (sin((q) / 160 + ph) + .5 * sin((q) / 61))
#define PIT(q) (path == 3 ? 5 * sin((q) / 1000 * 1.3 + ph) : 0) + shake * (cos((q) / 190 + ph) + .4 * sin((q) / 47))
    double m[9]; for (; pose <= t + 4; pose += 10) { gy += gauss() * .01; look(YAW(pose) + gauss() * .05 + gy, PIT(pose) + gauss() * .05, m); bc_pose(b, pose, m); }
    look(YAW(t), PIT(t), m); double open = 8 * gain, sx = ((YAW(t + 1)) - (YAW(t - 1))) * .5 * open * F / 57.3, sy = ((PIT(t + 1)) - (PIT(t - 1))) * .5 * open * F / 57.3;       // how far the picture smears
    gain += (goal - gain) * .1;
    if (fabs(gain - backGain) > .01) { backGain = gain; for (int i = 0; i < W * H + 4096; i++) back[i] = tone(ambient * gain * room[i] * (1 + noise * (((i * 2654435761u) >> 24) / 255. - .5))); }
    memcpy(px, back + (int)(R() * 4096), W * H);
#define PUT(A, E, X, Y) { double a_ = (A) / 57.29578, e_ = (E) / 57.29578, d[3] = {-sin(a_) * cos(e_), cos(a_) * cos(e_), sin(e_)}; double z = d[0] * m[6] + d[1] * m[7] + d[2] * m[8]; X = z < .1 ? -9999 : W * .5 + F * (d[0] * m[0] + d[1] * m[1] + d[2] * m[2]) / z; Y = z < .1 ? -9999 : H * .5 - F * (d[0] * m[3] + d[1] * m[4] + d[2] * m[5]) / z; }
#define SHINES(P) ({ int k_ = 0; while (k_ < K && real[P][k_] <= t) k_++; !k_ || !((k_ - 1) % 2 == 0); })
    double x, y;
    for (int i = 0; i < panes; i++) { Pane *q = &pane[i]; PUT(q->az, q->el, x, y); double w = q->w / 57.3 * F, h = q->h / 57.3 * F, L = q->L * gain; if (q->screen) { long c = t / q->cut; L *= .25 + .75 * fabs(sin(c * 12.9898 + id)); } if (x < -w || x > W + w) continue; int parts = q->bars + 1; for (int j = 0; j < parts; j++) patch(x - w / 2 + w * (j + .5) / parts, y, w / parts * (parts > 1 ? .78 : 1), h, L, 4 + fabs(sx) * .5); }
    int mineOn = SHINES(0);
    if (gloss) for (int p = 0; p < n && !alone; p++) if (SHINES(p)) { Pane *q = &shine[p]; PUT(p ? az[p] + q->az : q->az, p ? el[p] + q->el : q->el, x, y); if (x > -300 && x < W + 300) sheen(x, y, q->w / 57.3 * F / 3 + fabs(sx) / 2, q->h / 57.3 * F / 3 + fabs(sy) / 2, q->L * gain); }
    if (wall && mineOn && !alone) { PUT(az[1], el[1] - 4, x, y); patch(x, y, 300 / metres, 480 / metres, rnd(.8, .9) * gain * 1.1, 50); }          // your own flash on their shirt
    for (int i = 0; i < lamps; i++) { Lamp *l = &lamp[i]; double L = l->L; if (l->kind == 1 && fmod(t / l->period + l->phase, 1) > l->duty) continue; if (l->kind == 2) L *= .35 + .65 * (.5 + .5 * sin(t / l->period * 6.2831853 * 1.013 + l->phase)); PUT(l->az, l->el, x, y); spot(x, y, l->r, l->glow, L * gain, sx, sy); }
    double tx[4], ty[4], ux[4], uy[4]; int see[4] = {0}, hide = walker && fmod(t + ph * 300, 2600) < 600;
    if (mirror >= 2) { PUT(ox, oy, x, y); if (mineOn) spot(x, y, 26 / metres * sqrt(BC_LEVEL / .35) + 3, 14, 40 * BC_LEVEL / .35 * gain, sx, sy); }
    for (int p = 1; p < n && !alone; p++) {
      double a = az[p], e = el[p]; if (path == 4) a += 18 * sin(t / 1000 * 1.7 * speed + ph + p); if (path == 5) a = 13 * sin(t / 1000 * .9 * speed + p * 3.14159 + ph), e += p * 1.5;
      PUT(a, e, tx[p], ty[p]); PUT(a + mx, e + my, ux[p], uy[p]); int on = SHINES(p), gone = hide || mirror == 3;
      if (on && !gone) spot(tx[p], ty[p], rr, glow, torch * gain, sx, sy); if (on && mirror && !hide) spot(ux[p], uy[p], rr * .7, glow * .7, torch * .6 * gain, sx, sy);
#define IN(X, Y) (X > 26 && X < W - 26 && Y > 26 && Y < H - 26)
      see[p] = !hide && ((!gone && IN(tx[p], ty[p])) || (mirror == 3 && IN(ux[p], uy[p])));
      if (see[p] && !since[p]) since[p] = t; if (!see[p]) { if (since[p] > 0 && t - since[p] > 700) { if (alls < 64) all[alls++] = t - since[p]; if (first < 0) first = 9999; } since[p] = 0; }
    }
    if (getenv("DRAW") && t >= atof(getenv("DRAW")) && t < atof(getenv("DRAW")) + 1000 / fps) { char f[64]; snprintf(f, 64, "scene-%d.pgm", id); FILE *o = fopen(f, "wb"); fprintf(o, "P5\n%d %d\n255\n", W, H); fwrite(px, 1, W * H, o); fclose(o); }
    double now = t + rnd(18, 32); for (int p = 0; p < n; p++) for (int k = 0; k < K; k++) if (!told[p][k] && arrive[p][k] <= now) { told[p][k] = 1;
#ifndef BC_OWN_LIGHT
      if (!p) continue;
#endif
      bc_edge(b, p, k, cmd[p][k] + (p ? clock : 0), k & 1);
      if (ahead) for (int q = k + 1; q < K && q <= k + 5; q++) bc_plan(b, p, q, bc_due(p, start, q) + 3 + (p ? clock : 0) - (known ? q & 1 ? (p ? lagOn : myOn) : (p ? lagOff : myOff) : 0), q & 1); }
    BCLight L[BC_LIGHTS]; int q = bc_find(px, W, H, W, L);
#ifdef BC_OWN_LIGHT
    q = bc_check(b, t, L, q, W, H, F);
#endif
    bc_frame(b, t, L, q, W, H, F);
#ifdef BC_GLARE
    goal = bc_glare(b, px, W, H, W);
#endif
#ifdef DEBUG
    if (getenv("AT") && fabs(t - atof(getenv("AT"))) < 60) bc_show(b, t);
#endif
    BCTarget T[2 * BC_LIGHTS]; int z = bc_targets(b, t, T), has[4] = {0}, wrong = 0, near = -1; frames++;
    // On an opponent, or on their reflection, is right. Everything else is wrong. White circles: the game shows the one nearest to the middle.
#define ON(P, X, Y) (!alone && ((mirror != 3 && hypot((X) - tx[P], (Y) - ty[P]) < fmax(64, rr * 1.3)) || (mirror && hypot((X) - ux[P], (Y) - uy[P]) < 64)))
#ifdef BC_TWIN
    for (int i = 0; i < z; i++) if (T[i].twin) T[i].who = T[i].twin - 1;       // a circle on their reflection counts as a circle on them
#endif
    if (gloss) { int keep = 0; for (int i = 0; i < z; i++) if (!T[i].twin) T[keep++] = T[i]; z = keep; }                  // the game doesn't draw those: only what the players see counts here
    for (int i = 0; i < z; i++) { if (T[i].who < 0) { double d = hypot(T[i].x - W / 2, T[i].y - H / 2); if (d < W / 2 && (near < 0 || d < hypot(T[near].x - W / 2, T[near].y - H / 2))) near = i; continue; }
      int p = T[i].who, any = 0; if (p > 0 && p < n && ON(p, T[i].x, T[i].y)) { has[p] = 1; continue; } for (int o = 1; o < n; o++) if (ON(o, T[i].x, T[i].y)) any = o; if (any && T[i].state == 1) { has[any] = 1; continue; } if (hide && !alone && p < n && hypot(T[i].x - tx[p], T[i].y - ty[p]) < 160) continue;
      { double d = 1e9; for (int o = 1; o < n && !alone; o++) d = fmin(d, fmin(hypot(T[i].x - tx[o], T[i].y - ty[o]), mirror ? hypot(T[i].x - ux[o], T[i].y - uy[o]) : 1e9)); if (d > 160) farOff++; }
      wrong = 1; red++; if (T[i].state == 2) sure++; if (!why[0]) snprintf(why, sizeof why, "%s circle for %d at %.0f ms, %.0f,%.0f, size %.0f%s", T[i].state == 2 ? "proven" : "early", p, t, T[i].x, T[i].y, T[i].r, any ? ", on another opponent" : ""); if (getenv("WHY")) printf("   %.0f ms %s circle for %d at %.0f,%.0f size %.1f any %d | true %.0f,%.0f %s, last seen %.0f ms ago, circle %.0f ms old\n", t, T[i].state == 2 ? "PROVEN" : "early", p, T[i].x, T[i].y, T[i].r, any, alone || p >= n ? -9999 : tx[p], alone || p >= n ? -9999 : ty[p], alone || p >= n ? "absent" : hide ? "hidden" : SHINES(p) ? "lit" : "dark", t - T[i].seen, t - T[i].born); }
#ifdef BC_WHITE_SHOWN
    if (near >= 0) { int any = 0; for (int o = 1; o < n; o++) if (ON(o, T[near].x, T[near].y)) any = 1; if (!any) { white++; wrong = 1; } }
#endif
    wrongFrames += wrong;
    for (int p = 1; p < n && !alone; p++) if (see[p]) { inView++; shown += has[p]; if (has[p] && since[p] > 0) { double v = now + 8 - since[p]; if (alls < 64) all[alls++] = v; if (first < 0) first = v; since[p] = -1; } }
    // Shots: at an opponent with a hand that isn't perfectly steady, or on purpose beside them. Unproven circles are decided by the next change.
#define RAD(T) fmax(BC_AIM * W, fmin(W * .28, (T).r * 1.7))
    for (int i = 0; i < waits; i++) { int done = t - wait[i].t > 1300; for (int j = 0; j < z; j++) if (T[j].born == wait[i].born && T[j].state == 2 && T[j].who > 0) { done = 1; if (SAME && wait[i].who > 0 && wait[i].who != T[j].who) continue; if (T[j].who == wait[i].p || (T[j].who < 8 && wait[i].on[T[j].who])) landed++, seenHits += wait[i].had; else other++; } if (done) wait[i--] = wait[--waits]; }
    if (t > nextShot && !alone) { nextShot = t + rnd(180, 420); int p = 1 + (int)(R() * (n - 1)); if (see[p] && (since[p] < 0 || t - since[p] > 300)) {
      int glass = mirror == 3 || (mirror && R() < .15), aim = R() < .7; double gx = glass ? ux[p] : tx[p], gy2 = glass ? uy[p] : ty[p]; if (IN(gx, gy2)) {
        if (aim) { gx += gauss() * 13; gy2 += gauss() * 13; shots++; seenShots += has[p]; } else { double a = rnd(0, 6.283), d = fmax(BC_AIM * W, rr * 1.7) + rnd(40, 200); gx += cos(a) * d; gy2 += sin(a) * d; int close = 0; for (int o = 1; o < n; o++) if (ON(o, gx, gy2) || hypot(gx - tx[o], gy2 - ty[o]) < BC_AIM * W + 36 || (mirror && hypot(gx - ux[o], gy2 - uy[o]) < BC_AIM * W + 36)) close = 1; if (close) goto next; tries++; }
        int best = -1; double bd = 1e9; for (int i = 0; i < z; i++) { double d = hypot(T[i].x - gx, T[i].y - gy2); if (d < RAD(T[i]) && d < bd && T[i].who != 0) bd = d, best = i; }
        if (best >= 0) { if (T[best].state == 2 && T[best].who > 0) { int w = T[best].who; if (!aim) falseHits++; else if (w == p || ON(w, gx, gy2)) landed++, seenHits += has[p]; else other++; } else if (aim && T[best].crowd) { shots--; seenShots -= has[p]; crowds++; }      /* the app tells the player this one can't count: neither a hit nor a miss */
        else if (aim && waits < 8) { for (int q = 0; q < 8; q++) wait[waits].on[q] = q > 0 && q < n && ON(q, gx, gy2);      /* who really stood there, the same rule as for a direct hit */
          wait[waits].born = T[best].born, wait[waits].t = t, wait[waits].had = has[p], wait[waits].who = T[best].who < 0 ? T[best].hint : T[best].who, wait[waits++].p = p; } }
        else if (aim && mirror && glass) shots--, seenShots -= has[p];                                          // only one of the two is circled: shooting the other image isn't a miss of the recogniser
      } } next:; }
  }
  if (!alone && first < 0) for (int p = 1; p < n; p++) if (since[p] > 0 && t - since[p] > 700) { first = 9999; if (alls < 64) all[alls++] = 9999; } (void)seen0;
  printf("S %d %d %d %d %d %d %.0f %.3f %d %d %d %d %d %d %d %d %d %d", id, frames, wrongFrames, red, sure, white, first, inView ? shown / inView : -1, shots, landed, other, tries, falseHits, players, light, mirror, blinkers + buzz * 100, panes); for (int i = 0; i < alls; i++) printf(" %.0f", all[i]);
  printf("\nA %d %d %d %d\n", id, farOff, seenShots, seenHits); if (why[0]) printf("# %d: %s | %d players, light %d, %d blinking, %d buzzing, %d panes, mirror %d, path %d, %.1f m%s\n", id, why, players, light, blinkers, buzz, panes, mirror, path, metres, alone ? ", nobody there" : ""); fflush(stdout); bc_free(b);
}
int main(int argc, char **argv) {
  px = malloc(W * H); back = malloc(W * H + 4096); room = malloc((W * H + 4096) * sizeof *room); (void)up;
  for (int i = 0; i < 4096; i++) curve[i] = 255 * pow(i / 4095., 1 / 2.2); for (int i = 0; i < W * H + 4096; i++) room[i] = 1 + .25 * sin(i / 90.) + .25 * sin(i / (W * 170.));
  int a = argc > 1 ? atoi(argv[1]) : 0, z = argc > 2 ? atoi(argv[2]) : a, s = argc > 3 ? atoi(argv[3]) : 1; for (int i = a; i <= z; i += s) scene(i); return 0;
}
