extends RefCounted
## BWF Laws 1.1–1.11 and Diagram A. Lines count, so use their outer edges.
const HALF_LENGTH:=6.70
const BASE_MARK:=Vector3(0.,0.,3.19)
const SINGLES:=2.59
const DOUBLES:=3.05
const LINE:=.04
const SHORT_SERVICE:=1.98
const LONG_SERVICE:=5.94
const CENTER:=1.524
const POST:=1.55
const NET_DEPTH:=.76
const BAND:=.075/2.

static func singles_out(p:Vector3)->bool:
	# Vector3 stores 32-bit floats, even when script literals are 64-bit.
	return absf(p.x)>SINGLES+.000001 or absf(p.z)>HALF_LENGTH+.000001

static func height(x:float)->float:
	var t:=minf(absf(x)/DOUBLES,1.)
	return lerpf(CENTER,POST,t*t)


static func service_out(p:Vector3,side:int,score:int)->bool:
	var box:=side if score%2==0 else -side
	return singles_out(p) or -p.z*side<SHORT_SERVICE-.000001 or p.x*box>LINE*.5+.000001
