class_name Solutions
extends RefCounted

# One scripted win per chamber: [skill, x, ground row, direction]. Each step
# waits for a skeleton that can take the skill at that spot, then assigns it,
# which is exactly what a player's click does. Extra verbs:
#   ["release", x, y, 0]  click a standing blocker again
#   ["wait", ticks]       let time pass
# A fifth value makes a step wait for that skeleton number or later.

const STEPS := {
	1: [["builder", 324, 228, 1]],
	2: [["blocker", 210, 212, -1]],
	3: [["digger", 300, 148, 1]],
	4: [["builder", 264, 226, 1], ["blocker", 356, 214, 1], ["wait", 470], ["release", 356, 214, 0]],
	5: [["featherfall", 200, 112, 1], ["featherfall", 200, 112, 1], ["featherfall", 200, 112, 1], ["featherfall", 200, 112, 1],
		["featherfall", 200, 112, 1], ["featherfall", 200, 112, 1], ["featherfall", 200, 112, 1], ["featherfall", 200, 112, 1]],
	6: [["tunneler", 352, 236, 1], ["blocker", 110, 236, -1]],
	7: [["miner", 306, 100, 1]],
	8: [["climber", 280, 240, 1], ["climber", 280, 240, 1], ["blocker", 470, 164, 1], ["miner", 424, 164, -1], ["wait", 200], ["release", 470, 164, 0]],
	9: [["digger", 300, 122, 1]],
	10: [["blocker", 438, 206, 1], ["blaster", 438, 206, 1]],
	11: [["builder", 238, 224, 1], ["tunneler", 494, 206, 1], ["builder", 626, 206, 1]],
	12: [["builder", 210, 128, 1], ["digger", 420, 118, 1], ["tunneler", 556, 190, 1]],
	13: [["digger", 360, 150, 1], ["tunneler", 454, 218, 1], ["builder", 548, 218, 1]],
	14: [["builder", 244, 236, 1], ["blocker", 328, 226, 1], ["wait", 470], ["release", 328, 226, 0], ["builder", 454, 226, 1], ["builder", 664, 214, 1]],
	15: [["builder", 434, 96, 1], ["tunneler", 534, 96, 1], ["miner", 590, 96, 1]],
	16: [["builder", 230, 236, 1], ["builder", 278, 212, 1], ["tunneler", 324, 188, 1], ["builder", 534, 212, 1], ["builder", 688, 212, 1], ["tunneler", 794, 219, 1], ["builder", 874, 219, 1]],
	17: [["miner", 256, 122, 1], ["blocker", 464, 240, 1], ["wait", 1050], ["release", 464, 240, 0], ["builder", 594, 240, 1]],
	18: [["builder", 302, 268, 1], ["builder", 350, 244, 1], ["builder", 560, 220, -1], ["builder", 512, 196, -1]],
	19: [["blocker", 360, 112, 1], ["blaster", 360, 112, 1], ["builder", 576, 232, 1], ["builder", 754, 232, 1]],
	20: [["builder", 254, 160, 1], ["builder", 706, 160, -1], ["tunneler", 386, 152, 1], ["tunneler", 574, 152, -1]],
	21: [["builder", 234, 212, 1], ["tunneler", 374, 204, 1], ["tunneler", 474, 204, 1], ["builder", 594, 204, 1]],
	22: [["digger", 290, 150, 1], ["tunneler", 384, 218, 1], ["tunneler", 554, 252, 1]],
	23: [["climber", 250, 250, 1], ["miner", 380, 180, -1], ["tunneler", 440, 180, 1], ["builder", 554, 180, 1]],
	24: [["builder", 230, 124, 1], ["tunneler", 344, 116, 1], ["miner", 426, 116, 1], ["miner", 770, 121, 1], ["builder", 994, 240, 1], ["builder", 1086, 220, 1], ["blocker", 1193, 228, 1], ["blaster", 1193, 228, 1]],
}

# Runs one tick's worth of a plan. Returns the steps still to do.
static func advance(mr: Node, pending: Array) -> void:
	if pending.is_empty():
		return
	var step: Array = pending[0]
	if String(step[0]) == "wait":
		step[1] = int(step[1]) - 1
		if int(step[1]) <= 0:
			pending.pop_front()
		return
	var releasing := String(step[0]) == "release"
	var job := "blocker" if releasing else String(step[0])
	for s in mr.skeletons:
		if absi(s.x - int(step[1])) > (6 if releasing else 1) or absi(s.y - int(step[2])) > 5:
			continue
		if not releasing and s.dir != int(step[3]):
			continue
		if step.size() > 4 and s.id < int(step[4]):
			continue
		if releasing != (s.state == s.BLOCK) and job == "blocker":
			continue
		if mr.is_valid_target(s, job) and mr.assign(s, job):
			pending.pop_front()
			return
