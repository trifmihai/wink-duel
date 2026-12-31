# Wink Duel for iPhone

A real iPhone app, not a web page. It is free, and you don't need a Mac. You do need a Windows laptop for a few minutes, once per iPhone, and again about every 7 days.

Download the app file: https://github.com/trifmihai/wink-duel/raw/iphone/ios/download/WinkDuel.ipa

## Install it

Do steps 1 to 3 once on the laptop.

1. On the laptop, install **Sideloadly** from https://sideloadly.io. It is a free program from another company, not from Apple or from us.
2. It needs Apple's own iTunes and iCloud **from Apple's website**, not from the Microsoft Store. Sideloadly's page links to both. If you have the Store versions, uninstall them first.
3. Download `WinkDuel.ipa` with the link above.
4. Connect the iPhone with a cable. Tap **Trust** on the iPhone.
5. Open Sideloadly, drag `WinkDuel.ipa` into it, type an Apple account's email and press **Start**. It asks for the password and the code that appears on your iPhone. Apple needs them to sign the app. If you would rather not type your own, make a second free Apple account just for this.
6. On the iPhone: **Settings, General, VPN & Device Management**, tap your account, then **Trust**. Tap the Wink Duel icon once.
7. On the iPhone: **Settings, Privacy & Security**, at the very bottom, turn on **Developer Mode**. The iPhone restarts. The switch only appears after step 5. Apple says it lowers the iPhone's security a little. You can turn it off after playing; the app then won't open until you turn it on again.
8. Open Wink Duel. Allow the camera, and allow it to find devices on your local network.

Do steps 4 to 8 for the second iPhone too. Both iPhones need iOS 17 or later.

After about 7 days the app stops opening. Repeat steps 4 and 5 to renew it. Don't delete the old app first. A free account can have 3 such apps on an iPhone at once.

## Play

1. Turn on Wi-Fi and Bluetooth on both iPhones. They connect directly. No internet, code or link.
2. One taps **Start a duel**. The other taps **Join a duel** and picks the name.
3. The first one taps **Start**. Point the back of your iPhone at the other player.
4. A white circle is a light that may be a player. A red circle is the other player. Tap anywhere to fire.

Don't play if flashing lights can affect you or anyone near you. Stay at least a metre apart.

## Test it with 2 players (10 minutes)

Do this in a lit room first. Stand 3 metres apart.

1. **Connect.** Phone 1: **Start a duel**. Phone 2: **Join a duel**, tap the name. Phone 1: **Start**.
2. **Circle.** After 3, 2, 1, point the back of your phone at the other phone's flash. A red circle should be on it almost at once.
3. **Tracking.** Swing your phone away and back. The circle should be there again straight away.
4. **Shots.** Tap as fast as you like. Hits should sound, shake, and take 25 life each.
5. **Reload.** After 20 shots, raise the phone. The reload circle is always straight above you, and reloads by itself when you point at it.
6. **Out.** At 0 life the whole screen turns red for 8 seconds. Shake to get up faster.
7. **Flashbang.** After 2 knockouts, or after being knocked out twice, look for the yellow lightning circle and shoot it. Now you have a flashbang. Nothing happens until you press the lightning button at the bottom left. Then the other screen turns white for a second and can’t fire.
8. **Finish.** First to 3 knockouts. The result screen shows how fast the circles came, for example "Circle after 0.15 s".
9. **Send the log.** Both phones: **Share the match log**. It has no pictures and no names.

Then play again at 1 metre, at 8 metres, in the dark, and outside. For sunlight, choose a brighter flash in the **Lab**, page Seeing.

## Classes (test version, build 31)

Only in the version from the branch `classes-dev`. Everyone picks a class on the page with their name (main menu, first key), in the lobby or on the result. Before the match every phone shows who plays which class, how many hits you need, and what helps against it. The menu shows how many kills each class needs, but nothing is locked. **Lab**, page **New**, switches classes off for everyone.

Every tap fires. There is no limit on speed. Life, damage, bullets and the time to reload keep the classes even, and one rule for the Soldier and the Tank: **a hurried shot hits softer**. The small ring around the aim mark shows how hard the next one hits. It is full again 0.3 seconds after a shot. A Tank's hit takes 10 at 3 taps a second, 6 at 6 and 4 at 9, a Soldier's 19, 13 and 11.

| | Kills | Life | Damage | Bullets | Reload | Gun | Ability |
|---|---|---|---|---|---|---|---|
| Soldier | 0 | 156 | 19 | 15 | 2.6 s longer | As before | Flashbang: everyone else sees white for a second |
| Tank | 25 | 240 | 10 | 49 | 4.8 s longer | Heavy machine gun | Shield: 50 extra life in front of yours, for 3.5 seconds or until it breaks. You can fire meanwhile, and a flashbang goes through it |
| Assassin | 75 | 55 | 110 | 3 | 2.2 s longer | Sniper rifle | Hide: your flash is dark for 3 seconds. A shot ends that at once and counts once. After the whole 3 seconds the next shot counts double |

Nobody starts with an ability. Its circle comes somewhere in the room 8 to 15 seconds into the match and stays for 12 seconds. Shoot it, then press the button at the bottom left whenever you like. The next one comes 30 to 45 seconds after you used it, and sooner if you missed it.

**The circle around an opponent** has one piece for each hit they can still take from you. Each full hit breaks one off. Yellow means half or less, red and LAST HIT mean the next one knocks them out.

**How even they are**, in simulated matches (`tests/duel.c`, set to the 6 to 10 taps a second and 27% hits measured on 28 December): with two players every pairing wins 44 to 55 of 100, at 3, 6 and 9 taps a second and with poor, usual and good aim. A Tank with 9 taps a second beats an Assassin with 3 in 60 of 100 (build 29: 97). Not even yet: with three or four players the Assassin wins 52 to 61 of 100 and the Tank 5 to 13, rooms where you see each other only briefly or for long move the pairings by up to 17, and Tank against Tank takes about 4 minutes.

All numbers are in `WinkDuel/Classes.swift`. Every phone in the match needs this version.

## Playing again, ads and the licence (test version, build 32)

Only in the version from the branch `replay`.

- **The result** says one true thing you did well, also when you lost, and from the second match on how the evening stands: "Tonight: you 2, Sam 1." It never calls a match close that wasn't. When you meet a friend again, the lobby says how it stands between you: "You and Sam so far: 7 to 5." That goes by their name and stays on your phone.
- **One more?** is on. When someone taps **Play again**, everyone else is asked once.
- **Ads are only a picture of one.** Nothing is loaded and nothing is earned. One may come after **Play again**, never in a match and never over the result. It counts minutes played, not matches: about one for 3 minutes of play, always with a match between two of them, none in your first two matches, and none after a match under a minute until 5 minutes have been played. The next match waits for whoever has one.
- **Settings, Developer: licence and ads** compares three phones: everything open, a new player, and someone who has bought the game. Nothing can be bought yet.
- **Share the match diary**, in the same place, is a table of this phone's matches: how long, who won, and whether people played on. No names. It never leaves the phone unless you share it.

The rules are in `WinkDuel/Evening.swift`, and `tests/evening.swift` checks them.

## The version for testers (build 33)

From the branch `testers`: build 32 without its developer options. The reload version (it is always **Ring**), the pretend licence and the match diary can't be reached, and what an older build had stored for them is ignored. Every class is open and the test ads stay. To have the options back, build with `SWIFT_ACTIVE_COMPILATION_CONDITIONS=DEVELOPER`.

Before the first match on a phone, a page says plainly how much the game flashes. Everyone decides for themselves. It is `WarningView` in `WinkDuel/Screens.swift`, and `rehearse.sh` tries it at the start of the evening check.

## When a tap fires nothing

The screen says why, and there is no reason it doesn't show: `Game.stop` is the only place that can hold back a shot, and the screen reads the same place.

The ring around the aim mark says whether you can fire: **red** is empty, **yellow** fills up while it loads, with the seconds beside it, and **green** for a moment is loaded. Each tap in vain makes it jump. From the second tap on an empty weapon the arrow turns red and points at the reload. After 5 taps and at least a second there are words as well: whoever has just emptied a magazine is still tapping, and doesn't need them.

In builds with developer options, three versions of reloading can be compared, under **Developer** in the Settings and in the match setup: **Ring** (as above), **Instant** (no wait, with four other class numbers so that the pairings stay at 44 to 56 of 100) and **Text box** (the ring, and a small box that says it in words). The host's choice counts for everyone.

The other reasons have a small box below the aim mark: blinded, out, no flash, not started yet, over, phone still up after reloading, and two that only the Lab can switch on. `rehearse.sh` tries all of them and measures how long the words take. The match log counts them (`stops`, also how often the arrow and the words were needed), notes how long each empty weapon stayed empty (`toLoad`), and names the gun sounds that were really played (`guns`).

## Three new things to try

They are in the **Lab**, page **New**, and all off at first. The phone that starts the duel switches them on for everyone. Nobody knows yet whether they make the game better: try one at a time.

- **Loud means close.** When someone fires, you hear how near they are: loud and sharp in your room, softer from the next one, faint and dull from far away. Both iPhones have to be able to measure the distance by radio: 11 or later, but not SE or 16e.
- **Flashbang: the white only clears while you hold your phone up.** Pointed at the floor, the white stays, for 6 seconds at most. Flashbangs also come after 1 kill or death instead of 2.
- **Copycat.** A blue circle comes in the first 20 seconds. Shoot it, then press its button whenever you like. Every phone fizzes for 1.5 seconds. Whoever then holds their phone like you is hit: pointed ahead goes white, pointed at the floor loses 50 life, but never the last 25. The other way is safe.

The match log notes each use, and what this phone's player did in the 10 seconds after it. Two logs of the same match show both sides: `python3 tests/uses.py log-a.txt log-b.txt` compares them.

## Choose the sounds

**Settings**, **Sounds** in the main menu, or the line about the match in the lobby and then **Sounds**. Tap a sound to hear it and pick it. The page **In a match** plays your picks together. Picks count at once, on that phone only. **Send my picks** shares the list.

## How it recognises a player so fast

Every phone sends the others the exact moment its flash went dark or came back. The camera sees 60 pictures a second. When a light changes at the moment a phone said it changed, that light is that player. There are almost 6 such moments a second, with fewer than 3 flashes a second. Motion sensors keep the circle on the light while you turn.

- `WinkDuel/Core/beacon.c` does the recognising. `tests/beacon.c` draws camera pictures of 33 situations and checks every circle against the truth.
- After a match, **Share the match log** gives a text file with where bright spots were, how the phone moved and when flashes changed. It has no pictures and no names. `tests/replay.c` runs it through the same code again.
- `rehearse.sh` lets two simulated iPhones play a whole duel. It runs on GitHub's Mac on every change.

`tests/screenflash.py` counts how often the screen itself flashes when every tap fires and hits come in at the same time: never more than 3 times a second, at up to 16 taps a second.
