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
- [ ] First match between two real iPhones
- [ ] Accuracy at 2, 5 and 10 metres on real iPhones, see `TESTING.md`
- [ ] Sound in silent mode on a real iPhone
- [ ] 25 frames a second after 8 minutes on a real iPhone
- [ ] Body tracking: run the trial page, keep it only if it is fast enough and improves accuracy
- [ ] Camera filter tuned from a Flash Tag AR recording (the current one is a placeholder)
- [ ] Two new players finish a match without help
- [ ] Owner approves, then `next/` replaces the first version
- [ ] Android

Known limits
- Three opponents weaving across each other nonstop: circles stay on the right player but show only about 29% of the time (target was 35%).
- A circle takes about 3 seconds to appear the first time you see an opponent.
- A covered flash looks the same as hiding behind a wall, so the game can't warn about it reliably.

## Files

- `index.html`: the first version
- `next/`: the new version (`tracker.js` finds players, `game.js` has the rules, `net.js` connects phones, `sound.js` makes the sounds)
- `tests/`: simulated phones and camera
- `peerjs.min.js`: PeerJS 1.5.5, which connects the two phones (MIT, see `peerjs.LICENSE`)

The phones talk to each other directly where possible. The public PeerJS service introduces them and may relay game messages. Camera images never leave the phone.

Needs Safari on iOS 17.4 or later.
