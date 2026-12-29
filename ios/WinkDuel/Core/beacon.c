#include "beacon.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>
#ifdef DEBUG
#include <stdio.h>
#endif

// ---------------------------------------------------------------- finding lights
enum { GW = 90, GH = 160, BIG = 60, WHITE = 246 };
typedef struct { uint8_t g[GW * GH], c[GW * GH], a[GW * GH], seen[GW * GH]; int stack[GW * GH * 2], cells[GW * GH]; } Grid;
static _Thread_local Grid *grid;
static int fill(Grid *G, int s, int reach, int from, int to, int limit, long *sx, long *sy, int *peak, int *cells, int *box) {
  int top = 0, area = 0; box[0] = box[2] = 999; box[1] = box[3] = 0; G->stack[top++] = s; G->seen[s] = to; *sx = *sy = 0; *peak = 0;
  while (top) {
    int p = G->stack[--top], x = p % GW, y = p / GW; if (x < box[0]) box[0] = x; if (x > box[1]) box[1] = x; if (y < box[2]) box[2] = y; if (y > box[3]) box[3] = y; if (cells) cells[area] = p; area++; *sx += x; *sy += y; if (G->g[p] > *peak) *peak = G->g[p];
    for (int b = y - reach < 0 ? 0 : y - reach; b <= y + reach && b < GH; b++) for (int a = x - reach < 0 ? 0 : x - reach; a <= x + reach && a < GW; a++) { int q = b * GW + a; if (G->seen[q] == from && G->g[q] >= limit) { G->seen[q] = to; G->stack[top++] = q; } }
  }
  return area;
}
// Windows, strip lights and screens are long or have corners. A flash is a round spot, or a short streak while you turn.
static int pane(const int *b, int area) { int w = b[1] - b[0] + 1, h = b[3] - b[2] + 1, l = w > h ? w : h, s = w > h ? h : w; return l > 14 && (l > 2 * s || area > .9 * w * h); }
// What a flash looks like in a door, a door frame or on the floor: a strip, or a glow that fades slowly. A flash itself is round, and burnt out almost to its edge.
static int strip(const int *b) { int w = b[1] - b[0] + 1, h = b[3] - b[2] + 1, l = w > h ? w : h, s = w > h ? h : w; return l >= 4 && l > 1.7 * s ? BC_LONG : 0; }
static int soft(const uint8_t *p, int row, const int *b, int s, int limit) {
  int all = 0, core = 0, step = (b[1] - b[0] + 1) * (b[3] - b[2] + 1) > 24 ? 2 : 1; for (int y = b[2] * s; y < (b[3] + 1) * s; y += step) { const uint8_t *l = p + (long)y * row; for (int x = b[0] * s; x < (b[1] + 1) * s; x += step) { all += l[x] >= limit; core += l[x] >= 250; } }
  return core < all * .55 ? BC_SOFT : 0;
}
static int stands(const uint8_t *g, double x, double y, double r);
static const uint8_t *weights(void);
static float rank(const BCLight *l) { return l->r > 90 ? -l->r : l->r; }         // when there are too many: the largest first, but not whole windows
int bc_find(const uint8_t *p, int w, int h, int row, BCLight *out) {
  int s = w / GW < h / GH ? w / GW : h / GH; if (s < 1) return 0;
  if (!grid) grid = malloc(sizeof *grid);
  Grid *G = grid; int count[256] = {0}, n = 0; const uint8_t *W = weights();
  for (int y = 0; y < GH; y++) for (int x = 0; x < GW; x++) { int top = 0, hot = 0, all = 0; for (int j = 0; j < s; j++) { const uint8_t *l = p + (long)(y * s + j) * row + x * s; for (int i = 0; i < s; i++) { if (l[i] > top) top = l[i]; hot += W[l[i]]; all += l[i]; } } G->a[y * GW + x] = all / (s * s); G->g[y * GW + x] = top; G->c[y * GW + x] = hot / (s * s); count[top]++; }
  memset(G->seen, 0, sizeof G->seen);
  int mid = 0, sum = 0; while ((sum += count[mid]) < GW * GH / 2) mid++;
  int limit = mid + 45 < 200 ? 200 : mid + 45 > 250 ? 250 : mid + 45; BCLight all[96];
  for (int c = 0; c < GW * GH && n < 96; c++) if (G->g[c] >= limit && !G->seen[c]) {
    long sx, sy; int peak, box[4], area = fill(G, c, 2, 0, 1, limit, &sx, &sy, &peak, G->cells, box);
    if (area <= BIG) {
      float x = (float)sx / area + .5f, y = (float)sy / area + .5f, rw = (box[1] - box[0] + 1) * .5f, rh = (box[3] - box[2] + 1) * .5f, r = sqrtf(area / 3.14159f);
      // Half out of the picture: work out where its middle really is.
      if (rh > rw) { if (!box[0]) x = box[1] + 1 - rh, r = rh; else if (box[1] == GW - 1) x = box[0] + rh, r = rh; } if (rw > rh) { if (!box[2]) y = box[3] + 1 - rw, r = rw; else if (box[3] == GH - 1) y = box[2] + rw, r = rw; }
      all[n++] = (BCLight){x * s, y * s, r * s, strip(box) | soft(p, row, box, s, limit)}; continue; }
    if (area > GW * GH * .6) continue;
    // A big bright patch, such as a white wall or a shirt lit by your own flash: only a flash or a lamp burns out to pure white in it.
    for (int i = 0; i < area && n < 96; i++) { int q = G->cells[i]; if (G->g[q] < WHITE || G->seen[q] != 1) continue; long ux, uy; int pk, bx[4], a = fill(G, q, 1, 1, 2, WHITE, &ux, &uy, &pk, 0, bx); if (a > 1 && !pane(bx, a)) all[n++] = (BCLight){((float)ux / a + .5f) * s, ((float)uy / a + .5f) * s, sqrtf(a / 3.14159f) * s, 1 | strip(bx) | soft(p, row, bx, s, limit)}; }
  }
  // By day a flash doesn't burn out. If there is no clear light in the whole picture, a small spot counts that stands out from everything around it.
  if (!n && mid > 60) for (int c = 0; c < GW * GH && n < 96; c++) if (!G->seen[c] && G->g[c] >= 130 && G->g[c] < limit) { int x0 = c % GW, y0 = c / GW, v = G->g[c]; if (!x0 || !y0 || x0 == GW - 1 || y0 == GH - 1) continue; int most = 1; for (int j = -1; j <= 1 && most; j++) for (int i = -1; i <= 1; i++) if (G->g[c + j * GW + i] > v) { most = 0; break; } if (!most || stands(G->g, x0 + .5, y0 + .5, 1) < 40) continue;
    long sx, sy; int peak, box[4], area = fill(G, c, 1, 0, 3, v - 25, &sx, &sy, &peak, 0, box); if (area > 14 || pane(box, area)) continue; all[n++] = (BCLight){((float)sx / area + .5f) * s, ((float)sy / area + .5f) * s, sqrtf(area / 3.14159f) * s, 0}; }
  // The grain of a window or a bright wall that happens to be about as bright as the limit: a speck, no brighter than what is around it.
  { int o = 0; for (int i = 0; i < n; i++) { int q = stands(G->g, all[i].x / s, all[i].y / s, all[i].r / s); if (q >= 0 && q < 12) continue; all[o++] = all[i]; } n = o; }
  int m = 0; while (m < BC_LIGHTS && m < n) { int b = m; for (int i = m + 1; i < n; i++) if (rank(&all[i]) > rank(&all[b])) b = i; BCLight t = all[m]; all[m] = all[b]; all[b] = t; out[m] = all[m]; m++; }
  return m;
}

// ---------------------------------------------------------------- telling whose light it is
enum { EDGES = 16, TRACKS = 48, TURNS = 8, POSES = 64, LAMPS = 12, PATH = 9, PAST = 20 };
typedef struct { double t; long k; int on, plan; } Edge;      // plan: announced, and not yet reported as done
typedef struct { double lo, hi; int on, clean, used, judged, calm; } Turn;         // the light changed somewhere between two pictures
typedef struct {
  double from, back; int live, lit, shots, darkShots, away; double d[3], v[3], r, born, last, change, fast; float score[BC_PLAYERS]; long done[BC_PLAYERS]; int won[BC_PLAYERS], lost[BC_PLAYERS]; Turn turn[TURNS]; int turns, blinks; double odd, shaky; int off, run, row; double path[PATH][3], pathT[PATH]; int paths;
 double mute, strip, broke; } Track;      // broke: when it last did the opposite of what its player's flash should do
typedef struct { double t, m[9]; } Pose;
typedef struct { double t, m[9]; uint8_t g[GW * GH], c[GW * GH], a[GW * GH]; } Past;      // g: the brightest pixel of every cell, a: the mean of all of them, c: how much of the cell is burnt out. A phone's back is as white as its flash, but not as large
// The second way to see a flash, for when it isn't a neat spot: see pulses() below.
typedef struct { double d[3], v[3], at[3], t, born, r; long done, tried; int hits, miss, sure, weak; double kept[3], keptT, seen; } Pulse;      // kept: where they were last proven
// One place that got brighter or darker when a player's flash did. Every player has several, and the best one shows: a reflection or a door that moved may lead for a moment, but it can't keep the flash itself out.
enum { SPOTS = 6 };
typedef struct { double d[3], v[3], t, born, r, e, w, look, odd, extra; int hits, miss; } Spot;      // odd: how often it lately changed the wrong way round, as a blinking lamp does. extra: changes there in between, when nobody's flash changed, as a lamp that blinks faster does. e: evidence, look: how much it looks like the flash itself and not like something it shines on
struct Beacon {
  Spot spot[BC_PLAYERS][2][SPOTS]; long spotDone[BC_PLAYERS][2], spotTried[BC_PLAYERS][2]; int lead[BC_PLAYERS], bank[BC_PLAYERS];
  int players; Edge edge[BC_PLAYERS][EDGES]; int edges[BC_PLAYERS]; long top[BC_PLAYERS];
  int me; double gain, unrest; int strict; uint8_t was[GW * GH]; int wasOk;
  int close[BC_PLAYERS][BC_PLAYERS]; double prior[BC_PLAYERS][2], lag[BC_PLAYERS][2], dev[BC_PLAYERS][2]; int lags[BC_PLAYERS][2];
  Track tr[TRACKS]; int owner[BC_PLAYERS]; struct { double d[3], t, r; int ok; } mem[BC_PLAYERS]; struct { double d[3], t; } lamp[LAMPS];
  Pose pose[POSES]; int poses; double last, before, m[9]; float f; int w, h;
  Past past[PAST]; int pasts; Pulse pulse[BC_PLAYERS]; int pulseOff;
  struct Day *day; int dayOn; struct Seep *seep; struct Slow *slow;
  double churn[BC_PLAYERS], spun;      // what may match by chance here: how many places change at each flash of this player without belonging to him, and how fast the phone turned lately
  double shown[BC_PLAYERS][3], shownT[BC_PLAYERS];      // where the last proven circle of a player was
};
static void dayFresh(struct Day *);
static void seepFresh(Beacon *b, int o);
static void daylight(Beacon *b, double t);
static void faint(Beacon *b, double t);
static void slowFresh(Beacon *b, int o);
static void glow(Beacon *b, double t);
// Everyone goes dark at a different time, spread evenly over the period by how many play.
static int spread = 3;
static double offset(int slot) { return BC_PERIOD / spread * (slot & 3); }
double bc_when(int place, int players, double start, long k) { return start + BC_PERIOD / (players > 3 ? 4 : 3) * (place & 3) + (k >> 1) * BC_PERIOD + (k & 1 ? BC_DARK : 0); }
double bc_due(int slot, double start, long k) { return start + offset(slot) + (k >> 1) * BC_PERIOD + (k & 1 ? BC_DARK : 0); }
Beacon *bc_new(void) { Beacon *b = calloc(1, sizeof *b); b->strict = 1; bc_reset(b, 2); return b; }
void bc_strict(Beacon *b, int v) { b->strict = v < 0 ? 0 : v > 2 ? 2 : v; }
void bc_free(Beacon *b) { free(b->day); free(b->seep); free(b->slow); free(b); }
void bc_reset(Beacon *b, int players) { spread = BC_SPREAD ? BC_SPREAD : players > 3 ? 4 : 3; Pose p[POSES]; int n = b->poses, strict = b->strict; double gain = b->gain > 0 ? b->gain : 1; struct Day *day = b->day; struct Seep *seep = b->seep; struct Slow *slow = b->slow; int dayOn = b->dayOn; memcpy(p, b->pose, sizeof p); memset(b, 0, sizeof *b); b->day = day; b->dayOn = dayOn; if (day) dayFresh(day); b->seep = seep; seepFresh(b, -1); b->slow = slow; slowFresh(b, -1); memcpy(b->pose, p, sizeof p); b->poses = n; b->strict = strict; b->players = players; for (int i = 0; i < BC_PLAYERS; i++) { b->owner[i] = -1; b->top[i] = -1; for (int j = 0; j < EDGES; j++) b->edge[i][j].k = -1; } for (int i = 0; i < LAMPS; i++) b->lamp[i].t = -1e12;
  for (int i = 0; i < BC_PLAYERS; i++) { b->pulse[i].done = b->pulse[i].tried = -1; b->lead[i] = -1; for (int q = 0; q < 2; q++) b->spotDone[i][q] = b->spotTried[i][q] = -1; }
  b->me = -1; b->gain = gain; b->unrest = -1e12; for (int i = 0; i < BC_PLAYERS; i++) b->shownT[i] = -1e12; b->last = b->before = -1e12; b->f = 1000; b->w = 720; b->h = 1280; b->m[0] = b->m[4] = b->m[8] = 1; }
void bc_lag(Beacon *b, int w, double *off, double *on, int *n) { *off = b->lag[w][0]; *on = b->lag[w][1]; *n = b->lags[w][0] < b->lags[w][1] ? b->lags[w][0] : b->lags[w][1]; }

static int pulsing(const Beacon *b, int o, double t);
static double dot(const double *a, const double *b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }
static double angle(const double *a, const double *b) { double c[3] = {a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]}; return atan2(sqrt(dot(c, c)), dot(a, b)) * 57.29578; }
static void more(Beacon *b, const Track *k, double t) {
  for (int o = 0; o < BC_PLAYERS; o++) for (int c = 0; c < 2; c++) for (int i = 0; i < SPOTS; i++) { Spot *z = &b->spot[o][c][i]; if (z->e > 0 && t - z->t < 1500 && angle(z->d, k->d) < 3) z->extra++; }
}
static void unit(double *a) { double l = sqrt(dot(a, a)); if (l > 0) for (int i = 0; i < 3; i++) a[i] /= l; }
void bc_pose(Beacon *b, double t, const double m[9]) { Pose *p = &b->pose[b->poses++ % POSES]; p->t = t; memcpy(p->m, m, sizeof p->m); }
// How the phone was held at time t, between the two nearest measurements.
static void held(Beacon *b, double t, double *m) {
  const Pose *a = 0, *c = 0; int n = b->poses < POSES ? b->poses : POSES;
  for (int i = 0; i < n; i++) { const Pose *p = &b->pose[i]; if (p->t <= t && (!a || p->t > a->t)) a = p; if (p->t > t && (!c || p->t < c->t)) c = p; }
  if (!a && !c) { memset(m, 0, 72); m[0] = m[4] = m[8] = 1; return; }
  if (!a || !c || c->t - a->t > 100) {
    const Pose *q = a ? a : c, *o = 0; memcpy(m, q->m, 72);
    if (a && t - a->t < 60) { for (int i = 0; i < n; i++) if (b->pose[i].t < a->t && (!o || b->pose[i].t > o->t)) o = &b->pose[i]; if (o && a->t - o->t < 60) { double s = (t - a->t) / (a->t - o->t); for (int i = 0; i < 9; i++) m[i] += (a->m[i] - o->m[i]) * s; } }      // newest is a little old: keep turning
  } else { double s = (t - a->t) / (c->t - a->t); for (int i = 0; i < 9; i++) m[i] = a->m[i] + (c->m[i] - a->m[i]) * s; }
  unit(m); unit(m + 3); unit(m + 6);
}
static int place(const Beacon *b, const double *m, const double *d, float *x, float *y) { double z = dot(d, m + 6); if (z < .05) { *x = *y = -1e5f; return 0; } *x = b->w * .5 + b->f * dot(d, m) / z; *y = b->h * .5 - b->f * dot(d, m + 3) / z; return 1; }
int bc_place(Beacon *b, double t, const double d[3], float *x, float *y) { double m[9]; held(b, t, m); return place(b, m, d, x, y); }
// The direction in the room of a place in the picture taken at t. For a shot that has to wait: later it is only a hit if the player is still there.
void bc_dir(Beacon *b, double t, float x, float y, double d[3]) { double m[9], u = (x - b->w * .5) / b->f, v = -(y - b->h * .5) / b->f; held(b, t, m); for (int i = 0; i < 3; i++) d[i] = m[6 + i] + m[i] * u + m[3 + i] * v; unit(d); }
static int inside(const Beacon *b, float x, float y, float edge) { return x > edge && y > edge && x < b->w - edge && y < b->h - edge; }

static const Edge *edgeAt(const Beacon *b, int o, long k) { const Edge *e = &b->edge[o][k % EDGES]; return b->edges[o] && e->k == k ? e : 0; }
static double expect(const Beacon *b, int o, int on) { return b->lags[o][on] >= 3 ? b->lag[o][on] : b->prior[o][on] > 0 ? b->prior[o][on] : 40; }
static double slack(const Beacon *b, int o, int on) { if (b->lags[o][on] >= 3) return fmin(34, 12 + 2 * b->dev[o][on]); return b->prior[o][on] > 0 ? 26 : 44; }
static int darkNow(const Beacon *b, int o, double t) { const Edge *l = 0; for (int i = 0; i < EDGES; i++) { const Edge *e = &b->edge[o][i]; if (b->edges[o] && e->k >= 0 && e->t < t && (!l || e->t > l->t)) l = e; } return l && !l->on && !l->plan && t > l->t + expect(b, o, 0) + 26 && t < l->t + BC_DARK - 25; }
static void drop(Beacon *b, int i) { b->tr[i].live = 0; for (int o = 0; o < BC_PLAYERS; o++) if (b->owner[o] == i) b->owner[o] = -1; }
void bc_gone(Beacon *b, int o) { if (b->owner[o] >= 0) { Track *k = &b->tr[b->owner[o]]; for (int q = 0; q < TURNS; q++) k->turn[q].judged = 1; k->mute = b->last + 500; } b->owner[o] = -1; b->mem[o].ok = 0; seepFresh(b, o); slowFresh(b, o); b->edges[o] = 0; b->pulse[o].hits = 0; b->lead[o] = -1; b->bank[o] = 0; memset(b->spot[o], 0, sizeof b->spot[o]); for (int i = 0; i < EDGES; i++) b->edge[o][i].k = -1; for (int i = 0; i < TRACKS; i++) { b->tr[i].score[o] = 0; b->tr[i].won[o] = b->tr[i].lost[o] = 0; b->tr[i].done[o] = b->top[o]; } }

void bc_prior(Beacon *b, int o, double off, double on) { b->prior[o][0] = off; b->prior[o][1] = on; }
void bc_edge(Beacon *b, int o, long k, double t, int on) {
  if (o < 0 || o >= BC_PLAYERS || k < 0 || k + EDGES <= b->top[o]) return;
  // Whatever was announced for before this one and never reported was left out.
  for (int i = 0; i < EDGES; i++) if (b->edge[o][i].plan && b->edge[o][i].k >= 0 && b->edge[o][i].k < k) { b->edge[o][i].k = -1; b->edge[o][i].plan = 0; }
  if (edgeAt(b, o, k)) { b->edge[o][k % EDGES].t = t; b->edge[o][k % EDGES].plan = 0; return; }      // it was announced before it happened: this is when it really did
  b->edge[o][k % EDGES] = (Edge){t, k, on, 0}; b->edges[o]++; if (k > b->top[o]) b->top[o] = k;
}
void bc_plan(Beacon *b, int o, long k, double t, int on) { if (o >= 0 && o < BC_PLAYERS && k >= 0 && k + EDGES > b->top[o]) { Edge *e = &b->edge[o][k % EDGES]; if (b->edges[o] && e->k == k) { if (e->plan) e->t = t; return; } if (e->k > k) return; *e = (Edge){t, k, on, 1}; b->edges[o]++; if (k > b->top[o]) b->top[o] = k; } }
// When the last change was that this player's phone reported as done.
static double told(const Beacon *b, int o) { double t = -1e12; for (int i = 0; i < EDGES; i++) { const Edge *e = &b->edge[o][i]; if (e->k >= 0 && !e->plan && e->t > t) t = e->t; } return t; }
// Is player o's flash on at time t, as far as we know? 1 on, 0 off, -1 unknown
static int shining(const Beacon *b, int o, double t) { const Edge *l = 0; for (int i = 0; i < EDGES; i++) { const Edge *e = &b->edge[o][i]; if (b->edges[o] && e->k >= 0 && e->t + expect(b, o, e->on) <= t && (!l || e->t > l->t)) l = e; } return l && t - l->t < 400 && !l->plan ? l->on : -1; }

static void turned(Track *k, double lo, double hi, int on, int clean, int calm) { k->turn[k->turns++ % TURNS] = (Turn){lo, hi, on, clean, 0, 0, calm}; }
static double gap(const Turn *u, double at) { return at < u->lo ? u->lo - at : at > u->hi ? at - u->hi : 0; }
static void learn(Beacon *b, int o, const Edge *e, const Turn *u) {
  double v = (u->lo + u->hi) / 2 - e->t; int on = e->on, n = b->lags[o][on]; if (u->hi - u->lo > 40) return;
  if (n < 3) { b->lag[o][on] = (b->lag[o][on] * n + v) / (n + 1); b->dev[o][on] = 9; } else { double d = v - b->lag[o][on]; b->lag[o][on] += .15 * d; b->dev[o][on] += .1 * (fabs(d) - b->dev[o][on]); }
  b->lags[o][on]++;
}
// With three or more players: whether this light's last change was at one of player o's own moments. If not, someone may have walked past, and it could be another player's light by now.
static int ownTurn(const Beacon *b, const Track *k, int o) { if (!k->turns) return 1; const Turn *u = &k->turn[(k->turns - 1) % TURNS]; for (int j = 0; j < EDGES; j++) { const Edge *e = &b->edge[o][j]; if (e->k >= 0 && e->on == u->on && gap(u, e->t + expect(b, o, e->on)) <= slack(b, o, e->on) + 8) return 1; } return 0; }
static void judge(Beacon *b, double t) {
  for (int i = 0; i < TRACKS; i++) {
    Track *k = &b->tr[i]; if (!k->live) continue;
    for (int o = 0; o < BC_PLAYERS; o++) {
      if (!b->edges[o]) continue;
      for (int j = 0; j < EDGES; j++) {
        const Edge *e = &b->edge[o][j]; if (e->k <= k->done[o] || e->k < 0) continue;
        double at = e->t + expect(b, o, e->on), tol = slack(b, o, e->on); Turn *hit = 0;
        for (int q = 0; q < TURNS && q < k->turns; q++) { Turn *u = &k->turn[q]; if (u->on == e->on && gap(u, at) <= tol && (!hit || gap(u, at) < gap(hit, at))) hit = u; }
        if (hit) {
          // Changed at the very moment this player's flash did.
          int sure = b->lags[o][e->on] >= 3; k->score[o] += (k->blinks || k->lost[o] > k->won[o] + 1) && k->score[o] < 2 ? .6f : hit->clean ? (gap(hit, at) < (sure || b->prior[o][e->on] > 0 ? 16 : 36) * (hit->calm ? 1 : .55) ? sure ? 1.8f : 1.3f : .95f) : .6f; if (k->score[o] > 7) k->score[o] = 7;
          k->won[o]++; if (++k->row > 2) k->blinks = 0; hit->used |= 1 << o; k->done[o] = e->k; if (k->score[o] >= 3 || b->lags[o][e->on] < 3) if (k->won[o] >= 2 && hit->clean) learn(b, o, e, hit);
        } else if (e->plan) { if (t > at + BC_WAIT) k->done[o] = e->k; }      // only announced: it may have been left out or late, so nothing counts against a light yet
        else if (t > at + tol + 34) {
          // It should have changed and didn't. Only counts if we were looking at it all that time.
          k->done[o] = e->k; if (k->from < at - tol - 20 && !k->away && k->fast < at - 60) { if (k->lit == !e->on || k->lit) { k->score[o] -= 2.5f; k->lost[o]++; } if (k->score[o] < -6) k->score[o] = -6; }
        }
      }
    }
    for (int q = 0; q < TURNS && q < k->turns; q++) { Turn *u = &k->turn[q]; if (u->judged || t < u->hi + 110) continue; int wait = 0; if (t < u->hi + BC_WAIT) for (int o = 0; o < BC_PLAYERS; o++) if (b->edges[o] && told(b, o) + expect(b, o, 0) < u->hi + 20) wait = 1; if (wait) continue; u->judged = 1; if (u->used || !u->clean || u->hi < k->mute) continue; k->odd = t; more(b, k, t); if (++k->blinks > 1 || k->won[0] + k->won[1] + k->won[2] + k->won[3] < 2) b->unrest = t; k->row = 0; for (int o = 0; o < BC_PLAYERS; o++) if (k->score[o] > -6) k->score[o] -= 1.6f; }      // changed when nobody's flash did
  }
  // Each player owns one light: the one that agrees best. A reflection of it agrees just as well, but is smaller, or it is a strip or a soft glow.
  for (int o = 0; o < BC_PLAYERS; o++) {
    int own = b->owner[o], best = -1; double top = 0;
    if (own >= 0 && (!b->tr[own].live || b->tr[own].score[o] < .6)) own = b->owner[o] = -1;
    if (!b->edges[o]) continue;
    for (int i = 0; i < TRACKS; i++) {
      Track *k = &b->tr[i]; if (!k->live || k->score[o] < 1) continue; int other = 0; for (int p = 0; p < BC_PLAYERS; p++) if (p != o && k->score[p] > k->score[o] - .9) other = 1; if (other && i != own) continue;
      double s = k->score[o] + (i == own ? 1.5 : 0) + 1.6 * log(k->r + 2) - 9 * k->strip; if (i == own && (k->away || t - k->last > 230)) s = .1;      /* only remembered: a light that is there and agrees is better */ if (best < 0 || s > top) { best = i; top = s; }
    }
    if (best >= 0) { for (int p = 0; p < BC_PLAYERS; p++) if (p != o && b->owner[p] == best) { if (b->tr[best].score[p] >= b->tr[best].score[o]) best = -1; else b->owner[p] = -1; if (best < 0) break; } }
    if (best >= 0) b->owner[o] = best;
  }
}

// How fast it was moving while it was lit, from a straight line through its last places. Steadier than from one picture to the next.
static void course(Track *k) {
  int n = k->paths < PATH ? k->paths : PATH; if (n < 5) return; double mt = 0, md[3] = {0}, tt = 0, td[3] = {0};
  for (int i = 0; i < n; i++) { mt += k->pathT[i] / n; for (int a = 0; a < 3; a++) md[a] += k->path[i][a] / n; }
  for (int i = 0; i < n; i++) { double u = (k->pathT[i] - mt) / 1000; tt += u * u; for (int a = 0; a < 3; a++) td[a] += u * (k->path[i][a] - md[a]); }
  if (tt > 0) for (int a = 0; a < 3; a++) k->v[a] = td[a] / tt;
}
// Is this light really another player's, while the player of track i is dark?
static int taken(const Beacon *b, int i, const double *d, double P[TRACKS][3], double t) {
  int me = -1; for (int o = 0; o < BC_PLAYERS; o++) if (b->owner[o] == i && b->tr[i].score[o] >= 3) me = o;
  if (me < 0 || !darkNow(b, me, t)) return 0;
  if (b->lags[me][0] >= 2 && b->lags[me][1] >= 2) return 1;                      // they are certainly dark right now: whatever is shining here is something else
  for (int o = 0; o < BC_PLAYERS; o++) { int q = b->owner[o]; if (o != me && q >= 0 && q != i && b->tr[q].score[o] >= 2.4 && angle(P[q], d) < 4 && !darkNow(b, o, t)) return 1; }
  return 0;
}
// How much a spot stands out from what is around it. at: in cells
static int stands(const uint8_t *g, double x, double y, double r) {
  int cx = x, cy = y, top = 0, ring[16], n = 0; if (cx < 1 || cy < 1 || cx > GW - 2 || cy > GH - 2) return -1;
  for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) { int v = g[(cy + j) * GW + cx + i]; if (v > top) top = v; }
  int least = 999; for (int far = 2; far < 5; far += 2) {
    n = 0; for (int i = 0; i < 16; i++) { int a = cx + (r + far) * cos(i * .3927), c = cy + (r + far) * sin(i * .3927); if (a >= 0 && c >= 0 && a < GW && c < GH) ring[n++] = g[c * GW + a]; }
    if (n < 5) return -1; for (int i = 0; i < n; i++) for (int j = i + 1; j < n; j++) if (ring[j] < ring[i]) { int q = ring[i]; ring[i] = ring[j]; ring[j] = q; }
    if (top - ring[n / 2] < least) least = top - ring[n / 2];
  }
  return least < 0 ? 0 : least;
}
int bc_check(Beacon *b, double t, BCLight *L, int n, int w, int h, float f) {
  if (!grid) return n; double m[9], s = w / GW < h / GH ? w / GW : h / GH; held(b, t, m); int had = n; const uint8_t *g = grid->g;
  if (b->wasOk && t - b->last < 90) {
    int ow = b->w, oh = b->h; b->w = w; b->h = h; b->f = f;
    for (int i = 0; i < TRACKS && n < BC_LIGHTS; i++) {                 // lights that were here and seem gone
      Track *k = &b->tr[i]; if (!k->live || !k->lit || k->last < b->last) continue; double p[3]; float x, y, u, v; for (int a = 0; a < 3; a++) p[a] = k->d[a] + k->v[a] * (t - k->last) / 1000; unit(p);
      if (!place(b, m, p, &x, &y) || !place(b, b->m, k->d, &u, &v)) continue; int there = 0; for (int j = 0; j < had; j++) if (hypot(L[j].x - x, L[j].y - y) < 14 + L[j].r * .5 + k->r * .5 && L[j].r < k->r * 2.2 + 8) there = 1; if (there) continue;
      int before = stands(b->was, u / s, v / s, k->r / s), now = stands(g, x / s, y / s, k->r / s); if ((now > 20 && now > before * .5) || (before >= 0 && before < 8 && now >= 0 && g[(int)(y / s) * GW + (int)(x / s)] >= 250)) L[n++] = (BCLight){x, y, k->r, BC_STILL};
    }
    for (int j = 0; j < had; j++) {                                     // lights that seem new
      double d[3], a = (L[j].x - w * .5) / f, c = -(L[j].y - h * .5) / f; float u, v; for (int i = 0; i < 3; i++) d[i] = m[6 + i] + m[i] * a + m[3 + i] * c; unit(d); if (!place(b, b->m, d, &u, &v)) continue;
      int before = stands(b->was, u / s, v / s, L[j].r / s), now = stands(g, L[j].x / s, L[j].y / s, L[j].r / s); if (before > 15 && before > now * .3) L[j].big |= BC_BEFORE;
    }
    b->w = ow; b->h = oh;
  }
  memcpy(b->was, g, sizeof b->was); b->wasOk = 1; { Past *p = &b->past[b->pasts++ % PAST]; p->t = t; memcpy(p->m, m, sizeof p->m); memcpy(p->g, g, sizeof p->g); memcpy(p->c, grid->c, sizeof p->c); memcpy(p->a, grid->a, sizeof p->a); } return n;
}
static void pulses(Beacon *b, double t);
static int due(const Beacon *b, int o, double t);
void bc_frame(Beacon *b, double t, const BCLight *L, int n, int w, int h, float f) {
  double m[9]; held(b, t, m); if (n > BC_LIGHTS) n = BC_LIGHTS;
  double dt = t - b->last; int gapless = dt < 90; double turn = b->last > 0 && dt > 0 && dt < 200 ? angle(m + 6, b->m + 6) / dt * 1000 : 0; b->w = w; b->h = h; b->f = f;      // degrees a second
  if (dt > 0) { b->spun = fmax(b->spun * exp(-fmin(dt, 2000) / 300), turn); }
  if (dt > 1000 || dt <= 0) for (int i = 0; i < TRACKS; i++) if (b->tr[i].live) drop(b, i);
  double D[BC_LIGHTS][3]; int of[BC_LIGHTS]; for (int j = 0; j < n; j++) { of[j] = -1; double a = (L[j].x - w * .5) / f, c = -(L[j].y - h * .5) / f; for (int i = 0; i < 3; i++) D[j][i] = m[6 + i] + m[i] * a + m[3 + i] * c; unit(D[j]); }
  double P[TRACKS][3]; int got[TRACKS];
  for (int i = 0; i < TRACKS; i++) { got[i] = -1; Track *k = &b->tr[i]; if (!k->live) continue; double s = fmin(t - k->last, 200) / 1000 * (k->run < 5 ? k->run / 5. : 1); for (int a = 0; a < 3; a++) P[i][a] = k->d[a] + k->v[a] * s; unit(P[i]); }
  // Pictures were missing: anybody may have changed places meanwhile, so everyone has to show their own change again (counts with three or more players).
  if (!gapless) for (int i = 0; i < TRACKS; i++) b->tr[i].broke = t;
  // Nearest pairs first. A light that is dark may have moved a little further.
  for (;;) {
    double best = 1e9; int bi = -1, bj = -1;
    for (int i = 0; i < TRACKS; i++) { Track *k = &b->tr[i]; if (!k->live || got[i] >= 0) continue;
      for (int j = 0; j < n; j++) if (of[j] < 0 && !(L[j].big & BC_STILL)) { double wide = atan2(fmax(L[j].r, k->r), f) * 57.3, room = 1.6 + wide * .8 + fmin(5, (t - k->last) * .022) + fmin(3, turn * .008), a = angle(P[i], D[j]), q = L[j].r / k->r; if (!k->lit && (q > 4 || q < .25)) continue; if (!k->lit && (L[j].big & BC_BEFORE)) continue; if (a < room && taken(b, i, D[j], P, t)) continue; if (a < room && a + (k->lit ? 0 : .8) < best) { best = a + (k->lit ? 0 : .8); bi = i; bj = j; } } }
    if (bi < 0) break; got[bi] = bj; of[bj] = bi;
  }
  for (int i = 0; i < TRACKS; i++) {
    Track *k = &b->tr[i]; if (!k->live) continue; int j = got[i];
    if (turn > 140) k->fast = t;
    if (j >= 0) {
      // Their light has run into another one, so the middle of the bright spot is somewhere between: trust the way they were moving instead.
      if (k->lit && k->shots > 3 && k->off < 12 && t - k->last < 60) {
        int met = L[j].r > k->r * 1.35 + 3 || angle(P[i], D[j]) > .9 + fmin(1.5, turn * .004) + atan2(L[j].r, f) * 57.3 * .25; double wide = atan2(L[j].r, f) * 57.3;
        for (int q = 0; q < TRACKS && !met; q++) { Track *o = &b->tr[q]; if (q != i && o->live && o->lit && got[q] < 0 && t - o->last < 60 && angle(P[q], D[j]) < wide + .9) met = 1; }
        if (met) { k->off++; memcpy(k->d, P[i], 24); k->last = t; k->shots++; k->away = 0; continue; }
      }
      if (k->off >= 12 || (k->lit && k->shots > 3 && L[j].r > k->r * 2.2 + 8)) for (int o = 0; o < BC_PLAYERS; o++) if (k->score[o] > .9) k->score[o] = .9;      // can't tell any more which part is theirs: prove it again
      k->off = 0;
      double s = (t - k->last) / 1000; if (k->away) { k->v[0] = k->v[1] = k->v[2] = 0; k->run = 0; } k->run++;
      if (s > 0 && s < .3 && k->shots > 0 && k->run > 1) for (int a = 0; a < 3; a++) { double v = (D[j][a] - k->d[a]) / s; k->v[a] += (v - k->v[a]) * (k->shots < 6 && k->won[0] + k->won[1] + k->won[2] + k->won[3] < 3 ? 1. / (k->shots + 1) : k->lit ? .4 : .35); } 
      double sp = sqrt(dot(k->v, k->v)); if (sp > 2) for (int a = 0; a < 3; a++) k->v[a] *= 2 / sp;
      if (!k->lit) { if (!k->away) turned(k, b->last, t, 1, gapless && k->darkShots >= 2 && turn < 140 && !(L[j].big & BC_BEFORE), turn < 70); k->lit = 1; k->shots = 0; k->change = t; k->paths = 0; }
      memcpy(k->d, D[j], 24); { int q = k->paths++ % PATH; memcpy(k->path[q], D[j], 24); k->pathT[q] = t; } k->r += (L[j].r - k->r) * .4; if (turn < 60) k->strip += (((L[j].big & (BC_LONG | BC_SOFT)) != 0) - k->strip) * .25; if (k->away) { k->from = t; if (t - k->last > 200) for (int o = 0; o < BC_PLAYERS; o++) if (k->score[o] > 2.2) k->score[o] = 2.2; } k->last = t; k->shots++; k->away = 0; continue;
    }
    if (k->lit) { int still = 0; for (int q = 0; q < n; q++) if ((L[q].big & BC_STILL) && of[q] < 0 && angle(P[i], D[q]) < .7) { still = 1; of[q] = i; break; } if (still) { memcpy(k->d, P[i], 24); k->last = t; k->shots++; k->shaky = t; continue; } }      // only dimmer, or it met another light
    float x, y; int in = place(b, m, P[i], &x, &y) && inside(b, x, y, 14 + (float)k->r * .4f);
    if (!in) { if (k->lit) { k->lit = 0; k->change = t; k->darkShots = 0; } k->away = 1; }
    else if (k->lit) { turned(k, k->last, t, 0, gapless && k->shots >= 3 && turn < 140, turn < 70); course(k); k->lit = 0; k->darkShots = 1; k->change = t; }
    else k->darkShots++;
    int mine = 0; for (int o = 0; o < BC_PLAYERS; o++) if (b->owner[o] == i && k->score[o] >= 1.8) mine = 1;
    if (!in) k->back = t; else if (k->away) { k->away = 0; k->from = t; for (int a = 0; a < 3; a++) k->v[a] = 0; for (int o = 0; o < BC_PLAYERS; o++) if (k->score[o] > 2.2) k->score[o] = 2.2; }      // looking there again: they are probably still there, the next change decides
    if (t - k->last > (mine ? 1600 : 520) || t - fmax(k->last, k->back) > 520 || (k->away && !mine && t - k->last > 250)) drop(b, i);
  }
  for (int j = 0; j < n; j++) if (of[j] < 0 && !(L[j].big & BC_STILL)) {
    int i = 0; while (i < TRACKS && b->tr[i].live) i++; if (i == TRACKS) break;
    Track *k = &b->tr[i]; memset(k, 0, sizeof *k); k->live = k->lit = k->shots = 1; memcpy(k->d, D[j], 24); k->r = L[j].r; k->strip = (L[j].big & (BC_LONG | BC_SOFT)) && turn < 60; k->born = k->last = k->change = k->from = t; k->born += i * 1e-4; k->fast = k->odd = k->shaky = -1e12; for (int o = 0; o < BC_PLAYERS; o++) k->done[o] = -1;
    // Nothing was here in the last pictures, and we were looking: it has just switched on.
    float x, y; if (gapless && !(L[j].big & BC_BEFORE) && place(b, b->m, D[j], &x, &y) && inside(b, x, y, 30 + L[j].r)) { turned(k, b->last, t, 1, turn < 140 && b->last - b->before < 60, turn < 70); k->turn[0].judged = 1; }      // can prove a player, but a light that merely appears isn't blinking
    for (int o = 0; o < BC_PLAYERS; o++) for (int e = 0; e < EDGES; e++) { const Edge *q = &b->edge[o][e]; if (b->edges[o] && q->k > k->done[o] && q->t + expect(b, o, q->on) + slack(b, o, q->on) < b->last) k->done[o] = q->k; }
    // A player was seen in this direction a moment ago, their flash is on right now, and no lamp is known here: it is them until the next change says otherwise.
    int lamp = 0; for (int a = 0; a < LAMPS; a++) if (b->lamp[a].t > t - 20000 && angle(b->lamp[a].d, D[j]) < 2.5) lamp = 1;
    if (lamp) k->blinks = 1;
    else { int who = -1, two = 0; for (int o = 0; o < BC_PLAYERS; o++) if (b->mem[o].ok && b->owner[o] < 0 && t - b->mem[o].t < 3000 && t - b->unrest > BC_UNREST && !(L[j].big & BC_BEFORE) && shining(b, o, t) == 1) { double q = L[j].r / b->mem[o].r; if (q < 2.2 && q > .45 && angle(b->mem[o].d, D[j]) < fmin(14, 3 + 9 * (t - b->mem[o].t) / 1000)) { if (who >= 0) two = 1; who = o; } } if (who >= 0 && !two) k->score[who] = 1.05f; }
  }
  // A light that stays on while a player's flash is off can't be that player.
  for (int i = 0; i < TRACKS; i++) { Track *k = &b->tr[i]; if (k->live && k->lit && k->shots > 1) { int all = 1, any = 0; for (int o = 0; o < BC_PLAYERS; o++) if (b->edges[o]) { any = 1; if (k->lost[o] < 1 || k->score[o] > 0) all = 0; }
    if ((any && all) || (k->blinks > 1 && t - k->odd < 500)) { int s = 0; for (int a = 0; a < LAMPS; a++) { if (b->lamp[a].t > -1e11 && angle(b->lamp[a].d, k->d) < 2.5) { s = a; break; } if (b->lamp[a].t < b->lamp[s].t) s = a; } memcpy(b->lamp[s].d, k->d, 24); b->lamp[s].t = t; } } }
  // Two players' lights meet: from here on either could be either, until their next changes tell them apart.
  for (int o = 0; o < BC_PLAYERS; o++) for (int p = o + 1; p < BC_PLAYERS; p++) {
    int i = b->owner[o], j = b->owner[p]; if (i < 0 || j < 0) { b->close[o][p] = 0; continue; }
    double apart = angle(P[i], P[j]), wide = atan2(b->tr[i].r + b->tr[j].r, f) * 57.3; int was = b->close[o][p], is = apart < 2.4 + wide + (was ? .8 : 0); b->close[o][p] = is;
    if (is != was) for (int q = 0; q < 2; q++) { Track *k = &b->tr[q ? j : i]; int me = q ? p : o, him = q ? o : p; if (k->score[me] > 1.2) k->score[me] = 1.2; if (k->score[him] < 0) k->score[him] = 0; k->lost[him] = 0; }
  }
  if (b->players > 2) for (int o = 0; o < BC_PLAYERS; o++) for (int i = 0; i < TRACKS; i++) { Track *k = &b->tr[i]; if (!k->live || k->score[o] < 1) continue; int now = due(b, o, t); if ((k->lit && now == 0) || (!k->lit && (now == 1 || k->away))) k->broke = t;
    if (!k->lit && !k->away) for (int j = 0; j < n; j++) if (!(L[j].big & BC_STILL) && of[j] != i && angle(D[j], P[i]) < 1.5 + atan2(L[j].r, f) * 57.3) k->broke = t; }      // dark, but something shines right there: that wasn't their flash going out
  b->before = b->last; b->last = t; memcpy(b->m, m, sizeof m); judge(b, t); pulses(b, t); if (b->dayOn) daylight(b, t); faint(b, t); glow(b, t);
  for (int o = 0; o < BC_PLAYERS; o++) { int i = b->owner[o]; if (i >= 0 && b->tr[i].lit && b->tr[i].score[o] >= 2.4) { memcpy(b->mem[o].d, b->tr[i].d, 24); b->mem[o].t = t; b->mem[o].r = b->tr[i].r; b->mem[o].ok = 1; } }
}
// ---------------------------------------------------------------- the second way to see a flash
// Every player reports exactly when their flash changes. So compare the picture just before that moment with the one just after it: what
// became brighter (or darker) there is their flash. It needs no neat round spot, so it works right in front of someone too, where the light
// is a glare over half the picture, runs into a white phone and a shirt that your own flash lights up, and never looks the same twice.
static void widest(const uint8_t *g, uint8_t *o) { static _Thread_local uint8_t a[GW * GH]; for (int y = 0; y < GH; y++) for (int x = 0; x < GW; x++) { int v = g[y * GW + x]; if (x && g[y * GW + x - 1] > v) v = g[y * GW + x - 1]; if (x < GW - 1 && g[y * GW + x + 1] > v) v = g[y * GW + x + 1]; a[y * GW + x] = v; }
  for (int y = 0; y < GH; y++) for (int x = 0; x < GW; x++) { int v = a[y * GW + x]; if (y && a[(y - 1) * GW + x] > v) v = a[(y - 1) * GW + x]; if (y < GH - 1 && a[(y + 1) * GW + x] > v) v = a[(y + 1) * GW + x]; o[y * GW + x] = v; } }
// How much a change counts by how bright it is there when the flash is on. A wall or ceiling that the flash lights up changes as well, but only the flash itself burns out.
int pulseTop = 246;      // a flash burns out, a wall or shirt it shines on doesn't. (Recordings of the screen are dimmer: the test on footage lowers it)
static const uint8_t *weights(void) { static uint8_t w[256]; if (!w[255]) for (int i = 0; i < 256; i++) w[i] = (uint8_t)(255 * pow(i / 255., 9)); return w; }
#ifndef CROSS_FAR
#define CROSS_FAR 5
#define CROSS_NEAR 1
#endif
#ifndef CROWD
#define CROWD 1.5
#endif
#define SURE -1      // how believable a circle has to be before it shows, see bc_targets
// A change: when, where, how strong, brighter or darker. slim: how much longer than wide. core: the hot middle. gain: how much more is burnt out there. rim: how much changed around it. dull: how bright it is there without the flash.
typedef struct { double t, sum, last, d[3], all, r, slim, core, gain, rim, dull; int on, n; } Flip;
#define DAY_LEAST 600      // the weakest change that counts
#define GLARE 60      // this many cells and more: the glare of a flash close by
#define SPLIT .8
#define GMAX .7      // what the brightest pixel of a cell counts
#define GCOUNT 1.5      // and how much of the cell is burnt out
#define CELL 10
static int peaks(const Beacon *b, const Past *now, const Past *old, Flip *out, int most) {
  static _Thread_local uint8_t wide[2][GW * GH], full[2][GW * GH]; widest(old->c, full[0]); widest(now->c, full[1]); static _Thread_local int sum[2][(GW + 1) * (GH + 1)], val[GW * GH];
  double s = b->w / GW < b->h / GH ? b->w / GW : b->h / GH, f = b->f / s, R[9]; widest(old->g, wide[0]); widest(now->g, wide[1]); const uint8_t *hot = weights();
  for (int i = 0; i < 3; i++) for (int j = 0; j < 3; j++) R[i * 3 + j] = dot(old->m + i * 3, now->m + j * 3);
  int seen = 0, n = 0; memset(sum, 0, sizeof sum);
  for (int y = 0; y < GH; y++) { double c = -(y + .5 - GH * .5) / f; int line[2] = {0}; for (int x = 0; x < GW; x++) { double a = (x + .5 - GW * .5) / f, z = R[6] * a + R[7] * c + R[8]; int q = y * GW + x, v[2] = {0};
      if (z > .1) { int u = (int)floor(GW * .5 + f * (R[0] * a + R[1] * c + R[2]) / z), w = (int)floor(GH * .5 - f * (R[3] * a + R[4] * c + R[5]) / z); if (u >= 0 && w >= 0 && u < GW && w < GH) { seen++; int o = w * GW + u; 
        v[1] = now->g[q] - wide[0][o] - 16; v[0] = old->g[o] - wide[1][q] - 16; v[1] = v[1] < 0 ? 0 : v[1] * hot[now->g[q]] >> 8; v[0] = v[0] < 0 ? 0 : v[0] * hot[old->g[o]] >> 8; int c1 = now->c[q] - full[0][o] - CELL, c0 = old->c[o] - full[1][q] - CELL; v[1] = v[1] * GMAX + (c1 > 0 ? c1 * GCOUNT : 0); v[0] = v[0] * GMAX + (c0 > 0 ? c0 * GCOUNT : 0); if (v[1] > 255) v[1] = 255; if (v[0] > 255) v[0] = 255; } }
      for (int k = 0; k < 2; k++) { line[k] += v[k]; sum[k][(y + 1) * (GW + 1) + x + 1] = sum[k][y * (GW + 1) + x + 1] + line[k]; } } }
  if (seen < GW * GH / 3) return 0;
#define BOX2(S, X, Y, H) (S[((Y) + (H) + 1 > GH ? GH : (Y) + (H) + 1) * (GW + 1) + ((X) + (H) + 1 > GW ? GW : (X) + (H) + 1)] - S[((Y) - (H) < 0 ? 0 : (Y) - (H)) * (GW + 1) + ((X) + (H) + 1 > GW ? GW : (X) + (H) + 1)] - S[((Y) + (H) + 1 > GH ? GH : (Y) + (H) + 1) * (GW + 1) + ((X) - (H) < 0 ? 0 : (X) - (H))] + S[((Y) - (H) < 0 ? 0 : (Y) - (H)) * (GW + 1) + ((X) - (H) < 0 ? 0 : (X) - (H))])
  for (int on = 0; on < 2; on++) { const int *S = sum[on], *O = sum[!on];
    // Something that only moved is brighter on one side and darker on the other: take that off.
    for (int y = 0; y < GH; y++) for (int x = 0; x < GW; x++) val[y * GW + x] = BOX2(S, x, y, 7) ? 3 * BOX2(S, x, y, 1) + 2 * BOX2(S, x, y, 3) + BOX2(S, x, y, 7) - 2 * BOX2(O, x, y, 3) - BOX2(O, x, y, 7) : 0;
    for (int k = 0; k < most; k++) { int best = DAY_LEAST, bi = -1; for (int i = 0; i < GW * GH; i++) if (val[i] > best) best = val[i], bi = i; if (bi < 0) break;
      int bx = bi % GW, by = bi / GW; double mx = 0, my = 0, mm = 0, xx = 0, yy = 0, xy = 0; int area = 0, half = 8;
      for (int again = 0; again < 2; again++) { mx = my = mm = xx = yy = xy = 0; area = 0;
        for (int y = by - half < 0 ? 0 : by - half; y <= by + half && y < GH; y++) for (int x = bx - half < 0 ? 0 : bx - half; x <= bx + half && x < GW; x++) { int v = S[(y + 1) * (GW + 1) + x + 1] - S[y * (GW + 1) + x + 1] - S[(y + 1) * (GW + 1) + x] + S[y * (GW + 1) + x]; area += v > 60; double w = (double)v * v; mx += w * (x + .5); my += w * (y + .5); mm += w; w = v; xx += w * (x - bx) * (x - bx); yy += w * (y - by) * (y - by); xy += w * (x - bx) * (y - by); }
        if (area < GLARE || most < 4 || half > 8) break; half = 14; }      // a glare from close by: look at all of it, or one flash becomes several places next to each other
      int clearing = half > 8 ? 10 + (int)(sqrt(area / 3.14159) * SPLIT) : 10;
      for (int y = by - clearing < 0 ? 0 : by - clearing; y <= by + clearing && y < GH; y++) for (int x = bx - clearing < 0 ? 0 : bx - clearing; x <= bx + clearing && x < GW; x++) val[y * GW + x] = 0;
      if (mm <= 0) continue; double a = (mx / mm - GW * .5) / f, c = -(my / mm - GH * .5) / f; Flip *z = &out[n++]; memset(z, 0, sizeof *z); for (int i = 0; i < 3; i++) z->d[i] = now->m[6 + i] + now->m[i] * a + now->m[3 + i] * c; unit(z->d); z->all = best; z->core = BOX2(S, bx, by, 1);
      // gain: how much more is burnt out right there. rim: how much changed around it, brighter or darker. A door or a sleeve that moved changes all along its edge, a flash only in one round spot.
      { double a2 = (bx + .5 - GW * .5) / f, c2 = -(by + .5 - GH * .5) / f, z2 = R[6] * a2 + R[7] * c2 + R[8]; int u = (int)floor(GW * .5 + f * (R[0] * a2 + R[1] * c2 + R[2]) / z2), w2 = (int)floor(GH * .5 - f * (R[3] * a2 + R[4] * c2 + R[5]) / z2);
        for (int j = -6; j < 7; j++) for (int i = -6; i < 7; i++) { int x = bx + i, y = by + j, X = u + i, Y = w2 + j; if (x < 0 || y < 0 || X < 0 || Y < 0 || x >= GW || y >= GH || X >= GW || Y >= GH) continue; double v = (double)now->c[y * GW + x] - old->c[Y * GW + X]; if (!on) v = -v; if (abs(i) < 3 && abs(j) < 3) { z->gain += v; z->dull += (on ? old->g[Y * GW + X] : now->g[y * GW + x]) / 25.; } else if (abs(i) > 3 || abs(j) > 3) z->rim += fabs(v); } } z->r = sqrt((area + 1) / 3.14159) * s; { double h = (xx + yy) / 2, g = sqrt((xx - yy) * (xx - yy) / 4 + xy * xy); z->slim = sqrt((h + g) / fmax(h - g, h * .001)); } z->on = on; z->t = (now->t + old->t) / 2; } }
  return n;
}
#define ODD .65      // changed the wrong way round: no circle before it has been right twice more
#define SPOT_KEEP .8      // what is left of the evidence at the next change
#define SPOT_MISS .6      // and if nothing changed there
#define SPOT_WRONG .5      // or if it changed the other way round, as things do that only move
#define SPOT_CORE 60      // a flash has a small hot middle, a wall it shines on doesn't
#define SPOT_CLEAR 1.25      // how much more evidence than any other place
#define SHOW_TWO 6      // the evidence it takes for a circle after two changes
#define SHOW_MORE 5      // and later
#define SWAY 100      // degrees a second: turning that fast, a change counts half
#define STAY 4      // changes in a row: such a circle stays until the next change
#define SHARE .45      // a place with less evidence than that is no rival
// How much one change says. core, gain, rim, dull: see Flip.
static double worth(const Flip *f) { double w = 2 + .6 * log2(1 + f->core / 100) + .4 * log2(1 + fmax(0, f->gain) / 50) + .6 * log2(1 + f->all / 3000) - .42 * log2(1 + f->rim / 50) - .3 * (f->slim > 1.7) - .8 * f->dull / 100; return fmax(.1, w); }
// Of two that always change together, the one further above or below eye level is the reflection: in a door frame, on the ceiling or the floor.
static double looks(const Flip *f) { double up = fabs(asin(fmax(-1, fmin(1, f->d[2])))) * 57.3; return 1.4 * log2(1 + fmax(0, f->gain) / 50) - .85 * log2(1 + f->rim / 50) - 2.5 * f->dull / 100 - .5 * fmin(3, log2(f->slim)) - .15 * fmax(0, up - 4); }
static void ahead(const Spot *q, double t, double *d) { double s = fmin(fmax(t - q->t, 0), 400) / 1000; for (int i = 0; i < 3; i++) d[i] = q->d[i] + q->v[i] * s; unit(d); }
static void pulses(Beacon *b, double t) {
  for (int o = 0; o < BC_PLAYERS; o++) { if (o == b->me || !b->edges[o]) continue; Pulse *p = &b->pulse[o]; int fresh = 0;
    for (int bank = 0; bank < 2; bank++) { Spot *S = b->spot[o][bank]; double off = b->prior[o][0] > 0 ? b->prior[o][0] : 40, on = b->prior[o][1] > 0 ? b->prior[o][1] : 40;
      // What was learned about the delay may be wrong. While it is far from what the phones say about themselves, that is tried as well.
      if (bank && fabs(expect(b, o, 0) - off) < 22 && fabs(expect(b, o, 1) - on) < 22) { memset(S, 0, sizeof b->spot[o][1]); if (b->bank[o]) { b->bank[o] = 0; b->lead[o] = -1; } b->spotDone[o][1] = b->spotDone[o][0]; continue; }
      for (long k = b->spotDone[o][bank] + 1 > b->top[o] - EDGES + 1 ? b->spotDone[o][bank] + 1 : b->top[o] - EDGES + 1; k <= b->top[o]; k++) {
        const Edge *e = k >= 0 ? edgeAt(b, o, k) : 0; if (!e) continue; double at = e->t + (bank ? e->on ? on : off : expect(b, o, e->on)), room = b->lags[o][e->on] >= 3 || b->prior[o][e->on] > 0 ? 13 : 30; if (t < at + room || (e->plan && b->spotTried[o][bank] == k && t < at + BC_WAIT)) break;
        if (e->plan && b->spotTried[o][bank] == k) { b->spotDone[o][bank] = k; continue; } b->spotTried[o][bank] = k;
        const Past *A = 0, *B = 0; for (int i = 0; i < PAST && i < b->pasts; i++) { const Past *q = &b->past[i]; if (q->t <= at - room && (!A || q->t > A->t)) A = q; if (q->t >= at + room && (!B || q->t < B->t)) B = q; }
        if (!A || !B || at - A->t > 90 || B->t - at > 90) { if (!e->plan) b->spotDone[o][bank] = k; continue; }
        Flip F[2 * 4]; double sway = angle(A->m + 6, B->m + 6) / (B->t - A->t) * 1000; int n = peaks(b, B, A, F, 4), of[2 * 4], got[SPOTS]; memset(of, -1, sizeof of); memset(got, -1, sizeof got); const Past *lit = e->on ? B : A;
        for (int i = 0; i < n; i++) if (F[i].core < SPOT_CORE) F[i].on = -1;
        // Which change belongs to which place: the closest pair first.
        for (;;) { double least = 1; int bi = -1, bs = 0; for (int i = 0; i < n; i++) if (F[i].on == e->on && of[i] < 0) for (int q = 0; q < SPOTS; q++) if (S[q].e > 0 && got[q] < 0) { double d[3], s = fmin(fmax(lit->t - S[q].t, 0), 400) / 1000; ahead(&S[q], lit->t, d); double a = angle(d, F[i].d) / (3 + atan2(fmax(F[i].r, S[q].r), b->f) * 57.3 * .7 + s * (S[q].hits < 2 ? 25 : 14)); if (a < least) least = a, bi = i, bs = q; } if (bi < 0) break; of[bi] = bs; got[bs] = bi; }
        if (e->plan && (b->bank[o] != bank || b->lead[o] < 0 || got[b->lead[o]] < 0)) break;      // only announced: wait for the report before it counts against anyone
        b->spotDone[o][bank] = k; fresh = 1; if (bank == b->bank[o]) { int loose = 0; for (int i = 0; i < n; i++) loose += of[i] < 0; b->churn[o] += (loose - b->churn[o]) * .3; }
        for (int q = 0; q < SPOTS; q++) { Spot *z = &S[q]; if (z->e <= 0) continue; if (got[q] >= 0) { const Flip *f = &F[got[q]]; double s = (lit->t - z->t) / 1000, d[3]; ahead(z, lit->t, d); if (s > .1 && s < .6) for (int i = 0; i < 3; i++) z->v[i] += ((f->d[i] - z->d[i]) / s - z->v[i]) * (z->hits == 1 ? 1 : .6); else if (s >= .6) memset(z->v, 0, sizeof z->v);
            memcpy(z->d, f->d, 24); z->r += (f->r - z->r) * .5; z->t = lit->t; z->w = worth(f) / (1 + sway / SWAY); z->e = z->e * SPOT_KEEP + z->w; z->look += (looks(f) - z->look) * (z->hits < 3 ? .5 : .3); z->hits++; z->miss = 0; z->odd *= .8; z->extra *= .8; continue; }
          double d[3]; float x, y; ahead(z, lit->t, d); int in = place(b, lit->m, d, &x, &y) && inside(b, x, y, 20), wrong = 0; for (int i = 0; i < n; i++) if (F[i].on == !e->on && angle(d, F[i].d) < 3 + atan2(fmax(F[i].r, z->r), b->f) * 57.3 * .5) wrong = 1;
          z->e *= wrong ? SPOT_WRONG : in ? SPOT_MISS : SPOT_KEEP; if (in) z->miss++; z->odd = z->odd * .8 + wrong; if (z->e < .5 || (in && z->miss > 3) || lit->t - z->t > 1500) memset(z, 0, sizeof *z); }
        for (int i = 0; i < n; i++) if (F[i].on == e->on && of[i] < 0) { int q = 0; for (int c = 1; c < SPOTS; c++) if (S[c].e < S[q].e) q = c; double w = worth(&F[i]) / (1 + sway / SWAY); if (S[q].e > w) continue; S[q] = (Spot){.t = lit->t, .born = lit->t, .r = F[i].r, .e = w, .w = w, .look = looks(&F[i]), .hits = 1}; memcpy(S[q].d, F[i].d, 24); if (b->lead[o] == q && b->bank[o] == bank) b->lead[o] = -1; }
      } }
    if (fresh) { // Who leads now, and is it clear?
      int bb = -1, bq = 0; double top = 0; for (int bank = 0; bank < 2; bank++) for (int q = 0; q < SPOTS; q++) { const Spot *z = &b->spot[o][bank][q]; double e = z->e * (b->lead[o] == q && b->bank[o] == bank ? 1.1 : 1); if (z->e > 0 && e > top) top = e, bb = bank, bq = q; }
      int clear = 1; if (bb >= 0) { const Spot *S = b->spot[o][bb]; double most = 0; int first = -1, had = b->bank[o] == bb ? b->lead[o] : -1; for (int q = 0; q < SPOTS; q++) if (S[q].hits > 2 && S[q].miss < 2 && S[q].e > S[bq].e * SHARE) { double v = S[q].e * .15 + S[q].look + (q == had ? .4 : 0); if (first < 0 || v > most) most = v, first = q; }
        if (first >= 0) { bq = first; for (int q = 0; q < SPOTS; q++) if (q != bq && S[q].e > S[bq].e / SPOT_CLEAR && (S[q].hits < 3 || S[q].e * .15 + S[q].look > most - .4)) clear = 0; } else for (int q = 0; q < SPOTS; q++) if (q != bq && S[q].e > S[bq].e / SPOT_CLEAR) clear = 0; }
      if (bb < 0) { p->hits = 0; b->lead[o] = -1; }
      else { const Spot *z = &b->spot[o][bb][bq];
        if (b->lead[o] != bq || b->bank[o] != bb) p->seen = 0; b->lead[o] = bq; b->bank[o] = bb; memcpy(p->v, z->v, 24); if (p->t != z->t || p->born != z->born) memcpy(p->d, z->d, 24); memcpy(p->at, z->d, 24); p->t = z->t; p->born = z->born; p->r = z->r; p->hits = z->hits; p->miss = z->miss; p->sure = clear; p->weak = z->e < (z->hits < 3 ? SHOW_TWO : SHOW_MORE) || z->odd > ODD; if (p->hits > 2 && p->sure) { memcpy(p->kept, p->d, 24); p->keptT = p->t; }
        if (bb == 1 && z->hits > 3 && p->sure) for (int i = 0; i < 2; i++) b->lags[o][i] = 0; } }      // the phones were right about the delay: forget what was learned
    // Between two flashes: while it shines, stay on the brightest part of it.
    if (p->hits && b->pasts && shining(b, o, t) == 1 && t - p->t < 330) { const Past *n = &b->past[(b->pasts - 1) % PAST]; double s = b->w / GW < b->h / GH ? b->w / GW : b->h / GH; float x, y; int found = 0; const uint8_t *hot = weights(); if (n->t == t && place(b, n->m, p->d, &x, &y)) { int cx = x / s, cy = y / s; for (int step = 0; step < 3; step++) { double mx = 0, my = 0, mm = 0; for (int j = cy - 5; j <= cy + 5; j++) for (int i = cx - 5; i <= cx + 5; i++) if (i >= 0 && j >= 0 && i < GW && j < GH) { double w = n->g[j * GW + i] >= pulseTop ? hot[n->g[j * GW + i]] : 0; mx += w * (i + .5); my += w * (j + .5); mm += w; } if (mm < 1) { found = 0; break; } found = 1; x = mx / mm * s; y = my / mm * s; if (cx == (int)(x / s) && cy == (int)(y / s)) break; cx = x / s; cy = y / s; }
      double old[3]; memcpy(old, p->d, 24);
      double a = (x - b->w * .5) / b->f, c = -(y - b->h * .5) / b->f, d[3]; for (int i = 0; i < 3; i++) d[i] = n->m[6 + i] + n->m[i] * a + n->m[3 + i] * c; unit(d); for (int i = 0; i < 3; i++) p->d[i] += (d[i] - p->d[i]) * .5; if (found && angle(d, old) < 1.5 + atan2(p->r, b->f) * 57.3 * .7) { unit(p->d); p->seen = t; } else memcpy(p->d, old, 24); } }
  }
}
// ---------------------------------------------------------------- by day
#define DAY_NEAR 3      // degrees: changes this close together are at one place
#define DAY_LONG 1700      // ms: how far it looks back
#define DAY_AGE 700      // ms: newer changes count more
#define DAY_TURN 110      // degrees a second: turning faster, everything seems to change
#define DAY_ROOM 22      // ms: how exactly a change has to fit
#define DAY_ROOM3 16      // the same with three or more players
#define DAY_BAD .3      // what a change at any other moment costs
#define DAY_BAD3 1      // the same with three or more players
#define DAY_SLIM 1.7      // longer than that is a reflection in a frame or on the floor
#define DAY_STRIP .2      // what such a strip is worth
#define DAY_UNIT 1200
#define DAY_SPOT 1500      // what a small neat spot is worth
#define DAY_SHOW 5      // as much as it takes for a circle
#define DAY_MARGIN 1.4      // and for a proven one: how much better than any other place
#define DAY_OWN 40      // ms: a delay this close to what this phone's own flash would do is never believed
#define DAY_SHIFT 12
#define DAY_STEP3 2.3
#define DAY_KEPT .98      // how slowly the evidence for a delay fades
#define DAY_MEAN 1.3
#define DAY_VOTES 25      // enough evidence for a delay
#define DAY_FEW 8      // or this much, if it is twice that of any other
#define DAY_CLEAR 2
#define DAY_BETTER 1.3
// In daylight the picture is full of things as bright as a flash: windows, white doors, and door frames and hands that the flash itself lights up. And
// if the delay was once learned wrong from such a thing, a flash never came at the expected moment again. So by day a third way is added, that
// first notes everything that suddenly became brighter or darker, wherever and whenever, and only then asks: which place changes in the rhythm of
// a player, at whatever delay, and at no other time? Only used after bc_day(b, 1). Without it not one line above behaves differently.
enum { FLIPS = 72, PEAKS = 3, LAGS = 15 };
typedef struct { double d[3], v[3], at, r, seen, lag, power; int state, sure, hits; double born, bornAt, bornD[3]; } Found;
struct Day { Flip f[FLIPS]; int n; Found who[BC_PLAYERS]; double vote[BC_PLAYERS][LAGS], asked[BC_PLAYERS]; };
static double weight(const Flip *f) { return (f->slim > DAY_SLIM ? DAY_STRIP : 1) * log2(1 + f->all / DAY_UNIT); }
static double bound(const Beacon *b, const Flip *a, const Flip *c) { return DAY_NEAR + atan2(fmax(a->r, c->r), b->f) * 57.3 * .7 + fmin(7, fabs(a->t - c->t) * .012); }
// The change of player o that belongs to a moment, if there is one. room: ms
static const Edge *moment(const Beacon *b, int o, double t, int on, double room) { const Edge *r = 0; for (int i = 0; i < EDGES; i++) { const Edge *e = &b->edge[o][i]; if (e->k >= 0 && e->on == on && fabs(e->t - t) < room) { room = fabs(e->t - t); r = e; } } return r; }
// The place that changed at the most moments of player o, if what they do is seen L ms later. live: the changes of the last seconds, near: which of them are at one place
typedef struct { double score, mine, second, late; int at, hits, both, last; } Rhythm;
static Rhythm rhythm(const Beacon *b, int o, double L, const int *live, int n, uint8_t near[FLIPS][FLIPS], const uint8_t *own) {
  const Flip *F = b->day->f; const Edge *of[FLIPS]; Rhythm r = {0, 0, 0, 0, -1, 0, 0, -1}; int many = b->players > 2; double room = many ? DAY_ROOM3 : DAY_ROOM; for (int i = 0; i < n; i++) of[i] = moment(b, o, F[live[i]].t - L, F[live[i]].on, room);
  for (int i = 0; i < n; i++) { if (!of[i]) continue; double part[EDGES] = {0}, bad = 0, late = 0, sum = 0; int last = i;
    for (int j = 0; j < n; j++) { if (!near[i][j]) continue; const Flip *g = &F[live[j]]; double v = weight(g) * exp((g->t - b->last) / DAY_AGE); if (!of[j]) { if (!own[j]) bad += v; continue; }
      int k = of[j]->k % EDGES; if (v > part[k]) part[k] = v; late += (g->t - of[j]->t) * v; sum += v; const Flip *l = &F[live[last]]; if (g->t > l->t + 40 || (fabs(g->t - l->t) <= 40 && g->all > l->all)) last = j; }
    double good = 0; int c = 0, kinds = 0; for (int k = 0; k < EDGES; k++) if (part[k] > 0) { good += part[k]; c++; kinds |= 1 << b->edge[o][k].on; }
    double score = good - (many ? DAY_BAD3 : DAY_BAD) * bad; if (c < 2) score *= .5; if (kinds != 3) score *= .7; if (score > r.score) r = (Rhythm){score, good, 0, late / sum, i, c, kinds == 3, last}; }
  if (r.at >= 0) { double part[EDGES] = {0}; for (int j = 0; j < n; j++) if (of[j] && !near[r.at][j]) { int k = of[j]->k % EDGES; double v = weight(&F[live[j]]) * exp((F[live[j]].t - b->last) / DAY_AGE); if (v > part[k]) part[k] = v; } for (int k = 0; k < EDGES; k++) r.second += part[k]; }
  return r;
}
// Between two changes: while the flash is on, its middle is what is bright now and wasn't when it was last off. A window next to it was bright then too.
static void follow(Beacon *b, const Past *now, int o, Found *w, double t) {
  const Edge *l = 0, *was = 0; double L = w->sure ? w->lag : expect(b, o, 1); for (int i = 0; i < EDGES; i++) { const Edge *e = &b->edge[o][i]; if (e->k >= 0 && e->t + L < t - 12 && (!l || e->k > l->k)) l = e; }
  if (!l || !l->on || t > l->t + L + BC_DARK - 8) return; was = edgeAt(b, o, l->k - 1); double from = was ? was->t : l->t - BC_DARK; const Past *dark = 0;
  for (int i = 0; i < PAST && i < b->pasts; i++) { const Past *q = &b->past[i]; if (q->t > from + L + 22 && q->t < l->t + L - 14 && (!dark || q->t > dark->t)) dark = q; } if (!dark) return;
  double s = b->w / GW < b->h / GH ? b->w / GW : b->h / GH, f = b->f / s, R[9], p[3], u = fmin(fmax(t - w->seen, 0), 250) / 1000; float x, y; for (int i = 0; i < 3; i++) p[i] = w->d[i] + w->v[i] * u; unit(p); if (!place(b, now->m, p, &x, &y)) return;
  for (int i = 0; i < 3; i++) for (int j = 0; j < 3; j++) R[i * 3 + j] = dot(dark->m + i * 3, now->m + j * 3);
  const uint8_t *hot = weights(); double fx = x / s, fy = y / s, mm = 0; int wide = 4 + (int)fmin(8, w->r / s);
  for (int step = 0; step < 3; step++) { double mx = 0, my = 0; mm = 0; for (int j = (int)fy - wide; j <= (int)fy + wide; j++) for (int i = (int)fx - wide; i <= (int)fx + wide; i++) if (i >= 0 && j >= 0 && i < GW && j < GH) { int g = now->g[j * GW + i]; double a = (i + .5 - GW * .5) / f, c = -(j + .5 - GH * .5) / f, z = R[6] * a + R[7] * c + R[8]; if (z < .1) continue; int q = (int)floor(GW * .5 + f * (R[0] * a + R[1] * c + R[2]) / z), r = (int)floor(GH * .5 - f * (R[3] * a + R[4] * c + R[5]) / z), most = 0;
      for (int h = r - 1; h <= r + 1; h++) for (int k = q - 1; k <= q + 1; k++) if (k >= 0 && h >= 0 && k < GW && h < GH && dark->g[h * GW + k] > most) most = dark->g[h * GW + k]; double v = g - most - 16; if (v <= 0) continue; v = v * hot[g] / 255; v *= v; mx += v * (i + .5); my += v * (j + .5); mm += v; }
    if (mm < 900) return; mx /= mm; my /= mm; int same = fabs(mx - fx) < .5 && fabs(my - fy) < .5; fx = mx; fy = my; if (same) break; }
  double a = (fx - GW * .5) / f, c = -(fy - GH * .5) / f, d[3]; for (int i = 0; i < 3; i++) d[i] = now->m[6 + i] + now->m[i] * a + now->m[3 + i] * c; unit(d);
  double dt = (t - w->seen) / 1000; for (int i = 0; i < 3; i++) { if (dt > .008 && dt < .06) w->v[i] += ((d[i] - p[i]) / dt * .5 - 0) * .12; w->d[i] = p[i] + (d[i] - p[i]) * .6; } double sp = sqrt(dot(w->v, w->v)); if (sp > 1.2) for (int i = 0; i < 3; i++) w->v[i] *= 1.2 / sp; unit(w->d); w->seen = t;
}
static void daylight(Beacon *b, double t) {
  struct Day *y = b->day; const Past *now = &b->past[(b->pasts - 1) % PAST], *old = 0; if (!b->pasts || now->t != t) return;
  for (int i = 0; i < PAST && i < b->pasts; i++) { const Past *q = &b->past[i]; double a = t - q->t; if (a > 38 && a < 90 && (!old || fabs(a - 50) < fabs(t - old->t - 50))) old = q; }
  double turn = old ? angle(now->m + 6, old->m + 6) / (t - old->t) * 1000 : 0; Flip p[2 * PEAKS + 10]; int n = old && turn < DAY_TURN ? peaks(b, now, old, p, PEAKS) : 0;
  // A small neat spot far away: the first way notices it better.
  for (int i = 0; i < TRACKS && n < 2 * PEAKS + 10; i++) { const Track *k = &b->tr[i]; if (!k->live || !k->turns || k->away) continue; const Turn *u = &k->turn[(k->turns - 1) % TURNS]; if (u->hi != t || !u->clean || k->strip > .5) continue;
    Flip *z = &p[n++]; memset(z, 0, sizeof *z); memcpy(z->d, k->d, 24); z->t = (u->lo + u->hi) / 2; z->r = k->r; z->on = u->on; z->all = DAY_SPOT * (1 + pow(k->r / 12, 2)); }
  for (int i = 0; i < n; i++) { Flip *z = 0; for (int j = 0; j < FLIPS; j++) { Flip *q = &y->f[j]; if (q->n && q->on == p[i].on && t - q->last < 40 && p[i].t - q->t < 60 && angle(q->d, p[i].d) < DAY_NEAR + atan2(q->r, b->f) * 57.3 * .7 && (!z || q->last > z->last)) z = q; }
    if (!z) { z = &y->f[y->n++ % FLIPS]; *z = p[i]; z->n = 0; z->sum = z->t = 0; }
    double w = p[i].all; z->t = (z->t * z->sum + p[i].t * w) / (z->sum + w); z->sum += w; z->n++; z->last = t; if (p[i].all > z->all || z->n == 1) { z->all = p[i].all; z->r = p[i].r; z->slim = p[i].slim; memcpy(z->d, p[i].d, 24); } }
  static _Thread_local uint8_t near[FLIPS][FLIPS], own[FLIPS]; int live[FLIPS], m = 0, me = b->me; double mine = me >= 0 && b->prior[me][1] > 0 ? (b->prior[me][0] + b->prior[me][1]) / 2 : 40;
  for (int i = 0; i < FLIPS; i++) if (y->f[i].n && t - y->f[i].t < DAY_LONG) live[m++] = i;
  for (int i = 0; i < m; i++) { const Flip *f = &y->f[live[i]]; near[i][i] = 1; for (int j = 0; j < i; j++) near[i][j] = near[j][i] = angle(f->d, y->f[live[j]].d) < bound(b, f, &y->f[live[j]]);
    own[i] = me >= 0 && b->edges[me] && moment(b, me, f->t - mine, f->on, 24); }          // what changes at the moments of this phone's own flash is what this flash lights up: it says nothing about anyone else
  for (int o = 0; o < BC_PLAYERS; o++) { if (o == me || !b->edges[o]) continue; Found *w = &y->who[o]; double base = b->prior[o][1] > 0 ? (b->prior[o][0] + b->prior[o][1]) / 2 : 40; int many = b->players > 2;
#define DELAY(h) (base + ((h) - LAGS / 2) * (many ? DAY_STEP3 : 12.) + (many ? 0 : DAY_SHIFT))
    // The delay between two phones stays the same, so every change adds to what is known about it. A delay that was believed for a while and is wrong loses to the right one within seconds.
    if (t - y->asked[o] > 170) { y->asked[o] = t; double s[LAGS], all = 0; int c = 0, best = -1; for (int h = 0; h < LAGS; h++) { double L = DELAY(h); s[h] = -1;
        if (me >= 0 && b->edges[me]) { int same = 0; for (int i = 0; i < EDGES && !same; i++) { const Edge *e = &b->edge[o][i]; if (e->k >= 0 && moment(b, me, e->t + L - mine, e->on, DAY_OWN)) same = 1; } if (same) continue; }          // that would be this phone's own flash in a door or a mirror
        s[h] = rhythm(b, o, L, live, m, near, own).score; all += s[h]; c++; }
      for (int h = 0; h < LAGS; h++) { double *v = &y->vote[o][h]; *v *= DAY_KEPT; if (s[h] < 0) { *v = 0; continue; } *v += fmax(0, s[h] - all / c * DAY_MEAN); if (best < 0 || *v > y->vote[o][best]) best = h; }
      double next = 0; if (best >= 0) for (int h = 0; h < LAGS; h++) if (fabs(DELAY(h) - DELAY(best)) > (many ? 9 : 28)) next = fmax(next, y->vote[o][h]);
      if (best >= 0 && (y->vote[o][best] > DAY_VOTES || (y->vote[o][best] > DAY_FEW && y->vote[o][best] > next * DAY_CLEAR))) { double had = 0; if (w->sure) for (int h = 0; h < LAGS; h++) if (fabs(DELAY(h) - w->lag) < (many ? 2 : 9) && y->vote[o][h] > had) had = y->vote[o][h]; if (!w->sure || (fabs(DELAY(best) - w->lag) > (many ? 8 : 20) && y->vote[o][best] > had * DAY_BETTER)) { w->lag = DELAY(best); w->sure = 1; } } }
    Rhythm r = rhythm(b, o, w->sure ? w->lag : base, live, m, near, own); w->hits = r.hits; w->state = 0; if (r.at < 0) continue;
    const Flip *new = &y->f[live[r.last]]; if (w->sure && r.hits >= 4 && r.both) w->lag += .1 * fmax(-10, fmin(10, r.late - w->lag)); 
    w->power = r.score; w->state = r.hits >= 3 && r.both && r.mine > r.second * DAY_MARGIN ? 2 : r.hits >= 2 && r.score > DAY_SHOW ? 1 : 0; if (!w->sure && w->state) w->state--; if (t - new->t > 175 * 2 + 90) w->state = 0;
    if (new->t > w->at) { double s = (new->t - w->at) / 1000; if (s < .6 && s > .05 && angle(w->d, new->d) < 12) for (int i = 0; i < 3; i++) w->v[i] += ((new->d[i] - w->d[i]) / s - w->v[i]) * .4; else w->v[0] = w->v[1] = w->v[2] = 0; w->at = new->t; memcpy(w->d, new->d, 24); w->seen = t; w->r = new->r; }
    // The delay is known now: the two older ways may use it too, whatever they had learned. Only with three or more: a wrong delay found here blinded every other way for a whole match (the two recordings of 29 December).
    if (w->sure && b->players > 2) for (int i = 0; i < 2; i++) if (b->lags[o][i] < 3 || fabs(b->lag[o][i] - w->lag) > 22) { b->lag[o][i] = w->lag; b->dev[o][i] = 9; b->lags[o][i] = 3; }
    if (w->state) follow(b, now, o, w, t);
  }
}
// ---------------------------------------------------------------- a flash that hardly stands out
// In front of a window, on a white wall or a white phone nothing burns out more when the flash comes on: everything there is nearly white already, and the ways above only trust what burns out.
// (Recordings of a match by day: that is where most circles went missing.) But that place is a little brighter after every moment their flash comes on, and a little darker after every moment it goes off.
// So for every place the changes at their moments are added up, along the way they may have walked in between. Something that only moves is brighter on one side and darker on the other: that is taken off.
typedef struct { float sum[GW * GH]; double t, m[9]; long done; int n; } Faint;
typedef struct { double d[3], v[3], t, born, score, second, amp; int hits, n; double sure, odd, real, base, bornD[3], bornAt, bornIs, seen, used; } Hunch;      // sure: how believable it is, odd: how much it changes there while the flash should be steady, real: how much of the change is left when what was there may have moved a little, base: how bright it is around there without the flash
struct Seep { Faint f[BC_PLAYERS]; Hunch who[BC_PLAYERS]; };
#define FAINT_KEEP .82      // what is left of the sum at the next change
#define FAINT_STEP 3      // cells they may have moved in between
#define FAINT_FLOOR 2      // levels of brightness that are only noise
#define FAINT_NOISE 2.5      // times what changes everywhere in the picture
#define FAINT_EDGE .1      // and times how steep the picture is there: a small error of the motion sensor changes it
#define FAINT_MOST 5      // what one change can say at most
#define FAINT_WIDE 2      // how much a change of everything around it takes off
#define FAINT_MOVED 1      // and a change the other way round next to it
static void seepFresh(Beacon *b, int o) { if (b->seep) for (int i = 0; i < BC_PLAYERS; i++) if (o < 0 || i == o) { b->seep->f[i].n = 0; b->seep->f[i].done = -1; b->seep->f[i].t = -1e12; memset(&b->seep->who[i], 0, sizeof(Hunch)); b->seep->who[i].t = b->seep->who[i].seen = b->seep->who[i].used = -1e12; } }
#define FAINT_SHOW .3      // believable enough for a circle, when nothing else has found them
#define FAINT_SURE 3.3      // for a proven one
#define FAINT_OVER 2      // and to overrule what the other ways found somewhere else
#define FAINT_MAYBE .8      // or only took for possible
#define FAINT_FAST 10      // degrees a second: someone who moves that fast
#define FAINT_BRIEF 260      // is shown for so long after a change, unless another way follows them
#define FAINT_ODD 1.5      // what it costs to change in between
#define FAINT_FIRST 1      // more than that after a single change
#define FAINT_REAL 1.5      // and what it costs when a lamp that moved a little would explain it
#define FAINT_HITS 4      // changes in a row, at least, for a proven circle
#define FAINT_LOUD 15      // levels brighter: a light that stands out
#define FAINT_ROW 4      // changes in a row for such a light
#define FAINT_CALM .5
#define FAINT_BASE 40      // a place at least so bright: anywhere darker a flash stands out, and the other ways are better
#define FAINT_DIM .8      // the camera has hardly been turned down: a dark room, and then it has to be 90
static void average(const Beacon *b, double from, double to, const double *m, float *out) {      // the mean of the pictures between two moments, turned to how the phone was held at m
  static _Thread_local uint8_t n[GW * GH]; memset(out, 0, sizeof(float) * GW * GH); memset(n, 0, sizeof n); double s = b->w / GW < b->h / GH ? b->w / GW : b->h / GH; float f = b->f / s;
  for (int i = 0; i < PAST && i < b->pasts; i++) { const Past *q = &b->past[i]; if (q->t < from || q->t > to) continue; float R[9]; for (int x = 0; x < 3; x++) for (int y = 0; y < 3; y++) R[x * 3 + y] = dot(q->m + x * 3, m + y * 3);
    for (int y = 0; y < GH; y++) { float c = -(y + .5f - GH * .5f) / f; for (int x = 0; x < GW; x++) { float a = (x + .5f - GW * .5f) / f, z = R[6] * a + R[7] * c + R[8]; if (z < .1f) continue; float u = GW * .5f + f * (R[0] * a + R[1] * c + R[2]) / z - .5f, v = GH * .5f - f * (R[3] * a + R[4] * c + R[5]) / z - .5f;
        if (u < 0 || v < 0 || u >= GW - 1 || v >= GH - 1) continue; int U = u, V = v; float k = u - U, l = v - V; const uint8_t *p = q->a + V * GW + U; out[y * GW + x] += (p[0] * (1 - k) + p[1] * k) * (1 - l) + (p[GW] * (1 - k) + p[GW + 1] * k) * l; n[y * GW + x]++; } } }
  for (int i = 0; i < GW * GH; i++) out[i] = n[i] ? out[i] / n[i] : -1;
}
static void most(const float *in, float *out, int r) { static _Thread_local float a[GW * GH]; for (int y = 0; y < GH; y++) for (int x = 0; x < GW; x++) { float v = -1e9f; for (int i = x < r ? 0 : x - r; i <= x + r && i < GW; i++) if (in[y * GW + i] > v) v = in[y * GW + i]; a[y * GW + x] = v; }
  for (int y = 0; y < GH; y++) for (int x = 0; x < GW; x++) { float v = -1e9f; for (int i = y < r ? 0 : y - r; i <= y + r && i < GH; i++) if (a[i * GW + x] > v) v = a[i * GW + x]; out[y * GW + x] = v; } }
static void faint(Beacon *b, double t) {
  if (!b->pasts || b->players > 2) return; if (!b->seep) b->seep = calloc(1, sizeof *b->seep), seepFresh(b, -1); double s = b->w / GW < b->h / GH ? b->w / GW : b->h / GH, f = b->f / s;
  static _Thread_local float A[GW * GH], B[GW * GH], D[GW * GH], old[GW * GH], far[GW * GH]; static _Thread_local double I[(GW + 1) * (GH + 1)], J[(GW + 1) * (GH + 1)];
  for (int o = 0; o < BC_PLAYERS; o++) { if (o == b->me || !b->edges[o]) continue; Faint *q = &b->seep->f[o]; Hunch *w = &b->seep->who[o];
    for (long k = q->done + 1 > b->top[o] - EDGES + 1 ? q->done + 1 : b->top[o] - EDGES + 1; k <= b->top[o]; k++) {
      const Edge *e = k >= 0 ? edgeAt(b, o, k) : 0; if (!e) continue; double at = e->t + expect(b, o, e->on); if (t < at + 46 || (e->plan && t < at + BC_WAIT && t < at + 100)) break; q->done = k; if (t - at > 260) continue;
      const double *m = b->past[(b->pasts - 1) % PAST].m; average(b, at - 50, at - 11, m, A); average(b, at + 11, at + 50, m, B); double turn = q->n ? angle(m + 6, q->m + 6) : 0;
      if (q->n && at - q->t < 800 && turn < 40) { double R[9]; for (int x = 0; x < 3; x++) for (int y = 0; y < 3; y++) R[x * 3 + y] = dot(q->m + x * 3, m + y * 3);
        for (int y = 0; y < GH; y++) { double c = -(y + .5 - GH * .5) / f; for (int x = 0; x < GW; x++) { double a = (x + .5 - GW * .5) / f, z = R[6] * a + R[7] * c + R[8]; int u = -1, v = -1; if (z > .1) { u = (int)floor(GW * .5 + f * (R[0] * a + R[1] * c + R[2]) / z); v = (int)floor(GH * .5 - f * (R[3] * a + R[4] * c + R[5]) / z); } old[y * GW + x] = u >= 0 && v >= 0 && u < GW && v < GH ? q->sum[v * GW + u] : 0; } }
        most(old, far, FAINT_STEP); } else { memset(old, 0, sizeof old); memset(far, 0, sizeof far); q->n = 0; w->hits = 0; }
      memcpy(q->m, m, sizeof q->m); q->t = at; q->n++;
      double mean = 0; int c = 0, count[64] = {0}; for (int i = 0; i < GW * GH; i++) if (A[i] >= 0 && B[i] >= 0) { D[i] = e->on ? B[i] - A[i] : A[i] - B[i]; mean += fmin(12, fmax(-12, D[i])); c++; } else D[i] = 0; if (c < GW * GH / 3) { q->n = 0; continue; } mean /= c;
      for (int i = 0; i < GW * GH; i++) { if (A[i] >= 0 && B[i] >= 0) D[i] -= mean; int g = fabsf(D[i]) * 4; count[g > 63 ? 63 : g]++; } int half = 0, sum = 0; while (half < 63 && (sum += count[half]) < GW * GH / 2) half++; double noise = FAINT_FLOOR + FAINT_NOISE * half / 4.;
      for (int y = 0; y < GH; y++) { double l = 0, l2 = 0; for (int x = 0; x < GW; x++) { double v = D[y * GW + x]; l += v; l2 += v < 0 ? -v : 0; I[(y + 1) * (GW + 1) + x + 1] = I[y * (GW + 1) + x + 1] + l; J[(y + 1) * (GW + 1) + x + 1] = J[y * (GW + 1) + x + 1] + l2; } }
      double best = 0, amp = 0; int bi = -1; static _Thread_local float V[GW * GH];
      for (int y = 0; y < GH; y++) for (int x = 0; x < GW; x++) { int i = y * GW + x; if (A[i] < 0 || B[i] < 0) { q->sum[i] = old[i] * FAINT_KEEP; continue; } double in = 0, steep = 0; if (x && y && x < GW - 1 && y < GH - 1) { in = BOX2(I, x, y, 1) / 9; steep = fabsf(A[i + 1] - A[i - 1]) + fabsf(A[i + GW] - A[i - GW]); }
        double wide = (BOX2(I, x, y, 6) - BOX2(I, x, y, 3)) / 120, moved = BOX2(J, x, y, 5) / 121, v = (in - FAINT_WIDE * fmax(0, wide) - FAINT_MOVED * 3 * moved) / (noise + FAINT_EDGE * steep); V[i] = in; v = fmax(-FAINT_MOST, fmin(FAINT_MOST, v));
        double z = v + FAINT_KEEP * fmax(old[i], far[i] - .3); q->sum[i] = fmax(-2, z); if (z > best) best = z, bi = i, amp = in; }
      double second = 0; if (bi >= 0) for (int y = 0; y < GH; y++) for (int x = 0; x < GW; x++) if ((abs(x - bi % GW) > 9 || abs(y - bi / GW) > 9) && q->sum[y * GW + x] > second) second = q->sum[y * GW + x];
      w->score = best; w->second = second; w->amp = amp; w->n = q->n; if (bi < 0) { w->hits = 0; w->t = at; continue; }
      // Its middle: where it changed most around there.
      double mx = 0, my = 0, mm = 0, d[3]; for (int y = bi / GW - 3; y <= bi / GW + 3; y++) for (int x = bi % GW - 3; x <= bi % GW + 3; x++) if (x >= 0 && y >= 0 && x < GW && y < GH) { double v = fmax(0, V[y * GW + x]); v *= v; mx += v * (x + .5); my += v * (y + .5); mm += v; } if (mm > 0) mx /= mm, my /= mm; else mx = bi % GW + .5, my = bi / GW + .5;
      { double a = (mx - GW * .5) / f, h = -(my - GH * .5) / f; for (int i = 0; i < 3; i++) d[i] = m[6 + i] + m[i] * a + m[3 + i] * h; unit(d); } double off = angle(d, w->d); if (w->hits && at - w->t < 400 && off < 5) { double dt = (at - w->t) / 1000; for (int i = 0; i < 3; i++) w->v[i] += ((d[i] - w->d[i]) / dt - w->v[i]) * .4; w->hits++; } else { w->hits = 1; w->born = at; memset(w->v, 0, sizeof w->v); }
      { double lo = 1e9, hi = -1; for (int i = 0; i < PAST && i < b->pasts; i++) { const Past *p = &b->past[i]; if (p->t < at - BC_DARK + 26 || p->t > at - 14) continue; float x, y; if (!place(b, p->m, d, &x, &y)) continue; int cx = x / s, cy = y / s, top = 0; if (cx < 3 || cy < 3 || cx > GW - 4 || cy > GH - 4) continue;
          for (int j = -2; j <= 2; j++) for (int i = -2; i <= 2; i++) { int v = 0; for (int l = -1; l <= 1; l++) for (int k = -1; k <= 1; k++) v += p->a[(cy + j + l) * GW + cx + i + k]; if (v > top) top = v; } if (top < lo) lo = top; if (top > hi) hi = top; }
        double top[2] = {0, 0}; for (int j = -3; j <= 3; j++) for (int i = -3; i <= 3; i++) { int cx = (int)mx + i, cy = (int)my + j; if (cx < 1 || cy < 1 || cx > GW - 2 || cy > GH - 2) continue; double v[2] = {0, 0}; for (int l = -1; l <= 1; l++) for (int k = -1; k <= 1; k++) { int c = (cy + l) * GW + cx + k; v[0] += A[c]; v[1] += B[c]; } if (v[0] > top[0]) top[0] = v[0]; if (v[1] > top[1]) top[1] = v[1]; }
        double r = fmax(-1, fmin(1.5, (e->on ? top[1] - top[0] : top[0] - top[1]) / 9 / fmax(4, amp))); w->real = w->hits < 2 ? r : w->real + (r - w->real) * .3; { double l = 0; int c = 0; for (int j = -4; j <= 4; j++) for (int i = -4; i <= 4; i++) { int x = (int)mx + i, y = (int)my + j; if (x < 0 || y < 0 || x >= GW || y >= GH) continue; double u = e->on ? A[y * GW + x] : B[y * GW + x]; if (u >= 0) l += u, c++; } if (c) l /= c; w->base = w->hits < 2 ? l : w->base + (l - w->base) * .3; } double v = hi < 0 ? .5 : fmin(3, (hi - lo) / 9 / fmax(4, amp)); w->odd = w->hits < 2 ? v : w->odd + (v - w->odd) * .3; }
      memcpy(w->d, d, 24); w->t = at;
      // Weighed on a real match: the sum itself, how far ahead of the second best place it is, how often in a row it was there, how much brighter it gets, and how steady it is in between: a lamp that blinks at its own pace is not.
      w->sure = .255 * best - 3.64 * second / fmax(best, .1) + .29 * fmin(6, log2(w->hits)) + .22 * log2(1 + fmax(0, fmin(60, amp))) - .72 * w->odd - FAINT_ODD * fmax(0, w->odd - .6) - FAINT_REAL * fmax(0, .5 - w->real) - 1.15; }
  }
}
// ---------------------------------------------------------------- the last second, all at once
// Between two moments a hand or a face changes more than a small flash on a white phone. But over a whole second there are three flashes, and nothing else goes up and down with them.
// So every place of the picture is compared with the rhythm of their flash over that second: what goes with it, against everything that is left over once their flash, this phone's own flash and slow changes are taken off.
#ifndef GLOW_GAIN
#define GLOW_GAIN fmax(.15, b->gain)
#endif
#define GLOW_LIT 45      // half of the picture is at least so bright in a lit room
#define GLOW_DUSK 70      // the same while the camera measures no daylight: in dark rooms this way found more wrong places than right ones
#define GLOW_SHOW .7      // likely enough for a circle, when nothing else has found them
#define GLOW_WARY .8      // the same while something here blinks by itself
#define GLOW_OVER .92      // to overrule what the other ways only took for possible
#define GLOW_SURE .99      // for a proven one, and to overrule a proven one
#define GLOW_BETTER 1.25      // times as much must speak for another delay
#define GLOW_STAY 160      // ms a finding counts
#define GLOW_LONG 900      // ms that are compared
#define GLOW_GAP 24      // ms between two pictures that are kept
#define GLOW_EVERY 50      // ms between two comparisons
#define GLOW_WIDE .5f
#define GLOW_ENOUGH 14.f
#define GLOW_LOUD 200.f
#define GLOW_HALF 420
#define GLOW_KEEP .93f
#define GLOW_STEP 2
#define GLOW_MOST 20.f
#define GLOW_WALK .95f
#define GLOW_LAX .3
#define GLOW_AGREE 1
#define GLOW_YOUNG .6
#define GLOW_MOVED .5
#define GLOW_FLOOR 1.2      // levels of brightness: less than that is only noise
enum { KEEPS = 48, TERMS = 5, SHIFTS = 7 };
// How much later than expected the flash may come: a phone that hasn't measured its own yet doesn't say, and by day it often can't.
static const double SHIFT[SHIFTS] = {-36, -24, -12, 0, 12, 24, 36};
typedef struct { double t, m[9]; uint16_t a[GW * GH]; } Keep;
typedef struct { double d[3], t, score, second, raw, amp, z, agree, base, sure; int ok; } Glow;      // score: how much speaks for it by now, raw: what the last second alone says
struct Slow { Keep k[KEEPS]; int n; double did; Glow who[BC_PLAYERS], now[BC_PLAYERS]; double lit; float map[BC_PLAYERS][GW * GH]; double at[BC_PLAYERS], m[BC_PLAYERS][9]; double shift[BC_PLAYERS], vote[BC_PLAYERS][SHIFTS]; int turn, tries[BC_PLAYERS]; };
static void slowFresh(Beacon *b, int o) { if (b->slow) for (int i = 0; i < BC_PLAYERS; i++) if (o < 0 || i == o) { memset(&b->slow->who[i], 0, sizeof(Glow)); memset(&b->slow->now[i], 0, sizeof(Glow)); b->slow->who[i].t = b->slow->now[i].t = -1e12; b->slow->at[i] = -1e12; if (o < 0) { b->slow->shift[i] = 0; b->slow->tries[i] = 0; memset(b->slow->vote[i], 0, sizeof b->slow->vote[i]); } } if (b->slow && o < 0) b->slow->n = 0, b->slow->did = -1e12; }
// How much of their flash there is at time t, 0 to 1. -1: nobody knows.
static double wave(const Beacon *b, int o, double t, double late) { const Edge *l = 0; double at = 0; for (int i = 0; i < EDGES; i++) { const Edge *e = &b->edge[o][i]; if (e->k < 0) continue; double a = e->t + expect(b, o, e->on) + late; if (a <= t && (!l || a > at)) l = e, at = a; } if (!l || t - at > 260) return -1; double r = fmin(1, (t - at) / 8); return l->on ? r : 1 - r; }
// How likely it is to be them, 0 to 1. Weighed on every other 10 seconds of two real matches in a lit room, and tried on the 10 seconds in between.
static double likely(const Glow *g, int long_) { static const double W[2][8] = {{-10.41, .41, -1.23, .41, 1.19, 1.6, 2.62, .74}, {-9.89, 2.43, -2.82, .06, .5, .04, .47, .83}}; const double *w = W[long_];
  double v = w[0] + w[1] * log1p(g->score) + w[2] * g->second / (g->score + .1) + w[3] * log1p(fmax(0, g->raw)) + w[4] * log1p(fmax(0, g->amp)) + w[5] * log1p(fmax(0, g->z)) + w[6] * fmax(-1, fmin(1, g->agree)) + w[7] * g->base / 255; return 1 / (1 + exp(-v)); }
// The place with the most in `by`, and how much there is anywhere else.
static void pick(const Beacon *b, Glow *g, const float *by, const float *raw, const float *amp, const float *zed, const float *same, const Keep *k, const double *m, double s, float f, int room) {
  float best = 0; int bi = -1; for (int i = 0; i < GW * GH; i++) if (by[i] > best) best = by[i], bi = i; if (bi < 0) return; int X = bi % GW, Y = bi / GW; g->t = k->t; g->score = best; g->second = 0;
  for (int y = 0; y < GH; y++) for (int x = 0; x < GW; x++) if ((abs(x - X) > room || abs(y - Y) > room) && by[y * GW + x] > g->second) g->second = by[y * GW + x];
  double mx = 0, my = 0, mm = 0, top = 0; int bt = bi; for (int y = Y - 3; y <= Y + 3; y++) for (int x = X - 3; x <= X + 3; x++) if (x >= 0 && y >= 0 && x < GW && y < GH) { double v = raw[y * GW + x]; if (v > top) top = v, bt = y * GW + x; v *= v; mx += v * (x + .5); my += v * (y + .5); mm += v; } if (mm > 0) mx /= mm, my /= mm; else mx = X + .5, my = Y + .5;
  double a = (mx - GW * .5) / f, h = -(my - GH * .5) / f; for (int i = 0; i < 3; i++) g->d[i] = m[6 + i] + m[i] * a + m[3 + i] * h; unit(g->d); g->raw = top; g->amp = amp[bt]; g->z = zed[bt]; g->agree = same[bt]; g->base = k->a[bt] / 9.; g->ok = 1;
}
// Compares the last second with player o's flash, `late` ms later than expected.
static int fit(const Beacon *b, const struct Slow *q, int o, double late, const Keep *k, float f, float *score, float *amp, float *zed, float *same) { const double *m = k->m; double t = k->t;
  const Keep *S[KEEPS]; double A[KEEPS][TERMS]; int n = 0, own = b->me >= 0 && b->edges[b->me], dark = 0, lit = 0;
  for (int i = 0; i < KEEPS && i < q->n; i++) { const Keep *p = &q->k[(q->n - 1 - i) % KEEPS]; if (t - p->t > GLOW_LONG) break; if (angle(p->m + 6, m + 6) > 30) break; double w = wave(b, o, p->t, late), v = own ? wave(b, b->me, p->t, 0) : 0; if (w < 0) continue; double u = (p->t - t + GLOW_LONG / 2) / GLOW_LONG; S[n] = p; A[n][0] = w; A[n][1] = 1; A[n][2] = u; A[n][3] = u * u; A[n][4] = v < 0 ? .5 : v; n++; dark += w < .5; lit += w >= .5; }
  if (n < 12 || dark < 4 || lit < 4) return 0;
  // Three fits at once: the newer half, the older half, and all of it.
  static _Thread_local float Y[3][TERMS][GW * GH], Q[3][GW * GH], base[GW * GH]; static _Thread_local uint8_t miss[3][GW * GH]; memset(Y, 0, sizeof Y); memset(Q, 0, sizeof Q); memset(miss, 0, sizeof miss); for (int i = 0; i < GW * GH; i++) base[i] = k->a[i];
  int half = 0; while (half < n && t - S[half]->t < GLOW_HALF) half++; int count[3] = {half, n - half, n}, able[3]; float I[3][TERMS][TERMS];
  for (int c = 0; c < 3; c++) { double N[TERMS][2 * TERMS] = {{0}}; int on = 0; for (int l = c == 1 ? half : 0; l < (c ? n : half); l++) { on += A[l][0] >= .5; for (int i = 0; i < TERMS; i++) for (int j = 0; j < TERMS; j++) N[i][j] += A[l][i] * A[l][j]; } for (int i = 0; i < TERMS; i++) { N[i][i] += c < 2 && (i == 3) ? 1e3 : c < 2 && i == 4 ? .5 : 1e-4; N[i][TERMS + i] = 1; } able[c] = count[c] >= 8 && on >= 3 && count[c] - on >= 3;
    for (int i = 0; i < TERMS; i++) { double p = N[i][i]; for (int j = 0; j < 2 * TERMS; j++) N[i][j] /= p; for (int l = 0; l < TERMS; l++) if (l != i) { double r = N[l][i]; for (int j = 0; j < 2 * TERMS; j++) N[l][j] -= r * N[i][j]; } }
    for (int i = 0; i < TERMS; i++) for (int j = 0; j < TERMS; j++) I[c][i][j] = N[i][TERMS + j]; }
  if (!able[0]) return 0;
  for (int l = 0; l < n; l++) { const Keep *p = S[l]; int c = l >= half; float R[9]; for (int x = 0; x < 3; x++) for (int y = 0; y < 3; y++) R[x * 3 + y] = dot(p->m + x * 3, m + y * 3); float w0 = A[l][0], w2 = A[l][2], w3 = A[l][3], w4 = A[l][4];
    for (int y = 0; y < GH; y++) { float g = -(y + .5f - GH * .5f) / f; for (int x = 0; x < GW; x++) { float a = (x + .5f - GW * .5f) / f, z = R[6] * a + R[7] * g + R[8], u = GW * .5f + f * (R[0] * a + R[1] * g + R[2]) / z - .5f, v = GH * .5f - f * (R[3] * a + R[4] * g + R[5]) / z - .5f; int i = y * GW + x;
        if (!(z > .1f) || u < 0 || v < 0 || u >= GW - 1 || v >= GH - 1) { miss[c][i]++; continue; } int U = u, V = v; float e = u - U, h = v - V; const uint16_t *r = p->a + V * GW + U; float d = ((r[0] * (1 - e) + r[1] * e) * (1 - h) + (r[GW] * (1 - e) + r[GW + 1] * e) * h - base[i]) / 9;
        Y[c][0][i] += d * w0; Y[c][1][i] += d; Y[c][2][i] += d * w2; Y[c][3][i] += d * w3; Y[c][4][i] += d * w4; Q[c][i] += d * d; } } }
  for (int j = 0; j < TERMS; j++) for (int i = 0; i < GW * GH; i++) Y[2][j][i] = Y[0][j][i] + Y[1][j][i]; for (int i = 0; i < GW * GH; i++) { Q[2][i] = Q[0][i] + Q[1][i]; miss[2][i] = miss[0][i] + miss[1][i]; }
  static _Thread_local float plain[GW * GH]; 
  for (int i = 0; i < GW * GH; i++) { score[i] = plain[i] = amp[i] = zed[i] = same[i] = 0; if (miss[0][i] > count[0] * .3) continue; int all = able[1] && miss[1][i] <= count[1] * .3; float b0[3] = {0}, z = 0;
    for (int c = all ? 2 : 0; ; c = c == 2 ? 0 : 1) { float left = Q[c][i]; for (int j = 0; j < TERMS; j++) { float B = 0; for (int l = 0; l < TERMS; l++) B += I[c][j][l] * Y[c][l][i]; if (!j) b0[c] = B; left -= B * Y[c][j][i]; } if (c == 2 || !all) { float sd = sqrtf(fmaxf(0, left) / (count[c] - TERMS + 1)); if (sd < GLOW_FLOOR) sd = GLOW_FLOOR; z = b0[c] / (sd * sqrtf(I[c][0][0])); } if (!all || c == 1) break; }
    float B = all ? b0[2] : b0[0]; same[i] = all && B > 0 ? fminf(b0[0], b0[1]) / B : 0; if (all && B > 0) { float lo = fminf(b0[0], b0[1]) / B; z *= powf(fmaxf(.05f, fminf(1, lo + GLOW_LAX)), GLOW_AGREE); } else if (!all) z *= GLOW_YOUNG; amp[i] = B; zed[i] = z; }
  // Close up their flash lights everything around them: only what gets brighter than its surroundings counts, and beyond a point how much brighter says more than how surely.
  { static _Thread_local float J[(GW + 1) * (GH + 1)]; for (int y = 0; y < GH; y++) { float l = 0; for (int x = 0; x < GW; x++) { l += fmaxf(-40, amp[y * GW + x]); J[(y + 1) * (GW + 1) + x + 1] = J[y * (GW + 1) + x + 1] + l; } }
    for (int y = 0; y < GH; y++) for (int x = 0; x < GW; x++) { int i = y * GW + x; if (!zed[i]) continue; int x0 = x < 6 ? 0 : x - 6, x1 = x > GW - 7 ? GW : x + 7, y0 = y < 6 ? 0 : y - 6, y1 = y > GH - 7 ? GH : y + 7; float wide = (J[y1 * (GW + 1) + x1] - J[y0 * (GW + 1) + x1] - J[y1 * (GW + 1) + x0] + J[y0 * (GW + 1) + x0]) / ((x1 - x0) * (y1 - y0)), B = amp[i], C = B > 0 ? fmaxf(0, B - GLOW_WIDE * fmaxf(0, wide)) : -B;
      plain[i] = (B > 0 ? 1 : -1) * fminf(fabsf(zed[i]), GLOW_ENOUGH) * sqrtf(fminf(C, GLOW_LOUD) / 20); } }
  // Something that moves is brighter on one side and darker on the other.
  for (int y = 0; y < GH; y++) for (int x = 0; x < GW; x++) { int i = y * GW + x; if (plain[i] <= 1) continue; float low = 0; for (int h = y < 4 ? 0 : y - 4; h <= y + 4 && h < GH; h++) for (int l = x < 4 ? 0 : x - 4; l <= x + 4 && l < GW; l++) if (plain[h * GW + l] < low) low = plain[h * GW + l]; score[i] = plain[i] + GLOW_MOVED * low; }
  return 1;
}
static void glow(Beacon *b, double t) {
  if (!b->pasts || b->players > 2) return; const Past *now = &b->past[(b->pasts - 1) % PAST]; if (now->t != t) return; if (!b->slow) b->slow = calloc(1, sizeof *b->slow), slowFresh(b, -1); struct Slow *q = b->slow;
  if (q->n && t - q->k[(q->n - 1) % KEEPS].t < GLOW_GAP) return;
  Keep *k = &q->k[q->n++ % KEEPS]; k->t = t; memcpy(k->m, now->m, sizeof k->m); { static _Thread_local uint16_t row[GW * GH]; for (int y = 0; y < GH; y++) for (int x = 0; x < GW; x++) { const uint8_t *p = now->a + y * GW; row[y * GW + x] = p[x ? x - 1 : 0] + p[x] + p[x < GW - 1 ? x + 1 : x]; }
    for (int y = 0; y < GH; y++) for (int x = 0; x < GW; x++) k->a[y * GW + x] = row[(y ? y - 1 : 0) * GW + x] + row[y * GW + x] + row[(y < GH - 1 ? y + 1 : y) * GW + x]; }
  { int dim = 1; for (int o = 0; o < BC_PLAYERS; o++) if (b->edges[o] && wave(b, o, t, 0) > .1) dim = 0;      /* only while everybody's flash is dark: that is the room itself */ if (dim) { int c[256] = {0}, v0 = 0, sum = 0; for (int i = 0; i < GW * GH; i += 7) c[now->a[i]]++; while (v0 < 255 && (sum += c[v0]) < GW * GH / 14) v0++; double v = v0 / GLOW_GAIN; q->lit = q->n < 2 ? v : q->lit + (v - q->lit) * .06; } }
  if (t - q->did < GLOW_EVERY) return; q->did = t; double s = b->w / GW < b->h / GH ? b->w / GW : b->h / GH; float f = b->f / s; const double *m = k->m;
  static _Thread_local float score[GW * GH], amp[GW * GH], zed[GW * GH], same[GW * GH], sum[GW * GH]; q->turn++;
  for (int o = 0; o < BC_PLAYERS; o++) { if (o == b->me || !b->edges[o]) continue;
    // Every other time one other delay is tried. The delay between two phones stays the same, so a wrong one loses within seconds.
    if (b->prior[o][1] <= 0 && b->lags[o][1] < 3 && q->turn % 2 == 0) { int h = q->tries[o]++ % SHIFTS; double v = 0; Glow g = {0}; if (fit(b, q, o, SHIFT[h], k, f, score, amp, zed, same)) { pick(b, &g, score, score, amp, zed, same, k, m, s, f, 8); if (g.ok) v = likely(&g, 0) * fmin(20, g.score); } q->vote[o][h] += (v - q->vote[o][h]) * .3;
      if (h == SHIFTS - 1) { int best = 0, is = 0; for (int i = 0; i < SHIFTS; i++) { if (q->vote[o][i] > q->vote[o][best]) best = i; if (SHIFT[i] == q->shift[o]) is = i; } if (q->vote[o][best] > q->vote[o][is] * GLOW_BETTER + .3) q->shift[o] = SHIFT[best]; }
      if (q->tries[o] > SHIFTS) continue; }
    q->who[o].ok = q->now[o].ok = 0; if (!fit(b, q, o, b->prior[o][1] > 0 || b->lags[o][1] >= 3 ? 0 : q->shift[o], k, f, score, amp, zed, same)) continue;
    // They stay where they are, or walk on from there. A chance match is somewhere else every time.
    { static _Thread_local float old[GW * GH], far[GW * GH]; float keep = pow(GLOW_KEEP, (t - q->at[o]) / GLOW_EVERY); if (t - q->at[o] > 700) keep = 0; else { double *M = q->m[o]; float R[9]; for (int x = 0; x < 3; x++) for (int y = 0; y < 3; y++) R[x * 3 + y] = dot(M + x * 3, m + y * 3);
        for (int y = 0; y < GH; y++) { float g = -(y + .5f - GH * .5f) / f; for (int x = 0; x < GW; x++) { float a = (x + .5f - GW * .5f) / f, z = R[6] * a + R[7] * g + R[8]; int u = -1, v = -1; if (z > .1f) { u = floorf(GW * .5f + f * (R[0] * a + R[1] * g + R[2]) / z); v = floorf(GH * .5f - f * (R[3] * a + R[4] * g + R[5]) / z); } old[y * GW + x] = u >= 0 && v >= 0 && u < GW && v < GH ? q->map[o][v * GW + u] : 0; } } most(old, far, GLOW_STEP); }
      memcpy(q->m[o], m, sizeof q->m[o]); q->at[o] = t; for (int i = 0; i < GW * GH; i++) { float v = fminf(score[i], GLOW_MOST); if (keep > 0) v += keep * fmaxf(old[i], far[i] * GLOW_WALK); q->map[o][i] = sum[i] = v; } }
    pick(b, &q->now[o], score, score, amp, zed, same, k, m, s, f, 8); pick(b, &q->who[o], sum, score, amp, zed, same, k, m, s, f, 12); q->now[o].sure = q->now[o].ok ? likely(&q->now[o], 0) : 0; q->who[o].sure = q->who[o].ok ? likely(&q->who[o], 1) : 0; }
}
static void dayFresh(struct Day *y) { memset(y, 0, sizeof *y); }
void bc_day(Beacon *b, int on) { if (on && !b->day) b->day = calloc(1, sizeof *b->day); if (on && !b->dayOn) dayFresh(b->day); b->dayOn = on && b->day; }
int bc_daylag(const Beacon *b, int o, double *lag) { if (!b->dayOn || !b->day->who[o].sure) return 0; *lag = b->day->who[o].lag; return b->day->who[o].hits; }
// Where the second way sees player o at time t. 0 nowhere, 1 seen twice in the same place, 2 seen three times or more: proven
static int doubtful(const Beacon *b, const Pulse *p, int o, double t) {
  for (int i = 0; i < TRACKS; i++) { const Track *k = &b->tr[i]; if (k->live && t - k->last < 400 && k->r < 40 && k->lost[o] + k->blinks > k->won[o] && angle(k->d, p->d) < 3) return 1; }
  for (int i = 0; i < LAMPS && p->r < 40; i++) if (b->lamp[i].t > t - 20000 && angle(b->lamp[i].d, p->d) < 2.5) return 1;
  return 0; }
// Someone who has flashed at the right moments many times running, and hardly ever at a wrong one, is no lamp, whatever blinks beside them. Only with two players: then nobody else can be meant.
static int steady(const Beacon *b, const Pulse *p, int o) {
  if (b->players > 2 || b->strict == 2 || b->lead[o] < 0) return 0;
  const Spot *z = &b->spot[o][b->bank[o]][b->lead[o]]; return p->sure && !p->miss && z->hits >= 8 && z->e >= 10 && z->odd < .1 && z->extra < 2;
}
static int pulsing(const Beacon *b, int o, double t) {
  const Pulse *p = &b->pulse[o]; if (b->pulseOff || p->weak || !b->edges[o] || !p->hits || p->miss > (p->hits > 3) || t - p->t > BC_PERIOD + 60 + 175 * p->miss) return 0;
  // A lamp that blinks can match by chance, so a light that has changed at a wrong moment needs more proof here too.
  int doubt = doubtful(b, p, o, t) && !steady(b, p, o);
  int again = p->keptT > 0 && p->born - p->keptT < 1500 && angle(p->kept, p->d) < 18; if (doubt && (!again || p->r < 25)) return p->hits > 4 && p->sure ? 1 : 0;
  return p->hits > 2 && p->sure ? 2 : p->hits > 1 ? (p->sure || again) : again && p->sure; }
void bc_mine(Beacon *b, int who) { b->me = who; }
void bc_players(Beacon *b, int n) { b->players = n; }
double bc_careful(const Beacon *b, double t) { return fmax(0, fmin(BC_UNREST, b->unrest + BC_UNREST - t)); }
double bc_glare(Beacon *b, const uint8_t *p, int w, int h, int row) {
  int white = 0, bright = 0, n = 0; for (int y = 4; y < h; y += 8) for (int x = 4; x < w; x += 8) { int v = p[(long)y * row + x]; n++; white += v >= 250; bright += v >= 205; }
  if (white > n * .025) b->gain *= white > n * .08 ? .65 : .85; else if (bright < n * .025) b->gain *= 1.03;
  return b->gain = fmax(.15, fmin(1, b->gain));
}
// Two opponents close together: their own flashes have told them apart again, and the lights themselves don't touch. Then a shot at one of them can count.
static int apart2(const Beacon *b, int o, int p, double t) {
  if (b->players < 3 || o < 0 || p < 0 || o == b->me || p == b->me) return 0;
  int i = b->owner[o], j = b->owner[p]; if (i < 0 || j < 0 || i == j) return 0; const Track *a = &b->tr[i], *c = &b->tr[j];
  if (a->score[o] < 4.4 || c->score[p] < 4.4 || a->score[p] > -2 || c->score[o] > -2 || a->off || c->off || t - a->shaky < 400 || t - c->shaky < 400 || a->away || c->away || t - a->last > BC_DARK + 40 || t - c->last > BC_DARK + 40 || !ownTurn(b, a, o) || !ownTurn(b, c, p)) return 0;
  return angle(a->d, c->d) > atan2(a->r + c->r, b->f) * 57.3 + 2;
}
double bc_grow(double metres, double light) {
  // 15 cm of body, seen from that far away. Without a distance: the size of the light, as far as it says anything.
  double r = metres > 0 ? .21 / fmax(.3, metres) : 1.7 * light / 720;
  return fmax(BC_AIM, fmin(BC_AIM_MOST, r)) / BC_AIM;
}
// With three or more players: should this player's flash be lit now, by what was reported or announced? 1 yes, 0 no, -1 it is just changing, or nobody knows.
static int due(const Beacon *b, int o, double t) { const Edge *l = 0; for (int i = 0; i < EDGES; i++) { const Edge *e = &b->edge[o][i]; if (!b->edges[o] || e->k < 0) continue; double at = e->t + expect(b, o, e->on); if (fabs(t - at) < slack(b, o, e->on) + 10) return -1; if (at < t && (!l || e->t > l->t)) l = e; } return l && t - l->t < 400 ? l->on : -1; }
// Could another player be at this place by now? Everybody may have moved since they were last seen.
static int others(const Beacon *b, int o, const double *d, double r, double age, double t) {
  for (int q = 0; q < BC_PLAYERS; q++) { if (q == o || q == b->me || !b->edges[q]) continue; double wide = 1.5 + .03 * age + fmin(3, b->spun * .02);
    int w = b->owner[q]; if (w >= 0 && b->tr[w].live && angle(b->tr[w].d, d) < wide + .03 * fmin(700, t - b->tr[w].last) + atan2(b->tr[w].r + r, b->f) * 57.3) return 1;
    const Pulse *k = &b->pulse[q]; if (k->hits > 1 && t - k->t < 1500 && angle(k->d, d) < wide + .03 * fmin(700, t - fmax(k->t, k->seen)) + atan2(r, b->f) * 57.3) return 1;
    if (b->mem[q].ok && t - b->mem[q].t < 1500 && w < 0 && angle(b->mem[q].d, d) < wide + .03 * fmin(700, t - b->mem[q].t) + atan2(r, b->f) * 57.3) return 1; }
  if (age > 80) for (int q = 0; q < BC_PLAYERS; q++) { if (q == o || q == b->me || !b->edges[q]) continue; int w = b->owner[q]; if (!(w >= 0 && b->tr[w].live && t - b->tr[w].last < 700) && !(b->pulse[q].hits > 1 && t - b->pulse[q].t < 700)) return 1; }      // nobody knows where this one is
  return 0;
}
static int ahead2(const Beacon *b, const double *m, const Track *k, double t, float *u, float *v) { double p[3], s = fmin(fmax(t - k->last, 0), 250) / 1000 * (k->run < 5 ? k->run / 5. : 1); for (int a = 0; a < 3; a++) p[a] = k->d[a] + k->v[a] * s; unit(p); return place(b, m, p, u, v); }
// Three or more players: may a shot with the dot at x, y count for player o, whose circle is at cx, cy? Only if nobody else can be nearer to the dot: no other light, whoever it belongs to, lit or gone dark a moment ago, and nobody's last known place.
int bc_only(Beacon *b, double t, float x, float y, int o, float cx, float cy, double since) {
  if (b->players < 3) return 1; int soft = o & 8; o &= 7; double beside = soft ? 0 : 40; double m[9], D = hypot(x - cx, y - cy), edge = 8; held(b, t, m); int mine = -1; double md = 24;
  float r = 8; for (int i = 0; i < TRACKS; i++) { const Track *k = &b->tr[i]; float u, v; if (!k->live || !ahead2(b, m, k, t, &u, &v)) continue; double d = hypot(u - cx, v - cy); if (d < md) md = d, mine = i, r = k->r; }
  if (since < t && (mine < 0 || b->tr[mine].broke > since)) return 0;      // a shot that waited: the light has done something else than this player's flash since then
  // Two lamps close together melt into one patch, and its middle lies between them. Then the place where the picture changed at their moment says more, and somebody else who wasn't seen just now may be in it.
  int lost = 0; for (int q = 0; q < BC_PLAYERS; q++) { if (q == o || q == b->me || !b->edges[q]) continue; int w = b->owner[q]; if (!(w >= 0 && b->tr[w].live && t - b->tr[w].last < 250) && !(b->pulse[q].hits > 1 && t - fmax(b->pulse[q].t, b->pulse[q].seen) < 250)) lost = 1; }
  if (D > 40 - .25 * fmax(0, r - 25) - (lost && r > 33 ? 20 : 0)) return 0;
  { const Pulse *k = &b->pulse[o]; float u, v; if (k->hits > 2 && t - fmax(k->t, k->seen) < 400 && place(b, m, k->d, &u, &v) && hypot(u - cx, v - cy) > 45 + .2 * fmin(200, b->spun)) return 0; if (k->hits > 2 && r > 30 && t - fmax(k->t, k->seen) < 400 && place(b, m, k->d, &u, &v) && hypot(u - x, v - y) > 28 + .2 * fmin(200, b->spun)) return 0; }      // the two ways of seeing them don't agree
  for (int i = 0; i < TRACKS; i++) { const Track *k = &b->tr[i]; float u, v; if (i == mine || !k->live || t - k->last > 700 || !ahead2(b, m, k, t, &u, &v)) continue; if (hypot(u - x, v - y) < D + edge || hypot(u - cx, v - cy) < beside + (soft ? 0 : .5) * fmax(0, r - 25)) return 0; }
  for (int q = 0; q < BC_PLAYERS; q++) { if (q == o || q == b->me || !b->edges[q]) continue; double last = -1e12; const double *d = 0; int w = b->owner[q]; const Pulse *k = &b->pulse[q];
    for (int a = 0; a < 3; a++) { if (a == 0 && w >= 0 && b->tr[w].live) last = b->tr[w].last, d = b->tr[w].d; else if (a == 1 && (k->hits > 1 || (k->hits && t - k->t < 400))) last = fmax(k->t, k->seen), d = k->d; else if (a == 2 && b->mem[q].ok) last = b->mem[q].t, d = b->mem[q].d; else continue;
      if (t - last > 700) continue; float u, v; if (place(b, m, d, &u, &v) && (hypot(u - cx, v - cy) < beside + (soft ? 0 : .5) * fmax(0, r - 25) || hypot(u - x, v - y) < D + edge)) return 0; } }
  return 1;
}
#define DAY_HITS 3      // with two players: seen at this many flashes in a row before the way for daylight may add a circle, and never as proven
int bc_targets(Beacon *b, double t, BCTarget *out) {
  double m[9]; int n = 0; held(b, t, m);
  for (int i = 0; i < TRACKS && n < 2 * BC_LIGHTS; i++) {
    Track *k = &b->tr[i]; if (!k->live) continue; double p[3], s = fmin(fmax(t - k->last, 0), 250) / 1000 * (k->run < 5 ? k->run / 5. : 1); for (int a = 0; a < 3; a++) p[a] = k->d[a] + k->v[a] * s; unit(p);
    BCTarget q = {0, 0, (float)k->r, -1, 0, k->last, k->born}; if (k->away || !place(b, m, p, &q.x, &q.y) || !inside(b, q.x, q.y, -(float)k->r)) continue;
    if (b->me >= 0 && b->owner[b->me] == i) continue;
    for (int o = 0; o < BC_PLAYERS; o++) if (b->owner[o] == i) { int calm = b->strict < 2 && (t - b->unrest > BC_UNREST || !b->strict) && k->blinks == 0; if (k->score[o] < 2.4 && (!calm || k->lost[o] || t - k->shaky < 400 || k->r > 150)) { q.who = b->players > 2 ? -2 : -3; break; }
      if (!k->lit && t - fmax(k->last, k->back) > BC_DARK + 50 + fmax(0, expect(b, o, 1) - expect(b, o, 0))) { q.who = -2; break; }      // their flash should be back by now: they went behind something
      q.who = o; q.state = k->score[o] >= (b->players > 2 || b->strict == 2 ? 4.4 : calm ? 2.4 : 3.4) ? 2 : 1; if (b->players > 2 && !ownTurn(b, k, o)) q.state = 1; for (int p = 0; p < BC_PLAYERS; p++) if (p != o && b->close[o < p ? o : p][o < p ? p : o] && !apart2(b, o, p, t)) q.state = 1; }
    if (q.who == -1) for (int o = 0; o < BC_PLAYERS; o++) if (o != b->me && b->owner[o] >= 0 && b->tr[b->owner[o]].score[o] >= 2.4 && k->score[o] >= 3.4 && k->won[o] > 2 && k->lost[o] * 3 < k->won[o] && k->blinks == 0 && k->strip < .5) { int two = 0; for (int p = 0; p < BC_PLAYERS; p++) if (p != o && k->score[p] > 0) two = 1; if (!two && (k->lit || t - k->last < BC_DARK + 50)) q.twin = 1 + o; }
    if (q.twin) { q.state = 2; out[n++] = q; continue; }
    if (q.who == -2) continue; int held = q.who == -3; if (held) q.who = -1;
    if (q.who < 0 && !held) { int may = 0; for (int o = 0; o < BC_PLAYERS; o++) if (b->edges[o] && b->owner[o] < 0 && k->score[o] > -1 && k->lost[o] < 1) may = 1; if (!may || !k->lit || k->blinks > 2) continue; }
    out[n++] = q;
  }
  // The two ways check each other: a light is not proven while the comparison of pictures clearly sees that player somewhere else, or another player right there.
  for (int i = 0; i < n; i++) if (out[i].state == 2 && out[i].who >= 0) for (int q = 0; q < BC_PLAYERS; q++) { const Pulse *k = &b->pulse[q]; if (q == b->me || k->hits < 3 || !k->sure || t - k->t > BC_PERIOD) continue;
    double x = (out[i].x - b->w * .5) / b->f, y = -(out[i].y - b->h * .5) / b->f, d[3], wide = atan2(fmax(k->r, out[i].r), b->f) * 57.3; for (int a = 0; a < 3; a++) d[a] = m[6 + a] + m[a] * x + m[3 + a] * y; unit(d); double off = angle(d, k->d);
    if (q == out[i].who ? !out[i].twin && off > CROSS_FAR + wide * 1.2 : off < CROSS_NEAR + wide * .5) out[i].state = 1; }
  // What the comparison of pictures found: agrees with the light above, corrects it, or fills in where there is none.
  for (int o = 0; o < BC_PLAYERS; o++) { int how = o == b->me ? 0 : pulsing(b, o, t); if (!how) continue; const Pulse *k = &b->pulse[o]; float x, y; double kd[3], ks = fmin(fmax(t - fmax(k->t, k->seen), 0), 250) / 1000; for (int i = 0; i < 3; i++) kd[i] = k->d[i] + k->v[i] * ks; unit(kd); if (!place(b, m, kd, &x, &y) || !inside(b, x, y, (float)fmin(60, 20 + k->r * .8))) continue;
    // Two players in the same direction: a light that belongs to the other one, or that both could be, never becomes proven here.
    int other = 0; for (int q = 0; q < BC_PLAYERS; q++) if (q != o && q != b->me) { if (b->close[o < q ? o : q][o < q ? q : o]) how = 1; const Pulse *z = &b->pulse[q]; double w = 5 + atan2(fmax(k->r, z->r), b->f) * 57.3; if (z->hits > 1 && t - z->t < 700 && angle(z->d, kd) < w) how = 1; int i = b->owner[q]; if (i >= 0 && b->tr[i].live && b->tr[i].score[q] > 1 && angle(b->tr[i].d, kd) < w) other = 1; }
    if (other) continue;
    double since = t - fmax(k->t, k->seen); if (since > 45 && shining(b, o, t) == 1 && shining(b, o, t - 35) == 1 && (k->hits < STAY || k->miss || since > 230)) continue;      // it should be shining there, and it isn't. (Between white things that can't be told: someone who has just changed there several times running stays until the next change)
    if (since > (k->r >= 40 ? 60 : 35) || k->hits < (k->keptT > 0 && k->born - k->keptT < 1500 ? 4 : 6) || k->miss || sqrt(dot(k->v, k->v)) * 57.3 > 8 || (doubtful(b, k, o, t) && !steady(b, k, o))) how = 1;
    // A neat light close by knows better where it is, also while they move: take its place. Without one, someone who moves fast isn't where they were at their last change any more.
    double own = atan2(k->r, b->f) * 57.3, near = 1.2 + own * .8; const Track *l = 0; for (int i = 0; i < TRACKS; i++) { const Track *q = &b->tr[i]; double a = angle(q->d, kd); if (!q->live || q->away || t - q->last > BC_DARK + 60 || q->lost[o] > q->won[o] + 1 || a > near) continue; near = a; l = q; }
    if (b->players > 2 && (!l || l->score[o] < 1 || !ownTurn(b, l, o))) how = 1;      // a neat light only vouches for them if it has already changed when they did
    if (l) { double s = fmin(fmax(t - l->last, 0), 250) / 1000 * (l->run < 5 ? l->run / 5. : 1); for (int a = 0; a < 3; a++) kd[a] = l->d[a] + l->v[a] * s; unit(kd); if (!place(b, m, kd, &x, &y)) continue; }
    else if (sqrt(dot(k->v, k->v)) * 57.3 > 10 + own) continue;
    int at = -1; for (int i = 0; i < n; i++) if (out[i].who == o && !out[i].twin) at = i; double wide = atan2(fmax(k->r, at < 0 ? 0 : out[at].r), b->f) * 57.3;
    if (at >= 0 && hypot(out[at].x - x, out[at].y - y) < tan((3 + wide) / 57.3) * b->f) { if (how == 2 && out[at].state == 1 && k->r >= 25) out[at].state = 2; continue; }
    if (at >= 0) { /* a light that agrees as well, but somewhere else: a reflection. Where most got brighter, that is them */
      const Spot *S = b->spot[o][b->bank[o]]; double beside = 0; for (int q = 0; q < SPOTS; q++) if (q != b->lead[o] && S[q].e > beside) { float u, v; double d[3]; ahead(&S[q], t, d); if (place(b, m, d, &u, &v) && hypot(u - out[at].x, v - out[at].y) < 40 + S[q].r + out[at].r) beside = S[q].e; }
      if (b->lead[o] < 0 || k->hits < 3 || k->miss > (k->hits > 5) || (beside <= 0 && S[b->lead[o]].e < 6)) continue; out[at] = (BCTarget){x, y, (float)fmax(k->r, 8), o, how, k->t, k->born, 0}; continue; }
    if (at < 0) { int i = b->owner[o]; if (i >= 0 && b->tr[i].live && k->r < 40 && k->hits < 4 && b->tr[i].score[o] > 1 && t - b->tr[i].last < 250 && angle(b->tr[i].d, kd) > 3) continue; if (n >= 2 * BC_LIGHTS) continue; at = n++; }
    out[at] = (BCTarget){x, y, (float)fmax(k->r, 8), o, how, k->t, k->born, 0};
  }
  // How believable is a circle that has only a few changes behind it? Less so where many places change by chance, while the phone turns fast, and where it doesn't look like a flash: hot in the middle, dark before, little around it.
  for (int i = 0; i < n; i++) { int o = out[i].who; if (o < 0 || o == b->me || out[i].twin) continue; const Track *k = 0; for (int j = 0; j < TRACKS; j++) if (b->tr[j].live && b->tr[j].born == out[i].born) k = &b->tr[j];
    const Spot *z = b->lead[o] >= 0 ? &b->spot[o][b->bank[o]][b->lead[o]] : 0; int got = k ? k->won[o] : b->pulse[o].hits; double e = k ? k->score[o] : z ? z->e : 0, look = z ? z->look : 0;
    double x = (out[i].x - b->w * .5) / b->f, y = -(out[i].y - b->h * .5) / b->f, d[3]; for (int a = 0; a < 3; a++) d[a] = m[6 + a] + m[a] * x + m[3 + a] * y; unit(d);
    double sum = .25 + .42 * got + (k ? .09 : -.02) * fmin(e, 20) + (k ? .3 : .49) * fmax(-5, fmin(4, look)) - .52 * fmin(4, b->churn[o]) - (k ? .3 : .58) * fmin(120, b->spun) / 40 + (out[i].r >= 40 ? (k ? 2.4 : 1.3) : 0);
    double ago = t - b->shownT[o]; if (ago < 1500 && angle(b->shown[o], d) < 4 + ago * .012 + atan2(out[i].r, b->f) * 57.3 * .5) sum += 1.5;
    if (!b->dayOn && got < 9 && sum < SURE) { out[i] = out[--n]; i--; continue; }
    if (out[i].state == 2) { memcpy(b->shown[o], d, 24); b->shownT[o] = t; } }
  // By day the third way decides where a player is, unless only the other two are sure. What they found somewhere else is mostly a door frame or a hand that this flash lights up.
  // With two players in a lit room it only fills in: on real recordings it found more door frames and walls than players there.
  for (int late = 0; late < 2; late++) {
  if (b->dayOn && late == (b->players < 3)) for (int o = 0; o < BC_PLAYERS; o++) { if (o == b->me || !b->edges[o]) continue; const Found *w = &b->day->who[o]; if (late) { int had = 0; for (int i = 0; i < n; i++) if (out[i].who == o && !out[i].twin) had = 1; if (had || w->state < DAY_HITS) continue; } double p[3], s = fmin(fmax(t - w->seen, 0), 250) / 1000; float x = 0, y = 0; for (int i = 0; i < 3; i++) p[i] = w->d[i] + w->v[i] * s; unit(p); { int had = 0; for (int i = 0; i < n; i++) if (out[i].who == o && !out[i].twin && out[i].state > had) had = out[i].state; if (had && (b->players > 2 || (w->state < 2 && had >= w->state))) continue; }      /* with three or more the older ways come first: they never mix two players up */ int here = w->state && place(b, m, p, &x, &y) && inside(b, x, y, 8), was = 0; float ox = 0, oy = 0;
    for (int i = 0; i < n; i++) if (out[i].who == o && !out[i].twin) { int near = here && hypot(out[i].x - x, out[i].y - y) < 40 + w->r; if (near && out[i].state > was) { was = out[i].state; ox = out[i].x; oy = out[i].y; } if (here) { out[i] = out[--n]; i--; } }
    if (!here || n >= 2 * BC_LIGHTS) continue; if (was) { x = ox; y = oy; } int state = w->state; if (was == 2 && w->hits > 2) state = 2; if (b->players > 2 || late) state = 1;
    for (int q = 0; q < BC_PLAYERS; q++) if (q != o && q != b->me && b->edges[q]) { const Found *z = &b->day->who[q]; if (b->close[o < q ? o : q][o < q ? q : o] || (z->state && t - z->at < 700 && angle(z->d, w->d) < 5 + atan2(fmax(z->r, w->r), b->f) * 57.3)) state = 1; }
    out[n++] = (BCTarget){x, y, (float)fmax(w->r, 8), o, state, w->seen, w->at, 0}; }
  if (late) continue;
  // The fourth way fills in where the others found nothing, and overrules them where it is much surer. fusion
  if (b->seep && b->players < 3) for (int o = 0; o < BC_PLAYERS; o++) { if (o == b->me || !b->edges[o]) continue; Hunch *w = &b->seep->who[o]; int at = -1; for (int i = 0; i < n; i++) if (out[i].who == o && !out[i].twin && (at < 0 || out[i].state > out[at].state)) at = i;
    double fast = sqrt(dot(w->v, w->v)) * 57.3; int runs = 0; if (at >= 0) for (int i = 0; i < TRACKS; i++) { const Track *k = &b->tr[i]; if (k->live && k->born == out[at].born && t - k->last < 120 && sqrt(dot(k->v, k->v)) * 57.3 > 8) runs = 1; }      // a neat light that is followed while it runs is ahead of where the last change was
    Pulse spot = {.r = 14}; memcpy(spot.d, w->d, 24); int doubt = doubtful(b, &spot, o, t), loud = w->amp > FAINT_LOUD && t - b->shownT[o] > 3000 && t - w->seen > 3000;      /* nobody was here for a while, and this is no faint light: the other ways know better, a lamp may blink at the right moment two or three times */ double least = FAINT_SHOW + (w->base < (b->gain > FAINT_DIM ? 90 : FAINT_BASE) ? 9 : w->hits < 2 ? FAINT_FIRST : loud && w->hits < FAINT_ROW ? 3 : 0); if (w->hits && t - w->t < (at < 0 && (fast > FAINT_FAST || w->hits < 2) ? FAINT_BRIEF : BC_PERIOD + 70) && w->sure > least) { float x, y; int here = place(b, m, w->d, &x, &y) && inside(b, x, y, 8), state = w->sure > FAINT_SURE && w->hits > FAINT_HITS ? 2 : 1; if (doubt && (w->hits < 9 || w->odd > FAINT_CALM)) state = 1;      /* a light that blinked there at other moments: not proven so soon */
      if (here && at >= 0 && hypot(out[at].x - x, out[at].y - y) < 60 + out[at].r) { if (state > out[at].state) out[at].state = state; }
      else if (here && (at < 0 ? n < 2 * BC_LIGHTS : w->sure > (b->dayOn ? FAINT_SHOW : out[at].state == 2 ? FAINT_OVER : FAINT_MAYBE) + (runs ? 1.5 : 0))) { if (at < 0) at = n++; else for (int i = 0; i < n; i++) if (i != at && out[i].who == o && !out[i].twin) { out[i] = out[--n]; if (at == n) at = i; i--; } out[at] = (BCTarget){x, y, 14, o, state, w->t, w->born, 0}; w->used = t; } }
    // The fifth way, the last second all at once, in lit rooms only: in a dark one a flash stands out, and the other ways are better and sooner.
    if (b->slow) { const Glow *g = &b->slow->who[o], *l = &b->slow->now[o]; int fresh = g->ok && t - g->t < GLOW_STAY; if (l->ok && t - l->t < GLOW_STAY && (!fresh || l->sure > g->sure)) g = l, fresh = 1; float x, y;
      if (fresh && b->slow->lit > (b->dayOn ? GLOW_LIT : GLOW_DUSK) && place(b, m, g->d, &x, &y) && inside(b, x, y, 8)) { int state = g->sure > GLOW_SURE && !doubt ? 2 : 1;
        if (at >= 0 && hypot(out[at].x - x, out[at].y - y) < 60 + out[at].r) { if (state > out[at].state) out[at].state = state; }
        else if (at < 0 ? n < 2 * BC_LIGHTS && g->sure > (bc_careful(b, t) > 0 ? GLOW_WARY : GLOW_SHOW) : g->sure > (out[at].state == 2 ? GLOW_SURE : GLOW_OVER) + (runs ? .1 : 0)) { if (at < 0) at = n++; else for (int i = 0; i < n; i++) if (i != at && out[i].who == o && !out[i].twin) { out[i] = out[--n]; if (at == n) at = i; i--; } out[at] = (BCTarget){x, y, 14, o, state, g->t, w->t > 0 ? w->t : g->t, 0}; w->used = t; } } }
    if (at >= 0) { double x = (out[at].x - b->w * .5) / b->f, y = -(out[at].y - b->h * .5) / b->f, d[3]; for (int a = 0; a < 3; a++) d[a] = m[6 + a] + m[a] * x + m[3 + a] * y; unit(d); if (out[at].state == 2) w->seen = t; if (t - w->used < 700 && w->bornAt > 0 && fabs(t - w->bornAt) < 700 && angle(w->bornD, d) < 12) out[at].born = w->bornIs; else w->bornIs = out[at].born; w->bornAt = t; memcpy(w->bornD, d, 24); } }
  }
  // Whichever way found them last: the same circle keeps its birthday, or the app would take it for a new one at every flash.
  if (b->dayOn) for (int i = 0; i < n; i++) { int o = out[i].who; if (o < 0 || o == b->me || out[i].twin) continue; Found *w = &b->day->who[o]; double x = (out[i].x - b->w * .5) / b->f, y = -(out[i].y - b->h * .5) / b->f, d[3]; for (int a = 0; a < 3; a++) d[a] = m[6 + a] + m[a] * x + m[3 + a] * y; unit(d);
    if (w->bornAt > 0 && fabs(t - w->bornAt) < 700 && angle(w->bornD, d) < 12) out[i].born = w->born; else w->born = out[i].born;
    w->bornAt = t; memcpy(w->bornD, d, 24); }
  // Three or more players: a shot may never count for the wrong one. A circle is only proven while the light under it does what this player's flash does, and while nobody else can have come there. Otherwise their next change decides.
  // If their phone never said how late its flash comes, a learned delay (the mean of off and on) of more than half a turn could just as well be the next player's flash.
  // A reflection without a circle never counts then: what blinks at nearly our pace, or another player walking there, looks just like it.
  if (b->players > 2) for (int i = 0; i < n; i++) { if (out[i].twin) { out[i] = out[--n]; i--; continue; } int o = out[i].who; if (o < 0 || o == b->me || out[i].twin || out[i].state != 2) continue;
    double x = (out[i].x - b->w * .5) / b->f, y = -(out[i].y - b->h * .5) / b->f, d[3], best = 1.5 + atan2(out[i].r, b->f) * 57.3; for (int a = 0; a < 3; a++) d[a] = m[6 + a] + m[a] * x + m[3 + a] * y; unit(d);
    const Track *k = 0; for (int j = 0; j < TRACKS; j++) { const Track *q = &b->tr[j]; if (!q->live || q->score[o] < 1) continue; double p[3], s = fmin(fmax(t - q->last, 0), 250) / 1000 * (q->run < 5 ? q->run / 5. : 1); for (int a = 0; a < 3; a++) p[a] = q->d[a] + q->v[a] * s; unit(p); double a = angle(p, d); if (a < best) { best = a; k = q; } }
    int now = due(b, o, t); int rival = 0; if (k) for (int q = 0; q < BC_PLAYERS; q++) if (q != o && q != b->me && b->edges[q] && k->score[q] > k->score[o] - 4) rival = 1;
    int young = k ? k->won[o] < 2 : 1, shape = k ? k->strip >= .5 : 1, lagged = b->prior[o][0] <= 0 && (b->lags[o][0] < 3 || b->lags[o][1] < 3 || b->lag[o][0] + b->lag[o][1] > BC_PERIOD / 4);
    if (!k || rival || young || shape || lagged || !k->turns || !ownTurn(b, k, o) || k->turn[(k->turns - 1) % TURNS].hi <= k->broke || k->off || (k->lit && now == 0) || (!k->lit && now == 1) || (!k->lit && others(b, o, d, k->r, t - k->last, t)) || (k->lit && !(k->turns && k->turn[(k->turns - 1) % TURNS].on) && others(b, o, d, k->r, 0, t))) out[i].state = 1; }
  // Someone else is right beside them, or was a moment ago: nobody can tell later which of the two a shot at this circle was meant for.
  // Who else is right there. For a light without a name yet: a shot at it may only ever count for the one player who was just seen there (hint), and for nobody if there were two.
  for (int i = 0; i < n; i++) { out[i].crowd = 0; out[i].hint = -1; int o = out[i].who, there = 0; if (b->players < 3) continue; double x = (out[i].x - b->w * .5) / b->f, y = -(out[i].y - b->h * .5) / b->f, d[3]; for (int a = 0; a < 3; a++) d[a] = m[6 + a] + m[a] * x + m[3 + a] * y; unit(d);
    for (int q = 0; q < BC_PLAYERS; q++) { if (q == o || q == b->me || !b->edges[q] || (o >= 0 && !out[i].twin && apart2(b, o, q, t))) continue; int by = o >= 0 && b->close[o < q ? o : q][o < q ? q : o];
      const Pulse *k = &b->pulse[q]; if (k->hits > 1 && t - k->t < 700 && angle(k->d, d) < CROWD + atan2(fmax(k->r, out[i].r), b->f) * 57.3) by = 1;
      int w = b->owner[q]; if (w >= 0 && b->tr[w].live && t - b->tr[w].last < 700 && angle(b->tr[w].d, d) < CROWD + atan2(fmax(b->tr[w].r, out[i].r), b->f) * 57.3) by = 1;
      if (by) { there++; out[i].hint = q; } }
    if (o >= 0) { out[i].hint = -1; out[i].crowd = there > 0; if (there && !out[i].twin) out[i].state = 1; } else if (there > 1) { out[i].hint = -1; out[i].crowd = 1; } }
  return n;
}

// ---------------------------------------------------------------- this phone's own flash
double bc_brightness(const uint8_t *p, int w, int h, int row) { long sum = 0; int n = 0; for (int y = 8; y < h; y += 16) for (int x = 8; x < w; x += 16) { sum += p[(long)y * row + x]; n++; } return n ? (double)sum / n : 0; }
void bc_own(BCOwn *o, double t, double v, double sw, int on) {
  if (o->n && t - o->t[0] < 12) return;                     // at 120 pictures a second every other one is enough, or the 8 kept here would cover too little time
  for (int i = 7; i > 0; i--) { o->t[i] = o->t[i - 1]; o->v[i] = o->v[i - 1]; }
  o->t[0] = t; o->v[0] = v; if (o->n < 8) { o->n++; return; }
  if (t < sw + 100 || o->t[1] >= sw + 100) return;           // look back once, 100 ms after each switch
  int best = -1; double top = 0, all = 0; for (int i = 0; i < 7; i++) { double d = (o->v[i] - o->v[i + 1]) * (on ? 1 : -1); all += fabs(d); if (d > top) { top = d; best = i; } }
  if (best < 0 || top < 1.2 || top < all * .5 || o->t[best + 1] < sw - 25 || o->t[best] - o->t[best + 1] > 40) return;       // the room has to change once, clearly
  o->at[on][o->got[on]++ % 9] = (o->t[best] + o->t[best + 1]) / 2 - sw;
}
static double middle(const double *v, int n) { double s[9]; memcpy(s, v, n * 8); for (int i = 0; i < n; i++) for (int j = i + 1; j < n; j++) if (s[j] < s[i]) { double t = s[i]; s[i] = s[j]; s[j] = t; } return s[n / 2]; }
int bc_ownlag(const BCOwn *o, double *off, double *on) { if (o->got[0] < 3 || o->got[1] < 3) return 0; *off = fmax(1, middle(o->at[0], o->got[0] < 9 ? o->got[0] : 9)); *on = fmax(1, middle(o->at[1], o->got[1] < 9 ? o->got[1] : 9)); return 1; }
#ifdef DEBUG
#include <stdio.h>
void bc_show(Beacon *b, double t) { for (int i = 0; i < TRACKS; i++) { Track *k = &b->tr[i]; if (!k->live) continue; float x = 0, y = 0; place(b, b->m, k->d, &x, &y); int own = -1; for (int o = 0; o < 4; o++) if (b->owner[o] == i) own = o; printf("      %5.0f tr%d %s%s %4.0f,%4.0f r%.0f own%d strip %.2f sc %.1f %.1f %.1f w%d,%d l%d,%d blinks %d born %.0f seen %.0f v %.2f | ", t, i, k->lit ? "LIT" : "dark", k->away ? " away" : "", x, y, k->r, own, k->strip, k->score[0], k->score[1], k->score[2], k->won[0], k->won[1], k->lost[0], k->lost[1], k->blinks, k->born, k->last, sqrt(dot(k->v, k->v)) * 57.3); for (int q = 0; q < TURNS && q < k->turns; q++) printf("%c%.0f-%.0f%s ", k->turn[q].on ? '+' : '-', k->turn[q].lo, k->turn[q].hi, k->turn[q].clean ? "" : "?"); puts(""); }
  for (int o = 0; o < 4; o++) if (b->edges[o]) { printf("        p%d lag %.0f/%.0f slack %.0f/%.0f edges ", o, expect(b, o, 0), expect(b, o, 1), slack(b, o, 0), slack(b, o, 1)); for (int i = 0; i < EDGES; i++) if (b->edge[o][i].k >= 0 && b->edge[o][i].t > t - 500) printf("%c%.0f ", b->edge[o][i].on ? '+' : '-', b->edge[o][i].t); puts(""); } }
#endif

// ---------------------------------------------------------------- is it day?
// cd: how bright the place is that the camera points at, in candela per square metre: below 10 in a home in the evening, 20 to 100 in a room by day, hundreds by a window, thousands outside.
// On when most of the last four seconds were above `up`, off when nearly all were below `down`. In between everything stays as it was: a lamp, a door you walk through or the last light of the
// day don't switch it back and forth.
int bc_daytime(BCSky *s, double t, double cd, double up, double down) {
  if (cd <= 0 || (s->n && t - s->at < 250)) return s->on;
  if (s->n && t - s->at > 3000) s->n = 0;
  s->v[s->n++ % 16] = cd; s->at = t; if (s->n < 16) return s->on; int over = 0, under = 0; for (int i = 0; i < 16; i++) { over += s->v[i] > up; under += s->v[i] < down; }
  if (!s->on && over >= 11) s->on = 1; else if (s->on && under >= 14) s->on = 0;
  return s->on;
}
// The test of the brightness: up to three small patches of the picture around where a light is, or was a moment ago, 15 x 15 points of 8 x 8 pixels. Far too coarse to recognise anybody.
int bc_patches(Beacon *b, double t, BCPatch *out) {
  if (!b->pasts || !b->dayOn) return 0; const Past *p = &b->past[(b->pasts - 1) % PAST]; if (p->t != t) return 0; double s = b->w / GW < b->h / GH ? b->w / GW : b->h / GH; int n = 0;
  for (int k = 0; k < BC_PLAYERS + FLIPS && n < 3; k++) { const double *d; int who = -1; if (k < BC_PLAYERS) { if (k == b->me || !b->edges[k] || t - b->day->who[k].at > 1500) continue; d = b->day->who[k].d; who = k; } else { const Flip *f = &b->day->f[(b->day->n - 1 - (k - BC_PLAYERS) + 1000 * FLIPS) % FLIPS]; if (!f->n || t - f->t > 400) continue; d = f->d; }
    float x, y; if (!place(b, p->m, d, &x, &y) || !inside(b, x, y, 0)) continue; int cx = x / s, cy = y / s, same = 0; for (int i = 0; i < n; i++) same |= abs(out[i].x - cx) < 8 && abs(out[i].y - cy) < 8; if (same) continue;
    BCPatch *q = &out[n++]; q->who = who; q->x = cx; q->y = cy; for (int j = 0; j < 15; j++) for (int i = 0; i < 15; i++) { int a = cx + i - 7, c = cy + j - 7; q->v[j * 15 + i] = a < 0 || c < 0 || a >= GW || c >= GH ? 0 : p->g[c * GW + a]; } }
  return n;
}
