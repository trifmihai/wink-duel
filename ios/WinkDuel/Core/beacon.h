// Finds the opponents' flashes in the camera picture, and tells whose is whose from the moment each light goes dark or comes back.
// Plain C, so exactly this code can be tested on any computer. All times are milliseconds on this phone's clock.
#ifndef BEACON_H
#define BEACON_H
#include <stdint.h>
#define BC_PLAYERS 4
#define BC_LIGHTS 32
#define BC_PERIOD 350.0          // dark once every 350 ms: at most 3 times in any second, for everyone
#ifndef BC_DARK
#define BC_DARK 175.0            // dark for this long, then lit for as long. Every flash gives two moments to recognise it by. Uneven halves make the longest wait longer: shorter flashes were better close up and cooler, but slower far away and with moving players
#endif
#ifndef BC_SPREAD
#define BC_SPREAD 0             // 0: by the number of players. 4: always a quarter of the period, as up to build 19
#endif
#ifndef BC_WAIT
#define BC_WAIT 1100            // ms to wait for late news before a change counts as nobody's
#endif
#ifndef BC_UNREST
#define BC_UNREST 20000         // ms of extra care after a light that blinks by itself
#endif
#define BC_HALF 175.0            // a change every 175 ms on average
#define BC_LEVEL 0.2              // how bright the flash is, 0 to 1
#define BC_AIM 0.056              // radius of a circle that isn't close, as a part of the picture's width
#define BC_AIM_MOST 0.10          // and of the largest one, up close
#define BC_OWN_LIGHT 1
#define BC_GLARE 1
#define BC_TWIN 1
#define BC_EARLY 1               // a phone that knows its flash is slow switches it that much earlier, so that dark and lit really last equally long
enum { BC_BIG = 1, BC_STILL = 2, BC_BEFORE = 4, BC_LONG = 8, BC_SOFT = 16 };      // long: a strip of light, such as a flash reflected in a door frame. soft: fades slowly towards its edge, like a flash reflected in a door. A flash itself is burnt out almost to the edge. inside a big bright patch. Dimmer than it was, but still shining. Was already shining a moment ago
typedef struct { float x, y, r; int big; } BCLight;              // in pixels of the picture. big: the flags above
typedef struct { float x, y, r; int who, state; double seen, born; int twin, crowd, hint; } BCTarget;     // crowd: another player is right there as well. hint: no name yet, but this player was just seen there, or -1.
// who: player, or -1. state: 0 a light that may be a player, 1 recognised, 2 proven. twin: 1 + the player whose reflection this is, for example in a mirror. who is then -1
typedef struct Beacon Beacon;
Beacon *bc_new(void);
void bc_free(Beacon *);
#define BC_STRICT 1
void bc_players(Beacon *, int n);                                   // someone joined or left in the middle of a match
void bc_strict(Beacon *, int);                                      // how much proof a circle needs: 0 little, so it comes sooner, 1 normal, 2 always two matching changes. Stays set after bc_reset
void bc_reset(Beacon *, int players);                               // players: how many are in the match, this phone included
// When player `slot` should change its flash. k counts changes: even is dark, odd is light again.
double bc_when(int place, int players, double start, long k);      // the same for the game: place is the how-manieth player, counted without empty seats, so that two who stay never flash together
double bc_due(int slot, double start, long k);
int bc_find(const uint8_t *luma, int w, int h, int row, BCLight *out);     // out holds BC_LIGHTS
void bc_pose(Beacon *, double t, const double m[9]);                // how the phone is held: rows are the picture's right, up and forward directions in the room
void bc_plan(Beacon *, int who, long k, double t, int on);          // announced, but not done yet: bc_edge replaces it with what really happened
void bc_edge(Beacon *, int who, long k, double t, int on);          // player `who` really switched its flash at t. Repeats are ignored.
void bc_prior(Beacon *, int who, double off, double on);       // the delay player `who` measured on their own flash. 0, 0: not known
void bc_day(Beacon *, int on);                                      // on only while the camera measures daylight. Off, the default: nothing at all changes. Stays set after bc_reset
int bc_daylag(const Beacon *, int who, double *lag);                // by day: the delay that was found, 0 if none yet
void bc_gone(Beacon *, int who);                                    // player is out: their light means nothing now
int bc_check(Beacon *, double t, BCLight *, int n, int w, int h, float focal);     // straight after bc_find: which lights really switched, and which only dimmed, grew or met another light. Returns the new n
void bc_frame(Beacon *, double t, const BCLight *, int n, int w, int h, float focal);      // focal in pixels
void bc_mine(Beacon *, int who);                                    // this phone's own number. Give its own changes to bc_edge too: its light in a mirror is then never an opponent
double bc_glare(Beacon *, const uint8_t *luma, int w, int h, int row);     // how much darker the camera should be so that windows don't burn out: 1 normal to 0.2
double bc_careful(const Beacon *, double t);                          // how much longer every circle needs more proof, because something here blinks on its own. In ms
int bc_targets(Beacon *, double t, BCTarget *out);                 // where every light is at time t, out holds 2 * BC_LIGHTS
double bc_grow(double metres, double light);                          // how much larger than normal the circle of a proven opponent is: metres away, 0 if not known, and the radius of their light in the picture
int bc_place(Beacon *, double t, const double dir[3], float *x, float *y);     // where a direction in the room is in the picture, 0 if behind you
int bc_only(Beacon *, double t, float x, float y, int who, float cx, float cy, double since);      // three or more players: can nobody else be nearer to the dot at x, y than this player's circle at cx, cy? Otherwise the shot is too close to tell
void bc_dir(Beacon *, double t, float x, float y, double d[3]);      // the other way round: the direction of a place in the picture
void bc_lag(Beacon *, int who, double *off, double *on, int *n);    // learned delay between a switch and seeing it
// Measures this phone's own flash: how long after a switch the room really gets darker or brighter. Give it every picture's average brightness.
typedef struct { double t[8], v[8], at[2][9]; int n, got[2]; } BCOwn;
void bc_own(BCOwn *, double t, double brightness, double switched, int on);      // switched: when this phone last changed its flash
int bc_ownlag(const BCOwn *, double *off, double *on);           // 1 once both are known
double bc_brightness(const uint8_t *luma, int w, int h, int row);
// Day or not, from how bright the place is. Steady: see beacon.c
#define BC_DAY 60.0          // meant to keep rooms lit by lamps out: there this way of looking finds more reflections than players
#define BC_DUSK 35.0
#define BC_OUTSIDE 400.0
#define BC_INSIDE 200.0
#define BC_SUN 2500.0        // the picture is mostly in direct sun
#define BC_NOSUN 1500.0
typedef struct { double v[16], at; int n, on; } BCSky;
int bc_daytime(BCSky *, double t, double cd, double up, double down);
typedef struct { int who, x, y; uint8_t v[225]; } BCPatch;      // x, y: its middle, in units of 8 pixels
int bc_patches(Beacon *, double t, BCPatch *out);               // out holds 3
#endif
