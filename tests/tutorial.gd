extends SceneTree

const DT:=1./240.
var g
var t
var a
var errors:=0
var passes:=0

func _initialize(): call_deferred("run")

func check(ok:bool,note:String):
	if not ok:
		push_error("%d/%d "%[t.chapter,t.part]+note)
		errors+=1

func tap(k:int,ticks:=0,shift:=false):
	var e:=InputEventKey.new()
	e.keycode=k
	e.shift_pressed=shift
	e.pressed=true
	g._input(e)
	for i in ticks: advance()
	e.pressed=false
	g._input(e)

func advance():
	g.menu._physics_process(DT)
	check(not t.prompt(g).is_empty(),"missing prompt")

func until_wait():
	for i in 1900:
		advance()
		if t.frozen or t.state in [t.RESULT,t.DONE]: return
	check(false,"no prompt or result")

func verify_pass():
	until_wait()
	check(t.success and t.state==t.RESULT,"failed "+t.message)
	if t.chapter==t.MOVE:
		check(g.foot_phase==g.FootPhase.PLANTED and a.position.distance_to(g.destination)<.10 and a.position.distance_to(t.origin)>.7,"feet not at target")
	else:
		check(g.rally==2 and g.receiver==1 and g.ball.p.z<0. and not g.ball.hit_net,"no real return")
		if t.chapter==t.RETURN: check(a.position.distance_to(a.recovery.target)<.10,"unfinished recovery")
		if t.chapter==t.DIVE: check(a.struck_kind==g.F.BLOCK,"wrong dive shot")
		if t.chapter in [t.JUMP,t.REAR]: check(g.last_jump,"no jump")
		if t.expected_kind>=0: check(a.struck_kind==t.expected_kind,"wrong shot")
	if t.success: passes+=1
	for i in 720:
		advance()
		if t.state!=t.RESULT: break
	check(t.state in [t.SERVING,t.DONE],"no automatic progression")

func run():
	g=load("res://tour.tscn").instantiate()
	root.add_child(g)
	a=g.players[0]
	t=g.menu.guide
	g.menu.transition(g.menu.HOME,2)
	g.assist=true
	g.guide=false
	tap(KEY_ENTER)
	tap(KEY_ENTER)
	check(g.menu.page==g.menu.TUTORIAL and not g.assist and g.guide,"manual tutorial")
	until_wait()
	tap(KEY_ENTER)
	check(t.frozen and t.chapter==0 and t.part==0,"skip without arrival")
	tap(KEY_RIGHT)
	until_wait()
	check(t.state==t.RESULT and not t.success,"wrong direction counted")
	for i in 510: advance()
	check(t.state==t.SERVING and t.part==0,"retry after miss")
	for c in t.NAMES.size():
		for j in t.COUNTS[c]:
			check(t.chapter==c and t.part==j,"unexpected lesson")
			until_wait()
			check(t.frozen and g.receiver==0 and g.phase==g.PLAY,"no live feed")
			match c:
				t.MOVE:
					check(t.prompt(g)[0]==["A 或 W","D 或 W","A 或 S","D 或 S"][j],"missing diagonal choices")
					tap([KEY_LEFT,KEY_W,KEY_A,KEY_DOWN][j])
					check(not t.success and g.on_route(),"key alone passed")
				t.ADJUST:
					tap(KEY_A)
					until_wait()
					check(t.adjusted and a.position.x<t.origin.x-.18,"no adjustment")
					tap(KEY_J,72)
				t.SHOTS:
					tap([KEY_J,KEY_K,KEY_I,KEY_L,KEY_O][j],15 if j==3 else 72)
				t.AIM:
					var stroke:int=[KEY_K,KEY_J,KEY_I][j]
					var sign_x:int=-1 if j==1 else 1
					check(t.combo_stage(g)==t.Combo.START,"missing launch prompt")
					tap(stroke,0,j==1)
					check(g.slot<0,"selected before starting")
					tap([KEY_W,KEY_D,KEY_S][j])
					tap(stroke,0,j==1)
					check(g.slot<0 and t.combo_stage(g)==t.Combo.MOVE,"skipped movement")
					until_wait()
					check(g.on_route() and a.position.distance_to(t.origin)>=.65,"no real stride")
					check(t.prompt(g)[0]==["K","Shift+J","I"][j] and not t.needs_aim(g),"aim before shot")
					tap(KEY_A)
					check(g.aim==0.,"aimed before selection")
					if j==1:
						tap(KEY_J)
						check(g.slot<0,"flat clear accepted as high clear")
					if j==2:
						tap(KEY_I)
						until_wait()
						check(t.frozen and t.prompt(g)[0]=="I","weak smash did not offer another charge")
					tap(stroke,72,j==1)
					check(t.needs_aim(g) and t.prompt(g)[0]==("A 或 ←" if j==1 else "D 或 →"),"no steering cue on selection")
					until_wait()
					t.update_view(g,.1)
					check(t.frozen and g.aim==0. and g.aim_path.size()>1,"wait for aim")
					tap([KEY_RIGHT,KEY_A,KEY_D][j])
					check(g.aim*sign_x>0. and not t.needs_aim(g),"aim not changed")
				t.DEFEND:
					tap(KEY_D)
					until_wait()
					check(t.prompt(g)[0]=="K","no defense prompt")
					tap(KEY_K)
				t.RETURN:
					tap(KEY_W)
					until_wait()
					tap(KEY_J,72)
					until_wait()
					check(t.state==t.OUTGOING and not g.return_requested,"no return decision")
					tap(KEY_S)
				t.JUMP:
					tap(KEY_I,72)
					until_wait()
					tap(KEY_SPACE)
				t.REAR:
					tap([KEY_D,KEY_S,KEY_A][j],24)
					until_wait()
					check(t.prompt(g)[0]=="I","missing shot step")
					tap(KEY_I,72)
					until_wait()
					check(t.prompt(g)[0]=="空格" and not g.jump_order,"missing takeoff step")
					tap(KEY_SPACE)
				t.DIVE:
					tap(KEY_W)
					tap(KEY_E)
					until_wait()
					tap(KEY_J)
					check(g.slot<0 and t.hint!="","illegal dive shot")
					tap(KEY_K)
			verify_pass()
	check(t.state==t.DONE and t.seen.size()==9 and passes==20,"incomplete tutorial")
	tap(KEY_ENTER)
	check(g.menu.page==g.menu.PRACTICE and g.menu.focus==g.menu.Drill.GUIDE and g.assist and not g.guide and g.settings.visible,"menu restoration")
	tap(KEY_ENTER)
	for j in 4:
		t.start(g,t.MOVE,j)
		until_wait()
		tap([KEY_W,KEY_D,KEY_S,KEY_D][j])
		until_wait()
		check(t.success and a.position.distance_to(g.destination)<.10,"alternative diagonal key failed")
	t.start(g,t.AIM)
	until_wait()
	tap(KEY_A)
	until_wait()
	tap(KEY_K)
	check(t.needs_aim(g),"tap did not show steering prompt")
	until_wait()
	t.update_view(g,.1)
	check(t.frozen and g.aim_path.size()>1,"paused without aim preview")
	tap(KEY_D)
	until_wait()
	check(t.success,"D did not complete the guided return")
	t.start(g,t.SHOTS)
	until_wait()
	tap(KEY_I,72)
	until_wait()
	check(t.state==t.RESULT and not t.success,"incorrect stroke passed")
	tap(KEY_R)
	check(t.state==t.SERVING and t.part==0,"retry")
	t.start(g,t.SHOTS,1)
	until_wait()
	tap(KEY_K)
	until_wait()
	check(t.state==t.RESULT and not t.success and g.ball.hit_net,"net fault passed")
	t.start(g,t.REAR)
	until_wait()
	tap(KEY_I)
	tap(KEY_SPACE)
	check(g.slot<0 and t.prompt(g)[0]=="D","skipped direction")
	tap(KEY_D,240)
	tap(KEY_SPACE)
	tap(KEY_I,240)
	check(t.frozen and not g.jump_order and t.prompt(g)[0]=="空格","premature jump")
	tap(KEY_SPACE)
	check(g.jump_order,"missing ordered takeoff")
	tap(KEY_G)
	check(g.menu.page==g.menu.TUTORIAL and g.menu.visible,"obsolete multiball shortcut")
	tap(KEY_ESCAPE)
	check(g.menu.page==g.menu.PRACTICE and g.menu.visible,"escape to practice")
	tap(KEY_DOWN)
	tap(KEY_ENTER)
	check(not g.menu.visible and g.multi!=null and g.assist and g.settings.visible,"practice handoff")
	print("Tutorial tests failed: ",errors,"  completed tasks: ",passes)
	quit(errors)
