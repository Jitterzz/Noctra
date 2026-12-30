# What comes from where

| Part | License | Origin |
|---|---|---|
| `menu/` | GPL-3.0-or-later | Noctra |
| `loader/` | GPL-3.0-or-later | Based on [XS-BO3-Zombies-PS5](https://github.com/XyraL/XS-BO3-Zombies-PS5) by XyraLScripts, commit `010503fc856224dbae9898b2914172128b3c56e1`, files `src/main.c`, `check.c`, `read.c` and `write.c`. Changed in December 2026: made for version 1.33, split up differently, and it now looks after every match by itself. |
| DeadOps, which that loader builds on | MIT, see [licenses/DeadOps-MIT.txt](licenses/DeadOps-MIT.txt) | [DeadOps](https://github.com/ItsJokerZz/DeadOps), Copyright (c) 2026 ItsJokerZz, by way of [BO2-PS5-Mod-Menu](https://github.com/TheRealRetro/BO2-PS5-Mod-Menu) by TheRealRetro |
| `compiler/t6`, `compiler/t7`, `compiler/utils`, `compiler/stdinc.hpp` | GPL-3.0, see [compiler/LICENSE](compiler/LICENSE) | [Loadstone](https://github.com/Tazhys/loadstone) by Tazhys, commit `fcf34c4204697a090bc4774274bec9c02fea62b4`, folder `source/compiler`, unchanged. It builds on [gsc-tool](https://github.com/xensik/gsc-tool) by xensik and [atian-cod-tools](https://github.com/ate47/atian-cod-tools) by ate47. |
| `compiler/main.cpp`, `compiler/build.sh`, `test/`, `tools/`, `build.sh` | GPL-3.0-or-later | Noctra |

The two addresses in `loader/game.h` are facts about version 1.33 that were published by
[PS4-BO3-GSC-Injector](https://github.com/someguythatmods/ps4-bo3-gsc-injector) and Loadstone.

Black Ops III and its files are not part of this project.
