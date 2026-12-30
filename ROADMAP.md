# Development roadmap

These are proposed milestones. Version numbers beyond v0.32 are unassigned.

## 1. Validate the new profiles in game

- [ ] Replay the four-door driver test. Compare the initial hip and foot locations, dashboard stop, seat contact and release during braking.
- [ ] Capture a rear passenger and a second front occupant. Check whether a rear partition or centre tunnel pushes limbs into the next seat.
- [ ] Test a two-door vehicle, each high cab, a truck cab and an open truck bed. Record the shape ID, pose, relevant contacts and visible outcome for each.
- [ ] Identify the narrow frame and large vessel in game before naming them. Check which stations use the supported human rig.
- [ ] Preserve the jeep and fishing boat baselines after every change.

A profile is ready for wider testing when a measured pose selects it, the body settles in a plausible location and a deliberate exit releases support without leaving a suspended body.

## 2. Improve contact and recovery

- [ ] Test hard impacts at the dashboard and turret partition, overlapping occupants after seat changes, and release over low rails.
- [ ] Compare forearm and foot immersion with torso height after an on-foot water death and a fall overboard. Check recovery after repeated state changes.
- [ ] Test stair friction on slopes and moving platforms. Measure the effect on ordinary falls.
- [ ] Measure callback cost for several vehicles and cap diagnostic output in long sessions.

## 3. Prepare a release candidate

- [ ] Confirm the supported game and FCSE build combinations with clean installations and common mod combinations.
- [ ] Document observed incompatibilities and check rollback from a fresh install.
- [ ] Review contribution ownership, select a license and verify redistribution permission for every proposed release file.
- [ ] Obtain explicit owner approval before creating a remote, sharing code or publishing a release.

A passing mock suite is required for a candidate. Live vehicle, water and performance checks remain separate gates.
