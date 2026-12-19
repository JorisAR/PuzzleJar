class_name Help
## How every game is played, puzzles and table games alike, shown by HelpSheet. One shape for all of them:
##   goal   one sentence: how you win
##   how    what you do, one action or rule per line, in the order you meet them (2 to 6 lines)
##   more   optional extras you can play without knowing yet
## Voice: talk to the player ("you"), present tense, name things the way the screen does, no jargon.

const DATA := {
	"lilypad": {
		"goal": "Put exactly one frog in every row, every column and every coloured pond.",
		"how": [
			"Hold a square to place a frog.",
			"Frogs can't touch each other, not even corner to corner.",
			"Tap an empty square to cross it out. Drag to cross out several.",
			"Tap a frog or a cross to clear it.",
		]},
	"sweet_line": {
		"goal": "Fill and close every box.",
		"how": [
			"Tap a jar to send its top run of one colour onto the belt.",
			"The belt carries candy past the open boxes. A box takes candy of its own colour.",
			"Three candies close a box, and the next box drops in.",
			"If the belt fills up with candy no open box wants, it jams.",
		]},
	"jam_roll": {
		"goal": "Roll up until you reach the target size, before time runs out.",
		"how": [
			"Drag to roll.",
			"Pick up anything smaller than you. Everything you grab makes you bigger.",
			"Bigger things just block you, so come back for them later.",
		]},
	"one_thread": {
		"goal": "Draw one line that visits every square exactly once.",
		"how": [
			"Drag from the end of the line to extend it.",
			"Meet the numbered beads in order: 1, then 2, then 3.",
			"Drag back over the line to rub it out.",
		]},
	"glow_jars": {
		"goal": "Light every firefly jar.",
		"how": [
			"Light flows out from the glowing source along connected paths.",
			"Tap a tile to give it a quarter turn.",
		],
		"more": ["Every board has an answer without loops."]},
	"glow_hive": {
		"goal": "Light every firefly jar.",
		"how": [
			"Light flows out from the glowing source along connected paths.",
			"Tap a hexagon to turn it. There are six ways round.",
		],
		"more": ["Every board has an answer without loops."]},
	"spark_works": {
		"goal": "Light every bulb, with no sparks.",
		"how": [
			"Power runs from the battery along wire ends that meet. Tap a tile to turn it.",
			"A magnet with power flips every switch of its colour.",
			"Plain switches close and let power through. Switches with a white ring open and cut it.",
			"A live wire end that meets nothing sparks. Dead wires can point anywhere.",
		],
		"more": [
			"The battery, bulbs and magnets are bolted down.",
			"Some magnets must stay off, and not every tile is needed.",
			"The machine starts again from rest after every turn.",
		]},
	"hold_out": {
		"goal": "Survive the bomb storm until the clock runs out.",
		"how": [
			"Drag back from your blob and let go to fling it.",
			"You get one more fling in the air, and you can cling to walls.",
			"Bump bombs to kick them away. Terrain blocks blasts.",
			"When the sky laser or the nuke comes, the SAFE / HIDE tag says if you're covered.",
		]},
	"dig_out": {
		"goal": "Reach the buried jar before time runs out.",
		"how": [
			"You can't dig, but bombs can. Lure them down so their blasts open a way.",
			"Drag back from your blob and let go to fling it.",
			"You get one more fling in the air, and you can cling to walls.",
			"Metal shelves don't break, so find a way round them.",
		]},
	"sugar_loop": {
		"goal": "Empty every jar or seal it.",
		"how": [
			"Tap a jar to drop its top run of candy onto the belt.",
			"Candy falls into the first jar it passes that is empty, or has its own colour on top.",
			"Four of a colour seal a jar.",
			"If the belt is full and nothing on it has a jar to go to, it jams.",
		],
		"more": ["Candy never falls straight back into the jar it just left. It has to go all the way round first."]},
	"clack": {
		"goal": "Make the goal marble.",
		"how": [
			"Drag back and let go to fling a marble up the tray.",
			"Two marbles with the same number fuse into the next one up.",
			"Shots that fuse nothing add stones.",
			"A marble left below the line costs a heart. No hearts left and it's over.",
		]},
	"fuse_feud": {
		"goal": "Be the last team standing.",
		"how": [
			"Each turn, one of your blobs gets up to 3 hops and one item.",
			"Hops and throws work the same way: drag back and let go.",
			"Before moving you can tap another of your blobs to use it instead.",
			"A blob pops when it runs out of health or lands in lava.",
		],
		"more": ["A crate drops in every other round."]},
	"ant_picnic": {
		"goal": "Keep some cake until the last round is over.",
		"how": [
			"Every ant shows what it does next: an arrow is a step, red jaws are a bite.",
			"Tap a gummy, then a square to walk there.",
			"Tap an ant next to the gummy to shove it one square.",
			"Ants are gone when shoved into jam or off the blanket. Shoved into something solid, both get hurt.",
			"Tap End turn when you're done, and the ants go in order.",
		],
		"more": ["Soldier ants take two hits.", "New ants climb out of the holes along the top."]},
	"jam_spread": {
		"goal": "End with more jam on the toast than the blueberry bot.",
		"how": [
			"Drop a blob of jam on an empty square touching your own jam.",
			"Every blueberry square touching it turns strawberry. The bot does the same to you.",
			"Golden honey squares count double.",
		],
		"more": ["If one of you can't move, the other keeps going. When nobody can, it's over."]},
	"gummy_march": {
		"goal": "Get your gummy bears past the big boss fruit at the end.",
		"how": [
			"Drag to steer. Your bears shoot by themselves, in their own flavour.",
			"Only fruit of the same flavour really pops.",
			"Walk through a flavour gate to change flavour, or a number gate to change how many bears you have.",
			"Fruit that reaches you eats bears.",
		]},
	"jam_stand": {
		"goal": "Serve enough customers before closing time.",
		"how": [
			"Walk over things to use them. Bushes give fruit.",
			"A machine takes ingredients on its left pad and gives what it made on its right.",
			"Walk to the counter to serve the queue.",
			"Stand on coins to build machines, and on bells to hire helpers.",
			"Too many customers walking out ends the day.",
		]},
	"sticker_sheet": {
		"goal": "Fill in the hidden picture.",
		"how": [
			"The numbers by each row and column are its runs of filled squares, in order.",
			"3 1 means three filled, a gap, then one filled.",
			"Drag along a line to fill it.",
			"Switch to Cross to mark squares you know are empty.",
		]},
	"lunchbox": {
		"goal": "Pack every snack into the box with no gaps.",
		"how": [
			"Drag a snack to move it.",
			"Tap it to turn it. Snacks turn but never flip.",
		]},
	"nibble": {
		"goal": "Eat the whole picture.",
		"how": [
			"Tap a lane to send its front nibbler to a seat.",
			"It eats squares of its own colour that it can reach: on the edge, or next to something eaten.",
			"It keeps its seat until it has eaten its number.",
			"If every seat is taken and nobody can reach a bite, you're stuck.",
		],
		"more": ["Hold the picture to make everyone eat faster."]},
	"fade_words": {
		"goal": "Find every hidden word.",
		"how": [
			"Words run in straight lines: across, down or diagonally. Only their lengths are shown.",
			"Drag across a word to take it. Letters no word needs fade away.",
		],
		"more": ["On falling boards, letters drop into the gaps, so the order you take words in matters."]},
	"tumblers": {
		"goal": "Make every row a word.",
		"how": [
			"Spin a column up or down to turn its wheel.",
			"The first wheel is fixed.",
		]},
	"rungs": {
		"goal": "Climb from the top word to the bottom word.",
		"how": [
			"Each rung changes exactly one letter of the rung above.",
			"Every rung must be a real word.",
		],
		"more": ["Some rungs are given."]},
	"word_thread": {
		"goal": "Draw one thread through every square, so that reading along it spells the words.",
		"how": [
			"Start at the star and drag.",
			"The word lengths are your only clue. The thread spells the words one after the other.",
			"Drag back over the thread to rub it out.",
		]},
	"pairs_pyramid": {
		"goal": "Clear every card from the three peaks.",
		"how": [
			"Tap a card that nothing covers if it is one higher or lower than the top of the pile.",
			"Kings and aces count as neighbours.",
			"Stuck? Tap the deck to draw the next card onto the pile.",
			"No draws left and no card that fits: it's over.",
		],
		"more": ["The cards still to come are laid out below, so you can plan ahead."]},
	"packing_list": {
		"goal": "Fit every word into the grid.",
		"how": [
			"Tap a word, then tap where it goes.",
			"Words cross where they share a letter.",
		]},

	# --- at the table -----------------------------------------------------------------
	"jar_drop": {
		"goal": "Line up four of your marbles: across, down or diagonally.",
		"how": [
			"Take turns. Tap a column to drop a marble into it.",
			"It lands on top of whatever is there.",
			"If the jar fills up first, it's a draw.",
		],
		"more": ["With \"In a row\" set to Five you need five, which works best on the wide jar."]},
	"reversi": {
		"goal": "Have the most discs when nobody can move any more.",
		"how": [
			"Place a disc so that a line of theirs sits between it and another of yours.",
			"Every disc caught that way turns into your colour.",
			"Only moves that turn something count. Dots show where you can go.",
			"With no move you are skipped.",
		],
		"more": ["Corners can never be turned back."]},
	"jam_wars": {
		"goal": "Own every land, or the most when the last round ends.",
		"how": [
			"Place: you get armies for your lands. Tap one of yours, then choose how many.",
			"Attack: tap one of yours with 2 or more armies, then a neighbour. Roll is one round of dice, Blitz goes on until it's decided.",
			"Move: send armies once between connected lands of yours, or skip.",
			"High dice are compared. Ties go to the defender.",
		],
		"more": ["Holding a whole region gives extra armies every turn. The bonuses are under the board."]},
	"honey_isle": {
		"goal": "Be the first to reach the points goal on your own turn.",
		"how": [
			"Start: everyone places two cottages, each with a path. The second one brings its first goods.",
			"Roll: every tile with that number pays a good to each cottage on its corners, and two to each bakery.",
			"Trade: make an offer to the others, or swap 4 of a kind at the bank. Harbours are cheaper.",
			"Build: the buttons show what each thing costs. Tap one, then a glowing spot, then tap again to place it.",
			"Cottages need a path to them and two steps between them. A bakery replaces a cottage.",
			"A 7 pays nothing: anyone with more than 7 goods drops half, and the roller moves the ants. Their tile stops paying, and you take a good from someone there.",
		],
		"more": [
			"Points: cottage 1, bakery 2, longest path (5 or more) 2, most ant catchers (3 or more) 2, star card 1.",
			"Surprise cards can be played from the turn after you buy them, one per turn. Stars count by themselves.",
			"6 and 8 come up most often. The dots under a number show how often it's rolled.",
		]},
}


static func has(id: String) -> bool:
	return DATA.has(id)


static func of(id: String) -> Dictionary:
	return DATA.get(id, {})
