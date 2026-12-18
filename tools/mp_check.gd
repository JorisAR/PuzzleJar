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
	await _reversi()
	await _bots()
	_codes()
	await _pair_async()
	await _friends_and_match(0)
	await _friends_and_match(3) # every third message lost
	await _risk_net(0)
	await _risk_net(4)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("ws://"):
			await _ws_relay(a)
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
	n.invites = {}
	n.joining = {}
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
	LoopbackTransport.reset()
	var a := _peer("Ann", 0)
	var b := _peer("Bo", drop)
	a.acquire()
	b.acquire()
	var code: String = a.new_invite()
	check(code.length() == 9 and code[4] == "-", "invite code looks like ABCD-EFGH")
	check(b.join_with_code("nonsense") != "", "bad code refused")
	check(b.join_with_code(code.to_lower().replace("-", " ")) == "", "code accepted however it was typed")
	check(a.join_with_code(code) != "", "own code refused")
	var guard := 0
	if live:
		await _pump([a, b], [], 2.0) # let both subscriptions land
		a._hi_all(true)
		b._hi_all(true)
		if b.joining.has(NetCrypt.norm_code(code)):
			b._send_meet(NetCrypt.norm_code(code))
	while not (a.friends.has(b.my_id) and b.friends.has(a.my_id) and b.is_online(a.my_id)) and guard < 200:
		await _pump([a, b], [], 0.5)
		guard += 1
	check(a.friends.has(b.my_id) and b.friends.has(a.my_id), "both ends are friends")
	check(a.friends.get(b.my_id, {}).get("secret") == b.friends.get(a.my_id, {}).get("secret"), "they share one secret")
	check(a.friends.get(b.my_id, {}).get("name") == "Bo" and b.friends.get(a.my_id, {}).get("name") == "Ann", "names exchanged")
	check(a.is_online(b.my_id) and b.is_online(a.my_id), "both see each other online")
	check(a.invites.is_empty() and b.joining.is_empty(), "code spent")
	if not (a.friends.has(b.my_id) and b.friends.has(a.my_id)):
		return
	var got := []
	b.invited.connect(func(f: String, nm: String, g: String, c: String) -> void: got.append([f, nm, g, c]))
	var tcode: String = a.new_table_code(MpGames.code_char("jar_drop"))
	check(MpGames.game_of_code(tcode).id == "jar_drop", "table code names its game")
	var ra: NetRoom = a.open_room(tcode)
	var ma := MpMatch.host_game(JarDrop.new(), a.my_id, a.my_name, ra)
	var tries := 0
	while got.is_empty() and tries < 20:
		a.invite(b.my_id, "jar_drop", tcode)
		await _pump([a, b], [ma], 0.5)
		tries += 1
	check(not got.is_empty() and got[0][3] == tcode and got[0][1] == "Ann", "invite arrives with the table code")
	if got.is_empty():
		return
	var mb := MpMatch.join_game(JarDrop.new(), b.my_id, b.my_name, b.open_room(got[0][3]))
	await _pump([a, b], [ma, mb], 6.0)
	check(mb.joined() and mb.my_seat == 1, "guest got seat 1 (joined=%s)" % mb.joined())
	check(ma.seats[1].name == "Bo", "host sees the guest")
	ma.start()
	await _pump([a, b], [ma, mb], 3.0)
	check(mb.in_play() and mb.v == ma.v, "guest has the state")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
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
	ma.rematch()
	await _pump([a, b], [ma, mb], 4.0)
	check(mb.state == ma.state and ma.turn() == 1, "rematch: guest starts and both agree")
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


## Pairing when nobody is ever online together: the relay holds the hello and the answer.
func _pair_async() -> void:
	print("  -- pairing without overlap")
	LoopbackTransport.reset()
	var a := _peer("Ann", 0)
	var b := _peer("Bo", 0)
	var code: String = a.new_invite() # Ann hands out a code, then closes the app
	b.acquire()
	check(b.join_with_code(code) == "", "Bo types it")
	await _pump([b], [], 1.0)
	b.release() # Bo closes the app too
	a.acquire() # Ann opens hers later
	await _pump([a], [], 1.0)
	check(a.friends.has(b.my_id), "Ann picked up the hello from the relay")
	a.release() # and closes again
	check(not b.friends.has(a.my_id) and not b.joining.is_empty(), "Bo has not heard back yet")
	b.acquire() # Bo opens his later still
	await _pump([b], [], 1.0)
	check(b.friends.has(a.my_id) and b.joining.is_empty(), "Bo picked up the answer")
	check(a.friends[b.my_id].secret == b.friends[a.my_id].secret, "same secret both sides")
	b.release()
	a.queue_free()
	b.queue_free()


func _codes() -> void:
	check(NetCrypt.norm_code("ab-c d0o1il2") == "ABCD2", "norm drops lookalikes and junk (got %s)" % NetCrypt.norm_code("ab-c d0o1il2"))
	check(NetCrypt.pretty_code("ABCDEFGH") == "ABCD-EFGH", "pretty code")
	var c := NetCrypt.new_code(8)
	check(c.length() == 8 and NetCrypt.norm_code(c) == c, "generated codes are in the alphabet")
	check(NetCrypt.stretch("ABCD2345", "x") == NetCrypt.stretch("ABCD2345", "x") and NetCrypt.stretch("ABCD2345", "x") != NetCrypt.stretch("ABCD2345", "y"), "stretch is stable and per purpose")
	var all := MpGames.all()
	for g in all:
		check(MpGames.game_of_code(MpGames.code_char(g.id) + "ABCDEF").id == g.id, "code char round trip for " + g.id)
	check(MpGames.game_of_code("ZZZZZZZ") == null, "unknown game char is refused")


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
	Net.invites = {"K3F9QX2M": int(Time.get_unix_time_from_system())}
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
	f.open_sheet().close()
	await get_tree().create_timer(0.5).timeout
	ShareSheet.open(f, "Your invite", "add", "K3F9QX2M", "Add me on PuzzleJar:")
	await _shot("share", dir)
	f.open_sheet().close()
	await get_tree().create_timer(0.5).timeout
	f._type_friend_code("K3F9")
	await _shot("entry", dir)
	f.queue_free()
	for gid in ["jar_drop", "reversi"]:
		var t := MpTable.new()
		t.req = {"mode": "host", "game": gid, "with": "aaaaaaaaaaaa"}
		add_child(t)
		t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _shot("lobby_" + gid, dir)
		t.match_.start()
		var rng := RandomNumberGenerator.new()
		for k in 9:
			for w in 60:
				if t.match_.can_act():
					break
				await get_tree().create_timer(0.05).timeout
			if t.match_.is_over():
				break
			t.match_.act(t.match_.game.bot(t.match_.state, 0, rng, 1))
		await _shot("play_" + gid, dir)
		t.queue_free()
	await _risk_shots(dir)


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
	LoopbackTransport.reset()
	var a := _peer("Ann", 0)
	var b := _peer("Bo", drop)
	a.acquire()
	b.acquire()
	var key: String = a.new_table_code(MpGames.code_char("jam_wars"))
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


func _reversi() -> void:
	var g := Reversi.new()
	var s := g.new_state(2, 0, 0)
	check(g.count(s, 0) == 2 and g.count(s, 1) == 2, "reversi starts 2 v 2")
	check(g.legal(s.b, 1).size() == 4 and g.legal(s.b, 2).size() == 4, "four opening moves each")
	var c := s.duplicate(true)
	check(not g.apply(c, 1, 19) and not g.apply(c, 0, 0) and not g.apply(c, 0, 99) and not g.apply(c, 0, 2.0) and c == s, "refuses wrong seat, bad cells, floats")
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var passes := 0
	for gi in 12:
		var st := g.new_state(2, gi, gi % 2)
		var n := 0
		while g.turn(st) >= 0 and n < 200:
			var seat := g.turn(st)
			var a: Variant = g.bot(st, seat, rng, [0, 1, 2][gi % 3])
			if not g.apply(st, seat, a):
				check(false, "reversi bot move legal")
				break
			n += 1
			if int(st.ps) >= 0:
				passes += 1
			check(g.count(st, 0) + g.count(st, 1) == 4 + n, "disc count follows moves")
		check(g.winner(st) != -2, "reversi game %d finished" % gi)
	print("  reversi: 12 games finished, %d passes seen" % passes)
	var hard := 0
	for gi in 8:
		var st := g.new_state(2, gi, 0)
		var lvs := [2, 0] if gi % 2 == 0 else [0, 2]
		var t0 := Time.get_ticks_msec()
		while g.turn(st) >= 0:
			var seat := g.turn(st)
			g.apply(st, seat, g.bot(st, seat, rng, lvs[seat]))
		if g.winner(st) >= 0 and lvs[g.winner(st)] == 2:
			hard += 1
	print("  reversi: Hard beat Easy in %d of 8 games" % hard)
	check(hard >= 6, "Hard beats Easy at reversi (%d/8)" % hard)
	var st := g.new_state(2, 1, 0)
	var t0 := Time.get_ticks_usec()
	for i in 12:
		var seat := g.turn(st)
		g.apply(st, seat, g.bot(st, seat, rng, 2))
	print("  reversi: Hard move ~%d ms" % ((Time.get_ticks_usec() - t0) / 12000))


## Our own relay (node relay/relay.mjs): delivery, and a retained message reaching a late subscriber.
func _ws_relay(url: String) -> void:
	print("  -- own relay at ", url)
	var x := WsRelayTransport.new()
	var y := WsRelayTransport.new()
	x.url = url
	y.url = url
	var rx := []
	y.received.connect(func(t: String, p: PackedByteArray) -> void: rx.append([t, p.get_string_from_utf8()]))
	x.open()
	y.open()
	var t0 := Time.get_ticks_msec()
	while not (x.up and y.up) and Time.get_ticks_msec() - t0 < 5000:
		x.poll()
		y.poll()
		await get_tree().create_timer(0.05).timeout
	check(x.up and y.up, "both connect to the relay")
	var topic := "pj1/test/" + NetCrypt.random_hex(6)
	y.subscribe([topic])
	await get_tree().create_timer(0.4).timeout
	x.publish(topic, "hello".to_utf8_buffer())
	var late := "pj1/late/" + NetCrypt.random_hex(6)
	x.publish(late, "kept".to_utf8_buffer(), true)
	for i in 40:
		x.poll()
		y.poll()
		await get_tree().create_timer(0.025).timeout
	check(rx.size() == 1 and rx[0][1] == "hello", "message delivered through our relay")
	y.subscribe([late])
	for i in 40:
		y.poll()
		await get_tree().create_timer(0.025).timeout
	check(rx.size() == 2 and rx[1][1] == "kept", "retained message reaches a late subscriber")
	x.publish(late, PackedByteArray(), true) # clear
	await get_tree().create_timer(0.3).timeout
	var z := WsRelayTransport.new()
	z.url = url
	var rz := []
	z.received.connect(func(_t: String, p: PackedByteArray) -> void: rz.append(p))
	z.open()
	z.subscribe([late])
	for i in 60:
		x.poll()
		z.poll()
		await get_tree().create_timer(0.025).timeout
	check(rz.is_empty(), "a cleared retained message is gone")
	x.close()
	y.close()
	z.close()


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
		check(RiskMap.adj[i].size() >= 2, "land %d has neighbours" % i)
	for bad: Variant in [null, 5, {"k": "a"}, {"k": "p", "to": "x", "n": 1}, {"k": "p", "to": 99, "n": 1}, {"k": "f", "f": 0, "to": 1, "n": 1}, {"k": "e"}, {"k": "p", "to": 0, "n": 2.0}]:
		var c := s0.duplicate(true)
		check(not g.apply(c, 0, bad) and c == s0, "refuses %s without changing anything" % str(bad))
	check(not g.apply(s0, 1, {"k": "e"}), "wrong seat refused")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for players in [2, 3, 4]:
		for lv: Array in [[1, 1, 1, 1], [2, 0, 0, 0], [0, 2, 2, 2], [2, 2, 2, 2]]:
			var wins := [0, 0, 0, 0, 0]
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
	var s1 := g.new_state(3, 99, 1)
	var s2 := s1.duplicate(true)
	var r1 := RandomNumberGenerator.new()
	r1.seed = 4
	for i in 60:
		var seat := g.turn(s1)
		var a: Variant = g.bot(s1, seat, r1, 1)
		check(g.apply(s1, seat, a) and g.apply(s2, seat, a), "replay step")
	check(s1 == s2, "replaying the same moves gives the same state")
