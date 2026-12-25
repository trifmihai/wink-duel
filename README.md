# Wink Duel

A two-player phone duel in the real world. Get the other phone's flash inside your ring and fire. First to 5 hits wins.

Play: https://trifmihai.github.io/wink-duel/ (live once GitHub Pages is switched on)

## How a hit works

1. You fire while a bright light is inside your ring.
2. The other phone switches its flash off for about a quarter of a second, then on again.
3. Your camera has to see that light go off and come back. Lamps don't, so they never count.

## Status

- [x] Hit detection, scoring, rematch and practice mode (tested on simulated phones)
- [x] Joining by link or 4-letter code, no account needed (tested on simulated phones)
- [ ] First match between two real iPhones
- [ ] Tune detection from real shot logs: distance, indoors, sunlight
- [ ] Measure hit rate against scripted shots filmed by a third phone
- [ ] Android

## Files

- `index.html`: the whole game
- `peerjs.min.js`: PeerJS 1.5.5, which connects the two phones (MIT, see `peerjs.LICENSE`)

The phones talk to each other directly where possible. The public PeerJS service introduces them and may relay game messages. Camera images never leave the phone.

Needs Safari on iOS 17.4 or later.
