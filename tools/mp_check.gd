extends Node
## Multiplayer checks. godot --headless --path . res://tools/mp_check.tscn
## `-- live` also talks to the real public relays (needs internet).

var fails := 0
var live := false


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("  FAIL ", what)


func _ready() -> void:
	Save.persist = false
	if OS.get_cmdline_user_args().has("shots"):
		await _shots(OS.get_cmdline_user_args()[-1])
		get_tree().quit()
		return
	_crypt()
	_multi()
	_game()
	await _risk()
	await _bots()
	await _friends_and_match(0)
	await _friends_and_match(3) # every third message lost
	await _risk_net(0)
	await _risk_net(4)
	if OS.get_cmdline_user_args().has("live"):
		await _live()
		live = true
		await _friends_and_match(0)
	print("MP %s" % ("OK" if fails == 0 else "FAILED (%d)" % fails))
	get_tree().quit(fails)


func _crypt() -> void:
	var m := {"k": "x", "n": 5, "a": [1, 2, {"z": "ü"}]}
	var sealed := NetCrypt.seal("sekrit", m)
	check(NetCrypt.unseal("sekrit", sealed) == m, "round trip keeps ints and nesting")
	check(NetCrypt.unseal("other", sealed).is_empty(), "wrong key rejected")
	var bad := sealed.duplicate()
	bad[20] ^= 1
	check(NetCrypt.unseal("sekrit", bad).is_empty(), "tampering rejected")
	check(NetCrypt.unseal("sekrit", PackedByteArray([1, 2, 3])).is_empty(), "junk rejected")
	check(NetCrypt.seal("sekrit", m) != sealed, "fresh iv each time")


func _game() -> void:
	var g := JarDrop.new()
	var s := g.new_state(2, 1, 0)
	check(not g.apply(s, 1, 3), "wrong seat refused")
	check(not g.apply(s, 0, 9), "bad column refused")
	check(not g.apply(s, 0, 2.0), "float action refused")
	for i in 6:
		check(g.apply(s, i % 2, 0), "fill column 0 #%d" % i)
	check(not g.apply(s, 0, 0), "full column refused")
	s = g.new_state(2, 1, 0)
	for c in [0, 1, 0, 1, 0, 1, 0]: # seat 0 stacks four
		g.apply(s, g.turn(s), c)
	check(g.winner(s) == 0 and s.line.size() == 4, "vertical four wins")
	check(g.turn(s) == -1 and not g.apply(s, 1, 5), "nothing after the end")


func _bots() -> void:
	var g := JarDrop.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var tally := {}
	for pair: Array in [[0, 2], [2, 0], [1, 2], [2, 1], [0, 1], [1, 0]]:
		var w := 0
		var t0 := Time.get_ticks_msec()
		var games := 4
		for n in games:
			var s := g.new_state(2, n, n % 2)
			var lv: Array = pair
			while g.turn(s) >= 0:
				var seat := g.turn(s)
				var a: Variant = g.bot(s, seat, rng, lv[seat])
				check(g.apply(s, seat, a), "bot move legal")
			if g.winner(s) == 0:
				w += 1
			elif g.winner(s) == 1:
				w -= 1
		tally[str(pair)] = w
		print("  lv%d (seat0) vs lv%d: net wins %+d of %d, %d ms/game" % [pair[0], pair[1], w, games, (Time.get_ticks_msec() - t0) / games])
		await get_tree().process_frame
	check(tally["[2, 0]"] > 0 and tally["[0, 2]"] < 0, "hard beats easy from either seat")


## Pumps two peers (and their matches) the way the engine would, on simulated time.
func _pump(nets: Array, matches: Array, secs: float) -> void:
	var t := 0.0
	while t < secs:
		if live:
			await get_tree().create_timer(0.05).timeout
		for n in nets:
			n._process(0.05)
		for m: MpMatch in matches:
			m.tick(0.05)
		t += 0.05


func _peer(name_: String, drop: int) -> Node:
	var n: Node = load("res://net/net.gd").new()
	add_child(n)
	n.my_id = NetCrypt.random_hex(6)
	n.my_name = name_
	n.friends = {}
	n.pending = {}
	n.factory = func() -> NetTransport:
		if live:
			return MultiTransport.public_relays()
		var t := LoopbackTransport.new()
		t.drop_every = drop
		return t
	n.set_process(false)
	return n


func _friends_and_match(drop: int) -> void:
	print("  -- friends + match, drop_every=%d" % drop)
	var a := _peer("Ann", 0)
	var b := _peer("Bo", drop)
	a.acquire()
	b.acquire()
	var code: String = a.new_code()
	check(code.length() == 39, "code is 8 groups of 4")
	check(b.add_from_code("nonsense") != "", "bad code refused")
	check(b.add_from_code(code) == "", "code accepted")
	check(b.add_from_code(code) != "", "same code twice refused")
	var guard := 0
	if live:
		await _pump([a, b], [], 2.0) # let both subscriptions land before anyone speaks
		a._hi_all(true)
		b._hi_all(true)
	while not (a.friends.has(b.my_id) and b.is_online(a.my_id)) and guard < 200:
		await _pump([a, b], [], 0.5)
		guard += 1
	check(a.friends.has(b.my_id), "host added the friend back")
	check(a.friends[b.my_id].name == "Bo" and b.friends[a.my_id].name == "Ann", "names exchanged")
	check(a.is_online(b.my_id) and b.is_online(a.my_id), "both see each other online")
	check(a.pending.is_empty(), "code spent")
	if not a.friends.has(b.my_id):
		return
	var got := []
	b.invited.connect(func(f: String, nm: String, g: String, r: String) -> void: got.append([f, nm, g, r]))
	var key: String = a.new_room_key()
	var ra: NetRoom = a.open_room(key)
	var ma := MpMatch.host_game(JarDrop.new(), a.my_id, a.my_name, ra)
	var tries := 0
	while got.is_empty() and tries < 20:
		a.invite(b.my_id, "jar_drop", key)
		await _pump([a, b], [ma], 0.5)
		tries += 1
	check(not got.is_empty() and got[0][3] == key and got[0][1] == "Ann", "invite arrives")
	if got.is_empty():
		return
	var mb := MpMatch.join_game(JarDrop.new(), b.my_id, b.my_name, b.open_room(got[0][3]))
	await _pump([a, b], [ma, mb], 6.0)
	check(mb.joined() and mb.my_seat == 1, "guest got seat 1 (joined=%s)" % mb.joined())
	check(ma.seats[1].name == "Bo", "host sees the guest")
	ma.start()
	await _pump([a, b], [ma, mb], 3.0)
	check(mb.in_play() and mb.v == ma.v, "guest has the state")
	# play it out: each side plays its own turns, picking a random legal column
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var g := JarDrop.new()
	var moves := 0
	while not ma.is_over() and moves < 60:
		var mover := ma if ma.turn() == 0 else mb
		if mover.can_act():
			var legal: Array = []
			for c in 7:
				if int(mover.state.b[c]) == 0:
					legal.append(c)
			mover.act(legal[rng.randi() % legal.size()])
			moves += 1
		await _pump([a, b], [ma, mb], 0.4 if drop == 0 else 2.5)
	await _pump([a, b], [ma, mb], 8.0)
	check(ma.is_over(), "game finished (%d moves)" % moves)
	check(mb.v == ma.v and mb.state == ma.state, "both ends agree at the end")
	# rematch rotates who starts
	ma.rematch()
	await _pump([a, b], [ma, mb], 4.0)
	check(mb.state == ma.state and ma.turn() == 1, "rematch: guest starts and both agree")
	# the guest walks away: a bot takes the seat and the game goes on
	mb.leave()
	await _pump([a, b], [ma], 3.0)
	check(ma.seats[1].k == "bot", "leaver replaced by a bot")
	await _pump([a, b], [ma], 3.0)
	check(ma.turn() == 0 or ma.state.n > 0, "bot plays on")
	a.close_room(ra)
	a.release()
	b.release()
	a.queue_free()
	b.queue_free()


func _live() -> void:
	print("  -- live relays")
	for url in MqttTransport.BROKERS:
		var x := MqttTransport.new()
		var y := MqttTransport.new()
		x.urls = [url]
		y.urls = [url]
		var topic := "pj1/test/" + NetCrypt.random_hex(8)
		var rx := []
		y.received.connect(func(_t: String, p: PackedByteArray) -> void: rx.append(p))
		x.open()
		y.open()
		y.subscribe([topic])
		var t0 := Time.get_ticks_msec()
		while not (x.up and y.up) and Time.get_ticks_msec() - t0 < 9000:
			x.poll()
			y.poll()
			await get_tree().create_timer(0.05).timeout
		if not (x.up and y.up):
			print("  ", url, " -> could not connect")
			x.close()
			y.close()
			continue
		var t1 := Time.get_ticks_msec()
		await get_tree().create_timer(0.8).timeout # let the subscribe land
		x.publish(topic, "hello".to_utf8_buffer())
		while rx.is_empty() and Time.get_ticks_msec() - t1 < 6000:
			x.poll()
			y.poll()
			await get_tree().create_timer(0.02).timeout
		print("  ", url, " -> connected in ", t1 - t0, " ms, ", ("delivered in %d ms" % (Time.get_ticks_msec() - t1 - 800)) if not rx.is_empty() else "NOT delivered")
		x.close()
		y.close()


func _shot(name_: String, dir: String) -> void:
	for i in 4:
		await get_tree().process_frame
	await get_tree().create_timer(0.9).timeout
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name_])


func _shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	Net.factory = func() -> NetTransport: return LoopbackTransport.new()
	Net.friends = {"aaaaaaaaaaaa": {"name": "Mia", "secret": "s1"}, "bbbbbbbbbbbb": {"name": "Jonas", "secret": "s2"}}
	Net._seen["aaaaaaaaaaaa"] = Time.get_ticks_msec()
	var bg := ColorRect.new()
	bg.color = Pal.BG
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var h := HomeScreen.new()
	add_child(h)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _shot("home", dir)
	h.queue_free()
	var f := MpFriends.new()
	add_child(f)
	f.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _shot("friends", dir)
	f._add_sheet()
	await _shot("add", dir)
	f.queue_free()
	var t := MpTable.new()
	t.req = {"mode": "bot", "game": "jar_drop"}
	add_child(t)
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _shot("lobby", dir)
	t.match_.start()
	var rng := RandomNumberGenerator.new()
	for k in 14:
		for w in 60:
			if t.match_.can_act():
				break
			await get_tree().create_timer(0.05).timeout
		if t.match_.is_over():
			break
		t.match_.act(rng.randi_range(2, 4))
	await _shot("play", dir)
	t.queue_free()
	await _risk_shots(dir)


func _multi() -> void:
	var s := MultiTransport.new()
	var r := MultiTransport.new()
	for i in 2:
		s.add(LoopbackTransport.new())
		r.add(LoopbackTransport.new())
	var got := []
	r.received.connect(func(_t: String, p: PackedByteArray) -> void: got.append(p))
	s.open()
	r.open()
	check(s.up and r.up, "multi is up when any child is")
	r.subscribe(["t"])
	var msg := NetCrypt.seal("k", {"a": 1})
	s.publish("t", msg)
	r.poll()
	check(got.size() == 1, "same message via two relays arrives once (got %d)" % got.size())
	s.publish("t", NetCrypt.seal("k", {"a": 1}))
	r.poll()
	check(got.size() == 2, "a new message with the same content is not a repeat")


func _risk() -> void:
	RiskMap.ensure()
	var g := JamWars.new()
	check(RiskMap.pos.size() == 24, "24 lands")
	for r in 4:
		var lands := RiskMap.region_lands(r)
		var seen := {lands[0]: true}
		var todo: Array = [lands[0]]
		while not todo.is_empty():
			for n: int in RiskMap.adj[todo.pop_back()]:
				if RiskMap.region[n] == r and not seen.has(n):
					seen[n] = true
					todo.append(n)
		check(seen.size() == lands.size(), "region %d is one piece" % r)
	var s0 := g.new_state(2, 5, 0)
	for i in 24:
		check(g.connected(s0, 0, 0) and RiskMap.adj[i].size() >= 2, "land %d has neighbours" % i)
	# strictness: nonsense changes nothing
	for bad: Variant in [null, 5, {"k": "a"}, {"k": "p", "to": "x", "n": 1}, {"k": "p", "to": 99, "n": 1}, {"k": "f", "f": 0, "to": 1, "n": 1}, {"k": "e"}, {"k": "p", "to": 0, "n": 2.0}]:
		var c := s0.duplicate(true)
		check(not g.apply(c, 0, bad) and c == s0, "refuses %s without changing anything" % str(bad))
	s0 = g.new_state(2, 5, 0)
	check(not g.apply(s0, 1, {"k": "e"}), "wrong seat refused")
	# whole games, bots only
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for players in [2, 3, 4]:
		for lv: Array in [[1, 1, 1, 1], [2, 0, 0, 0], [0, 2, 2, 2], [2, 2, 2, 2]]:
			var wins := [0, 0, 0, 0, 0] # seats 0-3, draw
			var steps := 0
			var worst := 0
			var games := 3
			for gi in games:
				var s := g.new_state(players, gi * 7 + players, gi % players)
				var n := 0
				while g.turn(s) >= 0 and n < 4000:
					var seat := g.turn(s)
					var t0 := Time.get_ticks_usec()
					var a: Variant = g.bot(s, seat, rng, lv[seat])
					worst = maxi(worst, Time.get_ticks_usec() - t0)
					if not g.apply(s, seat, a):
						check(false, "bot move legal: " + str(a))
						break
					n += 1
					for i in 24:
						if int(s.a[i]) < 1:
							check(false, "army count below 1")
							n = 9999
				check(g.winner(s) != -2, "game %d/%d finished in %d actions" % [players, gi, n])
				steps += n
				wins[4 if g.winner(s) < 0 else g.winner(s)] += 1
			print("  risk %dp levels %s: wins %s, ~%d actions, slowest bot move %d ms" % [players, str(lv.slice(0, players)), str(wins), steps / games, worst / 1000])
		await get_tree().process_frame
	# strength: Hard should beat Easy and Normal over a decent number of 2-player games
	for weak: int in [0, 1]:
		var hard_wins := 0
		var total := 24
		for gi in total:
			var s := g.new_state(2, 1000 + gi, gi % 2)
			var lvs := [2, weak] if gi % 4 < 2 else [weak, 2]
			var n := 0
			while g.turn(s) >= 0 and n < 4000:
				var seat := g.turn(s)
				g.apply(s, seat, g.bot(s, seat, rng, lvs[seat]))
				n += 1
			if g.winner(s) >= 0 and lvs[g.winner(s)] == 2:
				hard_wins += 1
		print("  risk: Hard beat level %d in %d of %d games" % [weak, hard_wins, total])
		check(hard_wins > total * 0.6, "Hard beats level %d (%d/%d)" % [weak, hard_wins, total])
	# determinism: the same actions on the same start give the same game
	var s1 := g.new_state(3, 99, 1)
	var s2 := s1.duplicate(true)
	var r1 := RandomNumberGenerator.new()
	r1.seed = 4
	for i in 60:
		var seat := g.turn(s1)
		var a: Variant = g.bot(s1, seat, r1, 1)
		check(g.apply(s1, seat, a) and g.apply(s2, seat, a), "replay step")
	check(s1 == s2, "replaying the same moves gives the same state")


func _risk_shots(dir: String) -> void:
	var t := MpTable.new()
	t.req = {"mode": "bot", "game": "jam_wars"}
	add_child(t)
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	t.match_.tap_seat(2) # off -> open
	t.match_.tap_seat(2) # open -> bot
	await _shot("risk_lobby", dir)
	t.match_.start()
	var m: MpMatch = t.match_
	var g := m.game
	var s := m.state
	var land := -1
	for i in 24:
		if int(s.o[i]) == 0 and not g._enemy_ns(s, i).is_empty() and (land < 0 or int(s.a[i]) > int(s.a[land])):
			land = i
	t.view._sel = land
	t.view._update()
	await _shot("risk_place", dir)
	m.act({"k": "p", "to": land, "n": int(s.pool)})
	var tgt: int = g._enemy_ns(s, land)[0]
	t.view._sel = land
	t.view._tgt = tgt
	t.view._update()
	await _shot("risk_attack", dir)
	m.act({"k": "a", "f": land, "to": tgt, "all": true})
	await _shot("risk_after", dir)


## Two people (and a bot) playing Jam Wars through rooms, the guest's moves picked by the bot brain.
func _risk_net(drop: int) -> void:
	print("  -- jam wars over rooms, drop_every=%d" % drop)
	var a := _peer("Ann", 0)
	var b := _peer("Bo", drop)
	a.acquire()
	b.acquire()
	var key: String = a.new_room_key()
	var ma := MpMatch.host_game(JamWars.new(), a.my_id, a.my_name, a.open_room(key))
	var mb := MpMatch.join_game(JamWars.new(), b.my_id, b.my_name, b.open_room(key))
	ma.tap_seat(2)
	ma.tap_seat(2) # a bot in seat 2
	await _pump([a, b], [ma, mb], 5.0)
	check(mb.joined() and ma.seats[2].k == "bot", "guest seated, bot added")
	ma.start()
	await _pump([a, b], [ma, mb], 3.0)
	check(mb.in_play() and mb.state == ma.state, "guest has the board")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var steps := 0
	while not ma.is_over() and steps < 3000:
		for m: MpMatch in [ma, mb]:
			if m.can_act():
				m.act(m.game.bot(m.state, m.my_seat, rng, 1))
				steps += 1
		await _pump([a, b], [ma, mb], 0.3 if drop == 0 else 1.6)
	await _pump([a, b], [ma, mb], 8.0)
	check(ma.is_over(), "jam wars finished (%d human moves)" % steps)
	check(mb.v == ma.v and mb.state == ma.state, "both ends agree on the final board")
	a.release()
	b.release()
	a.queue_free()
	b.queue_free()
