// Finds the opponents' flashes in the camera picture, and tells whose is whose from the moment each light goes dark or comes back.
// Plain C, so exactly this code can be tested on any computer. All times are milliseconds on this phone's clock.
#ifndef BEACON_H
#define BEACON_H
#include <stdint.h>
#define BC_PLAYERS 4
#define BC_LIGHTS 16
#define BC_PERIOD 350.0          // dark once every 350 ms: at most 3 times in any second, for everyone
#define BC_HALF 175.0            // dark for half of that, so every flash gives two moments to recognise it by
typedef struct { float x, y, r; int big; } BCLight;              // in pixels of the picture
typedef struct { float x, y, r; int who, state; double seen, born; } BCTarget;     // who: player, or -1. state: 0 a light that may be a player, 1 recognised, 2 proven
typedef struct Beacon Beacon;
Beacon *bc_new(void);
void bc_free(Beacon *);
void bc_reset(Beacon *, int players);                               // players: how many are in the match, this phone included. 1: practice, any light will do
// When player `slot` should change its flash. k counts changes: even is dark, odd is light again.
double bc_due(int slot, double start, long k);
int bc_find(const uint8_t *luma, int w, int h, int row, BCLight *out);     // out holds BC_LIGHTS
void bc_pose(Beacon *, double t, const double m[9]);                // how the phone is held: rows are the picture's right, up and forward directions in the room
void bc_edge(Beacon *, int who, long k, double t, int on);          // player `who` really switched its flash at t. Repeats are ignored.
void bc_prior(Beacon *, int who, double off, double on);       // the delay player `who` measured on their own flash. 0, 0: not known
void bc_gone(Beacon *, int who);                                    // player is out: their light means nothing now
void bc_frame(Beacon *, double t, const BCLight *, int n, int w, int h, float focal);      // focal in pixels
int bc_targets(Beacon *, double t, BCTarget *out);                 // where every light is at time t, out holds 2 * BC_LIGHTS
int bc_place(Beacon *, double t, const double dir[3], float *x, float *y);     // where a direction in the room is in the picture, 0 if behind you
void bc_lag(Beacon *, int who, double *off, double *on, int *n);    // learned delay between a switch and seeing it
// Measures this phone's own flash: how long after a switch the room really gets darker or brighter. Give it every picture's average brightness.
typedef struct { double t[8], v[8], at[2][9]; int n, got[2]; } BCOwn;
void bc_own(BCOwn *, double t, double brightness, double switched, int on);      // switched: when this phone last changed its flash
int bc_ownlag(const BCOwn *, double *off, double *on);           // 1 once both are known
double bc_brightness(const uint8_t *luma, int w, int h, int row);
#endif
