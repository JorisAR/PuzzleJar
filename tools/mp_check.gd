extends Node
## Multiplayer checks. godot --headless --path . res://tools/mp_check.tscn
## `-- isle` only checks Honey Isle, `-- strength` plays Hard against two Normals 300 times,
## `-- shots <dir>` saves pictures of every screen (needs a window), and
## `-- live` also talks to the real public relays (needs internet).

var fails := 0
var live := false


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("  FAIL ", what)


func _ready() -> void:
	Save.persist = false
	Save.mp_tables = {}
	Save.mp_setup = {}
	Save.mp_color = -1
	Save.marbles = []
	MpHistory._loaded = true
	MpHistory._rows = []
	if OS.get_cmdline_user_args().has("shots"):
		await _shots(OS.get_cmdline_user_args()[-1])
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("strength"): # Hard against two Normals, many times over
		await _isle_bots(300)
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("isle"): # just the island
		_isle_rules()
		await _isle_bots()
		await _isle_net(0)
		await _isle_net(4)
		print("MP %s" % ("OK" if fails == 0 else "FAILED (%d)" % fails))
		get_tree().quit(fails)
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
	_help()
	_variants()
	_isle_rules()
	await _isle_bots()
	await _isle_net(0)
	await _isle_net(4)
	_table()
	_old_version()
	await _screens()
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
	t.req = {"mode": "host", "game": "jam_wars"}
	add_child(t)
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	t.match_.set_seat(2, "bot")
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
	t.queue_free()
	await _isle_shots(dir)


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
	ma.set_seat(2, "bot")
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


# --- the table itself ------------------------------------------------------------------------

func _help() -> void:
	for g in Games.LIST:
		check(Help.has(g.id), "help for " + g.id)
	for g in MpGames.all():
		check(Help.has(g.id), "help for " + g.id)
		check(MpGames.options(g).size() <= 20, "options fit in one number: " + g.id)


## Every option of every table game: the state starts, and two bots can play it out.
func _variants() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for g in MpGames.all():
		var list := MpGames.options(g)
		for i in list.size():
			for c in list[i].vals.size():
				var o := Rules.unpack(list, Rules.put(list, 0, i, c))
				check(o.get(list[i].key, list[i].vals[list[i].def]) == list[i].vals[c], "%s option %s unpacks" % [g.id, list[i].key])
				var s := g.new_state(g.min_players, 5, 0, o)
				var n := 0
				while g.winner(s) == -2 and n < 6000:
					var seat: int = g.actors(s)[0]
					if not g.apply(s, seat, g.bot(s, seat, rng, 0)):
						check(false, "%s %s=%s: bot stuck" % [g.id, list[i].key, list[i].names[c]])
						break
					n += 1
				check(g.winner(s) != -2, "%s %s=%s finishes (%d)" % [g.id, list[i].key, list[i].names[c], n])
				check(g.standing(s).size() == g.min_players, g.id + " standing lists everyone")


## Colours, sharing one device, putting a table away, history and marbles.
func _table() -> void:
	var m := MpMatch.host_game(HoneyIsle.new(), "me", "Me", null)
	m.set_seat(1, "local")
	m.set_seat(2, "bot", 2)
	check(m.seats[2].lv == 2 and m.seats[1].k == "local", "seats are what you set")
	m.set_seat(0, "bot")
	check(m.seats[0].k == "human", "the host stays seated")
	m.set_seat(1, "off")
	check(m.seats[1].k == "local", "can't go under the minimum")
	var old := int(m.seats[0].c)
	m.set_color(0, int(m.seats[2].c))
	check(int(m.seats[2].c) == old, "picking a taken colour swaps")
	m.start()
	check(m.seats.size() == 3 and m.here == -1, "a hidden game starts with nobody holding the device")
	check(m.state.h.size() == 3 and m.shown().h[0].size() == 1 and m.shown().h[1].size() == 1, "nobody's hand shows before the hand-over")
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var passes := 0
	var n := 0
	while not m.is_over() and n < 8000:
		var p := m.pass_to()
		if p >= 0:
			m.take(p)
			passes += 1
			check(m.shown().h[p].size() == 5 and m.shown().h[1 - p].size() == 1, "you see your own hand only")
		if m.can_act():
			m.act(m.game.bot(m.state, m.here, rng, 1))
		m.tick(0.5)
		n += 1
		if n == 60:
			var kept := m.store()
			check(m.can_store(), "a table without online players can be kept")
			var back := MpMatch.resume(HoneyIsle.new(), "me", "Me", bytes_to_var(var_to_bytes(kept)))
			check(back != null and back.state == m.state and back.here == -1 and back.color_of(0) == m.color_of(0), "it comes back as it was")
			m = back
			kept.gen = -1
			check(MpMatch.resume(HoneyIsle.new(), "me", "Me", kept) == null, "a table from other rules is refused")
	check(m.is_over() and passes > 4, "two on one device and a bot finish (%d hand-overs)" % passes)
	var row := MpHistory.add(m)
	check(not row.is_empty() and MpHistory.add(m).is_empty(), "a result is written down once")
	check(MpHistory.earns(row) == (m.game.winner(m.state) == 0), "only my own win earns a marble")
	row.seats[2].k = "local"
	row.w = 0
	check(not MpHistory.earns(row), "beating only people on this device earns none")
	m.reopen()
	check(m.phase == MpMatch.Phase.LOBBY and m.seats.size() == 4 and m.seats[3].k == "off", "the table can be changed afterwards")


func _old_version() -> void:
	LoopbackTransport.reset()
	var said := []
	var a := _peer("Ann", 0)
	a.acquire()
	var key: String = a.new_table_code(MpGames.code_char("reversi"))
	var ma := MpMatch.host_game(Reversi.new(), a.my_id, "Ann", a.open_room(key))
	ma._on_join({"pid": "x", "name": "Old"}, "x")
	check(ma.seats[1].k == "open", "an older app isn't seated")
	var mb := MpMatch.new()
	mb.host = false
	mb.me = "b"
	mb.game = Reversi.new()
	mb.left.connect(func(why: String) -> void: said.append(why))
	mb._client_msg({"k": "room", "g": "reversi", "seats": []})
	check(said.size() == 1 and "older" in said[0], "and is told why")
	a.release()
	a.queue_free()


# --- Honey Isle --------------------------------------------------------------------------------

func _isle_rules() -> void:
	var g := HoneyIsle.new()
	var s := g.new_state(3, 4, 1)
	check(s.hx.count(HoneyIsle.NONE) == 1 and s.deck.size() == 25, "one beach, 25 cards")
	check(g.turn(s) == 1 and g.cottage_spots(s, 1).size() == IsleMap.CORNERS, "every corner is free at first")
	for seed_ in 40:
		var b := g.new_state(4, seed_, 0)
		for h in IsleMap.HEXES:
			for x: int in IsleMap.hex_near[h]:
				check(not (b.nu[h] in [6, 8] and b.nu[x] in [6, 8]), "no 6 beside an 8")
	var order: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	while int(s.ph) in [HoneyIsle.COTTAGE, HoneyIsle.PATH]:
		if int(s.ph) == HoneyIsle.COTTAGE:
			order.append(g.turn(s))
		g.apply(s, g.turn(s), g.bot(s, g.turn(s), rng, 2))
	check(order == [1, 2, 0, 0, 2, 1] and g.turn(s) == 1 and int(s.ph) == HoneyIsle.ROLL, "set up goes round and back (%s)" % str(order))
	var junk: Array = [null, 3, {}, {"k": "h", "v": 2}, {"k": "e"}, {"k": "buy"}, {"k": "play", "c": 0}, {"k": "d", "c": [1, 0, 0, 0, 0]}, {"k": 4}, {"k": "re", "id": 0, "y": true}, {"k": "no"}, {"k": "b", "x": 3}, {"k": "s", "p": 0}]
	for a: Variant in junk:
		var c := s.duplicate(true)
		check(not g.apply(c, 1, a) and c == s, "refuses %s before the roll" % str(a))
	s.ph = HoneyIsle.MAIN
	s.h = [[0, 0, 0, 0, 3], [4, 0, 1, 0, 0], [0, 0, 0, 2, 0]]
	junk = [{"k": "bt", "g": [4, 0, 0, 0, 0], "w": [0, 0, 0, 0, 2]}, {"k": "bt", "g": [-4, 0, 0, 0, 0], "w": [0, 0, 0, 0, -1]}, {"k": "bt", "g": [4.0, 0, 0, 0, 0], "w": [0, 0, 0, 0, 1]},
		{"k": "of", "g": [5, 0, 0, 0, 0], "w": [0, 0, 0, 1, 0]}, {"k": "of", "g": [1, 0, 0, 0, 0], "w": [1, 0, 0, 0, 0]}, {"k": "of", "g": [0, 0, 0, 0, 0], "w": [1, 0, 0, 0, 0]},
		{"k": "r", "e": 0}, {"k": "h", "v": 0}, {"k": "c", "v": 0}, {"k": "buy"}, {"k": "play", "c": HoneyIsle.PICK, "x": 0, "y": 1}, {"k": "roll"}]
	for a: Variant in junk:
		var c := s.duplicate(true)
		check(not g.apply(c, 1, a) and c == s, "refuses %s in a turn" % str(a))
	# an offer: seat 0 can't pay, seat 2 can
	check(g.apply(s, 1, {"k": "of", "g": [1, 0, 0, 0, 0], "w": [0, 0, 0, 1, 0]}), "offer made")
	check(g.actors(s) == [2] and not g.apply(s, 1, {"k": "e"}), "only those who can pay are asked, and the turn waits")
	check(g.apply(s, 2, {"k": "re", "id": int(s.of.id), "y": true}), "offer taken")
	check(s.h == [[0, 0, 0, 0, 3], [3, 0, 1, 1, 0], [1, 0, 0, 1, 0]] and s.of.is_empty(), "goods changed hands: %s" % str(s.h))
	check(g.apply(s, 1, {"k": "of", "g": [1, 0, 0, 0, 0], "w": [0, 0, 0, 1, 0]}) and g.apply(s, 2, {"k": "re", "id": int(s.of.id), "y": false}) and s.of.is_empty() and g.turn(s) == 1, "a no ends the offer, not the turn")
	# what others may see
	var v := g.view_state(s, 0)
	check(v.h[0].size() == 5 and v.h[1] == [-5] and v.deck == [-25] and int(v.rs) == 0 and v.dn == [], "others' goods, the deck and the dice stay hidden")
	check(g.hand_count(v, 1) == 5, "but not how many")
	check(g.view_state(v, 0) == v, "a view of a view is the same view (guests look twice)")
	# same moves, same game
	var s1 := g.new_state(3, 77, 0)
	var s2 := s1.duplicate(true)
	for i in 300:
		if g.winner(s1) != -2:
			break
		var seat: int = g.actors(s1)[0]
		var a: Variant = g.bot(s1, seat, rng, 1)
		check(g.apply(s1, seat, a) and g.apply(s2, seat, a), "isle replay step")
	check(s1 == s2, "isle replays the same")


func _isle_sane(g: HoneyIsle, s: Dictionary) -> bool:
	for i in 5:
		var n := int(s.bank[i])
		for p in int(s.n):
			if int(s.h[p][i]) < 0:
				return false
			n += int(s.h[p][i])
		if n != 19 or int(s.bank[i]) < 0:
			return false
	for c in IsleMap.CORNERS:
		if int(s.co[c]) >= 0:
			for b: int in IsleMap.corner_near[c]:
				if int(s.co[b]) >= 0:
					return false
	return true


func _isle_bots(only_hard := 0) -> void:
	var g := HoneyIsle.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var o := {"goal": 10}
	for set_: Array in [["hard v easy", [2, 0, 0], 16], ["hard v normal", [2, 1, 1], 150], ["normal v easy", [1, 0, 0], 16], ["four normals", [1, 1, 1, 1], 6], ["two hards", [2, 2], 6]]:
		if only_hard > 0:
			if set_[0] != "hard v normal":
				continue
			set_[2] = only_hard
		var won := 0
		var acts := 0
		var rounds := 0
		var capped := 0
		var worst := 0
		for gi: int in set_[2]:
			var lv: Array = set_[1]
			var k := lv.size()
			var s := g.new_state(k, 300 + gi, gi % k, o)
			var n := 0
			while g.winner(s) == -2 and n < 12000:
				for seat: int in g.actors(s):
					var t0 := Time.get_ticks_usec()
					var a: Variant = g.bot(s, seat, rng, lv[(seat + gi) % k])
					worst = maxi(worst, Time.get_ticks_usec() - t0)
					if not g.apply(s, seat, a):
						check(false, "isle bot move legal: %s in phase %d" % [str(a), int(s.ph)])
						n = 99999
					break
				n += 1
				if not _isle_sane(g, s):
					check(false, "isle goods or spacing broken")
					n = 99999
			check(g.winner(s) != -2, "isle game finished")
			acts += n
			rounds += int(s.rd) / k
			capped += 1 if g.points(s, maxi(0, g.winner(s)), true) < int(s.goal) else 0
			won += 1 if g.winner(s) >= 0 and (g.winner(s) + gi) % k == 0 else 0
		print("  isle %s: seat A won %d of %d, ~%d actions, ~%d rounds, %d hit the round limit, slowest bot move %.1f ms" % [set_[0], won, set_[2], acts / set_[2], rounds / set_[2], capped, worst / 1000.0])
		if set_[1].size() == 3:
			check(won > set_[2] * 0.36, "%s: better than its share of a third" % set_[0])
		await get_tree().process_frame


## Two people and a bot over rooms: nobody is sent what they shouldn't know, and both ends agree.
func _isle_net(drop: int) -> void:
	print("  -- honey isle over rooms, drop_every=%d" % drop)
	LoopbackTransport.reset()
	var a := _peer("Ann", 0)
	var b := _peer("Bo", drop)
	a.acquire()
	b.acquire()
	var key: String = a.new_table_code(MpGames.code_char("honey_isle"))
	var g := HoneyIsle.new()
	var ma := MpMatch.host_game(g, a.my_id, "Ann", a.open_room(key))
	var mb := MpMatch.join_game(HoneyIsle.new(), b.my_id, "Bo", b.open_room(key))
	mb.my_color = 5
	ma.set_seat(2, "bot")
	var list := MpGames.options(g)
	for i in list.size():
		if list[i].key == "goal":
			ma.set_opts(Rules.put(list, 0, i, 0))
	await _pump([a, b], [ma, mb], 6.0)
	check(mb.joined() and int(ma.seats[1].c) == 5 and mb.opts == ma.opts, "guest seated in their colour, sees the options")
	ma.start()
	await _pump([a, b], [ma, mb], 3.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var steps := 0
	var deals := 0
	while not ma.is_over() and steps < 2500:
		for m: MpMatch in [ma, mb]:
			if m.can_act() and g.actors(m.state).has(m.my_seat):
				m.act(m.game.bot(m.state if m == ma else mb.shown(), m.my_seat, rng, 1))
				steps += 1
		if not mb.is_over() and mb.in_play():
			if mb.state.h[0].size() != 1 or mb.state.h[1].size() != 5 or int(mb.state.rs) != 0:
				check(false, "guest was told too much")
				break
		if not ma.state.of.is_empty():
			deals += 1
		await _pump([a, b], [ma, mb], 0.3 if drop == 0 else 1.6)
	await _pump([a, b], [ma, mb], 8.0)
	if not ma.is_over():
		print("  stuck: v %d/%d ph %d t %d pend %s of %s guest of %s owe %s h %s log %s" % [ma.v, mb.v, int(ma.state.ph), int(ma.state.t), str(mb._pend), str(ma.state.of), str(mb.state.of), str(ma.state.owe), str(ma.state.h), str(ma.state.log)])
	check(ma.is_over(), "isle finished over the net (%d human moves, offers on %d looks)" % [steps, deals])
	check(mb.v == ma.v and mb.is_over() and mb.state == ma.game.view_state(ma.state, 1), "both ends agree on the final island")
	a.release()
	b.release()
	a.queue_free()
	b.queue_free()


# --- screens ---------------------------------------------------------------------------------

func _full(c: Control) -> Control:
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


## Opens every table and plays it to the end through the real screens, sheets and all.
func _screens() -> void:
	print("  -- screens")
	Save.calm = true
	Net.factory = func() -> NetTransport: return LoopbackTransport.new()
	LoopbackTransport.reset()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	for g in MpGames.all():
		for shared in [false, true]:
			var t := MpTable.new()
			t.req = {"mode": "host", "game": g.id}
			_full(t)
			t.match_.set_seat(1, "local" if shared else "bot", 0)
			if g.id == "honey_isle":
				t.match_.set_seat(2, "bot", 0)
			await get_tree().process_frame
			t._main.pressed.emit()
			check(t.match_.in_play() and t.view.visible and not t._card.visible, g.id + " starts")
			var jar := Save.marbles.size()
			var hist := MpHistory.rows().size()
			var n := 0
			while not t.match_.is_over() and n < 9000:
				if t._cover.visible:
					t._cover.pressed.emit()
				if t.view.enabled and g.actors(t.match_.state).has(t.match_.here):
					t.view.act.emit(g.bot(t.match_.state, t.match_.here, rng, 1))
				t._process(0.5)
				n += 1
				if n % 25 == 0:
					await get_tree().process_frame
			check(t.match_.is_over(), g.id + " ends on screen")
			await get_tree().create_timer(0.8).timeout
			var won := MpHistory.won(MpHistory.rows().back())
			check(t.open_sheet() != null and MpHistory.rows().size() == hist + 1, g.id + " shows its result")
			check(Save.marbles.size() == jar + (1 if won and (not shared or g.id == "honey_isle") else 0), g.id + " marble (won %s, shared %s)" % [won, shared])
			_fits(t.open_sheet(), g.id + " end sheet")
			t.match_.rematch()
			await get_tree().create_timer(0.5).timeout
			check(t.match_.in_play() and not t.match_.is_over() and t.open_sheet() == null, g.id + " rematch")
			t.queue_free()
			await get_tree().process_frame
			check(Save.mp_tables.has(g.id), g.id + " is kept when you leave")
			var again := MpTable.new()
			again.req = {"mode": "resume", "game": g.id}
			_full(again)
			await get_tree().process_frame
			check(again.match_.in_play() and again.match_.secs >= 0.0, g.id + " carries on")
			again.queue_free()
			Save.mp_tables = {}
			await get_tree().process_frame
	var host := _full(Control.new()) as Control
	for id: String in Help.DATA:
		HelpSheet.open(host, id, id, Pal.BRAND)
		await get_tree().process_frame
		await get_tree().process_frame
		for c in host.get_children():
			_fits(c as Sheet, "help for " + id)
			c.free()
	host.queue_free()
	Save.marbles = []


func _fits(s: Sheet, what: String) -> void:
	if s:
		check(s.card.size.y <= s.size.y and s.card.size.x <= s.size.x, "%s fits (%s in %s)" % [what, s.card.size, s.size])


func _isle_shots(dir: String) -> void:
	seed(5)
	var t := MpTable.new()
	t.req = {"mode": "host", "game": "honey_isle"}
	_full(t)
	var m := t.match_
	m.rng.seed = 11
	m.set_seat(1, "bot")
	m.set_seat(2, "bot")
	await _shot("isle_lobby", dir)
	SeatSheet.open(t, m, 1)
	await _shot("isle_seat", dir)
	t.open_sheet().close()
	m.start()
	while not m.can_act():
		await get_tree().process_frame
	var v := t.view as IsleView
	v._sel = v._spots[20]
	v._update()
	await _shot("isle_setup", dir)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	for k in 4000:
		if m.is_over() or int(m.state.rd) > 24 and m.can_act() and int(m.state.ph) == HoneyIsle.MAIN and m.state.of.is_empty():
			break
		if m.can_act() and m.game.actors(m.state).has(0):
			m.act(m.game.bot(m.state, 0, rng, 1))
		m.tick(0.5)
	m.state.h[0] = [2, 1, 1, 4, 3]
	m.state.dc[0] = [1, 1, 0, 1, 0]
	m.state.dv = 0
	t._sync()
	await _shot("isle_main", dir)
	v._press("path")
	await _shot("isle_path", dir)
	v._press("path")
	v._press("trade")
	await _shot("isle_trade", dir)
	t.open_sheet().close()
	await get_tree().create_timer(0.4).timeout
	v._press("cards")
	await _shot("isle_cards", dir)
	t.open_sheet().close()
	await get_tree().create_timer(0.4).timeout
	v._play_card(HoneyIsle.PICK)
	await _shot("isle_pick", dir)
	t.open_sheet().close()
	await get_tree().create_timer(0.4).timeout
	m.state.t = 1
	m.state.of = {"id": 99, "by": 1, "g": [1, 0, 1, 0, 0], "w": [0, 0, 0, 0, 1], "a": [0, 2, 2]}
	t._sync()
	await _shot("isle_offer", dir)
	m.state.of = {}
	m.state.t = 0
	t._menu_sheet()
	await _shot("isle_menu", dir)
	t.open_sheet().close()
	HelpSheet.open(t, "honey_isle", "Honey Isle", t._game.accent)
	await _shot("isle_help", dir)
	t.open_sheet().close()
	m.state.w = 0
	m.changed.emit()
	await get_tree().create_timer(1.0).timeout
	await _shot("isle_end", dir)
	t.queue_free()
	var p := MpTable.new()
	p.req = {"mode": "host", "game": "honey_isle"}
	_full(p)
	p.match_.set_seat(1, "local")
	p.match_.start()
	await _shot("isle_pass", dir)
	p.queue_free()
	var f := _full(MpFriends.new())
	await _shot("hub", dir)
	MpHistorySheet.open(f, func(_g: String) -> void: pass)
	await _shot("history", dir)
	f.queue_free()
