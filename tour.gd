extends RefCounted
# All ids index the same draw for the entire event. Zero is the local player.
const CHAMP:=0
const OPEN:=1
const PRACTICE:=2
const MODES:=["锦标赛","公开赛","练习赛"]
const VENUES:=["杭州 · 云汀馆","东京 · 星湾馆","巴黎 · 暮光馆"]
# Height, fingertip span and hip-to-floor length are measured in cm.
# Speed is the fresh running limit in m/s. Other abilities are point ratings.
const HEROES:=[
	["林越","均衡型",180,72,184,95,84,4.69,84,84,88,"0988fc","50f5ff"],
	["陆骁","强攻型",192,84,202,102,98,4.22,76,76,81,"ed5a29","ffd463"],
	["许飞","速度型",172,64,177,91,76,5.38,86,97,86,"00ac8e","bcff49"],
	["陈屿","耐力型",184,74,189,98,80,4.51,99,83,91,"8346ea","e3baff"]]
const ATTRIBUTES:=["height","weight","wingspan","leg_length","power","speed","stamina","agility","technique"]
const LABELS:=["身高","体重","臂展","下肢长度","力量","速度","体力","敏捷","技术"]
const NAMES:=["周奕","沈舟","安川","贺森","陈朔","魏衡","宋辰","顾岩","梁野","方卓","高远","孙恺","唐宇","叶帆","江默","易桐","于畅","罗鸣","谢朗","白修"]
const GROUPS:=[[[0,1],[2,3]],[[0,2],[1,3]],[[0,3],[1,2]]]
const FILE:="user://aero-tour-1.save"
var file_path:=FILE
var d:Dictionary={}
var rng:=RandomNumberGenerator.new()

static func game_won(a:int,b:int)->bool:
	return a==30 or (a>=21 and a-b>=2)

static func hero(id:int)->Dictionary:
	var h:Array=HEROES[id]
	var p:={"name":h[0],"style":h[1],"kit":h[11],"trim":h[12]}
	for i in ATTRIBUTES.size(): p[ATTRIBUTES[i]]=h[i+2]
	return p

# Horizontal racket coverage includes the racket, a projected half-span
# and the supported lean. Anchor the reference athlete at 1.50 m.
static func coverage(p:Dictionary)->float:
	var extra_cm:float=(p.height-180)+2*(p.wingspan-184)+(p.leg_length-95)
	return (750.+extra_cm)/500.

func new_event(mode:int,id:int,venue:int):
	rng.randomize()
	var names=NAMES.duplicate()
	names.shuffle()
	var roster=[hero(id)]
	var n:=8 if mode==CHAMP else 16
	for j in range(1,n):
		var style:=rng.randi_range(0,3)
		roster.append({"name":names.pop_back(),"style":HEROES[style][1],"type":style,"bonus":rng.randi_range(0,3),"kit":["ea3942","f27724","bf3174","d93d58"][style],"trim":"ffe695"})
	var lots=range(n)
	lots.shuffle()
	d={"mode":mode,"venue":venue,"id":id,"roster":roster,"lots":lots,"round":0,"draw":range(n),
		"results":[],"history":[],"done":false,"outcome":"","active":false}
	prepare_match()

func groups()->bool:
	return d.mode==CHAMP and d.round<3

func stage()->String:
	if groups(): return "小组赛 · 第 %d 轮"%(d.round+1)
	return {16:"十六强",8:"四分之一决赛",4:"半决赛",2:"决赛"}[d.draw.size()]

func pairs()->Array:
	var list=[]
	if groups():
		for base in [0,4]:
			for pair in GROUPS[d.round]: list.append([base+pair[0],base+pair[1]])
	else:
		for j in range(0,d.draw.size(),2): list.append([d.draw[j],d.draw[j+1]])
	return list

func rival()->int:
	for pair in pairs():
		if 0 in pair: return pair[1] if pair[0]==0 else pair[0]
	return -1

func profile(id:int)->Dictionary:
	var p:Dictionary=d.roster[id].duplicate()
	if id==0:
		# Old saves stored a coverage radius in "reach", not a wingspan.
		var defaults:=hero(d.id)
		for field in ATTRIBUTES:
			if not p.has(field): p[field]=defaults[field]
		return p
	# Each round raises the baseline. Styles redistribute the same budget.
	var tier:int=([0,1,2,3,4] if d.mode==CHAMP else [0,1,3,4])[d.round]
	var t:int=p.type
	p.level=58+9*tier+p.bonus
	p.height=174+2*tier+[3,8,-2,2][t]+p.bonus
	p.weight=roundi(72.+.72*(p.height-180))+[0,4,-3,1][t]
	p.wingspan=p.height+[3,8,4,5][t]
	p.leg_length=roundi(p.height*.528)+[0,1,1,0][t]
	p.agility=mini(99,p.level+[1,-3,6,0][t])
	p.technique=mini(99,p.level+[4,0,1,2][t])
	p.speed=3.34+.35*tier+[.10,-.06,.32,.0][t]+.026*p.bonus
	p.stamina=mini(99,p.level+[1,-3,0,6][t])
	p.power=mini(99,p.level+[1,6,-3,-1][t])
	return p

func prepare_match():
	d.games=[0,0]
	d.sets=[]
	d.score=[0,0]
	d.energy=[1.,1.]
	d.server=rng.randi_range(0,1)
	d.end=rng.randi_range(0,1)
	d.pause_kind=""
	d.active=false

func point(side:int):
	d.score[side]+=1
	d.server=side
	if game_won(d.score[side],d.score[1-side]):
		d.games[side]+=1
		d.sets.append(d.score.duplicate())
		d.pause_kind="match" if d.games[side]==2 else "game"
	elif d.score[side]==11 and d.score[1-side]<11:
		d.pause_kind="interval"

func resume_play():
	if d.pause_kind=="game":
		d.score=[0,0]
		d.end=1-d.end
	elif d.pause_kind=="interval" and d.sets.size()==2:
		d.end=1-d.end
	d.pause_kind=""

func simulate(a:int,b:int)->Array:
	var chance:float=.50+(float(profile(a).level)-profile(b).level)*.012
	var sets=[]
	var wins=[0,0]
	while wins.max()<2:
		var s=[0,0]
		while true:
			var i:=0 if rng.randf()<chance else 1
			s[i]+=1
			if game_won(s[i],s[1-i]):
				wins[i]+=1
				break
		sets.append(s)
	return sets

func record(a:int,b:int,sets:Array)->int:
	var win=[0,0]
	var diff:=0
	for s in sets:
		win[0 if s[0]>s[1] else 1]+=1
		diff+=s[0]-s[1]
	var w:=a if win[0]>win[1] else b
	d.results.append({"a":a,"b":b,"win":w,"gd":win[0]-win[1],"pd":diff,"group":groups(),"sets":sets,"stage":stage()})
	return w

func standings(base:int)->Array:
	var table={}
	for j in range(base,base+4): table[j]={"id":j,"won":0,"lost":0,"gd":0,"pd":0,"beat":[]}
	for r in d.results:
		if not r.group or not table.has(r.a): continue
		table[r.win].won+=1
		var loser:int=r.b if r.win==r.a else r.a
		table[loser].lost+=1
		table[r.win].beat.append(loser)
		for key in ["gd","pd"]:
			table[r.a][key]+=r[key]
			table[r.b][key]-=r[key]
	return rank_rows(table.values(),0)

# Recheck head-to-head whenever a multi-way tie narrows to two.
func rank_rows(rows:Array,criterion:int)->Array:
	if rows.size()<2: return rows
	if criterion>0 and rows.size()==2:
		if rows[0].id in rows[1].beat: rows.reverse()
		return rows
	if criterion>=3:
		rows.sort_custom(func(a,b): return d.lots[a.id]<d.lots[b.id])
		return rows
	var key:String=["won","gd","pd"][criterion]
	var buckets={}
	for row in rows:
		if not buckets.has(row[key]): buckets[row[key]]=[]
		buckets[row[key]].append(row)
	var keys=buckets.keys()
	keys.sort()
	keys.reverse()
	var result=[]
	for k in keys: result.append_array(rank_rows(buckets[k],criterion+1))
	return result

func advance():
	if d.done or d.pause_kind!="match": return
	var winners=[]
	var group:=groups()
	var won:bool=d.games[0]==2
	d.history.append({"stage":stage(),"name":d.roster[rival()].name,"sets":d.sets,"won":won})
	for pair in pairs():
		if 0 in pair: winners.append(record(0,rival(),d.sets))
		else: winners.append(record(pair[0],pair[1],simulate(pair[0],pair[1])))
	d.active=false
	if group and d.round==2:
		var a:=standings(0)
		var b:=standings(4)
		winners=[a[0].id,b[1].id,b[0].id,a[1].id]
		if not 0 in winners: d.outcome="小组赛止步"
	elif not group:
		if not won: d.outcome="亚军" if d.draw.size()==2 else "止步"+stage()
		elif winners.size()==1: d.outcome="冠军"
	if d.outcome!="":
		d.done=true
		return
	if not group or d.round==2: d.draw=winners
	d.round+=1
	prepare_match()

# Portable fallback when the host blocks the application data directory.
func paths()->Array:
	return storage_paths(file_path)

static func storage_paths(path:String)->Array:
	if not path.begins_with("user://"): return [path]
	var exe:=OS.get_executable_path()
	var folder:=exe.get_base_dir() if exe.get_file().to_lower()=="aero.exe" else ProjectSettings.globalize_path("res://build")
	var local:=folder.path_join(path.get_file())
	var a:=FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0
	var b:=FileAccess.get_modified_time(local) if FileAccess.file_exists(local) else 0
	return [local,path] if b>a else [path,local]

func save_progress()->bool:
	for path in paths():
		if write_file(path): return true
	return false

func write_file(path:String)->bool:
	var file:=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file==null: return false
	file.store_var(d)
	file.flush()
	var ok:=file.get_error()==OK
	file.close()
	if not ok: return false
	return DirAccess.rename_absolute(path+".tmp",path)==OK

func load_progress()->bool:
	for path in paths():
		if read_file(path): return true
	return false

func read_file(path:String)->bool:
	if not FileAccess.file_exists(path): return false
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null: return false
	var data=file.get_var()
	if not data is Dictionary or not data.has("roster") or not data.has("pause_kind"): return false
	d=data
	rng.randomize()
	return true
