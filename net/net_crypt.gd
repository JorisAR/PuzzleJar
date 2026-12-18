class_name NetCrypt
## Everything that crosses a public relay is sealed first: AES-256-CBC plus HMAC-SHA256, both keyed from a
## secret that only the people who should read it hold. The relay sees topic names (hashes) and noise.

const MAX_BYTES := 60000


static func topic(kind: String, secret: String) -> String:
	return "pj1/%s/%s" % [kind, (secret + "|topic|" + kind).sha256_text().substr(0, 32)]


## Codes people read out and type: no 0/O/1/I/L, so nothing to mix up. 8 of these is about 40 bits.
const ALPHABET := "23456789ABCDEFGHJKMNPQRSTUVWXYZ"


static func new_code(n: int) -> String:
	var b := Crypto.new().generate_random_bytes(n)
	var out := ""
	for i in n:
		out += ALPHABET[b[i] % ALPHABET.length()]
	return out


## Whatever was typed or pasted, reduced to characters a code can contain.
static func norm_code(s: String) -> String:
	var out := ""
	for ch in s.to_upper():
		if ALPHABET.contains(ch):
			out += ch
	return out


static func pretty_code(c: String) -> String:
	return c.substr(0, 4) + "-" + c.substr(4) if c.length() > 4 else c


## A short code is guessable offline, so make each guess cost: thousands of hashes per try.
static func stretch(code: String, purpose: String) -> String:
	var h := ("pj-%s|%s" % [purpose, code]).sha256_text()
	for i in 3000:
		h = (h + code).sha256_text()
	return h


static func random_hex(bytes: int) -> String:
	return Crypto.new().generate_random_bytes(bytes).hex_encode()


static func seal(secret: String, msg: Dictionary) -> PackedByteArray:
	var plain := var_to_bytes(msg) # no objects, so reading it back can never run anything
	var pad := 16 - plain.size() % 16
	for i in pad:
		plain.append(pad)
	var crypto := Crypto.new()
	var iv := crypto.generate_random_bytes(16)
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_ENCRYPT, (secret + "|enc").sha256_buffer(), iv)
	var body := iv + aes.update(plain)
	aes.finish()
	return body + crypto.hmac_digest(HashingContext.HASH_SHA256, (secret + "|mac").sha256_buffer(), body)


## {} when the data is not ours (wrong key, damaged, or noise from someone else on the relay).
static func unseal(secret: String, data: PackedByteArray) -> Dictionary:
	var n := data.size()
	if n < 64 or n > MAX_BYTES or (n - 48) % 16 != 0:
		return {}
	var body := data.slice(0, n - 32)
	var crypto := Crypto.new()
	var mac := crypto.hmac_digest(HashingContext.HASH_SHA256, (secret + "|mac").sha256_buffer(), body)
	if not crypto.constant_time_compare(mac, data.slice(n - 32)):
		return {}
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_DECRYPT, (secret + "|enc").sha256_buffer(), body.slice(0, 16))
	var plain := aes.update(body.slice(16))
	aes.finish()
	if plain.is_empty():
		return {}
	var pad := plain[plain.size() - 1]
	if pad < 1 or pad > 16 or pad > plain.size():
		return {}
	plain.resize(plain.size() - pad)
	var v: Variant = bytes_to_var(plain)
	return v if v is Dictionary else {}
