extends SceneTree
const Receive=preload("support/receive.gd")
const F=preload("res://flight.gd")
const DT:=1./120.
var g
var a
var errors:=0
var trials:=0
func _initialize(): call_deferred("run")

func check(ok:bool,msg:String):
	if not ok:
		push_error(msg)
		errors+=1

func press(code:int,down:=true,shift:=false):
	var e:=InputEventKey.new()
	e.keycode=code & ~KEY_MASK_SHIFT
	e.pressed=down
	e.shift_pressed=shift or (code & KEY_MASK_SHIFT)!=0
	g._input(e)

func tap(code:int):
	press(code)
	press(code,false)

func feed(kind:int,x:float,z:float,team:=0,auto:=false,preselect:=false,read:=true):
	g.reset()
	g.assist=auto
	g.phase=g.PLAY
	g.receiver=team
	g.random.seed=343
	a=g.players[team]
	a.serving=false
	a.position=Vector3(-x,0.,z)*a.side
	a.pose(0.)
	if preselect:
		g.receiver=1
		tap(KEY_K)
		g.receiver=0
	var origin:=Vector3(0.,2.42 if kind==F.SMASH else 1.68,-4.5*a.side)
	g.ball=F.shot(origin,kind,-a.side,0.,0.,.60)
	g.plan(kind)
	if read: Receive.read_ball(g)

func bone(key:String)->Vector3:
	return a.rig.get_bone_global_pose(a.bones[key]).origin

func heel_point()->Vector3:
	var shoe:Transform3D=a.rig.get_bone_global_pose(a.bones.ShoeR)
	var basis:Basis=shoe.basis*a.rest[a.bones.ShoeR].transposed()
	return a.to_global(shoe.origin+basis*Vector3(0.,-a.Footwork.FLOOR,a.Footwork.HEEL_BACK))

func knee_angle()->float:
	var knee:=bone("CalfR")
	return rad_to_deg((bone("ThighR")-knee).angle_to(bone("ShoeR")-knee))

func check_plant(tag:String):
	var front:=(bone("ToeR")-bone("ShoeR")).slide(Vector3.UP).normalized()
	check((bone("ShoeR")-bone("CalfR")).dot(front)>0.,"knee ahead of ankle "+tag)
	check(knee_angle()>90. and knee_angle()<=140.1,"plant angle "+tag)

func check_extension(axis:Vector3,tag:String):
	# About 100 ms before contact, the lead leg should already be
	# coming through under the reaching arm, even on the backhand.
	var hip:=bone("Hip")
	check((bone("CalfR")-hip).dot(axis)>.20,"knee late during reach "+tag)
	check((bone("ShoeR")-hip).dot(axis)>-.06,"foot trailing the hips "+tag)
	check((a.sweet_spot-hip).dot(axis)>.75,"racket late during stride "+tag)

func take(kind:int,x:float,z:float,code:=KEY_J,team:=0,auto:=false,dt:=DT):
	feed(kind,x,z,team,auto)
	var start:Vector3=a.reach_center()
	var tag:="%s x%.2f z%.2f team%d"%[F.NAMES[kind],x,z,team]
	if team==0:
		if not auto:
			check(not g.on_route() and start.distance_to(a.position)<.001,"moved before key "+tag)
			tap(KEY_LEFT if x<0. else KEY_RIGHT)
		var route=a.footwork
		tap(code)
		check(route==a.footwork,"stroke restarted the approach "+tag)
	var w=a.footwork
	check(w.defense and w.active,"no step "+tag)
	if not w.defense: return
	var target:Vector3=g.destination
	var stride:=target-start
	var line:Vector3=g.intercept-start
	line.y=0.
	check(stride.normalized().dot(line.normalized())>.999 and stride.length()<=a.step_limit()+.001,"stride "+tag)
	if kind==F.DRIVE and z==3.5 and absf(x)==2.3:
		check(g.landing.z>z and stride.z<0.,"chased floor mark "+tag)
	if team==0:
		tap(KEY_F)
		check(g.one_step_return(0) and not g.jump_order and w==a.footwork,"second push "+tag)
	var ready:=false
	var airborne:=false
	for i in 320:
		g.tick(dt,dt)
		if g.rally or g.phase==g.OVER: break
		if w.age<w.split_time: check(a.position.distance_to(start)<.001,"early shift "+tag)
		if w.age>w.drive_start and bone("ShoeR").y>.14: airborne=true
		if airborne:
			if a.prep>.75: ready=true
			check(heel_point().y>.003,"early heel "+tag)
	check(ready and w.struck and g.rally==1,"missed preparation or contact "+tag)
	check(heel_point().y>.012 and a.position.distance_to(target)<.003,"impact stance "+tag)
	check(a.to_global(a.sweet_spot).distance_to(g.start)<.005,"racket miss "+tag)
	var elapsed:=0.
	while elapsed<.10 and heel_point().y>.001:
		g.tick(dt,dt)
		elapsed+=dt
	check(elapsed>=.025 and elapsed<=.07,"heel timing "+tag)
	check_plant(tag)
	print(tag," step ",stride," heel delay ",elapsed)
	trials+=1

func landing_depth(ball)->float:
	for i in 1200:
		ball.step()
		if ball.hit_net: return 0.
		if ball.landed: return -ball.p.z
	return -1.

func check_return(kind:int,tag:String):
	var p:Vector3=g.intercept
	var prior:=0.
	var speed:=0.
	for strength in [.10,.25,.55,.75,1.]:
		var flight=g.player_flight(p,kind,strength)
		var launch:float=flight.v.length()
		var depth:=landing_depth(flight)
		var gap:float=flight.net_height-F.tape(p.x)
		check(gap>.025 and gap<.19,"tape clearance "+tag+" "+str(strength))
		check(depth>prior and depth<g.Court.HALF_LENGTH and launch>speed,"power and depth "+tag)
		prior=depth
		speed=launch
		if strength==.55:
			print(tag," ",F.NAMES[kind]," height %.2f gap %.2f depth %.2f"%[p.y,gap,depth])
	var high:=Vector3(p.x,1.70,p.z)
	var high_shot=g.player_flight(high,kind,.55)
	var low_shot=g.player_flight(p,kind,.55)
	check(high_shot.v.normalized().y<low_shot.v.normalized().y,"contact pitch "+tag)
	if kind==F.DRIVE:
		check(high_shot.v.length()>low_shot.v.length(),"drive speed by height "+tag)
		var raised=g.stroke_flight(0,high,kind,1.,0.,1.,true,1)
		check(landing_depth(raised)>g.Court.HALF_LENGTH,"overhit suppressed "+tag)
	else:
		var pressed=g.stroke_flight(0,p,kind,.55,0.,-1.,true)
		check(landing_depth(pressed)==0. and pressed.hit_net,"net fault suppressed "+tag)

func drill(number:int,code:int,auto:bool):
	g.assist=auto
	tap(KEY_1+number-1)
	a=g.players[0]
	for i in 30: g.tick(DT,DT)
	var tag:="G%d key %d assist %s"%[number,code,auto]
	check(g.inspecting_split() and g.foot_phase==g.FootPhase.WAIT,"preview "+tag)
	tap(code)
	check(not g.on_route() and g.slot<0 and not g.drill_playing,"stroke started drill "+tag)
	tap(KEY_LEFT if number%2 else KEY_RIGHT)
	var w=a.footwork
	check(w.defense and g.slot<0 and not g.charging,"direction should only start feet "+tag)
	tap(code)
	check(w==a.footwork,"restarted feet "+tag)
	check(g.defense_drill and g.drill_playing and w.defense and g.slot==g.SLOTS.find(code),"trigger "+tag)
	if not w.defense: return
	var hand:=1 if number%2==0 else -1
	check(g.locked_hand==hand and w.push==-hand,"split direction "+tag)
	check(w.parallel and g.players[1].struck_kind==(F.SMASH if number>=7 else F.DRIVE),"lateral feed "+tag)
	if number>=7:
		check(absf(g.intercept.x)>2.4 and g.intercept.y<.9,"wide low smash "+tag)
	else:
		check(absf(g.intercept.x)<2.4 and g.intercept.y>1.25,"side drive "+tag)
	check(g.landing.z<6.7 and absf(g.landing.x)<2.59 and g.launch>=100.,"feed "+tag)
	var target:Vector3=g.intercept
	var velocity:Vector3=g.player_flight(target,g.selected,g.power).v
	if code in [KEY_K,KEY_L]: check_return(F.DRIVE if code==KEY_L else F.BLOCK,tag)
	var prepared:=false
	var extended:=false
	for i in 100:
		g.tick(DT,DT)
		if g.rally: break
		if w.age>w.drive_start and a.prep>.75: prepared=true
		if not extended and a.stroke_time>=-.1001:
			check_extension(w.reach,tag)
			extended=true
	check(extended,"missed defensive reach "+tag)
	check(velocity.distance_to(g.ball.v)<.01,"flight preview "+tag)
	check(g.rally==1 and prepared and g.start.distance_to(target)<.005,"contact "+tag)
	check(a.to_global(a.sweet_spot).distance_to(g.start)<.005 and heel_point().y>.012,"impact pose "+tag)
	for i in 6: g.tick(DT,DT)
	var heel:=heel_point()
	var knee:=knee_angle()
	var hip:=bone("Hip")
	check(absf(heel.y)<.004 and bone("ShoeR").y>.12,"heel first "+tag)
	check(knee>=130. and knee<=140.1,"deep lunge angle "+tag)
	check((bone("ShoeR")-bone("ShoeL")).dot(w.reach)>1. and (bone("ShoeR")-hip).dot(w.reach)>.50,"right lunge "+tag)
	for i in 12:
		g.tick(DT,DT)
		check(heel.distance_to(heel_point())<.007,"heel slide "+tag)
		check_plant(tag)
	check(bone("ShoeR").y<.113 and knee_angle()<knee-12.,"knee braking "+tag)
	check(hip.y-bone("Hip").y>.04 and (bone("Hip")-hip).dot(w.reach)>.045,"no weight transfer "+tag)
	for i in 80: g.tick(DT,DT)
	check(g.rally==1 and g.drill_done() and g.showing_drill(),"freeze "+tag)
	tap(KEY_SPACE)
	check(g.inspecting_split() and g.drill_number==number and g.defense_drill and g.rally==0,"retry "+tag)
	tap(KEY_LEFT if hand<0 else KEY_RIGHT)
	check(a.footwork.defense and g.on_route() and g.slot<0,"retry needs another stroke "+tag)
	trials+=1

func charge(number:int,code:int,frames:int,slow:bool):
	g.review_swing=slow
	tap(KEY_1+number-1)
	tap(KEY_LEFT if number%2 else KEY_RIGHT)
	press(code)
	var rate:float=g.playback_rate()
	var tag:="charge G%d key%d frames%d rate%.2f"%[number,code,frames,rate]
	check(g.charging and g.power==0.,tag+" start")
	for i in frames: g.tick(DT*rate,DT)
	press(code,false)
	var expected:=minf(1.,frames*DT/g.CHARGE_SECONDS)
	check(not g.charging and absf(g.power-expected)<.0001,tag+" release")
	for i in 1200:
		if g.rally: break
		g.tick(DT*rate,DT)
	check(g.rally==1 and absf(g.last_power-expected)<.0001,tag+" impact")
	g.review_swing=false

# Sample the actual skinned arm on the lateral drive, including the
# last frame in flight and the hand roll through the contact frame.
func drive_arm(dt:float,full:bool):
	tap(KEY_6)
	a=g.players[0]
	for i in 30: g.tick(DT,DT)
	tap(KEY_RIGHT)
	if full: press(KEY_L)
	else: tap(KEY_L)
	var previous:=Basis.IDENTITY
	var last_elbow:=Quaternion.IDENTITY
	var last_tip:=Vector3.ZERO
	var roll:=0.
	var phases:=0
	for frame in ceili(.65/dt):
		g.tick(dt,dt*4. if full else dt)
		var t:float=a.stroke_time
		if t<-.18: continue
		var shoulder:=bone("ArmR")
		var elbow:=bone("WristR")
		var wrist:=bone("Grip")
		var socket:Basis=a.rig.get_bone_global_pose(a.bones["Grip"]).basis
		var joint:Quaternion=a.rig.get_bone_global_pose(a.bones["ElbowR"]).basis.get_rotation_quaternion()
		var hand:int=a.bones["HandR"]
		var palm:Basis=a.rig.get_bone_global_pose(hand).basis*a.rest[hand].transposed()
		var tip:=wrist+socket.y*.535
		var angle:=rad_to_deg((shoulder-elbow).angle_to(wrist-elbow))
		check(palm.x.dot(socket.z)>.999 and -palm.y.dot((wrist-elbow).normalized())>.999,"drive grip detached")
		if last_tip!=Vector3.ZERO:
			check(previous.get_rotation_quaternion().angle_to(socket.get_rotation_quaternion())<dt*68.,"drive grip flipped")
			check(last_elbow.angle_to(joint)<dt*38.,"drive elbow flipped")
			if t>=-.035 and t<=.027:
				check(tip.z<last_tip.z,"drive reversed during release")
				roll+=previous.z.slide(-palm.y).signed_angle_to(socket.z,-palm.y)
		if t>=-.116 and t<=-.098:
			phases|=1
			check(shoulder.y-elbow.y>0. and shoulder.y-elbow.y<.042 and elbow.x-shoulder.x>.31,"drive elbow not opened")
			check(absf(angle-130.)<4. and socket.y.y>.90,"drive arm angle or upright racket")
			check(shoulder.z-bone("ArmL").z>.19,"drive chest did not open")
		if t>=-.057 and t<=-.045:
			phases|=2
			check(tip.z>wrist.z+.24 and socket.z.y<-.85,"missing backward racket layback")
		if t==0.:
			phases|=4
			check(g.rally==1 and a.struck_kind==F.DRIVE and a.struck_hand==1,"drive contact")
			check(a.to_global(tip).distance_to(g.start)<.003 and socket.z.z>.87,"drive face or contact")
			check(absf(angle-130.)<8. and shoulder.y-elbow.y<.07,"dropped drive elbow")
		if t>.03:
			check(roll<deg_to_rad(-85.) and tip.z<wrist.z-.30,"forearm did not pronate through drive")
			break
		previous=socket
		last_elbow=joint
		last_tip=tip
	if full: press(KEY_L,false)
	check(phases==7,"skipped drive pose")

func diagonal(number:int,code:int,practice:bool):
	var side:=1 if number%2==0 else -1
	var smash:=number>=7
	g.split_only=practice
	if practice:
		press(KEY_1+number-1,true,true)
		press(KEY_1+number-1,false)
	else:
		feed(F.SMASH if smash else F.DRIVE,side*1.52,4.75)
		var origin:=Vector3(0.,2.6 if smash else 1.71,-5.45)
		g.ball=F.shot(origin,F.SMASH if smash else F.DRIVE,-1,0.,0.,.30 if smash else .36)
		g.plan(F.SMASH if smash else F.DRIVE)
		Receive.read_ball(g)
	tap(KEY_W)
	var original=a.footwork
	for i in 4: g.tick(DT,DT)
	tap(code)
	check(a.footwork==original and original.age>0.,"lost split while selecting")
	var tag:="front %d %s drill %s"%[number,OS.get_keycode_string(code),practice]
	var w=a.footwork
	var start:Vector3=a.position
	check(g.landing.z<start.z and w.defense and w.diagonal_front and w.push==-side,"split "+tag)
	check(g.destination.z<start.z and (g.destination.x-start.x)*side>0. and g.locked_hand==side,"direction "+tag)
	var prepared:=false
	for i in 150:
		var prev:Vector3=a.reach_center()
		g.tick(DT,DT)
		check(a.reach_center().distance_to(prev)<=a.STEP_SPEED*DT+.0001,"step speed "+tag)
		if w.age<w.drive_start: check(a.position==start,"early displacement "+tag)
		if g.rally or g.phase!=g.PLAY: break
		if w.age>w.drive_start and a.prep>.75: prepared=true
	check(prepared and g.rally==1 and w.struck and a.covers(g.start),"live contact "+tag)
	check(heel_point().y>.005 and a.to_global(a.sweet_spot).distance_to(g.start)<.005,"heel and strings "+tag)
	trials+=1

func late_attempt(tag:String):
	var w=a.footwork
	check(g.on_route() and w.defense,"missing rescue "+tag)
	for i in 120:
		var prev:Vector3=a.reach_center()
		g.tick(DT,DT)
		check(a.reach_center().distance_to(prev)<=a.STEP_SPEED*DT+.0001,"rushed step "+tag)
		if g.rally or g.phase!=g.PLAY: break
	check(g.rally==0 and g.phase==g.OVER and not w.struck,"guaranteed late hit "+tag)

func simultaneous_start():
	for drill in [false,true]:
		for first_shot in [false,true]:
			for direction in [KEY_D,KEY_RIGHT]:
				if drill:
					g.split_feed(5,g.DrillFeed.LIVE)
				else:
					feed(F.DRIVE,2.3,3.5)
				var first:int=KEY_K if first_shot else direction
				var second:int=direction if first_shot else KEY_K
				press(first)
				for i in 3: g.tick(DT,DT)
				press(second)
				var w=a.footwork
				check(g.on_route() and w.defense and g.one_step_return(0),"simultaneous press missed the step")
				check(g.slot==2 and g.charging and g.aim==0.,"start direction changed shot")
				for i in 4: g.tick(DT,DT)
				press(first,false)
				press(second,false)
				check(not g.charging and g.power>0. and g.aim==0.,"lost simultaneous charge")
				for i in 100:
					g.tick(DT,DT)
					if g.rally or g.phase==g.OVER: break
				check(w.struck and g.rally==1,"missed simultaneous return")
	g.split_only=false
	feed(F.DRIVE,2.3,3.5)
	press(KEY_K)
	for i in 10: g.tick(DT*.25,DT)
	tap(KEY_D)
	check(g.aim==0. and g.on_route() and g.slot<0,"expired chord consumed the new direction")
	press(KEY_K,false)
	feed(F.DRIVE,2.3,3.5)
	tap(KEY_K)
	tap(KEY_D)
	check(g.aim==0. and g.on_route() and g.slot<0,"expired selection blocked start")

func manual_smash_keys():
	for gap in [.85,2.3]:
		for lag in [-6,0,6]:
			for direction in [KEY_LEFT,KEY_D]:
				feed(F.SMASH,gap,5.8)
				var origin:Vector3=a.position
				press(KEY_K if lag<0 else direction)
				for i in absi(lag): g.tick(DT,DT)
				press(direction if lag<0 else KEY_K)
				var left:bool=direction==KEY_LEFT
				var wrong:bool=left and gap>a.reach_radius
				if lag<0 and gap<a.reach_radius:
					check(g.slot==2 and g.charging and (g.aim<0. if left else g.aim>0.),"immediate aim lost after block")
					check(not g.on_route() and g.wrong_step==null and a.adjustment==null,"aim initiated a defensive step")
					press(direction,false)
					press(KEY_K,false)
					continue
				check(g.slot==2 and g.charging and g.aim==0.,"defensive chord lost stroke or steered")
				check((g.wrong_step!=null)==wrong,"defensive chord ignored direction")
				if lag<0: check(is_equal_approx(g.power,absf(lag)*DT/g.CHARGE_SECONDS),"lost early charge")
				for i in 3: g.tick(DT,DT)
				press(direction,false)
				press(KEY_K,false)
				var lift:=0.
				for i in 80:
					g.tick(DT,DT)
					lift=maxf(lift,maxf(bone("ShoeL").y,bone("ShoeR").y))
					if g.phase!=g.PLAY or g.rally: break
				var dx:float=a.position.x-origin.x
				check(lift>.13 and (dx<-.05 if left else dx>.05),"smash direction did not move the feet")
				if wrong: check(g.rally==0,"wrong direction rescued the smash")
				elif gap<a.reach_radius: check(g.rally>0,"inside shuffle lost the block")
	# A separate direction after the overlap window still aims a body block.
	feed(F.SMASH,.85,5.8)
	press(KEY_K)
	for i in ceili(g.SMASH_CHORD/DT)+1: g.tick(DT*.25,DT)
	tap(KEY_A)
	check(g.wrong_step==null and g.aim<0. and a.adjustment==null,"late steering became a step")
	press(KEY_K,false)
	# The shuttle can hit the floor during the split. Scoring is final,
	# but either direction must still carry the player onto the next foot.
	for direction in [KEY_A,KEY_D]:
		feed(F.SMASH,2.3,5.8)
		var origin:Vector3=a.position
		while g.ball.elapsed<48*DT: g.tick(DT,DT)
		press(KEY_K)
		for i in 4: g.tick(DT,DT)
		tap(direction)
		press(KEY_K,false)
		var w=a.footwork
		for i in 20:
			g.tick(DT,DT)
			if g.phase==g.OVER: break
		check(g.phase==g.OVER and w.finishing_step and g.rally==0,"miss truncated split")
		var score=g.scores.duplicate()
		for i in 80: g.tick(DT,DT)
		var dx:float=a.position.x-origin.x
		check(not w.finishing_step and (dx<-.15 if direction==KEY_A else dx>.15),"late step did not land")
		check(g.scores==score and not w.struck,"late footwork changed the point")

func compare_speed():
	var previous:float=a.push_strength
	for tired in [false,true]:
		feed(F.SMASH,2.3,5.8)
		a.push_strength=.75 if tired else 1.
		g.energy[0]=0. if tired else 1.
		tap(KEY_D)
		tap(KEY_K)
		var w=a.footwork
		check(w.defense and w.reach.z<0.,"forward step missing at different speed")
		if tired:
			late_attempt("slower diagonal")
		else:
			for i in 100:
				g.tick(DT,DT)
				if g.rally or g.phase!=g.PLAY: break
			check(g.rally==1 and w.struck and a.covers(g.start),"normal speed should reach diagonal")
	a.push_strength=previous

func front_pickup(side:int,code:int,practice:bool):
	g.split_only=true
	tap(KEY_1+side)
	a=g.players[0]
	if practice:
		tap(code)
		check(not g.on_route() and g.slot<0,"net drill started from stroke")
	else:
		g.split_only=false
		g.assist=false
		g.ball=Receive.net_feed(-1 if side==0 else 1)
		g.plan(F.NET)
		Receive.read_ball(g)
	tap(KEY_A if side==0 else KEY_D)
	var route=a.footwork
	for i in 3: g.tick(F.DT,F.DT)
	tap(code)
	var tag:=" side %d code %d practice %s"%[side,code,practice]
	check(g.on_route() and a.footwork==route and g.slot==g.SLOTS.find(code),"net selection"+tag)
	var prepared:=false
	var extended:=false
	for i in 220:
		g.tick(F.DT,F.DT)
		if g.rally or g.phase!=g.PLAY: break
		if route.closing and a.prep>.75: prepared=true
		if not extended and a.stroke_time>=-.1001:
			check_extension(route.reach,tag)
			extended=true
	check(extended,"missed net reach"+tag)
	check(prepared and route.struck and g.rally==1,"net preparation"+tag)
	check(heel_point().y>.005 and a.to_global(a.sweet_spot).distance_to(g.start)<.005,"net interception"+tag)
	var landed:=false
	for i in 30:
		g.tick(F.DT,F.DT)
		if not landed and heel_point().y<.001:
			check(i<14 and bone("ShoeR").y>.12,"net heel first"+tag)
			check(knee_angle()>=130.,"net lunge underextended"+tag)
			landed=true
		if landed: check_plant(tag)
	check(landed,"net plant missing"+tag)
	check(heel_point().y<.004,"net heel landing"+tag)
	trials+=1

func net_spacing(side:int,auto:bool,dt:float):
	g.reset()
	g.assist=auto
	g.split_only=false
	g.receiver=0
	g.phase=g.PLAY
	a=g.players[0]
	a.serving=false
	a.position=Vector3(-1.65*side,0.,2.65 if side==0 else 2.60)
	a.pose(0.)
	var kind:=F.DROP if side==0 else F.SLICE
	g.ball=F.shot(Vector3(0.,2.42,-4.5),kind,-1,0.,0.,.60)
	g.plan(kind)
	if not auto and not g.close_ball: tap(KEY_W)
	tap(KEY_K)
	g.power=.5
	var tag:=" net spacing %d assist %s dt %.4f"%[side,auto,dt]
	for tick in ceili(2./dt):
		g.tick(dt,dt)
		if g.rally or g.phase!=g.PLAY: break
	check(g.rally==1 and a.to_global(a.sweet_spot).distance_to(g.start)<.005,"missed strings"+tag)
	var shoulder:Vector3=a.shape.get_bone_global_pose(a.bones.ArmR).origin
	var elbow:Vector3=a.shape.get_bone_global_pose(a.bones.WristR).origin
	var hand:Vector3=a.shape.get_bone_global_pose(a.bones.HandR).origin
	var bend:=rad_to_deg((shoulder-elbow).angle_to(hand-elbow))
	check(bend>(108. if side==0 else 127.) and bend<165.,"crowded or locked elbow %.1f"%bend+tag)
	check(elbow.y>shoulder.y-.21,"dropped elbow"+tag)
	trials+=1
	if side==0: return
	var w=a.footwork
	check(w.closing and w.net_trim>.08,"oversized last step"+tag)
	var anchor:=Vector3.ZERO
	for i in ceili(.13/dt):
		g.tick(dt,dt)
		if heel_point().y>.002: continue
		check_plant(tag)
		if bone("ShoeR").y>.111: continue
		if anchor==Vector3.ZERO: anchor=a.to_global(bone("ShoeR"))
		check(anchor.distance_to(a.to_global(bone("ShoeR")))<.004,"front shoe slipped"+tag)
	check(anchor!=Vector3.ZERO,"no supported plant"+tag)

func low_feed(x:float,z:float,lag:float,kind:=F.SLICE):
	g.reset()
	g.phase=g.PLAY
	g.receiver=0
	g.assist=false
	a=g.players[0]
	a.position=Vector3(-x,0.,z)
	a.serving=false
	a.pose(0.)
	g.ball=F.shot(Vector3(0.,2.42,-4.5),kind,-1,0.,0.,.6)
	g.plan(kind)
	for i in roundi(lag/F.DT): g.tick(F.DT,F.DT)

func grounded_chase():
	# A short block and a distant miss both start from the current guard.
	for close in [true,false]:
		low_feed(.45 if close else 2.4,5.8,.29,F.SMASH if close else F.SLICE)
		var previous:=bone("Hip")
		var shoulder:=bone("Thorax")
		tap(KEY_D if close else KEY_W)
		tap(KEY_K)
		var lowest:=previous.y
		var peak:=0.
		for i in 220:
			g.tick(F.DT,F.DT)
			var hip:=bone("Hip")
			if i==0 and close:
				check(hip.distance_to(previous)<.025,"hip moved ahead of the first step")
				check(bone("Thorax").distance_to(shoulder)<.035,"chest threw forward on key-down")
			lowest=minf(lowest,hip.y)
			peak=maxf(peak,absf(hip.y-previous.y)/F.DT)
			previous=hip
			if g.rally>0 or (g.phase!=g.PLAY and not a.missed_reach): break
		check(a.dive==null and peak<3.2,"abrupt hip drop or rebound")
		if close:
			check(g.rally==1 and lowest>.60,"lost a reachable block")
		else:
			check(g.rally==0 and lowest>.68,"collapsed into a distant miss")
			check(g.phase!=g.PLAY and not a.missed_reach,"missed step did not settle")

func check_dive_feet(t:float):
	for side in ["L","R"]:
		var index:int=a.bones["Shoe"+side]
		var shoe:Transform3D=a.rig.get_bone_global_pose(index)
		var rotation:Basis=shoe.basis*a.rest[index].transposed()
		var shin:=bone("Calf"+side)-shoe.origin
		var angle:=rad_to_deg(shin.angle_to(-rotation.z))
		check(angle>=60.,"folded diving ankle "+side)
		check((shoe.origin+rotation*Vector3(0,-.095,-.218)).y>-.001,"toe under court "+side)
		if t>=0. and t<=.29:
			check(rotation.z.y>.98 and absf(angle-90.)<5.,"prone shoe angle "+side)

func check_dive_face(incoming:Vector3,hand:int):
	var grip:Transform3D=a.rig.get_bone_global_pose(a.bones.Grip)
	var face:Vector3=-hand*grip.basis.z
	var elbow:Vector3=a.shape.get_bone_global_pose(a.bones.WristR).origin
	var ray:Vector3=(a.sweet_spot-elbow).normalized()
	var source:Vector3=-incoming.normalized()
	check(a.struck_hand==hand,"wrong side of diving racket")
	check(face.dot(source)>.88 and face.dot(source.slide(ray).normalized())>.999,"dive face missed incoming lane")
	check(absf(face.dot((grip.origin-elbow).normalized()))<.001,"grip rolled apart from wrist")

func diving_saves():
	low_feed(2.4,3.4,.22)
	g.assist=true
	g.start_approach()
	check(a.dive!=null,"assisted rescue should not require E")
	low_feed(2.4,5.8,.29)
	g.assist=true
	g.start_approach()
	check(a.dive==null,"assisted mode forced an impossible dive")
	low_feed(2.4,3.4,.20)
	tap(KEY_D)
	tap(KEY_E)
	tap(KEY_K)
	for i in 150:
		g.tick(F.DT,F.DT)
		if g.rally>0 or a.dive!=null: break
	check(g.rally==1 and a.dive==null,"E overrode a reachable final stride")
	low_feed(2.4,3.4,.27)
	tap(KEY_D)
	tap(KEY_K)
	for i in 150: g.tick(F.DT,F.DT)
	check(a.dive==null and g.rally==0,"manual rescue without E")
	for shot in [KEY_K,KEY_L,KEY_J,KEY_NONE]:
		low_feed(-2.4 if shot==KEY_L else 2.4,3.4,.27)
		if shot==KEY_L: press(KEY_E)
		check(a.dive==null and not g.on_route(),"manual dive without direction")
		tap(KEY_A if shot==KEY_L else KEY_D)
		if shot==KEY_L: press(KEY_E,false)
		else:
			if shot==KEY_K:
				for i in 6: g.tick(F.DT,F.DT)
			tap(KEY_E)
		var dive=a.dive
		check(dive!=null and g.intercept.y<.88,"no low diving rescue")
		if dive==null: return
		tap(KEY_O)
		tap(KEY_I)
		tap(KEY_SPACE)
		check(g.slot<0 and not g.jump_order,"overhead or jump during a dive")
		if shot!=KEY_NONE: tap(shot)
		var incoming:Vector3=g.expected_velocity
		var landed:=false
		var dt:=DT if shot==KEY_L else F.DT
		for i in 420:
			var before:bool=dive.struck
			g.tick(dt,dt)
			if not before and dive.struck:
				check_dive_face(incoming,g.BACKHAND if shot==KEY_L else g.FOREHAND)
				check(a.to_global(a.sweet_spot).distance_to(g.start)<.008,"dive missed the strings")
				check(a.struck_kind==(F.BLOCK if shot==KEY_K else F.DRIVE),"illegal diving return")
			if dive.age<dive.opening: check(a.position==dive.origin,"slid before pushing off")
			if dive.age>dive.opening and dive.age<=dive.impact+.83:
				check_dive_feet(dive.age-dive.impact)
			if dive.age>dive.impact+.20 and dive.age<dive.impact+.29:
				landed=true
				check(bone("Hip").y<.23 and bone("Head").y<.38,"body did not land")
				check(g.needs_support(0) and not g.in_reach(0,a.position+Vector3.UP,0.),"prone second hit")
			if a.dive==null: break
			check(bone("WristR").y>.035 and bone("Grip").y>.035,"arm below court")
		check(landed and a.dive==null and bone("Hip").y>.7,"failed to stand up")
		check(dive.struck==(shot in [KEY_K,KEY_L]),"E needs a separate K/L stroke")
	low_feed(2.4,4.,.22)
	var height:float=a.height_m
	a.height_m=1.60
	a.wingspan_m=1.50
	a.leg_m=.80
	a.fit_model()
	tap(KEY_D)
	tap(KEY_E)
	tap(KEY_K)
	var short_dive=a.dive
	check(short_dive!=null,"short reach suppressed a manual attempt")
	if short_dive!=null:
		check(short_dive.extension<1.35,"ignored shorter limbs")
		for i in 420: g.tick(F.DT,F.DT)
		check(not short_dive.struck and g.rally==0 and a.dive==null,"short dive returned or failed to recover")
	a.height_m=height
	a.wingspan_m=1.84
	a.leg_m=.95
	a.fit_model()
	low_feed(2.4,4.,.22)
	tap(KEY_D)
	tap(KEY_E)
	tap(KEY_K)
	var tall_dive=a.dive
	for i in 150:
		g.tick(F.DT,F.DT)
		if g.rally>0: break
	check(tall_dive!=null and tall_dive.struck,"taller player lost reachable dive")
	low_feed(2.4,5.8,.29)
	tap(KEY_D)
	tap(KEY_K)
	check(a.dive==null and g.on_route(),"unbounded dive")
	var first_step:=false
	var origin:Vector3=a.position
	var previous:Vector3=a.to_global(bone("Hip"))
	for i in 150:
		g.tick(F.DT,F.DT)
		var hip:Vector3=a.to_global(bone("Hip"))
		if a.Footwork.flat(a.to_global(bone("ShoeR"))-origin).length()>.46: first_step=true
		if not first_step: check(a.Footwork.flat(hip-origin).length()<.35,"trunk led a distant reach")
		check(hip.distance_to(previous)<.065,"hips snapped during a missed pickup")
		previous=hip
	check(first_step and g.rally==0,"missed step reached an impossible ball")
	low_feed(2.4,3.4,.22,F.CLEAR)
	tap(KEY_D)
	tap(KEY_E)
	check(a.dive==null,"dove at a high clear")
	low_feed(2.4,3.4,.22)
	tap(KEY_A)
	tap(KEY_E)
	check(a.dive==null and g.wrong_step!=null,"wrong key granted a dive")
	# Feed from the rear court so a real read, push and airborne
	# rescue still fit before the smash hits the floor.
	g.start_multi(6)
	g.multi.bag.assign([1])
	g.multi.choose_feed()
	a.position=Vector3(-1.6,0.,3.45)
	g.ball.p=g.multi.source+Vector3.FORWARD*1.25
	g.fire(1,F.SMASH,1,.6)
	Receive.read_ball(g)
	tap(KEY_RIGHT)
	tap(KEY_L)
	tap(KEY_E)
	var rescue=a.dive
	check(rescue!=null,"four-line smash did not trigger a dive")
	if rescue!=null:
		for i in 410:
			g.tick(F.DT,F.DT)
			if a.dive==null: break
			check(g.multi.feeds==1,"new feed during recovery")
		check(rescue.struck and a.struck_kind==F.DRIVE and a.dive==null,"practice dive failed")
	# Request E after the lateral push has raised the heel. The planted
	# forefoot can still drive a save without a second opening step.
	for lane in [0,1]:
		g.start_multi(g.MultiBall.DEFEND)
		g.multi.bag.assign([lane])
		g.multi.choose_feed()
		a.position=Vector3(1.6 if lane==0 else -1.6,0.,3.45)
		a.pose(0.)
		g.ball.p=g.multi.source+Vector3.FORWARD*1.25
		g.fire(1,F.SMASH,1,.6)
		Receive.read_ball(g)
		tap(KEY_A if lane==0 else KEY_D)
		tap(KEY_K)
		for i in 36: g.tick(F.DT,F.DT)
		check(a.dive==null and a.footwork.defense,"E test lost its lateral push")
		tap(KEY_E)
		for i in 100:
			g.tick(F.DT,F.DT)
			if a.dive!=null: break
		var lateral=a.dive
		check(lateral!=null and lateral.opening==0.,"no diving transition during a smash return")
		if lateral==null: continue
		var incoming:Vector3=g.expected_velocity
		for i in 120:
			g.tick(F.DT,F.DT)
			if lateral.struck: break
		check(lateral.struck and a.to_global(a.sweet_spot).distance_to(g.start)<.006,"smash rescue missed the strings")
		check_dive_face(incoming,g.BACKHAND if lane==0 else g.FOREHAND)
	g.multi=null
	g.split_only=false
	g.reset()

func running_save(lane:int,practice:bool,lag:float,dt:float,expect_dive:bool,reachable:=true,request:=true,start_z:=5.):
	var tag:=" lane %d practice %s lag %.3f z %.1f"%[lane,practice,lag,start_z]
	g.assist=false
	g.start_multi(g.MultiBall.FOUR)
	g.multi.bag.assign([lane])
	g.multi.choose_feed()
	a=g.players[0]
	a.position=Vector3(0.,0.,start_z)
	a.pose(0.)
	g.multi.delay=F.DT
	g.tick(F.DT,F.DT)
	if not practice:
		# Replay the same incoming flight with the ordinary rally planner.
		g.multi=null
		g.split_only=false
		g.plan(F.NET)
	var start:Vector3=a.position
	for i in roundi(lag/dt): g.tick(dt,dt)
	check(a.position==start and a.dive==null,"automatic manual start"+tag)
	tap(KEY_W)
	tap(KEY_K if practice else KEY_L)
	check(g.on_route() and a.dive==null,"skipped approach"+tag)
	var rescue=null
	var previous:Dictionary={}
	var hit:=false
	for i in ceili(1.8/dt):
		if request and i==roundi(.125/dt): tap(KEY_E)
		var before:Vector3=a.position
		g.tick(dt,dt)
		if a.dive!=null and rescue==null:
			rescue=a.dive
			check(rescue.opening==0. and rescue.support in ["L","R"],"replayed split"+tag)
			check(rescue.plants[rescue.support].origin.y<.119,"push without support"+tag)
			check(rescue.origin.distance_to(start)>.3 and rescue.origin.distance_to(before)<.001,"takeoff snap"+tag)
			check(rescue.entry.dot(rescue.axis)>3. and before.distance_to(a.position)>dt*3.,"lost running speed"+tag)
			check(rescue.impact-rescue.opening<=rescue.drive.duration,"exceeded airtime"+tag)
			var dv:float=rescue.drive.delta_speed*rescue.push_time/rescue.drive.push_time
			check(rescue.launch.distance_to(rescue.entry)<=dv+.001,"exceeded impulse"+tag)
			var push:Vector3=.5*(rescue.entry+rescue.launch)*rescue.push_time
			var coast:Vector3=rescue.launch*(rescue.impact-rescue.push_time)
			check((push+coast).distance_to(rescue.offset)<.0001,"impulse integration"+tag)
		if not hit and g.receiver==1 and g.rally==2:
			hit=true
			check(a.to_global(a.sweet_spot).distance_to(g.start)<.006,"off strings"+tag)
			if rescue!=null and start_z>5.:
				var distance:float=a.Footwork.flat(g.start-rescue.origin).length()
				check(distance>2.1*a.height_m,"old height ceiling"+tag)
				check((a.position-rescue.origin).distance_to(rescue.offset)<.001,"slide before contact"+tag)
				check(rescue.struck and not rescue.can_hit(a,g.start),"repeated contact"+tag)
		if rescue==null and (hit or g.phase!=g.PLAY): break
		if rescue!=null and a.dive==null: break
		# A successful control shot can be returned live by the coach.
		# Only a missed attempt should hold the next fresh feed.
		if rescue!=null and practice and not hit: check(g.multi.feeds==1,"new feed during missed dive"+tag)
		if rescue!=null and rescue.age>.06 and rescue.age<rescue.impact+.29:
			check_dive_feet(rescue.age-rescue.impact)
		for name in ["Hip","ShoeL","ShoeR","ArmR","Grip"]:
			var q:Quaternion=a.rig.get_bone_global_pose(a.bones[name]).basis.get_rotation_quaternion()
			if rescue!=null and previous.has(name) and rescue.age<rescue.impact+.15:
				check(q.angle_to(previous[name])<deg_to_rad(15.)*dt/F.DT,"rotation spike "+name+tag)
			previous[name]=q
	check((rescue!=null)==expect_dive,"ground/dive decision"+tag)
	check(hit==reachable and a.dive==null,"unexpected return or recovery"+tag)
	if rescue!=null and reachable:
		check(rescue.struck and a.struck_kind==(F.BLOCK if practice else F.DRIVE),"wrong diving return"+tag)
	elif rescue!=null:
		check(not rescue.struck and rescue.target.distance_to(g.intercept)>.055,"miss snapped to shuttle"+tag)
	g.multi=null
	g.split_only=false
	g.reset()
	trials+=1

func profile_dives():
	var radii:=[]
	for id in 4:
		g.practice_profiles(g.Tour.hero(id))
		for y in [.22,.52,.88]:
			g.reset()
			a=g.players[0]
			a.serving=false
			a.pose(0.)
			var drive=a.Dive.Drive.new(a,"",g.run_speed(0))
			if y==.52: radii.append(drive.extension(y))
			var goal:Vector3=a.position+Vector3(0,y,-2.83)
			var save=a.Dive.new(a,goal,.35,.06,"",drive)
			save.face_incoming(Vector3(-3.,-5.,6.),g.FOREHAND)
			a.dive=save
			save.advance(a,save.impact)
			a.pose(0.)
			check(save.can_hit(a,goal),"missed profile dive")
			var shoulder:Vector3=a.shape.get_bone_global_pose(a.bones.ArmR).origin
			var elbow:Vector3=a.shape.get_bone_global_pose(a.bones.WristR).origin
			var grip:Vector3=bone("Grip")
			var angle:=rad_to_deg((shoulder-elbow).angle_to(grip-elbow))
			check(angle>150. and angle<165.,"diving elbow locked")
			check(absf(shoulder.distance_to(elbow)-drive.upper)<.001,"upper arm stretched")
			check(absf(elbow.distance_to(grip)-drive.fore)<.001,"forearm stretched")
			var face:Vector3=-a.grip_socket.transform.basis.z
			var frame=g.Replay.Pose.new(a)
			a.reset_motion()
			check(a.rig.get_bone_pose_position(a.bones.HandR).is_equal_approx(a.rig.get_bone_rest(a.bones.HandR).origin),"dive wrist persisted")
			a.pose(0.)
			var restored=g.Replay.Pose.new(a)
			frame.apply(a,frame,0.)
			var tip:Vector3=a.to_global(a.grip_socket.transform*(Vector3.UP*a.Stroke.LENGTH))
			check(tip.distance_to(goal)<.001,"dive replay off strings")
			check(face.dot(-a.grip_socket.transform.basis.z)>.999,"dive replay changed racket face")
			restored.apply(a,restored,0.)
	check(radii[1]>radii[3] and radii[3]>radii[0] and radii[0]>radii[2],"profile reach order")

func standing_blocks():
	for key in [KEY_K,KEY_L]:
		for side in [-1,1]:
			feed(F.SMASH,.6*side,3.5)
			var start:Vector3=a.position
			check(not a.covers(g.landing),"expected a deep smash outside the circle")
			tap(key)
			check(g.aiming() and not g.on_route(),"K/L ignored a reachable crossing")
			var planned:Vector3=g.intercept
			g.update_aim_preview(1.)
			var preview:Vector3=g.aim_velocity
			for j in 180:
				g.tick(F.DT,F.DT)
				if g.rally or g.phase==g.OVER: break
			check(g.rally==1 and a.position==start,"standing block missed or started a run")
			if not g.rally: continue
			check(a.struck_kind==F.BLOCK and a.struck_hand==side,"wrong defensive stroke or side")
			check(g.start==planned and g.start.z<start.z and preview.distance_to(g.ball.v)<.01,"block prediction changed")
			check(a.to_global(a.sweet_spot).distance_to(g.start)<.005,"block off strings")
			var depth:=landing_depth(g.ball)
			check(depth>.15 and depth<3.5,"tapped defense did not cross short")
		feed(F.SMASH,2.3,3.5)
		tap(key)
		check(not g.aiming(),"stretch beyond racket length")
		feed(F.SMASH,1.45,4.5)
		tap(key)
		check(not g.aiming(),"low pass inside the horizontal radius exceeded 3D reach")
		# The diagonal crosses the body after the optimal contact. Its
		# landing is to the right but the racket should be on the left.
		for z in [3.5,4.8]:
			feed(F.SMASH,0.,z,0,false,false,false)
			a.position.x=tan(.17)*(4.5+z+.35)
			g.ball=F.new(g.ball.p,g.ball.v.rotated(Vector3.UP,.17))
			g.plan(F.SMASH)
			Receive.read_ball(g)
			check(g.landing.x>a.position.x,"bad diagonal setup")
			tap(key)
			for j in 180:
				g.tick(F.DT,F.DT)
				if g.rally or g.phase==g.OVER: break
			check(g.rally==1 and a.struck_hand==g.BACKHAND and g.start.x<a.position.x,"used landing side on diagonal")
		feed(F.SMASH,.6,3.5)
		for j in 68: g.tick(F.DT,F.DT)
		tap(key)
		check(not g.aiming(),"returned a smash after it passed")

func run():
	g=load("res://main.tscn").instantiate()
	g.settings.file_path=""
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	grounded_chase()
	standing_blocks()
	for dt in [DT,F.DT]:
		for auto in [false,true]:
			for side in [-1,0,1]: net_spacing(side,auto,dt)
	diving_saves()
	for lane in [0,1]:
		# Start early enough to finish on foot, then repeat with a late dive.
		running_save(lane,true,.285,F.DT,false)
		running_save(lane,true,.400,F.DT,true)
		running_save(lane,true,.350,F.DT,true,true,true,5.60)
		running_save(lane,false,.350,F.DT,true,true,true,5.60)
		running_save(lane,true,.435,F.DT,true)
		running_save(lane,false,.435,DT,true)
		running_save(lane,true,.400,F.DT,false,false,false)
		running_save(lane,true,.550,DT,true,false)
		running_save(lane,false,.550,F.DT,true,false)
	for x in [-2.3,2.3]:
		take(F.DRIVE,x,3.5)
		take(F.SMASH,x,3.5,KEY_K,0,false,F.DT)
		take(F.DRIVE,signf(x)*1.8,1.4,KEY_L)
		take(F.SMASH,x,5.8,KEY_K)
	take(F.DRIVE,-2.,3.6,KEY_J,1)
	# Too close to the net to read this smash in front. The low shuttle
	# will pass through the circle, but must not cause a backwards swing.
	for side in [-1,1]:
		feed(F.SMASH,side*.55,1.,1)
		for frame in 180:
			g.tick(DT,DT)
			if g.phase==g.OVER or g.rally: break
			check(not a.approaching or a.target.z<=0.,"pulled the racket behind the hip")
		check(g.phase==g.OVER and g.rally==0 and g.winner==0,"blocked a smash after it passed")
	take(F.DRIVE,2.2,3.5,KEY_J,0,true)
	feed(F.DRIVE,-2.,3.5,0,false,true)
	check(not a.footwork.defense and not g.on_route() and not g.charging,"preselection started feet")
	for kind in [F.DRIVE,F.SMASH]:
		for code in g.SLOTS:
			feed(kind,2.3,3.5)
			var start:Vector3=a.position
			tap(code)
			for i in 20: g.tick(DT,DT)
			check(not g.on_route() and not a.footwork.defense and a.position==start,"stroke alone started feet")
			if code==KEY_SPACE: check(g.slot<0 and g.locked_hand==0,"Space selected a defensive stroke")
	feed(F.DRIVE,-2.,3.5)
	tap(KEY_A)
	tap(KEY_K)
	tap(KEY_BACKSPACE)
	check(not g.one_step_return(0) and not a.footwork.defense,"cancel before push")
	feed(F.DRIVE,2.3,3.5)
	tap(KEY_RIGHT)
	var route=a.footwork
	tap(KEY_J)
	check(g.on_route() and a.footwork==route and route.defense,"manual route replaced")
	feed(F.SMASH,1.8,3.5)
	for i in 30: g.tick(DT,DT)
	tap(KEY_D)
	tap(KEY_J)
	late_attempt("late smash")
	# At the front, the same lateral gap as in midcourt is too far:
	# once the split ends the fast drive is already passing behind us.
	feed(F.DRIVE,2.3,.8)
	for i in 5: g.tick(DT,DT)
	tap(KEY_D)
	tap(KEY_L)
	late_attempt("late net-side drive")
	feed(F.DRIVE,0.,3.5)
	tap(KEY_K)
	check(not g.on_route(),"body block needs no push")
	feed(F.DRIVE,2.3,3.5,0,true)
	var free=a.footwork
	for i in 62: g.tick(DT,DT)
	check(free.defense and g.rally==0 and heel_point().y<.003,"unselected shot or hanging foot")
	feed(F.DRIVE,3.12,3.5)
	var original_ratio:float=a.step_ratio
	a.step_ratio=.50
	tap(KEY_J)
	check(not g.on_route(),"beyond stride")
	a.step_ratio=original_ratio
	for kind in [F.DROP,F.CLEAR]:
		feed(kind,-2.2,3.5)
		tap(KEY_J)
		check(not g.on_route(),"ordinary feed")
	simultaneous_start()
	manual_smash_keys()
	compare_speed()
	for practice in [false,true]:
		for side in 2:
			for code in [KEY_J,KEY_K,KEY_L]: front_pickup(side,code,practice)
		for number in range(5,9):
			for code in [KEY_J,KEY_K,KEY_L]: diagonal(number,code,practice)
	g.split_only=true
	for number in range(5,9):
		for code in g.SLOTS: drill(number,code,code in [KEY_SPACE,KEY_L,KEY_K])
	for dt in [DT,F.DT]:
		drive_arm(dt,false)
		drive_arm(dt,true)
	for slow in [false,true]:
		charge(5,KEY_L,12,slow)
		charge(6,KEY_SPACE,18,slow)
		charge(7,KEY_K,24,slow)
		charge(8,KEY_L,6,slow)
	charge(5,KEY_L,80,true)
	charge(1,KEY_SPACE,12,false)
	charge(3,KEY_J,18,false)
	charge(4,KEY_SPACE,24,false)
	tap(KEY_8)
	tap(KEY_D)
	press(KEY_K)
	for i in 80:
		if g.rally: break
		g.tick(DT,DT)
	check(g.rally==1 and not g.charging and absf(g.last_power-.266667/g.CHARGE_SECONDS)<.015,"charge until impact")
	press(KEY_K,false)
	g.multi=null
	g.split_only=false
	profile_dives()
	print("Defense tests failed: ",errors," trials ",trials)
	quit(mini(1,errors))
