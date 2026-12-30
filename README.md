# Far Cry 2 Ragdoll Retention

An experimental FCSE Lua plugin for **Far Cry 2 single-player**. It lets a dead occupant slump into a seat, slide against the cabin or fall out as the vehicle moves. It also adds buoyancy to tracked ragdolls in water.

**Development snapshot v0.32 · Private · Source only**

The jeep and fishing boat have had in-game tests. The additional vehicle profiles in v0.32 have passed offline tests and still need live calibration. Start with the [feature list](docs/FEATURES.md) and [development roadmap](ROADMAP.md).

## Build locally

You need Windows, your own compatible Far Cry 2 installation, an installed FCSE runtime with LuaJIT FFI and mid-hook support, and Python 3.10 or later. Python uses only the standard library. A separate Lua 5.3 interpreter is optional for offline tests.

From the root of this repository, in PowerShell, set the path to your own game directory.

```powershell
$bin = 'D:\Games\Far Cry 2\bin'
$engine = Join-Path $bin 'Dunia.dll'
python tools/build.py $engine
```

The builder verifies the entire engine file before reading the compatibility checks. It writes only `build/ragdoll_retention.lua`. It does not change the game installation. A failed build can leave a previous output in place. Install only after a successful build.

| File | Expected SHA-256 for unmodified v0.32 |
| --- | --- |
| Local Dunia.dll | `6353936a54aa841350bb30ff005727859cdef1aa10c209209b220b399e862765` |
| Built plugin | `a19726d23c33fde87f8466d836da56aa02d7eb95e2ac59690f7a469409f750e5` |

Other engine builds are unverified. Keep the version and signature checks enabled. The tracked [Lua template](src/ragdoll_retention.lua.in) contains the project code. The build fills 26 compatibility markers locally so executable byte sequences stay outside Git.

## Integrate into a mod setup

1. Close the game. Back up any existing `bin/plugins/ragdoll_retention.lua` outside the plugins directory. Record the original plugin list.
2. Build locally and run the tests below. Review other plugins for overlapping hooks, particularly vehicle death, Havok motion, animation export and ragdoll filters.
3. Copy the generated Lua file into the FCSE plugins directory. Keep exactly one active copy. For a mod manager, map the file to `bin/plugins/ragdoll_retention.lua` within the game directory.
4. Launch via `FCSE.exe`. Check `bin/fcse.log` for `RAGRET 0.32 READY 20/20 mode=SUPPRESS_VEHICLE`, `KICK28 loop_signature=true` and `WATER27 grid_signature=true`. The older diagnostic labels are intentional.
5. Run a short vehicle and water test using the [integration guide](docs/INTEGRATION.md). If a hook is skipped, the plugin enters trace-only mode or the game becomes unstable, close the game and restore the previous setup.

To uninstall, close FCSE, remove only the installed plugin and restore the backup if applicable. No game archives need replacing. Runtime hooks can conflict with other mods or crash the game. Use a disposable test save.

## Run tests

```powershell
python -m unittest discover -s tests
python tools/check.py $engine --lua 'D:\Tools\Lua53\lua.exe'
```

The first command runs without the game. The second rebuilds the plugin and runs [mock FCSE callbacks](tests/regression.lua) with a local engine image. If using a trusted Lua 5.3 shared library instead, replace the `--lua` option with `--library 'D:\Tools\Lua53\lua53.dll'`. The library must match your Python process architecture. Offline tests do not launch the game or reproduce its full physics simulation.

## For developers

- [Feature list and validation status](docs/FEATURES.md)
- [Integration, diagnostics and profile development](docs/INTEGRATION.md)
- [Chassis identification table](docs/vehicles.csv)
- [Roadmap and release criteria](ROADMAP.md)

This is an unofficial project. Supply the game, FCSE and test interpreter separately. Keep generated plugins, game binaries, asset archives, saves, logs and third-party distributions out of commits and releases. This repository uses an explicit file allowlist in `.gitignore`. Review additions before changing it.

No public license has been selected. This documentation does not grant redistribution rights. Keep the repository and its contents private pending owner approval.
