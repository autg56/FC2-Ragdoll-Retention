# Features and current limits

| Area | Behavior | Evidence and limits |
| --- | --- | --- |
| Vehicle deaths | Suppresses the matched scripted launch impulse. Preserves the local hit response and allows natural release during impacts. | Jeep and fishing boat sessions. Alternate death paths may bypass detection. |
| Vehicle motion | Transfers verified chassis motion to the ragdoll, including rotation around the vehicle centre. Refreshes inactivity counters while supported. | Jeep driving, braking and turning tests. Very slow or unverified motion can skip the initial transfer. |
| Jeep | Supports seats, backrests, dashboard, footwells, open sides and a gunner slumping against the turret. | In-game iteration. The gunner uses guided physics. No custom animation files are supplied. |
| Occupant contact | Compares body segments of supported occupants in the same vehicle. Includes head, torso and limb contact. | Live contact telemetry and mock tests. Some overlap can persist during seat changes or crashes. |
| Rendering | Interpolates the exported skeletal pose between physics updates. | The v0.23 implementation is preserved. It addresses the visible stepping of moving bodies. |
| Fishing boat | Shared deck, rails, helm, bench, backrest and gun mount. Handles a separate impulse for standing occupants on an identified hull. | Live deck and rail contacts. The standing case requires a recently identified matching boat. |
| Water | Applies depth-dependent lift and drag per segment. The torso carries more weight while hands and feet can dip below the surface. | Resurfacing observed in v0.29. The lighter v0.30 tuning has offline tests. Waves, currents and engine despawning are outside the model. |
| Ground | Reduces low-speed sliding when the body has a suitable stationary support contact. | Conditional friction. A steep staircase can still cause a fall. |
| Additional vehicles | Shape and pose checks select cabins, rear partitions, sills, footwells, truck beds or larger deck sections. | v0.32 is provisional. One distinct four-door driver pose was captured. Most other poses are synthetic. See [vehicles.csv](vehicles.csv). |
| Fallback | Estimates a small moving seat or deck for other verified occupants with a complete human rig. | Unknown wrappers, damaged rigs or unsupported poses can skip support entirely. |

## Scope

The plugin applies contact corrections to tracked ragdolls. It does not replace vehicle meshes, globally change collision layers, alter weapon ballistics or delay AI seat changes. Contact surfaces are an approximation of the cabin. They do not track every moving door, broken panel or deformation. Strong impacts can push bodies past a contact surface.

A successful startup confirms hook installation. It cannot confirm a particular vehicle profile or the quality of the final pose. Validate both visually and through the log.
