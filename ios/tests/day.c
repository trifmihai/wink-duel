// Is it day? The switch must not flicker at dusk, by a lamp or when walking through a door.
// Build and run: cc -O2 -o /tmp/day day.c ../WinkDuel/Core/beacon.c -lm && /tmp/day
#include "../WinkDuel/Core/beacon.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
static double noise(double k) { return exp(k * (2. * rand() / RAND_MAX - 1)); }
static int bad;
static void check(const char *name, double (*cd)(double), double secs, int most, int end) {
  int worst = 0, last = 0, wrong = 0;
  for (int run = 0; run < 200; run++) { srand(run); BCSky s = {0}; int on = 0, n = 0; for (double t = 0; t < secs * 1000; t += 16.7) { int x = bc_daytime(&s, t, cd(t / 1000) * noise(.5), BC_DAY, BC_DUSK); if (x != on) { on = x; n++; } } if (n > worst) worst = n; last = on; wrong += end >= 0 && last != end; }
  int ok = worst <= most && !wrong; bad += !ok; printf("%s %-44s switched at most %d times\n", ok ? "PASS" : "FAIL", name, worst);
}
static double night(double t) { return 4; }
static double evening(double t) { return 14; }
static double lamp(double t) { return fmod(t, 9) < 2 ? 150 : 8; }                    // past a bright lamp every few seconds
static double muzzle(double t) { return fmod(t, .35) < .175 ? 60 : 6; }               // the other one's flash right in front of you
static double room(double t) { return 100 + 30 * sin(t); }
static double lamps(double t) { return 38 + 8 * sin(t); }                              // a room with strong lamps in the evening
static double sunny(double t) { return 4000; }
static double dusk(double t) { return 120 * exp(-t / 120); }                          // the light goes in ten minutes
static double dawn(double t) { return 2 * exp(t / 120); }
static double door(double t) { return fmod(t, 6) < 3 ? 2000 : 25; }                   // in and out every three seconds
static double cellar(double t) { return t < 30 ? 2000 : 3; }
int main(void) {
  check("a dark room", night, 120, 0, 0); check("a lit room in the evening", evening, 120, 0, 0); check("a room with strong lamps", lamps, 120, 0, 0); check("walking past a lamp", lamp, 120, 0, 0); check("a flash right in front of you", muzzle, 120, 0, 0);
  check("a room by day", room, 120, 1, 1); check("in the sun", sunny, 120, 1, 1); check("dusk", dusk, 600, 2, 0); check("dawn", dawn, 600, 1, 1); check("in and out of a door", door, 120, 1, 1); check("from the sun into the cellar", cellar, 60, 2, 0);
  return bad > 0;
}
