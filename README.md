# Noctra

A mod menu for **Black Ops III Zombies** on a jailbroken **PS5**.

![Noctra](docs/noctra.png)

## What you need

- A jailbroken PS5 with [Payload Manager](https://github.com/itsPLK/ps5-payload-manager). Made for firmware 14.42.
- Call of Duty: Black Ops III, the PS4 version, on version **1.33**. To check, highlight the game, press Options and choose Information.

## Put it on your PS5

1. In Payload Manager, open **Settings → Manage Sources → Add Source** and add this address:

   ```
   https://raw.githubusercontent.com/Jitterzz/Noctra/payload/payloads.json
   ```

2. Get **Noctra** from the list.

## Play

1. After every restart of the PS5, jailbreak it the way you always do, then start **Noctra** in Payload Manager. Once is enough. It stays in the background.
2. Open Black Ops III and go to the Zombies lobby. Wait for **"The menu is in."**
3. Start a match. Within two minutes it says **"Ready."**
4. Hold **L2** and press **R3**.

When a match starts, Noctra shows its name for about four seconds. L2 + R3 skips that.

| Button | What it does |
|---|---|
| L2 + R3 | Open the menu |
| L1 / R1 | Up / down, hold to go fast |
| Square | Select |
| R3 | Back, or close |

## Good to know

- **Don't leave a match before it says "Ready."** Until then, going back to the lobby can crash the game.
- **Restart Game starts without the menu.** Go back to the lobby and start again from there.
- Every match after the first one works by itself, as long as Noctra runs.
- Stay offline. Noctra keeps itself off in public matches.
- No file of the game is changed. Closing the game undoes everything.
- If something goes wrong, `/data/noctra/noctra.log` on the PS5 says what happened.

## What's in it

Player, field of view, every weapon on the map with or without Pack-a-Punch, wonder weapons, all Multiplayer camos, perks, power-ups, GobbleGums, points, rounds, zombies, the map, teleports, fun stuff, options for everyone, and eight looks. Each map opens with its own look. The menu pops up in the middle of the screen. Under **Menu Look**, **Where It Opens** moves it to the left or the right side.

## Build it

GitHub builds it on every push. To build it yourself on Ubuntu 24.04:

```
sudo apt-get install clang-18 lld-18 llvm-18 gcc python3
PS5_PAYLOAD_SDK=/opt/ps5-payload-sdk ./build.sh
```

You need the [PS5 payload SDK](https://github.com/ps5-payload-dev/sdk) from its main branch, because its newest release doesn't know firmware 14.42 yet.

| Folder | What's in it |
|---|---|
| `menu/` | The menu itself |
| `loader/` | The part that runs on the PS5 and puts the menu into the game |
| `compiler/` | The script compiler, from Loadstone |
| `test/` | A pretend game to try the loader on a PC |
| `tools/` | Checks |

## Thanks to

- **[XyraLScripts](https://github.com/XyraL/XS-BO3-Zombies-PS5)**, whose PS5 loader for version 1.00 this one is based on
- **[Tazhys](https://github.com/Tazhys/loadstone)** for Loadstone: the script compiler, and how 1.33 says which mode you're in
- **[xensik](https://github.com/xensik/gsc-tool)** and **[ate47](https://github.com/ate47/atian-cod-tools)**, whose work the compiler builds on
- **[someguythatmods](https://github.com/someguythatmods/ps4-bo3-gsc-injector)** for where 1.33 keeps its scripts
- **[TheRealRetro](https://github.com/TheRealRetro/BO2-PS5-Mod-Menu)** and **[ItsJokerZz](https://github.com/ItsJokerZz/DeadOps)**, whose loaders XyraL's started from
- **[John Törnblom](https://github.com/ps5-payload-dev/sdk)** for the PS5 payload SDK
- **[Serious](https://github.com/shiversoftdev/t7-source)** for the readable copy of the game's scripts

## License

[GPL-3.0-or-later](LICENSE). See [NOTICE.md](NOTICE.md) for what comes from where.

Not affiliated with Activision, Treyarch or Sony. No game files are included. Use it at your own risk.
