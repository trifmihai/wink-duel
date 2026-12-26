# Wink Duel

A two-player phone duel in the real world. Get the other phone's flash inside your ring and fire. First to 5 hits wins.

Play: https://trifmihai.github.io/wink-duel/

## How a hit works

1. You fire while a bright light is inside your ring.
2. The other phone switches its flash off for about a quarter of a second, then on again.
3. Your camera has to see that light go off and come back. Lamps don't, so they never count.

## New version, waiting for approval

Try it: https://trifmihai.github.io/wink-duel/next/

2 to 4 players. Each phone blinks its flash at its own uneven rhythm, so the camera can tell who is who. A light that may be an opponent gets a white circle at once. It turns red when its rhythm matches an opponent. Tap anywhere to fire. Life goes from 100 to 0 in steps of 25, you have 20 bullets that fire as fast as you tap, you reload by aiming above you, and the first to 3 knockouts wins.

## iPhone app

A real app in `ios/`, not a web page. Free to install from a Windows laptop: see [ios/README.md](ios/README.md). A plan for the App Store, not started: [ios/APPSTORE.md](ios/APPSTORE.md).

It recognises a player by the exact moments their flash goes dark and comes back, which the phones tell each other. The web versions stay as they are.

- [x] Red circle usually about 0.05 to 0.25 seconds after their flash comes into view, 2 to 4 players (33 simulated situations, 28 meet their target)
- [x] After a player gets back up, the circle returns within 0.3 seconds (simulated)
- [x] Shots at a lamp that imitates a flash never count (simulated)
- [x] Two simulated iPhones find each other and play a full duel (build 10; build 11 played one against a simulated opponent)
- [x] Installs and opens on a real iPhone
- [ ] Circle time on real iPhones: the result screen shows it, and the match log can be replayed
- [ ] Full duel between two real iPhones: flash, vibration, sound, connection
- [ ] Accuracy at 2, 5 and 10 metres on real iPhones

Misses its target in simulation
- Lamps that blink or buzz: they can delay the first circle to about 0.6 seconds, and can get a dashed, unproven circle for a moment.
- 1 metre and 30 pictures a second: the slowest circles are at or just over the limit (0.26 and 0.30 seconds).

## Status

First version (the link at the top)
- [x] Hit detection, scoring, rematch, practice, joining by link or code (simulated phones)
- [x] Online with GitHub Pages

New version (`next/`)
- [x] Own flash rhythm per player, at most 3 flashes in any second, checked in simulated matches
- [x] Circles only on confirmed opponents, 2 to 4 players, lamps ignored (simulated)
- [x] Life, bullets, reload circle, knockouts, revive, life pickup, first to 3 (simulated)
- [x] Sounds, hit effects, Reduce Motion, four optional helpers (simulated)
- [x] Two real iPhones connect and play (first real test)
- [x] Circle appears at 1 metre and half a metre (simulated, needs a real check)
- [x] First real test found no sound and no circles. Causes fixed: room echo built at the wrong audio rate for iPhones; own flash glinting on the other phone, slow flashes and unequal clocks hid the circle (simulated, needs a real check)
- [x] Faster circle: the light near your aim gets a white circle at once, one on-time blink turns it red, and a shot fired just before that still counts (simulated, needs a real check)
- [x] The game remembers where each opponent was, so the red circle is there about 0.1 seconds after you turn back. It must be proven by the next blink before a shot counts (simulated, needs a real check)
- [x] Circles sit on the light in every picture during fast swings, and are thicker, solid red with a dark outline (simulated, needs a real check)
- [x] With 2 players both phones blink 2.6 times a second. If a flash, connection or camera can't keep up, both drop to 1.9 (simulated, needs a real check)
- [x] Heart rate and breathing follow the fight, near misses crack past you, the lens cracks where you're hit, stronger kicks and buzzes, optional names (simulated, needs a real check)
- [x] The screen turns solid bright red while you're out, so others can see it on your face (needs a real check)
- [x] Phone ticks on every shot; hits and knockouts play a deep buzz (needs a real check)
- [x] Menu, circles and lens redrawn after the game's official Steam screenshots, with our own art
- [x] Bodycam look and sound: bent lens, recoil, muffled hearing, room echo (simulated, needs a real check)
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
- The first circle of a match takes about 1.5 seconds with 2 players, longer if a phone's flash is slow. After that it comes back about 0.1 seconds after you turn back to an opponent, or about 0.3 seconds if they moved somewhere else (2 players, simulated).
- If a lamp shines exactly where an opponent just stood, it can get a red circle for up to about 0.6 seconds. Shots at it don't count.
- A lamp you haven't looked at before can get a white circle for a moment.
- A mirror image of an opponent, or a broken lamp flickering at about the same speed as a player, can get a circle for a moment.
- Safari can only switch the flash on or off, not dim it. Paper tape over the flash softens it.
- Each phone stays at 3 flashes a second or fewer, the WCAG 2.3.1 limit. Two phones seen together add up to more.
- A covered flash looks the same as hiding behind a wall, so the game can't warn about it reliably.

## Files

- `index.html`: the first version
- `next/`: the new version (`tracker.js` finds players, `game.js` has the rules, `net.js` connects phones, `sound.js` makes the sounds, `view.js` draws the bodycam lens, `menu.js` draws the start screen, `mono.woff2` is Martian Mono under the SIL Open Font License)
- `tests/`: simulated phones and camera
- `peerjs.min.js`: PeerJS 1.5.5, which connects the two phones (MIT, see `peerjs.LICENSE`)
- `next/record.html`, `next/record.js`: records test clips for improving the tracking. Clips stay on the phone until the player shares them, and never belong in this project (`.gitignore` refuses videos). `tests/record.js` checks it, `tests/align.js` puts a clip on the phones' shared clock
- `tools/`: compares tracking methods on recorded clips kept in a private folder. `replay.js` runs today's flash tracking with the game's own code, `detect.js` runs the body detectors, `sheet.js` makes sheets for marking the player by hand, `score.js` compares. A third of the scenes, listed in `clips.js`, stays locked until the final score

The phones talk to each other directly where possible. The public PeerJS service introduces them and may relay game messages. Camera images never leave the phone. A name you type stays on your phone and is sent only to the phones in your duel.

Needs Safari on iOS 17.4 or later.
