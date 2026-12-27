extends RefCounted

# Inspect the plan on the first legal start frame, before the split
# advances. Tick the real shuttle and any remaining landing together.
static func read_ball(game):
	advance_to_read(game)
	if game.phase==game.PLAY: game.update_start()

static func advance_to_read(game):
	for frame in 90:
		if not game.reading_return or game.phase!=game.PLAY: return
		if game.ball.elapsed+game.delay>=game.reaction: return
		game.tick(game.F.DT,game.F.DT)
	assert(false,"receiver did not finish reading the shuttle")

# Low pickup from the short service line. After 125 ms it passes the
# original gait fixture at (1.42, 1.13, -1.26) with the same velocity.
static func net_feed(lane:int,firm:=false):
	var point:=Vector3(1.338*lane,.525,-1.982)
	var velocity:=Vector3(.740*lane,6.096,6.512)
	if firm:
		point=Vector3(1.337*lane,.520,-1.989)
		velocity=Vector3(.748*lane,6.151,6.586)
	return preload("res://flight.gd").new(point,velocity)
