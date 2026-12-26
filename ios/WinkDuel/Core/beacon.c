#include "beacon.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

// ---------------------------------------------------------------- finding lights
enum { GW = 90, GH = 160, BIG = 60, WHITE = 246 };
typedef struct { uint8_t g[GW * GH], seen[GW * GH]; int stack[GW * GH * 2], cells[GW * GH]; } Grid;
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
static float rank(const BCLight *l) { return l->r > 90 ? -l->r : l->r; }         // when there are too many: the largest first, but not whole windows
int bc_find(const uint8_t *p, int w, int h, int row, BCLight *out) {
  int s = w / GW < h / GH ? w / GW : h / GH; if (s < 1) return 0;
  if (!grid) grid = malloc(sizeof *grid);
  Grid *G = grid; int count[256] = {0}, n = 0;
  for (int y = 0; y < GH; y++) for (int x = 0; x < GW; x++) { int top = 0; for (int j = 0; j < s; j++) { const uint8_t *l = p + (long)(y * s + j) * row + x * s; for (int i = 0; i < s; i++) if (l[i] > top) top = l[i]; } G->g[y * GW + x] = top; count[top]++; }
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
  int m = 0; while (m < BC_LIGHTS && m < n) { int b = m; for (int i = m + 1; i < n; i++) if (rank(&all[i]) > rank(&all[b])) b = i; BCLight t = all[m]; all[m] = all[b]; all[b] = t; out[m] = all[m]; m++; }
  return m;
}

// ---------------------------------------------------------------- telling whose light it is
enum { EDGES = 16, TRACKS = 48, TURNS = 8, POSES = 64, LAMPS = 12, PATH = 9 };
typedef struct { double t; long k; int on; } Edge;
typedef struct { double lo, hi; int on, clean, used, judged, calm; } Turn;         // the light changed somewhere between two pictures
typedef struct {
  double from, back; int live, lit, shots, darkShots, away; double d[3], v[3], r, born, last, change, fast; float score[BC_PLAYERS]; long done[BC_PLAYERS]; int won[BC_PLAYERS], lost[BC_PLAYERS]; Turn turn[TURNS]; int turns, blinks; double odd, shaky; int off, run, row; double path[PATH][3], pathT[PATH]; int paths;
 double mute, strip; } Track;
typedef struct { double t, m[9]; } Pose;
struct Beacon {
  int players; Edge edge[BC_PLAYERS][EDGES]; int edges[BC_PLAYERS]; long top[BC_PLAYERS];
  int me; double gain, unrest; int strict; uint8_t was[GW * GH]; int wasOk;
  int close[BC_PLAYERS][BC_PLAYERS]; double prior[BC_PLAYERS][2], lag[BC_PLAYERS][2], dev[BC_PLAYERS][2]; int lags[BC_PLAYERS][2];
  Track tr[TRACKS]; int owner[BC_PLAYERS]; struct { double d[3], t, r; int ok; } mem[BC_PLAYERS]; struct { double d[3], t; } lamp[LAMPS];
  Pose pose[POSES]; int poses; double last, before, m[9]; float f; int w, h;
};
static const double OFFSET[BC_PLAYERS] = {0, 87.5, 175, 262.5};      // everyone goes dark at a different time
double bc_due(int slot, double start, long k) { return start + OFFSET[slot & 3] + (k >> 1) * BC_PERIOD + (k & 1 ? BC_DARK : 0); }
Beacon *bc_new(void) { Beacon *b = calloc(1, sizeof *b); b->strict = 1; bc_reset(b, 2); return b; }
void bc_strict(Beacon *b, int v) { b->strict = v < 0 ? 0 : v > 2 ? 2 : v; }
void bc_free(Beacon *b) { free(b); }
void bc_reset(Beacon *b, int players) { Pose p[POSES]; int n = b->poses, strict = b->strict; double gain = b->gain > 0 ? b->gain : 1; memcpy(p, b->pose, sizeof p); memset(b, 0, sizeof *b); memcpy(b->pose, p, sizeof p); b->poses = n; b->strict = strict; b->players = players; for (int i = 0; i < BC_PLAYERS; i++) { b->owner[i] = -1; b->top[i] = -1; for (int j = 0; j < EDGES; j++) b->edge[i][j].k = -1; } for (int i = 0; i < LAMPS; i++) b->lamp[i].t = -1e12;
  b->me = -1; b->gain = gain; b->unrest = -1e12; b->last = b->before = -1e12; b->f = 1000; b->w = 720; b->h = 1280; b->m[0] = b->m[4] = b->m[8] = 1; }
void bc_lag(Beacon *b, int w, double *off, double *on, int *n) { *off = b->lag[w][0]; *on = b->lag[w][1]; *n = b->lags[w][0] < b->lags[w][1] ? b->lags[w][0] : b->lags[w][1]; }

static double dot(const double *a, const double *b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }
static double angle(const double *a, const double *b) { double c[3] = {a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]}; return atan2(sqrt(dot(c, c)), dot(a, b)) * 57.29578; }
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
static int inside(const Beacon *b, float x, float y, float edge) { return x > edge && y > edge && x < b->w - edge && y < b->h - edge; }

static const Edge *edgeAt(const Beacon *b, int o, long k) { const Edge *e = &b->edge[o][k % EDGES]; return b->edges[o] && e->k == k ? e : 0; }
static double expect(const Beacon *b, int o, int on) { return b->lags[o][on] >= 3 ? b->lag[o][on] : b->prior[o][on] > 0 ? b->prior[o][on] : 40; }
static double slack(const Beacon *b, int o, int on) { if (b->lags[o][on] >= 3) return fmin(b->players > 2 ? 21 : 34, 12 + 2 * b->dev[o][on]); return b->players > 2 ? 21 : b->prior[o][on] > 0 ? 26 : 44; }
static int darkNow(const Beacon *b, int o, double t) { const Edge *l = 0; for (int i = 0; i < EDGES; i++) { const Edge *e = &b->edge[o][i]; if (b->edges[o] && e->k >= 0 && e->t < t && (!l || e->t > l->t)) l = e; } return l && !l->on && t > l->t + expect(b, o, 0) + 26 && t < l->t + BC_DARK - 25; }
static void drop(Beacon *b, int i) { b->tr[i].live = 0; for (int o = 0; o < BC_PLAYERS; o++) if (b->owner[o] == i) b->owner[o] = -1; }
void bc_gone(Beacon *b, int o) { if (b->owner[o] >= 0) { Track *k = &b->tr[b->owner[o]]; for (int q = 0; q < TURNS; q++) k->turn[q].judged = 1; k->mute = b->last + 500; } b->owner[o] = -1; b->mem[o].ok = 0; b->edges[o] = 0; for (int i = 0; i < EDGES; i++) b->edge[o][i].k = -1; for (int i = 0; i < TRACKS; i++) { b->tr[i].score[o] = 0; b->tr[i].won[o] = b->tr[i].lost[o] = 0; b->tr[i].done[o] = b->top[o]; } }

void bc_prior(Beacon *b, int o, double off, double on) { b->prior[o][0] = off; b->prior[o][1] = on; }
void bc_edge(Beacon *b, int o, long k, double t, int on) {
  if (o < 0 || o >= BC_PLAYERS || k < 0 || edgeAt(b, o, k) || k + EDGES <= b->top[o]) return;
  b->edge[o][k % EDGES] = (Edge){t, k, on}; b->edges[o]++; if (k > b->top[o]) b->top[o] = k;
}
// Is player o's flash on at time t, as far as we know? 1 on, 0 off, -1 unknown
static int shining(const Beacon *b, int o, double t) { const Edge *l = 0; for (int i = 0; i < EDGES; i++) { const Edge *e = &b->edge[o][i]; if (b->edges[o] && e->k >= 0 && e->t + expect(b, o, e->on) <= t && (!l || e->t > l->t)) l = e; } return l && t - l->t < 400 ? l->on : -1; }

static void turned(Track *k, double lo, double hi, int on, int clean, int calm) { k->turn[k->turns++ % TURNS] = (Turn){lo, hi, on, clean, 0, 0, calm}; }
static double gap(const Turn *u, double at) { return at < u->lo ? u->lo - at : at > u->hi ? at - u->hi : 0; }
static void learn(Beacon *b, int o, const Edge *e, const Turn *u) {
  double v = (u->lo + u->hi) / 2 - e->t; int on = e->on, n = b->lags[o][on]; if (u->hi - u->lo > 40) return;
  if (n < 3) { b->lag[o][on] = (b->lag[o][on] * n + v) / (n + 1); b->dev[o][on] = 9; } else { double d = v - b->lag[o][on]; b->lag[o][on] += .15 * d; b->dev[o][on] += .1 * (fabs(d) - b->dev[o][on]); }
  b->lags[o][on]++;
}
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
        } else if (t > at + tol + 34) {
          // It should have changed and didn't. Only counts if we were looking at it all that time.
          k->done[o] = e->k; if (k->from < at - tol - 20 && !k->away && k->fast < at - 60) { if (k->lit == !e->on || k->lit) { k->score[o] -= 2.5f; k->lost[o]++; } if (k->score[o] < -6) k->score[o] = -6; }
        }
      }
    }
    for (int q = 0; q < TURNS && q < k->turns; q++) { Turn *u = &k->turn[q]; if (u->judged || t < u->hi + 110) continue; int wait = 0; if (t < u->hi + 420) for (int o = 0; o < BC_PLAYERS; o++) if (b->edges[o] && b->top[o] >= 0 && b->edge[o][b->top[o] % EDGES].t + expect(b, o, 0) < u->hi + 20) wait = 1; if (wait) continue; u->judged = 1; if (u->used || !u->clean || u->hi < k->mute) continue; k->odd = t; if (++k->blinks > 1 || k->won[0] + k->won[1] + k->won[2] + k->won[3] < 2) b->unrest = t; k->row = 0; for (int o = 0; o < BC_PLAYERS; o++) if (k->score[o] > -6) k->score[o] -= 1.6f; }      // changed when nobody's flash did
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
  memcpy(b->was, g, sizeof b->was); b->wasOk = 1; return n;
}
void bc_frame(Beacon *b, double t, const BCLight *L, int n, int w, int h, float f) {
  double m[9]; held(b, t, m); if (n > BC_LIGHTS) n = BC_LIGHTS;
  double dt = t - b->last; int gapless = dt < 90; double turn = b->last > 0 && dt > 0 && dt < 200 ? angle(m + 6, b->m + 6) / dt * 1000 : 0; b->w = w; b->h = h; b->f = f;      // degrees a second
  if (dt > 1000 || dt <= 0) for (int i = 0; i < TRACKS; i++) if (b->tr[i].live) drop(b, i);
  double D[BC_LIGHTS][3]; int of[BC_LIGHTS]; for (int j = 0; j < n; j++) { of[j] = -1; double a = (L[j].x - w * .5) / f, c = -(L[j].y - h * .5) / f; for (int i = 0; i < 3; i++) D[j][i] = m[6 + i] + m[i] * a + m[3 + i] * c; unit(D[j]); }
  double P[TRACKS][3]; int got[TRACKS];
  for (int i = 0; i < TRACKS; i++) { got[i] = -1; Track *k = &b->tr[i]; if (!k->live) continue; double s = fmin(t - k->last, 200) / 1000 * (k->run < 5 ? k->run / 5. : 1); for (int a = 0; a < 3; a++) P[i][a] = k->d[a] + k->v[a] * s; unit(P[i]); }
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
    else { int who = -1, two = 0; for (int o = 0; o < BC_PLAYERS; o++) if (b->mem[o].ok && b->owner[o] < 0 && t - b->mem[o].t < 3000 && t - b->unrest > 20000 && !(L[j].big & BC_BEFORE) && shining(b, o, t) == 1) { double q = L[j].r / b->mem[o].r; if (q < 2.2 && q > .45 && angle(b->mem[o].d, D[j]) < fmin(14, 3 + 9 * (t - b->mem[o].t) / 1000)) { if (who >= 0) two = 1; who = o; } } if (who >= 0 && !two) k->score[who] = 1.05f; }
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
  b->before = b->last; b->last = t; memcpy(b->m, m, sizeof m); judge(b, t);
  for (int o = 0; o < BC_PLAYERS; o++) { int i = b->owner[o]; if (i >= 0 && b->tr[i].lit && b->tr[i].score[o] >= 2.4) { memcpy(b->mem[o].d, b->tr[i].d, 24); b->mem[o].t = t; b->mem[o].r = b->tr[i].r; b->mem[o].ok = 1; } }
}
void bc_mine(Beacon *b, int who) { b->me = who; }
void bc_players(Beacon *b, int n) { b->players = n; }
double bc_careful(const Beacon *b, double t) { return fmax(0, fmin(20000, b->unrest + 20000 - t)); }
double bc_glare(Beacon *b, const uint8_t *p, int w, int h, int row) {
  int white = 0, bright = 0, n = 0; for (int y = 4; y < h; y += 8) for (int x = 4; x < w; x += 8) { int v = p[(long)y * row + x]; n++; white += v >= 250; bright += v >= 205; }
  if (white > n * .025) b->gain *= white > n * .08 ? .65 : .85; else if (bright < n * .025) b->gain *= 1.03;
  return b->gain = fmax(.15, fmin(1, b->gain));
}
int bc_targets(Beacon *b, double t, BCTarget *out) {
  double m[9]; int n = 0; held(b, t, m);
  for (int i = 0; i < TRACKS && n < 2 * BC_LIGHTS; i++) {
    Track *k = &b->tr[i]; if (!k->live) continue; double p[3], s = fmin(fmax(t - k->last, 0), 250) / 1000 * (k->run < 5 ? k->run / 5. : 1); for (int a = 0; a < 3; a++) p[a] = k->d[a] + k->v[a] * s; unit(p);
    BCTarget q = {0, 0, (float)k->r, -1, 0, k->last, k->born}; if (k->away || !place(b, m, p, &q.x, &q.y) || !inside(b, q.x, q.y, -(float)k->r)) continue;
    if (b->me >= 0 && b->owner[b->me] == i) continue;
    for (int o = 0; o < BC_PLAYERS; o++) if (b->owner[o] == i) { int calm = b->strict < 2 && (t - b->unrest > 20000 || !b->strict) && k->blinks == 0; if (k->score[o] < 2.4 && (!calm || k->lost[o] || t - k->shaky < 400 || k->r > 150)) { q.who = b->players > 2 ? -2 : -3; break; }
      if (!k->lit && t - fmax(k->last, k->back) > BC_DARK + 50 + fmax(0, expect(b, o, 1) - expect(b, o, 0))) { q.who = -2; break; }      // their flash should be back by now: they went behind something
      q.who = o; q.state = k->score[o] >= (b->players > 2 || b->strict == 2 ? 4.4 : calm ? 2.4 : 3.4) ? 2 : 1; for (int p = 0; p < BC_PLAYERS; p++) if (p != o && b->close[o < p ? o : p][o < p ? p : o]) q.state = 1; }
    if (q.who == -1) for (int o = 0; o < BC_PLAYERS; o++) if (o != b->me && b->owner[o] >= 0 && b->tr[b->owner[o]].score[o] >= 2.4 && k->score[o] >= 3.4 && k->won[o] > 2 && k->lost[o] * 3 < k->won[o] && k->blinks == 0 && k->strip < .5) { int two = 0; for (int p = 0; p < BC_PLAYERS; p++) if (p != o && k->score[p] > 0) two = 1; if (!two && (k->lit || t - k->last < BC_DARK + 50)) q.twin = 1 + o; }
    if (q.twin) { q.state = 2; out[n++] = q; continue; }
    if (q.who == -2) continue; int held = q.who == -3; if (held) q.who = -1;
    if (q.who < 0 && !held) { int may = 0; for (int o = 0; o < BC_PLAYERS; o++) if (b->edges[o] && b->owner[o] < 0 && k->score[o] > -1 && k->lost[o] < 1) may = 1; if (!may || !k->lit || k->blinks > 2) continue; }
    out[n++] = q;
  }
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
