# Integration and profile development

## Runtime boundaries

Install the generated plugin as a standalone FCSE module. Other mods do not need to call its functions. The module registers its own load and update callbacks and has no stable public Lua API. Do not paste a second copy into a combined startup script.

The code targets one 32-bit Windows engine build. The builder reads the verified local image to fill compatibility markers. At runtime the plugin checks the loaded module and individual hook sites before enabling gameplay modifications. An unsupported build needs independent validation. Do not edit out the guards to force compatibility.

Keep geometry files and collision-layer settings under the control of the host mod. If that mod replaces a chassis, treat it as a new shape until the contact fit is measured again. When two plugins change the same impulse, bone filter or animation buffer, test them separately and assign one owner to the change. Load order alone does not resolve conflicting writes.

## Follow a death through the source

The [source template](../src/ragdoll_retention.lua.in) stays in a single Lua chunk so FCSE can load it without a module search path. Numeric suffixes on functions refer to the iteration that introduced them.

| Search for | Purpose |
| --- | --- |
| `install`, `probe`, `watch` | Check the runtime and register guarded callbacks. |
| `beginMotion`, `link`, `water27.owner` | Correlate health, physics and ragdoll objects using the entity and ID. Components can have different addresses. |
| `identify13`, `catalog18`, `auto26` | Inspect the moving chassis, match shape samples and validate the 16-body pose. |
| `prepareCarry`, `vehicle_impulse`, `water27.secondary` | Handle inherited motion, the scripted launch and the standing boat occupant case. |
| `solve19`, `seat_support` | Resolve contacts between supported bodies and apply bounded changes to motion. |
| `boat31`, `solve31` | Handle the fishing boat surfaces. |
| `fleet32.build`, `fleet32.attach`, `fleet32.contact` | Build and select provisional panels and solve contact in chassis coordinates. |
| `pose_export`, `water27.step`, `groundStep22` | Interpolate visual poses, apply water forces and handle ground friction. |

## Verify an installation

After starting FCSE, load a test save and perform one change at a time. In the same PowerShell session as the README, inspect the current log before relaunching.

```powershell
Select-String -LiteralPath (Join-Path $bin 'fcse.log') -Pattern 'RAGRET 0\.32 .*(READY|DISABLED|SKIPPED|FIT32|CONTACT32|RIDE_STOP|FLOAT28|KICK28)'
```

| Scenario | What to check |
| --- | --- |
| Four-door car | Record a front-seat death, let the vehicle coast, then brake. Check `PROFILE23`, `FIT32 active`, `CONTACT32` and `RIDE`. Repeat with a rear passenger. |
| Jeep | Test gunner first, then front occupants. Drive off after settling, turn and brake. Look for floating bodies, visible stepping and tunnelling. Check `POSE23` and `CONTACT25`. |
| Fishing boat | Test a gunner, then a driver who has stood up. Check `OWNER29`, `KICK28` and `HULL31`. Repeat with a seated driver. |
| Water | Use a separate on-foot death in water if both boat occupants stayed aboard. Observe for ten seconds. Look for increasing `WATER27 wet` step counts and `FLOAT28 surfaced` after deep immersion. |

`FIT32 fallback` means the candidate failed additional checks. `CONTACT32` counts corrections since the previous report. A zero can mean the body never touched that panel. `RIDE_STOP clear32` means a body left the supported region. `shape_changed32` means the chassis shape changed. Keep raw logs private. They can contain actor identifiers, process addresses, locations and output from unrelated plugins.

## Extend a profile

1. Reproduce the issue with a known build. Record the vehicle class, occupant station and a minimal anonymized pose in chassis-local metres. X is lateral, Y forward and Z up for these profiles.
2. Check the [shape table](vehicles.csv). Do not assign a unique model name to a shared fingerprint. Require the shape, family and pose checks to agree.
3. Edit the Lua template, never the generated output. Keep new surfaces finite. Use measured feet and pelvis positions for the floor and cushion. Leave a plausible release path.
4. Add a synthetic fixture to [regression.lua](../tests/regression.lua). Exercise the positive match, nearby mismatches, release, an identity change and more than one physics rate. Keep the source section markers used by the tests intact.
5. Rebuild and rerun the offline suite. Check in game with and without the other mod enabled. Document any approximations and update the roadmap.

## Local project hygiene

The generated plugin contains compatibility bytes specific to the verified local image. Keep the build directory private. No executable, game archive, dependency, save, runtime log or generated plugin belongs in Git. Review `git diff --cached` and `git status --ignored` before committing. Add new source paths explicitly to the allowlist. Avoid forced adds.
