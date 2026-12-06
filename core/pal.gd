class_name Pal
## Every colour in the app lives here.

const BG := Color("f4f3fb")
const CARD := Color("ffffff")
const INK := Color("2d2a4a")
const MUTED := Color("76739a")
const LINE := Color("e3e1f0")
const BRAND := Color("5b54d6")
const BAD := Color("f0506a")
const GOOD := Color("35b97c")
const NIGHT := Color("1d1b3a")

## Candy colours. Ordered so the first few are the easiest to tell apart;
## each one also gets its own glyph (see Art.candy) for colour-blind players.
const CANDY: Array[Color] = [
	Color("ff6b6b"), Color("4d9bff"), Color("ffc53d"), Color("37c98b"),
	Color("a66bff"), Color("ff8fc7"), Color("22b8c9"), Color("8a6a55"),
]

## Pond tints for Lilypad.
const POND: Array[Color] = [
	Color("b4e4c0"), Color("ffe09c"), Color("ffc4bc"), Color("bfd3ff"),
	Color("dcc6fa"), Color("a9e6e6"), Color("fbc8e2"), Color("d3dba4"), Color("d2cfe0"), Color("f2c9a1"),
]
