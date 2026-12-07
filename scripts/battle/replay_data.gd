class_name ReplayData
extends RefCounted
## Everything needed to re-simulate a battle exactly (docs/replay.md): the battle config and
## RNG seed, each simulation step's dt, and the player ship's control state per step. Enemy AIs
## and all gameplay randomness are deterministic given the seed, so they are not recorded.

var config: Dictionary = {}
var seed_value := 0
## 64-bit: the simulation's dt is a double, and a 32-bit copy would already diverge.
var dts := PackedFloat64Array()
## Per step: [main_drive, throttle_cap, thrust_input, desired_basis, tracking, target_index,
## aim_local, groups, ai_fire, ability_requests, missile_hold] with groups = [[held, latched,
## fire_at_will], ...]. Values are
## stored exactly as they were (a Basis, not a quaternion: the round trip is not bit-exact).
var frames: Array = []
## Battle result and a state fingerprint at the last recorded step (replay self-check).
var result := ""
var end_snapshot := ""
## Debug (--replay-test): a fingerprint per step, so a replay can report where it diverged.
var checks: Array = []


func duration() -> float:
	var t := 0.0
	for dt in dts:
		t += dt
	return t
