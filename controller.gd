extends RefCounted

# Translate only inside the game. Never inject events into the OS or
# Input singleton, which would generate a second press on the next tick.
const BUTTONS:={
	JOY_BUTTON_B:KEY_J, JOY_BUTTON_Y:KEY_I,
	JOY_BUTTON_A:KEY_O, JOY_BUTTON_X:KEY_K,
	JOY_BUTTON_RIGHT_STICK:KEY_C,
	JOY_BUTTON_DPAD_UP:KEY_M, JOY_BUTTON_DPAD_DOWN:KEY_B, JOY_BUTTON_DPAD_LEFT:KEY_U,
	JOY_BUTTON_START:KEY_ESCAPE, JOY_BUTTON_BACK:KEY_G,
	JOY_BUTTON_RIGHT_SHOULDER:KEY_SPACE, JOY_BUTTON_LEFT_SHOULDER:KEY_SHIFT
}
const MENU_BUTTONS:={
	JOY_BUTTON_A:KEY_ENTER, JOY_BUTTON_B:KEY_BACKSPACE,
	JOY_BUTTON_X:KEY_TAB, JOY_BUTTON_Y:KEY_E,
	JOY_BUTTON_RIGHT_SHOULDER:0, JOY_BUTTON_RIGHT_STICK:0
}
const PAUSE_BUTTONS:={JOY_BUTTON_A:KEY_ESCAPE,JOY_BUTTON_B:KEY_ESCAPE,JOY_BUTTON_BACK:KEY_H}
const REPLAY_BUTTONS:={
	JOY_BUTTON_A:KEY_ENTER, JOY_BUTTON_B:KEY_ESCAPE, JOY_BUTTON_X:KEY_R,
	JOY_BUTTON_DPAD_RIGHT:KEY_RIGHT
}
const RESULT_BUTTONS:={JOY_BUTTON_A:KEY_SPACE,JOY_BUTTON_X:KEY_R}
const DRILL_BUTTONS:={JOY_BUTTON_DPAD_RIGHT:KEY_PAGEDOWN}
const TUTORIAL_BUTTONS:={JOY_BUTTON_BACK:KEY_R}
const TUTORIAL_NEXT:={JOY_BUTTON_BACK:KEY_R,JOY_BUTTON_A:KEY_ENTER}
const DEAD_ZONE:=.18
const PUSH:=.45
const RELEASE:=.24
var left:=Vector2.ZERO
var menu_push:=false
var button_keys:={}
var device:=-1
var held:={}
var stick:=Vector2.ZERO
var in_use:=false

func reset():
	device=-1
	left=Vector2.ZERO
	menu_push=false
	button_keys.clear()
	held.clear()
	stick=Vector2.ZERO

func bindings(g)->Dictionary:
	if g.settings.opened: return MENU_BUTTONS
	if g.menu and g.menu.visible:
		if g.menu.page!=g.menu.TUTORIAL: return MENU_BUTTONS
		var guide=g.menu.guide
		return TUTORIAL_NEXT if guide.state in [guide.RESULT,guide.DONE] else TUTORIAL_BUTTONS
	if g.pause: return PAUSE_BUTTONS
	if g.replay.active: return REPLAY_BUTTONS
	if g.multi and g.multi.mode==g.MultiBall.MENU: return MENU_BUTTONS
	if g.split_only: return DRILL_BUTTONS
	if g.phase==g.OVER: return RESULT_BUTTONS
	return {}

func translate(event:InputEvent,g)->Array[InputEventKey]:
	var events:Array[InputEventKey]=[]
	if device!=-1 and device!=event.device: return events
	var context:=bindings(g)
	if event is InputEventJoypadButton:
		var id:int=event.button_index
		if event.pressed:
			if button_keys.has(id): return events
			var key:int=context.get(id,BUTTONS.get(id,0))
			if key==0: return events
			if id==JOY_BUTTON_DPAD_RIGHT and held.has(KEY_SHIFT):
				key=KEY_LEFT if key==KEY_RIGHT else KEY_PAGEUP
			button_keys[id]=key
		# A menu can disappear on key-down. Release the original binding.
		change(events,button_keys.get(id,0),event.pressed)
		if not event.pressed: button_keys.erase(id)
	elif event is InputEventJoypadMotion:
		match event.axis:
			JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y:
				if event.axis==JOY_AXIS_LEFT_X: left.x=event.axis_value
				else: left.y=event.axis_value
				move(events,is_same(context,MENU_BUTTONS))
			JOY_AXIS_RIGHT_X,JOY_AXIS_RIGHT_Y:
				if event.axis==JOY_AXIS_RIGHT_X: stick.x=event.axis_value
				else: stick.y=event.axis_value
				if stick.length()>DEAD_ZONE: device=event.device
			JOY_AXIS_TRIGGER_LEFT,JOY_AXIS_TRIGGER_RIGHT:
				var key:=KEY_Q if event.axis==JOY_AXIS_TRIGGER_LEFT else KEY_L
				change(events,key,event.axis_value>(.30 if held.has(key) else .55))
	if not events.is_empty(): device=event.device
	return events

func move(events:Array[InputEventKey],navigation:bool):
	# Release first so a direct reversal never holds two opposite keys.
	for key in [KEY_A,KEY_D,KEY_W,KEY_S]:
		if not held.has(key): continue
		var component:float=left.x if key in [KEY_A,KEY_D] else left.y
		if key in [KEY_A,KEY_W]: component=-component
		if component<=RELEASE: change(events,key,false)
	if maxf(absf(left.x),absf(left.y))<=RELEASE:
		menu_push=false
		return
	if menu_push: return
	if navigation:
		# One tilt selects one item, including when both axes move.
		if maxf(absf(left.x),absf(left.y))<PUSH: return
		menu_push=true
		if absf(left.y)>=absf(left.x): change(events,KEY_S if left.y>0. else KEY_W,true)
		else: change(events,KEY_D if left.x>0. else KEY_A,true)
		return
	if absf(left.x)>=PUSH: change(events,KEY_D if left.x>0. else KEY_A,true)
	if absf(left.y)>=PUSH: change(events,KEY_S if left.y>0. else KEY_W,true)

func change(events:Array[InputEventKey],key:int,down:bool):
	if key==0 or held.has(key)==down: return
	if down: held[key]=true
	else: held.erase(key)
	var press:=InputEventKey.new()
	press.keycode=key
	press.pressed=down
	press.shift_pressed=held.has(KEY_SHIFT) and key in [KEY_SHIFT,KEY_J,KEY_K,KEY_L,KEY_A,KEY_D,KEY_W,KEY_S]
	if key==KEY_SHIFT: press.location=KEY_LOCATION_LEFT
	events.append(press)

func camera_motion(dt:float)->Vector2:
	var radius:=stick.length()
	if radius<=DEAD_ZONE: return Vector2.ZERO
	var strength:=(minf(1.,radius)-DEAD_ZONE)/(1.-DEAD_ZONE)
	return stick.normalized()*strength*strength*360.*dt
