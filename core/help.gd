class_name Help
## The "?" sheet in each game: how it plays and how you win. Keep each one short enough
## to read in a few seconds. Paragraphs are split on blank lines.

const TEXT := {
	"lilypad": "Goal: put exactly one frog in every row, every column and every coloured pond.\n\nFrogs can't touch each other, not even corner to corner.\n\nHold a square to place a frog. Tap an empty square to cross it out; tap anything else to clear it. Drag to cross out a run of squares.",
	"sweet_line": "Goal: fill and close every box.\n\nTap a jar to send its top run of one colour onto the belt. The belt carries candy past the open boxes, and a box takes candy of its own colour. Three candies close a box and the next one drops in.\n\nThe belt is small. If it fills up with candy no open box wants, it jams.",
	"jam_roll": "Goal: roll up until you reach the target size before time runs out.\n\nDrag to roll. You can pick up anything smaller than you; bigger things just block you. Everything you grab makes you bigger.",
	"one_thread": "Goal: draw one line that visits every square exactly once.\n\nThe numbered beads have to be met in order: 1, then 2, then 3 and so on. Drag from the end of the line to extend it; drag back over it to rub it out.",
	"glow_jars": "Goal: light every firefly jar.

Light flows out from the glowing source along connected paths. Tap a tile to give it a quarter turn. Every board has an answer, with no loops.",
	"glow_hive": "Goal: light every firefly jar.\n\nLight flows out from the glowing source along connected paths. Tap a hexagon to turn it (six ways round).",
	"spark_works": "Goal: light every bulb, with no sparks.

Power runs from the battery along wire ends that meet. Tap a tile to turn it. The battery, bulbs and magnets are bolted down.

A magnet with power flips every switch of its colour: plain switches close and let power through, switches with a white ring open and cut it. Some magnets must stay off.

A live wire end that meets nothing sparks. Dead wires can point anywhere, and not every tile is needed. The machine runs again from rest after every turn.",
	"hold_out": "Goal: survive the bomb storm until the clock runs out.\n\nDrag back from your blob and let go to fling it. You get one more fling in the air, and you can cling to walls. Bump bombs to kick them away.\n\nTerrain blocks blasts. When the sky laser or nuke comes, the SAFE / HIDE tag tells you if you're covered.",
	"dig_out": "Goal: reach the buried jar before time runs out.\n\nYou can't dig, but bombs can. Lure them down so their blasts open a way, past the metal shelves.\n\nDrag back from your blob and let go to fling it. You get one more fling in the air, and you can cling to walls.",
	"sugar_loop": "Goal: empty every jar or seal it.\n\nTap a jar to drop its top run of candy onto the belt. Candy rides round and drops into the first jar it passes that is empty or has its own colour on top. Four of a colour seal a jar.\n\nIf the belt is full and nothing on it has a jar to go to, it jams.",
	"clack": "Goal: make the goal marble.\n\nDrag back and let go to fling a marble up the tray. Two marbles with the same number fuse into the next one up.\n\nShots that fuse nothing add stones. A marble left below the line costs a heart; run out of hearts and it's over.",
	"fuse_feud": "Goal: be the last team standing.\n\nEach turn, one of your blobs gets up to 3 hops and one item. Hops and throws are both drag back and let go. Before moving you can tap another of your blobs to use it instead.\n\nA blob pops when it runs out of health or lands in lava. Crates drop in every other round.",
	"ant_picnic": "Goal: keep some cake until the last round is over.

Every ant shows what it will do next: an arrow is a step, red jaws are a bite. Tap a gummy, tap a square to walk there, then tap an ant next to it to shove it one square. Ants die in jam, off the blanket, or when shoved into something solid (which hurts what they hit, too). Soldier ants take two hits.

When your gummies are done, tap End turn and the ants go in order. New ants climb out of the holes along the top.",
	"jam_spread": "Goal: end with more jam on the toast than the blueberry bot.

Take turns dropping a blob of jam on an empty square touching your own jam. Every blueberry square touching your new blob turns strawberry (and the bot does the same to you). Golden honey squares count double.

If one of you can't move, the other keeps going. When nobody can, the bigger total wins.",
	"gummy_march": "Goal: get your gummy bears past the big boss fruit at the end.\n\nDrag to steer. Your bears shoot their own flavour, and only fruit of that flavour really pops. Walk through a flavour gate to change flavour, or a number gate to change how many bears you have.\n\nFruit that reaches you eats bears.",
	"jam_stand": "Goal: serve enough customers before closing time.\n\nWalk over things to use them: bushes give fruit, a machine's left pad takes ingredients, its right pad gives what it made, and the counter serves the queue. Stand on coins to build machines, and on bells to hire helpers.\n\nToo many customers walking out ends the day.",
	"sticker_sheet": "Goal: fill in the hidden picture.\n\nThe numbers by each row and column are the runs of filled squares in that line, in order. 3 1 means three filled, a gap, then one filled.\n\nDrag along a line to fill. Switch to Cross to mark squares you know are empty.",
	"lunchbox": "Goal: pack every snack into the box with no gaps.\n\nDrag a snack to move it and tap it to turn it. Snacks turn but never flip.",
	"nibble": "Goal: eat the whole picture.\n\nTap a lane to send its front nibbler to a seat. It eats squares of its own colour, but only ones it can reach: on the edge, or next to something already eaten.\n\nIt keeps its seat until it has eaten its number. If every seat is taken and nobody can reach a bite, you're stuck.\n\nHold the picture to make everyone eat faster.",
	"fade_words": "Goal: find every hidden word.\n\nWords run in straight lines: across, down or diagonally. Only their lengths are shown. Drag across a word to take it; letters no word needs fade away.\n\nOn falling boards, letters drop into the gaps, so the order you take words in matters.",
	"tumblers": "Goal: make every row a word.\n\nSpin a column up or down to turn its wheel. The first wheel is fixed.",
	"rungs": "Goal: climb from the top word to the bottom word.\n\nEach rung changes exactly one letter of the rung above, and every rung must be a real word. Some rungs are given.",
	"word_thread": "Goal: draw one thread from the star through every square, so that reading along it spells the words.

The word lengths are your only clue: the thread spells them one after the other. Drag back over the thread to rub it out.",
	"pairs_pyramid": "Goal: clear every card from the three peaks.\n\nTap a card that nothing covers if its rank is one higher or lower than the top card of the pile. Kings and aces count as neighbours. Cards that fit glow.\n\nStuck? Tap the deck to draw the next card onto the pile. The cards still to come are laid out below, so you can plan ahead. If you run out of draws with no card that fits, it's over.",
	"packing_list": "Goal: fit every word into the grid.\n\nThere are no clues: tap a word, then tap where it goes. Words cross where they share a letter.",
}


static func text_of(id: String) -> String:
	return TEXT.get(id, "")
