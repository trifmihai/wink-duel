// Runs a match log shared from a real iPhone through the recogniser again, so a change can be checked against real matches.
// Build and run: clang -O2 -o /tmp/replay ios/tests/replay.c ios/WinkDuel/Core/beacon.c -lm && /tmp/replay wink-duel-log.txt
// The log has where bright spots were, how the phone was held and when flashes changed. It has no pictures.
#include "../WinkDuel/Core/beacon.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static int cmp(const void *a, const void *b) { double x = *(double *)a - *(double *)b; return x < 0 ? -1 : x > 0; }
int main(int argc, char **argv) {
  FILE *f = argc > 1 ? fopen(argv[1], "r") : 0; if (!f) { puts("usage: replay wink-duel-log.txt"); return 2; }
  static char line[16384]; Beacon *b = bc_new(); long frames = 0, with = 0, proven = 0; int me = -1; double from[BC_PLAYERS] = {0}, first[4096], known[64]; int n = 0, k = 0;
  while (fgets(line, sizeof line, f)) {
    if (line[1] == ' ' && strchr("YLBWH", line[0])) continue;          // daylight: how bright it was, the delays found, the patches. The delays believed, how the phone was doing
    if (!strchr("PFREGDSN", line[0]) || line[1] != ' ') { printf("%.600s\n", line); continue; }          // the summary
    double v[8 + 4 * BC_LIGHTS]; int c = 0; char *p = line + 1, *e; while (c < 3 + 4 * BC_LIGHTS) { double x = strtod(p, &e); if (e == p) break; v[c++] = x; p = e; }
    int who = c > 1 ? (int)v[1] : 0; if (strchr("EGDN", line[0]) && (who < 0 || who >= BC_PLAYERS)) continue;
    if (line[0] == 'P' && c >= 10) bc_pose(b, v[0], v + 1);
    else if (line[0] == 'R') { bc_reset(b, who); if (c > 2) bc_mine(b, me = (int)v[2]); memset(from, 0, sizeof from); }
    else if (line[0] == 'S') bc_strict(b, who);
    else if (line[0] == 'G') { bc_gone(b, who); from[who] = 0; }
    else if (line[0] == 'D' && c >= 4) bc_prior(b, who, v[2], v[3]);
    else if (line[0] == 'N' && c >= 5) bc_plan(b, who, (long)v[2], v[3], (int)v[4]);
    else if (line[0] == 'E' && c >= 5) { bc_edge(b, who, (long)v[2], v[3], (int)v[4]); if (!from[who]) from[who] = v[3]; }
    else if (line[0] == 'F' && c >= 3) {
      BCLight L[BC_LIGHTS]; int m = 0; for (int i = 3; i + 3 < c && m < BC_LIGHTS; i += 4) L[m++] = (BCLight){v[i], v[i + 1], v[i + 2], (int)v[i + 3]};
      bc_frame(b, v[0], L, m, 720, 1280, v[1]); BCTarget T[2 * BC_LIGHTS]; int q = bc_targets(b, v[0], T), any = 0, sure = 0;
      for (int i = 0; i < q; i++) if (T[i].who >= 0) {
        any = 1; if (T[i].state == 2) sure = 1; int old = 0; for (int j = 0; j < k; j++) if (known[j] == T[i].born) old = 1;
        if (!old) { known[k++ % 64] = T[i].born; if (k > 63) k = 63; double s = from[T[i].who] > T[i].born ? from[T[i].who] : T[i].born; if (v[0] >= s && n < 4096) first[n++] = v[0] - s; }
      }
      frames++; with += any; proven += sure;
    }
  }
  qsort(first, n, sizeof *first, cmp);
  printf("%ld pictures, a circle in %.0f%%, proven in %.0f%%\n", frames, frames ? 100. * with / frames : 0, frames ? 100. * proven / frames : 0);
  if (n) printf("%d first circles: middle %.0f ms, 95%% within %.0f ms\n", n, first[n / 2], first[(int)(n * .95)]);
  for (int o = 0; o < BC_PLAYERS; o++) { double off, on; int c; bc_lag(b, o, &off, &on, &c); if (c) printf("player %d: seen %.0f ms after going dark, %.0f ms after lighting up (%d learned)\n", o, off, on, c); }
  return 0;
}
