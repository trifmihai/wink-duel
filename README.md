# Wink Duel

A two-player phone duel in the real world. Get the other phone's flash inside your ring and fire. First to 5 hits wins.

Play: https://trifmihai.github.io/wink-duel/

## How a hit works

1. You fire while a bright light is inside your ring.
2. The other phone switches its flash off for about a quarter of a second, then on again.
3. Your camera has to see that light go off and come back. Lamps don't, so they never count.

## New version, waiting for approval

Try it: https://trifmihai.github.io/wink-duel/next/

2 to 4 players. Each phone blinks its flash at its own uneven rhythm, so the camera can tell who is who. A circle appears around a light only after its rhythm matches an opponent. Tap anywhere to fire. Life goes from 100 to 0 in steps of 25, you have 6 bullets, you reload by aiming above you, and the first to 3 knockouts wins.

## Status

First version (the link at the top)
- [x] Hit detection, scoring, rematch, practice, joining by link or code (simulated phones)
- [x] Online with GitHub Pages

New version (`next/`)
- [x] Own flash rhythm per player, at most 2 flashes in any second (simulated)
- [x] Circles only on confirmed opponents, 2 to 4 players, lamps ignored (simulated)
- [x] Life, bullets, reload circle, knockouts, revive, life pickup, first to 3 (simulated)
- [x] Sounds, hit effects, Reduce Motion, four optional helpers (simulated)
- [x] Two real iPhones connect and play (first real test)
- [x] Circle appears at 1 metre and half a metre (simulated, needs a real check)
- [x] First real test found no sound and no circles. Causes fixed: room echo built at the wrong audio rate for iPhones; own flash glinting on the other phone, slow flashes and unequal clocks hid the circle (simulated, needs a real check)
- [x] Faster circle: the light near your aim is marked at once, one on-time blink confirms a known opponent, and a shot fired just before the circle still counts (simulated, needs a real check)
- [x] With 2 players both phones use the fastest rhythm, still at most 2 flashes in any second (simulated)
- [x] Phone ticks on every shot; hits and knockouts play a deep buzz (needs a real check)
- [x] Menu, circles and lens redrawn after the game's official Steam screenshots, with our own art
- [x] Bodycam look and sound: bent lens, recoil, camera falls when you're out, muffled hearing, room echo (simulated, needs a real check)
- [ ] Accuracy at 2, 5 and 10 metres on real iPhones, see `TESTING.md`
- [ ] Sound in silent mode on a real iPhone
- [ ] 25 frames a second after 8 minutes on a real iPhone
- [ ] Body tracking: run the trial page, keep it only if it is fast enough and improves accuracy
- [ ] Bodycam sound tuned against a real recording (built from written descriptions so far)
- [ ] Epidemic Sound effects: waiting on a plan that covers games
- [ ] Two new players finish a match without help
- [ ] Owner approves, then `next/` replaces the first version
- [ ] Android

Known limits
- 3 and 4 players: when opponents cross in front of each other the circle hides until it is sure again. The simulated 3-player match used to put it on the wrong player now and then. The latest run was clean, but it needs a real check. With three opponents weaving nonstop it shows about a fifth of the time (target was 35%).
- Safari can't vibrate an iPhone by itself. Only a finger on the screen can cause a tick, and only on iOS 18 or later.
- The first circle of a match takes about 2 seconds, longer if a phone's flash is slow. After that it comes back about 0.6 seconds after an opponent steps into view (2 players, simulated).
- A mirror image of an opponent can get a circle for a moment.
- A covered flash looks the same as hiding behind a wall, so the game can't warn about it reliably.

## Files

- `index.html`: the first version
- `next/`: the new version (`tracker.js` finds players, `game.js` has the rules, `net.js` connects phones, `sound.js` makes the sounds, `view.js` draws the bodycam lens, `menu.js` draws the start screen, `mono.woff2` is Martian Mono under the SIL Open Font License)
- `tests/`: simulated phones and camera
- `peerjs.min.js`: PeerJS 1.5.5, which connects the two phones (MIT, see `peerjs.LICENSE`)

The phones talk to each other directly where possible. The public PeerJS service introduces them and may relay game messages. Camera images never leave the phone.

Needs Safari on iOS 17.4 or later.
