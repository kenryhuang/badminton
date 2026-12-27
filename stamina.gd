extends RefCounted
## Costs in stamina points. The match saves the remaining fraction, so a
## 76-point attacker and a 99-point endurance player pay for the same work.
const F=preload("res://flight.gd")
const DEFAULT_CAPACITY:=84
const INTERVAL_REST:=.20
const GAME_REST:=.42

# Ground distance comes from the root, not the moving reach circle or the
# target. Only pay for gaining height once, even if the jump misses the ball.
static func movement_cost(delta:Vector3,dt:float,cadence:=0.)->float:
	if dt<=0.: return 0.
	var distance:=Vector2(delta.x,delta.z).length()
	var sprint:=smoothstep(2.5,5.5,distance/dt)
	# Rapid changes of support cost extra per metre. Use actual distance
	# so a planted wait adds no steps, including during slow motion.
	var turnover:=smoothstep(.94,1.18,cadence)
	return .025*dt+distance*(.085+.070*sprint+.058*turnover)+maxf(0.,delta.y)*2.4

# Acceleration work is charged on velocity changes, not on key repeats.
# A reversal includes braking the old direction and launching the next.
var velocity:=Vector3.ZERO

func measure(delta:Vector3,dt:float,cadence:float,mass:float)->float:
	if dt<=0.: return 0.
	var next:=Vector3(delta.x,0.,delta.z)/dt
	var prev:=velocity.length()
	var speed:=next.length()
	var launch:=maxf(0.,speed-prev)
	var turn:=maxf(0.,(next-velocity).length()-absf(speed-prev))
	velocity=next
	return (movement_cost(delta,dt,cadence)+.043*launch+.036*turn)*mass/72.

static func shot_cost(kind:int,charge:float)->float:
	var exertion:=pow(clampf(charge,0.,1.),2.)
	match kind:
		F.SMASH: return .95+1.05*exertion
		F.KILL: return .64+.70*exertion
		F.CLEAR,F.FLAT_CLEAR,F.LIFT,F.HIGH_LIFT,F.PUSH: return .38+.49*exertion
		F.DRIVE: return .34+.42*exertion
		F.SLICE: return .29+.34*exertion
		F.DROP,F.BLOCK: return .21+.19*exertion
		F.SERVE: return .25+.26*exertion
		_: return .13+.12*exertion

# Small early losses are barely perceptible. Exhausted players can still
# cover close shots. Fatigue changes attainable speed, never input timing.
static func fatigue(remaining:float)->float:
	var spent:=clampf(1.-remaining,0.,1.)
	return spent*spent*(2.-spent)

static func speed_factor(remaining:float)->float:
	return 1.-.28*fatigue(remaining)

# The same opening reserve applies to the meter and the shuttle.
static func charge_limit(rating:float,remaining:float)->float:
	var effective:=rating*(1.-.20*fatigue(remaining/.95))
	return clampf(.58+.005*effective,.58,1.)

static func power_factor(remaining:float,kind:int)->float:
	# Leave the opening exchanges at full power. Precision strokes have
	# much less dependence on maximal force than attacking strokes.
	var loss:=fatigue(remaining/.95)
	match kind:
		F.SMASH,F.KILL: return 1.-.20*loss
		F.DRIVE,F.CLEAR,F.FLAT_CLEAR,F.LIFT,F.HIGH_LIFT,F.PUSH: return 1.-.14*loss
		F.SERVE: return 1.-.07*loss
		_: return 1.-.035*loss

static func recovered(remaining:float,rest:String)->float:
	var amount:=.0125+.02*(1.-remaining)
	if rest=="interval": amount=INTERVAL_REST
	elif rest=="game": amount=GAME_REST
	return minf(1.,remaining+amount)
