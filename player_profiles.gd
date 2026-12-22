extends RefCounted
## Per-player edits are independent of the roster frozen into a tournament.
const Tour=preload("res://tour.gd")
const MINIMUM:=[155,45,145,74,30,3.,30,30,30]
const MAXIMUM:=[205,110,225,117,100,6.5,100,100,100]
const UNITS:=[" cm"," kg"," cm"," cm",""," m/s","","",""]
const HINTS:=[
	"影响头顶击球高度、步幅和覆盖范围",
	"体重越大，制动和变向的负担越大",
	"双臂平举时指尖间距，影响接球范围",
	"髋关节到地面的距离，影响步幅",
	"影响蓄力上限、蹬地和重心恢复",
	"影响最快移动速度和步频上限",
	"体力上限越高，连续进攻越持久",
	"影响来球反应时间和重心恢复",
	"技术越高，点按调角和选位越精细"]
var path:="" if DisplayServer.get_name()=="headless" else "user://aero-players.cfg"
var custom:Dictionary={}
var practice_id:=-1

func player(id:int)->Dictionary:
	return custom[id].duplicate() if custom.has(id) else Tour.hero(id)

static func value(p:Dictionary,i:int)->String:
	var v=p[Tour.ATTRIBUTES[i]]
	return ("%.2f"%v if i==5 else str(int(v)))+UNITS[i]

static func set_stat(p:Dictionary,i:int,value_in:float):
	var key:String=Tour.ATTRIBUTES[i]
	var v:=clampf(value_in,MINIMUM[i],MAXIMUM[i])
	if i==5: p[key]=roundf(100.*v)/100.
	else: p[key]=roundi(v)
	# Keep arm span and leg length plausible even after a height edit.
	p.wingspan=clampi(p.wingspan,p.height-10,p.height+20)
	p.leg_length=clampi(p.leg_length,roundi(.48*p.height),roundi(.57*p.height))

func load_players():
	if path.is_empty(): return
	var cfg:=ConfigFile.new()
	for file in Tour.storage_paths(path):
		if not FileAccess.file_exists(file) or cfg.load(file)!=OK: continue
		var selected=cfg.get_value("practice","id",-1)
		if selected is int and selected>=-1 and selected<Tour.HEROES.size(): practice_id=selected
		custom.clear()
		for id in Tour.HEROES.size():
			var section:="player_%d"%id
			if not cfg.has_section(section): continue
			var p:=Tour.hero(id)
			for i in Tour.ATTRIBUTES.size():
				var key:String=Tour.ATTRIBUTES[i]
				var v=cfg.get_value(section,key,p[key])
				if (v is int or v is float) and is_finite(v): set_stat(p,i,v)
			custom[id]=p
		return

func save_players()->bool:
	if path.is_empty(): return true
	var cfg:=ConfigFile.new()
	cfg.set_value("practice","id",practice_id)
	for id in custom:
		for key in Tour.ATTRIBUTES:
			cfg.set_value("player_%d"%id,key,custom[id][key])
	for file in Tour.storage_paths(path):
		if cfg.save(file)==OK: return true
	return false
