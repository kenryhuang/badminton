extends SceneTree
const Receive=preload("support/receive.gd")
# Feed the actual match solver. Measure the posed bones, not just IK goals.
const F=preload("res://flight.gd")
const W=preload("res://footwork.gd")
var game
var player
var failures:=0
var count:=0

func _initialize(): call_deferred("run")

func check(ok:bool,why:String):
	if ok: return
	failures+=1
	if failures<=12: push_error(why)

func bone(n:String)->Vector3:
	return player.rig.get_bone_global_pose(player.bones[n]).origin

# Check against the rotating rib cage. Court X changes sign on a pivot.
func check_balance(tag:String):
	var thorax:int=player.bones["Thorax"]
	var chest:Basis=player.rig.get_bone_global_pose(thorax).basis*player.rest[thorax].transposed()
	var shoulder:=bone("ArmL")
	var elbow:=bone("WristL")
	var hand:=bone("HandL")
	var angle:=rad_to_deg((shoulder-elbow).angle_to(hand-elbow))
	check((elbow-shoulder).dot(chest.x)<-.055,"left elbow tucked behind ribs"+tag)
	check((hand-shoulder).dot(chest.x)<-.065,"left hand crossed torso"+tag)
	check((hand-shoulder).dot(chest.z)<.15,"hand behind back"+tag)
	check(angle>72. and angle<161.,"free elbow flexion"+tag)
	if player.footwork.lunge>.85 and player.foot_mix>.9:
		check((hand-shoulder).dot(chest.x)<-.35 and hand.y<shoulder.y,"open the free arm"+tag)

func feed(team:int,s:int,k:int,wide:bool):
	game.reset()
	game.phase=game.PLAY
	game.receiver=team
	game.assist=true
	player=game.players[team]
	player.serving=false
	var side:int=player.side
	# Start outside standing reach so even the short feed requires a lunge.
	# Leave time for the far player to read the short feed before pushing.
	# The AI now leaves time to plant before a net reply. Start its wide
	# feed deeper to retain a full running lunge instead of a short step.
	var depths:=[2.25,2.94,3.92,3.12] if team==0 else [2.42,3.02,4.52,3.12]
	var base:=Vector3(s*[.30 if team==0 else 1.02,.4,-.57,0.][k],0,depths[k])
	if wide: base.x-=.30*s
	player.position=base*side
	player.pose(0.)
	var from:=Vector3(s*1.42,1.13,-1.26) if k<3 else Vector3(s*1.14,2.42,-4.85)
	var world:=Vector3(from.x*side,from.y,from.z*side)
	game.ball=F.shot(world,F.NET if k<3 else F.CLEAR,-side,s*(.18 if k<3 else .32*side),0,.34 if k<3 else .66)
	if team==0 and k<3: game.ball=Receive.net_feed(s)
	# Preserve the backhand turn test even when a forehand is also reachable.
	if team==0 and k==3 and s<0: game.locked_hand=game.BACKHAND
	game.plan()
	Receive.read_ball(game)
	if team==0:
		game.begin_charge(1)
		game.charging=false
		game.power=.52

func exercise(team:int,s:int,k:int,dt:float,wide:=false):
	feed(team,s,k,wide)
	var tag:=" team %d side %d range %d"%[team,s,k]
	var w=player.footwork
	# The mirrored short feed can land almost straight ahead.
	var aim:Vector3=player.global_basis.inverse()*(game.landing-player.reach_center())
	var diagonal_front:=k<3 and not W.is_lateral(aim.z,aim.x)
	check(w.diagonal_front==diagonal_front,"front diagonal classification"+tag)
	var push:="R" if s<0 else "L"
	var lead:="L" if s<0 else "R"
	check(w.push==-s,"push foot"+tag)
	if team==0:
		var expected:=mini(k,W.CHASSE) if k!=3 else (W.CHASSE_CROSS if s>0 else W.CHASSE)
		if wide: expected=W.CROSSOVER
		check(w.pattern==expected,"step count"+tag)
	var split:=false
	var lifted:=false
	var passed:=false
	var previous:=[bone("ShoeL"),bone("ShoeR")]
	var rotations:={}
	var support:Vector3
	var locked:=false
	var crossed:=false
	var caught:=false
	var rear_pass:=0.
	var rear_turn:=false
	var contacts:=[]
	var footprints:=[]
	var airborne:=[false,false]
	var first_push:=INF
	var arrived:=INF
	for frame in ceili(3./dt):
		game.tick(dt,dt)
		if w.distance>=.10: first_push=minf(first_push,w.age)
		if w.distance>=w.length-.005: arrived=minf(arrived,w.age)
		for name in ["ShoeL","ShoeR","ThighL","ThighR","CalfL","CalfR","ArmL","WristL","HandL"]:
			var q:Quaternion=player.rig.get_bone_global_pose(player.bones[name]).basis.get_rotation_quaternion()
			if rotations.has(name):
				check(q.angle_to(rotations[name])<deg_to_rad(15.)*dt*240.,"rotation spike "+name+tag)
			rotations[name]=q
		if k<3 or player.hand<0: check_balance(tag)
		var r:=bone("ShoeR")
		var l:=bone("ShoeL")
		for i in 2:
			var foot:=l if i==0 else r
			check(foot.is_finite() and foot.distance_to(previous[i])<dt*19.,"ankle snap"+tag)
			previous[i]=foot
		if w.age<w.split_time*.78 and minf(l.y,r.y)>.14: lifted=true
		if not split and w.age>=w.split_time*.96:
			split=true
			var behind:=bone("Shoe"+push)
			var ahead:=bone("Shoe"+lead)
			check(behind.dot(w.direction)<-.21 and ahead.dot(w.direction)>.21,"split direction"+tag)
			check(behind.x*s<-.08 and behind.z*(1 if k<3 else -1)>.085,"wrong diagonal"+tag)
			if diagonal_front:
				var axis:=(ahead-behind).normalized()
				check(bone("Hip").dot(axis)>.06,"missing transfer toward lead ankle"+tag)
				var knee:=bone("Calf"+lead)
				var toe:=(bone("Toe"+lead)-ahead).slide(Vector3.UP).normalized()
				var flex:=rad_to_deg((bone("Thigh"+lead)-knee).angle_to(ahead-knee))
				check(flex>90. and flex<130.,"front support angle"+tag)
				check((knee-ahead).dot(toe)<.215,"knee ahead of toe"+tag)
			else:
				check(bone("Hip").dot(w.direction)<-.018,"missing push-off load"+tag)
		if team==0 and k==3 and w.age>=w.split_time and game.rally==0:
			check(l.distance_to(r)>.205,"rear feet collided"+tag)
			for side in 2:
				var ankle:=r if side else l
				if ankle.y>.145: airborne[side]=true
				if airborne[side] and ankle.y<.117:
					airborne[side]=false
					contacts.append(side)
					footprints.append(w.distance+ankle.dot(w.route))
			if w.age>w.drive_start+w.lead_time+.025:
				check(maxf(l.y,r.y)<.12,"extra lift while waiting"+tag)
				if player.hand<0: check(player.pivot>.98,"delayed backhand pivot"+tag)
		if not w.closing and w.distance>.48:
			var diff:Vector3=bone("Shoe"+push)-bone("Shoe"+lead)
			var gap:float=diff.dot(w.route)
			if gap>.22: crossed=true
			if w.long_cross: rear_pass=maxf(rear_pass,gap)
			if absf(gap)<.14 and diff.length()<.43: caught=true
		if k==3 and w.distance>.86 and w.turn*player.hand<-.5: rear_turn=true
		if w.closing:
			if r.y>.2: passed=true
			if w.lunge>.69:
				var anchor:Vector3=player.to_global(l)
				if not locked: support=anchor
				locked=true
				check(anchor.distance_to(support)<.03,"trailing foot slide"+tag)
		if game.rally or game.phase!=game.PLAY: break
	check(split and lifted,"no split hop"+tag)
	check(game.rally==1,"failed to receive"+tag)
	if game.rally:
		check(player.to_global(player.sweet_spot).distance_to(game.start)<.003,"contact"+tag)
	var at:Vector3=player.position
	var center:Vector3=player.reach_center()
	var hip:Vector3=player.to_global(bone("Hip"))
	if k<3:
		if w.close_at_hit>=0.:
			# Test the stance after the heel rolls onto the sole.
			for i in ceili((w.duration-w.close_at_hit)/dt):
				game.tick(dt,dt)
				check(player.position.distance_to(at)<.001,"root moved before landing"+tag)
				if w.elapsed_close>=.60*w.duration:
					if not locked: support=player.to_global(bone("ShoeL"))
					locked=true
					check(player.to_global(bone("ShoeL")).distance_to(support)<.03,"unloaded support"+tag)
		check(passed and locked,"no final stride"+tag)
		var r:=bone("ShoeR")
		var l:=bone("ShoeL")
		check((r-l).dot(w.reach)>.93 and r.z<l.z,"right must lead"+tag)
		check(absf(r.y-.11)<.012 and absf(l.y-.11)<.015,"ground contact"+tag)
		var toe:=W.flat(bone("ToeR")-r).normalized()
		check(toe.dot(w.reach)>.97,"toe off line"+tag)
		var knee:=bone("CalfR")
		var flex:=(bone("ThighR")-knee).angle_to(r-knee)
		check(flex>deg_to_rad(90.) and flex<deg_to_rad(117.),"leading knee"+tag)
		check((r-knee).dot(toe)>0.,"knee passed the lead ankle"+tag)
		var rear:=bone("CalfL")
		check((bone("ThighL")-rear).angle_to(l-rear)>flex+.46,"rear leg should extend"+tag)
		if team==0 and k==1: check(caught and not crossed,"chasse"+tag)
		if team==0 and k==2: check(crossed==wide,"short deadline chasse or wide crossover"+tag)
	else:
		if team==0:
			# The long, slow clear allows a measured stride and a planted wait.
			var deadline:float=w.length/game.run_speed(0)*1.34+.19
			check(first_push<=.18 and arrived<deadline,"late rear drive"+tag)
			check(arrived>.82 if s>0 else arrived>.66,"rushed rear steps"+tag)
			if s>0:
				check(contacts==[0,1,0,1],"forehand footfalls "+str(contacts)+tag)
				if footprints.size()==4:
					check(footprints[2]-footprints[0]>2.20,"short crossover"+tag)
				# The trailing ankle just clears the lead shoe on this retreat.
				# Keep the full distance between plants checked above.
				check(caught and rear_pass>.14 and rear_pass<.22,"forehand must gather then pass closely"+tag)
				check(player.position.z>game.start.z+.20,"did not get behind the shuttle"+tag)
				check(bone("ShoeR").z>bone("ShoeL").z+.25,"lost forehand plant"+tag)
			else:
				check(contacts==[1,0,1],"backhand footfalls "+str(contacts)+tag)
		check(rear_turn and player.struck_hand==(1 if team==1 else s),"rear approach"+tag)
		check((player.pivot>.9)==(player.struck_hand<0),"backhand pivot"+tag)
	var toe:Vector3=player.to_global(bone("ShoeR"))
	var moved:=false
	var travel:=0.
	var hip_shift:=0.
	check(w.push_at()<.68,"excessive recovery"+tag)
	for j in ceili(maxf(.30+w.brake_extra,player.recovery.return_at+.14)/dt):
		var t:float=player.strike_age
		game.tick(dt,dt)
		if t<player.recovery.return_at:
			check(W.flat(player.position-at).length()<.001,"premature return"+tag)
		elif W.flat(player.position-at).length()>.001:
			moved=true
		if k<3 and t<w.release_at():
			var axis:Vector3=w.drift.normalized()*player.side
			travel=maxf(travel,(player.reach_center()-center).dot(axis))
			hip_shift=maxf(hip_shift,(player.to_global(bone("Hip"))-hip).dot(axis))
			check(player.to_global(bone("ShoeR")).distance_to(toe)<.012,"sliding lunge"+tag)
		if k<3 or player.hand<0: check_balance(tag)
	if k<3:
		check(moved and travel>w.drift.length()*.94,"missing weight transfer or push"+tag)
		check(hip_shift>travel*.5,"pelvis did not follow the lunge"+tag)
		if k==2: check(w.brake_extra>.060,"wide lunge stopped too early"+tag)
		if k==0: check(w.brake_extra<.075,"short lunge stopped too late"+tag)
	check(not w.active,"did not recover"+tag)
	count+=1

func run():
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.random.seed=41
	# Isolate stride length, residual speed and braking ability.
	var w=W.new()
	var a=game.players[0]
	w.last_span=.45
	w.absorb(a,Vector3.FORWARD*2.)
	var short:float=w.push_at()
	w.last_span=1.45
	w.absorb(a,Vector3.FORWARD*2.)
	var wide:float=w.push_at()
	w.absorb(a,Vector3.FORWARD*5.)
	var fast:float=w.push_at()
	check(short<wide and wide<fast,"stride and speed must each delay push-off")
	a.braking_strength=1.3
	w.absorb(a,Vector3.FORWARD*5.)
	check(w.push_at()<fast,"braking attribute ignored")
	a.braking_strength=1.
	w.absorb(a,Vector3.ZERO)
	check(w.brake_extra==0. and w.drift==Vector3.ZERO,"settled stride carried momentum")
	for team in 2:
		for k in 4:
			for s in [-1,1]:
				exercise(team,s,k,1./240.)
				if team==0: exercise(team,s,k,1./120.)
	for s in [-1,1]: exercise(0,s,2,1./240.,true)
	print("Footwork cases ",count)
	print("Footwork tests failed: ",failures)
	quit(int(failures>0))
