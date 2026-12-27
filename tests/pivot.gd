extends SceneTree
const Receive=preload("support/receive.gd")
const F=preload("res://flight.gd")
const DT:=1./120
var g
var a
var errors:=0
func _initialize(): call_deferred("run")
func check(ok:bool,why:String):
	if not ok:
		errors+=1
		if errors<=10: push_error(why)

func feed(left:float,auto_move:bool):
	g.reset()
	g.assist=auto_move
	g.phase=g.PLAY
	g.receiver=0
	a.serving=false
	g.ball=F.shot(Vector3(0,2.42,-4.5),F.CLEAR,-1,0,0,.5)
	g.plan()
	a.position=Vector3(g.landing.x+left,0,g.landing.z)
	g.plan()
	Receive.read_ball(g)
	g.begin_charge(1)
	g.charging=false
	g.power=.56

func forward()->Vector3:
	var idx:int=a.bones["Chest"]
	return a.rig.get_bone_global_pose(idx).basis*a.rest[idx].transposed()*Vector3.FORWARD

func foot(key:String)->Vector3:
	return a.rig.get_bone_global_pose(a.bones["Shoe"+key]).origin

func take(left:float,auto_move:bool):
	feed(left,auto_move)
	var tag:="left %.3f assist %s"%[left,auto_move]
	var h:=1 if left<=1. else -1
	check(g.locked_hand==h and g.round_head==(h==1),tag+" wrong choice")
	var elbow:=Vector3.ZERO
	var drop_height:=0.
	var turned:=false
	var min_gap:=1.
	var peak_lift:=0.
	for j in 540:
		if g.receiver!=0 or g.phase!=g.PLAY: break
		g.tick(DT,DT)
		if h==1:
			check(a.pivot<.01,tag+" turned on forehand")
			continue
		var t:float=a.stroke_time
		var r:=foot("R")
		var l:=foot("L")
		min_gap=minf(min_gap,r.distance_to(l))
		if t<-.20: peak_lift=maxf(peak_lift,r.y)
		if t>=-.211 and t<-.19: elbow=a.elbow_position
		if t>=-.114 and t<-.105:
			turned=true
			check(a.elbow_position.y>elbow.y+.19 and a.elbow_position.z>elbow.z+.08,tag+" elbow did not lead up and back")
			check(a.grip_position.y<a.elbow_position.y and a.sweet_spot.y<a.grip_position.y,tag+" failed racket drop")
			drop_height=a.sweet_spot.y
		if t>=-.19:
			check(forward().z>.82 and (r-l).dot(forward())>.30 and r.z>l.z+.20,tag+" torso or lead foot")
	check(g.rally==1 and a.struck_hand==h,tag+" miss or wrong side")
	check(a.to_global(a.sweet_spot).distance_to(g.start)<.002,tag+" missed strings")
	if h<0:
		check(turned and a.sweet_spot.y>drop_height+1.0 and peak_lift>.20,tag+" missing step or upward arc")
		check(min_gap>.235,tag+" feet too close "+str(min_gap))
	else:
		check(a.around_head and a.hit.x<0 and a.hit.y>1.80,tag+" contact not overhead left")
	print(tag," hand ",a.struck_hand," local hit ",a.hit," facing ",forward()," min foot gap ",min_gap)
	for j in 60: a.pose(DT)
	check(forward().z<-.96 and foot("R").x>foot("L").x and a.pivot==0.,tag+" failed recovery")

func jump_smash(auto_move:bool,early_block:bool,dt:float):
	feed(1.1,auto_move)
	g.begin_charge(4)
	g.request_jump()
	var tag:=" backhand jump assist %s early %s"%[auto_move,early_block]
	check(g.jump_order and g.locked_hand==-1,"missing jump"+tag)
	var turned:=false
	var airborne:=false
	for frame in ceili(3./dt):
		g.tick(dt,dt)
		if a.launch_time<0. and a.launch_time>-.055:
			turned=forward().z>.9 and foot("R").z>foot("L").z+.25
		if a.position.y>.001:
			airborne=true
			check(turned and forward().z>.82,"turned after takeoff"+tag)
		if g.rally or g.phase!=g.PLAY: break
	check(airborne and g.last_jump and a.struck_hand<0 and a.struck_kind==F.SMASH,"no backhand smash"+tag)
	check(a.to_global(a.sweet_spot).distance_to(g.start)<.003,"missed backhand strings"+tag)
	var w=a.footwork
	check(w.back_turn_at>a.landing_span and w.push_at()>w.back_turn_at and w.balance_extra>=0.,"invalid landing order"+tag)
	if early_block:
		g.receiver=0
		g.ball=F.shot(Vector3(1.42,1.13,-1.26),F.NET,-1,.18,0.,.34)
		g.plan()
		check(g.waiting_to_land,"early block bypassed support"+tag)
	else:
		# Give the recovery room to finish even if the smash was a winner.
		g.ball=F.shot(Vector3(.3,2.42,4.5),F.CLEAR,1,0.,0.,.5)
		g.plan()
		g.steer_keys[KEY_W]=0.
	var support:=Vector3.ZERO
	var stop:=Vector3.ZERO
	var landed:=false
	var released:=false
	for frame in ceili(1./dt):
		var age:float=a.strike_age
		g.tick(dt,dt)
		if age>=w.push_at(): break
		check(a.footwork==w,"lost landing to new approach"+tag)
		if age<w.back_turn_at:
			check(forward().z>.82 and foot("R").z>foot("L").z+.2,"turned before absorbing landing"+tag)
		if age>=a.landing_span and age<w.back_turn_at:
			landed=true
			check(absf(foot("L").y-.11)<.005 and absf(foot("R").y-.11)<.005,"unplanted landing"+tag)
		if age>=w.back_turn_at:
			if stop==Vector3.ZERO: stop=a.position
			check(a.position.distance_to(stop)<.001,"ran before finishing turn"+tag)
			check(minf(foot("L").y,foot("R").y)<.115,"both shoes lifted during turn"+tag)
			if forward().z<-.85: released=true
		if age>=a.landing_span and a.pivot>.21:
			var idx:int=a.bones["ShoeL"]
			var shoe:Transform3D=a.rig.get_bone_global_pose(idx)
			var toe:Vector3=a.to_global(shoe.origin+shoe.basis*a.rest[idx].transposed()*a.Footwork.BALL_OF_FOOT)
			if support==Vector3.ZERO: support=toe
			check(toe.distance_to(support)<.008,"sliding support"+tag)
	check(landed and released,"incomplete recovery"+tag)
	if early_block:
		check(not g.waiting_to_land and a.footwork!=w,"no restart after block"+tag)
	else:
		for frame in ceili(.14/dt): g.tick(dt,dt)
		check(a.position.z<stop.z-.1,"held return failed"+tag)

func late_backhand():
	feed(1.1,false)
	g.begin_charge(4)
	var last:Array=g.high_points[-1]
	var rise:=sqrt(2.*(last[0].y-g.jump_base(0))/g.JUMP_G)
	while last[2]-g.ball.elapsed-rise>.30: g.tick(DT,DT)
	g.request_jump()
	check(not g.jump_order and g.jump_hint=="来不及转身" and g.slot==4,"late turn should keep smash grounded")
	for i in 180:
		g.tick(DT,DT)
		if g.rally or g.phase!=g.PLAY: break
	check(g.rally==1 and a.struck_hand<0 and a.struck_kind==F.SMASH and not g.last_jump,"lost grounded backhand")

func run():
	g=load("res://main.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	a=g.players[0]
	for auto_move in [true,false]:
		for left in [.45,.99,1.,1.01,1.20]: take(left,auto_move)
	jump_smash(false,false,DT)
	jump_smash(true,true,DT*.5)
	late_backhand()
	feed(.83,true)
	g.clear_choice()
	g.candidates=[[a.position+Vector3(-.5,1.52,-.5),Vector3.ZERO,.44]]
	check(g.stance_for(a)==-1,"low ball forced overhead")
	feed(1.22,true)
	a.position.x-=.96
	g.begin_charge(4)
	check(g.locked_hand==-1,"lost backhand lock")
	g.clear_choice()
	g.begin_charge(4)
	check(g.locked_hand==1 and g.round_head,"cancel did not re-evaluate")
	print("Pivot tests failed: ",errors)
	quit(mini(1,errors))
