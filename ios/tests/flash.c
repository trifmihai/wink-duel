// Measures the flash's rhythm: the most times a phone goes dark, or lights up, within any one second. The same steps as WinkDuel/Torch.swift,
// with late wake-ups, a learned delay that changes during the match, and getting back up at any moment. WCAG 2.3.1 allows 3 in any one second.
// Build and run: clang -O2 -o /tmp/flash ios/tests/flash.c ios/WinkDuel/Core/beacon.c -lm && /tmp/flash
#include "../WinkDuel/Core/beacon.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
static double rnd(double a, double b) { return a + (b - a) * rand() / RAND_MAX; }
static int most(const double *a, int n) { int top = 0; for (int i = 0, j = 0; i < n; i++) { while (a[i] - a[j] >= 1000) j++; if (i - j + 1 > top) top = i - j + 1; } return top; }
int main(void) {
  enum { MAX = 20000 }; static double dark[MAX], light[MAX]; int worst = 0, worstUp = 0; long all = 0; double litSum = 0, darkSum = 0; long lits = 0, darks = 0, skipped = 0;
  for (int run = 0; run < 2000; run++) {
    int slot = run % 4, nd = 0, nu = 0, hard = run % 2; double now = rnd(0, 1e6), end = now + 130000, start = rnd(-1e6, 0), off = 0, on = 0; long k = 0;
    double wentDark = -1, cameOn = -1, learnt = now + rnd(1000, 9000), stop = now + rnd(5000, 30000);
#define WHEN(k) (bc_due(slot, start, k) - (k & 1 ? on : off))
#define REST(a, n) (n < 3 ? 0 : fmax(0, a[n - 3] + 1010 - now))
#define BEGIN { now += REST(light, nu); cameOn = now; light[nu++] = now; k = fmax(0, floor((now - start) / BC_HALF) - 2); while (k % 2 || bc_due(slot, start, k) < now + 60) k++; }
    BEGIN
    while (now < end && nd < MAX - 2 && nu < MAX - 2) {
      if (now > learnt) { off = rnd(0, 30); on = rnd(0, 80); learnt = now + (hard ? rnd(300, 5000) : 1e9); }
      if (now > stop) { if (cameOn > wentDark) { now = fmax(now, REST(dark, nd) + now); dark[nd++] = wentDark = now; } now += rnd(4000, 8000); stop = now + rnd(3000, 30000); BEGIN continue; }      // knocked out, then up again
      double due = WHEN(k), wake = fmax(now, due) + rnd(0, 3) + (hard && rnd(0, 1) < .03 ? rnd(20, 250) : 0); now = wake; int lit = k & 1;
      if (!lit && (now - due > 70 || REST(dark, nd) > 0 || REST(light, nu) - fmax(0, WHEN(k + 1) - now) > 0)) { k += 2; skipped++; continue; }
      if (lit) now += REST(light, nu);
      now += rnd(1, 5); if (lit) { light[nu++] = now; darkSum += now - wentDark; darks++; cameOn = now; } else { dark[nd++] = now; litSum += now - cameOn; lits++; wentDark = now; }
      k++; if (!(k & 1)) while (WHEN(k) < now - 40) k += 2;
    }
    int a = most(dark, nd), c = most(light, nu); if (a > worst) worst = a; if (c > worstUp) worstUp = c; all += nd;
  }
  printf("%ld flashes in %d simulated matches: lit %.0f ms, dark %.0f ms on average, %ld left out for safety\nmost times dark in any one second: %d, most times lit up: %d (limit 3)\n", all, 2000, litSum / lits, darkSum / darks, skipped, worst, worstUp);
  return worst > 3 || worstUp > 3;
}
