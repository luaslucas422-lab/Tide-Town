# TIDE TOWN

**An open-world beach sandbox for Meta Quest.** You arrive broke in a sunny coastal city. You can work, steal, drive, swim and dig for treasure while the tide really comes in and goes out.

Built with **Godot 4.6** (GL Compatibility renderer, OpenXR). The whole world is generated in code, so there are no big asset files.

## Get the APK (no PC needed)

Every push to `main` builds the game on GitHub Actions:

1. Open the repo's **Releases** and find **"Tide Town (latest build)"**. Download `TideTown.apk`.
2. Sideload it onto your Quest (Developer Mode on) with SideQuest, Bugjaeger or another sideloader.
3. On the Quest, open it from **Library > Unknown Sources**.

The **Actions** tab also has a `screenshots` artifact. It shows how the game looks on a virtual screen.

## Controls

| Input | Action |
|---|---|
| Left stick | Walk / swim (click to sprint) |
| Right stick | Snap turn |
| **B** | Jump |
| **A / X** next to a car | Get in / out |
| **Grip** | Grab props, wallets and treasure, and grab the **steering wheel** |
| Grip + swing fast | Punch |
| Grip on someone's back pocket | Pickpocket (sneak up behind them and move slowly) |
| Driving: **RT** / **LT** | Gas / brake and reverse (left stick steers if your hands are off the wheel) |
| Look at your left wrist | Watch: money, wanted stars, time, weather, tide |

On a PC (no headset), use **WASD + mouse**, **E** to get in and out of cars, **Space** to jump and **Shift** to sprint.

## What's in v0.1

- **Coastal city**: boardwalk, coast road, a grid of pastel buildings with glowing windows at night, parks, a police station, kiosks and street lamps
- **Real tides**: the sea rises and falls every 8 minutes. Low tide uncovers a **sandbar treasure** and lets you walk into **Smuggler's Cave** to loot the chest. High tide floods it.
- **Ocean**: rolling waves, fresnel shine and pixel foam along the shoreline
- **Day/night**: a full 24 h cycle every 12 minutes, with sunsets, a moon and lit-up windows
- **Weather**: sunny, fog, big-wave days, storms and **hurricanes**, with pixel rain, lightning and huge swells
- **VR hands-on crime**: pickpocket by hand, punch people so they drop their wallet, then grab it. Witnesses raise your **wanted level**, police chase you on foot and you get **BUSTED** if they catch you. Escape by car.
- **Cars**: 4 convertibles you steer by grabbing the actual wheel. You can drive onto the sand, and the engine floods if you drive into the sea.
- **Swimming**: float on the waves with pixel splashes
- **Beach life**: 26 NPCs, beach balls you can throw, umbrellas, palms, a lifeguard tower and the pier

## Next stages (planned)

1. **Jobs**: lifeguard, fishing, ice cream truck route, treasure hunting with a metal detector
2. **Economy**: shops, outfits, cars to buy and **multiple properties**
3. **Building**: free building with blueprints that unlock as you **level up**, paid with in-game money
4. **Creatures**: crabs, sharks, food-stealing seagulls and the sea monster
5. **Minigames**: beach volleyball, surf contests and races
6. **Story missions** plus jetskis, boats and surfboards

## Project layout

```
scripts/game.gd      global state: money, wanted, clock, tide, weather (autoload "Game")
scripts/main.gd      boots OpenXR, sky/sun/moon, spawns everything, police spawner
scripts/world.gd     builds the city, beach, sea, pier, cave
scripts/player.gd    VR body, movement, swimming, driving, watch + toasts, rain
scripts/hand.gd      VR hands: grab, throw, punch, pickpocket
scripts/car.gd       arcade car with a grabbable steering wheel
scripts/npc.gd       beach-goers and police
scripts/treasure.gd  tide-locked treasure
scripts/floaty.gd    floating grabbable props (beach balls, wallets)
scripts/fx.gd        pixel-art particle effects
shaders/             ocean, sand, buildings, roads
keys/debug.keystore  debug signing key (password "android") so updates install over each other
```
