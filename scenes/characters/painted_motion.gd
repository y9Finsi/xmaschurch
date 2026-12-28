extends RefCounted
## Actor timing, not a render effect. All passes see the same pose clock.
## Exposure holds belong to a cue; the breath clock never stops during them.
const STYLES := {
	"liza_seat":Vector3(4.5,.80,.79), "liza_neutral":Vector3(4.35,1.04,1.0),
	"liza_arms":Vector3(4.15,1.10,1.0), "liza_camera":Vector3(4.9,.70,.68),
	"young_stand":Vector3(3.55,1.05,1.17), "young_tea":Vector3(4.06,1.05,.72),
	"boy_ground":Vector3(3.22,.84,.84), "swing_boy":Vector3(3.48,.65,.79),
	"father_push":Vector3(3.63,.88,.94), "father_seat":Vector3(4.57,.82,.71),
	"father_stand":Vector3(4.25,.95,.93), "father_carry":Vector3(4.02,.58,.60),
	"holiday_hold":Vector3(3.98,.63,.61), "girl_star":Vector3(3.27,.64,.76),
	"girl_home":Vector3(3.33,.75,.93), "girl_glass":Vector3(3.69,.67,.67),
	"girl_glass_reach":Vector3(3.51,.60,.81), "girl_vision_down":Vector3(3.92,.59,.65),
	"hero_seat":Vector3(4.8,1.06,.80), "hero_listen":Vector3(4.35,.93,.67),
	"hero_lying":Vector3(5.85,.64,.29), "son_down":Vector3(3.98,.92,.72),
	"son_up":Vector3(3.76,1.04,.93), "friend_cap":Vector3(3.37,1.02,1.20),
	"friend_curls":Vector3(3.65,1.00,1.13), "guest_jacket":Vector3(3.12,.77,1.13),
	"guest_cap":Vector3(3.99,.91,.94), "guest_scarf":Vector3(4.52,.88,.76),
	"guest_man":Vector3(4.75,.95,.52), "guest_braid":Vector3(3.77,.99,1.03),
	"guest_woman":Vector3(5.06,.79,.68), "mother":Vector3(4.48,.96,.78),
	"father_floor":Vector3(5.38,.69,.50), "guest_spirit":Vector3(6.09,.67,.66),
}

static func style(key: String) -> Vector3:
	return STYLES.get(key, Vector3(4.28,.92,.92))

static func breath(seconds: float, period: float, seed: float, lag := 0.0) -> float:
	var p := fposmod((seconds-lag)/period + seed*.17,1.0)
	# Short inhalation, short pause at the top, longer weighted exhalation.
	if p < .36:
		return -1.0 + 2.0 * smoothstep(0.0,.36,p)
	if p < .43:
		return 1.0
	return 1.0 - 2.0 * smoothstep(.43,1.0,p)

static func weight(seconds: float, seed: float) -> float:
	return .77*sin(seconds*.88+seed) + .23*sin(seconds*1.67+seed*1.63)

static func accent(age: float, start: float, peak: float, end: float) -> float:
	return smoothstep(start,peak,age) * (1.-smoothstep(peak,end,age))

static func settle(age: float, speed: float) -> float:
	return sin(age*speed*2.35) * exp(-age*speed)
