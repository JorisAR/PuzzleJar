class_name ShareSheet
## "Send this to a friend": the phone's own share sheet where the browser has one, and plain buttons
## everywhere else (copy, WhatsApp, text message). Nothing here needs the system keyboard.


## `kind` is "add" (a friend code) or "join" (a table code).
static func open(parent: Control, title: String, kind: String, code: String, message: String) -> Sheet:
	var url := Net.link_for(kind, code)
	var text := "%s %s (code %s)" % [message, url, NetCrypt.pretty_code(code)]
	var s := Sheet.open(parent)
	s.dismissable = true
	s.add_title(title)
	var big := Ui.label(NetCrypt.pretty_code(code), 56, Pal.BRAND)
	s.add_item(big, 72, 6)
	s.add_text("They open the link, or type the code")
	if OS.has_feature("web"):
		var b := s.add_button("Share…", "next", Pal.BRAND, Color.WHITE, func() -> void: pass, false)
		b.pressed.connect(func() -> void:
			if not Net.native_share(message, url):
				Net.copy_text(text)
				b.text = "Link copied")
	var cp := s.add_button("Copy link", "copy", Pal.BG, Pal.INK, func() -> void: pass, false)
	cp.pressed.connect(func() -> void:
		Net.copy_text(text)
		cp.text = "Copied")
	var row := s.add_pair("WhatsApp", "", func() -> void: Net.open_whatsapp(text), "Text", "", func() -> void: Net.open_sms(text))
	s.show_up()
	return s
