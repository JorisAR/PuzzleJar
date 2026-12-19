# PuzzleJar: design notes (first draft)

**One line:** a jar of bite-sized puzzles. Solve one, earn a marble, drop it in the jar.

Godot 4.7, portrait phones first, web second. Compatibility renderer everywhere.

## Pillars

1. **Thirty seconds to fun.** Tap a game, set the slider (or Continue), play. No menus between levels.
2. **One rule per game.** It fits on one line under the title.
3. **Everything answers your finger.** Every tap gets motion and sound straight away; animation rarely blocks input.
4. **Never unfair.** Boards are generated, and checked, before you see them.

## The loop

Home -> pick a game -> solve -> a marble drops into the jar -> Next puzzle.
36 marbles fill a jar; full jars go on the shelf (Shelf button on home: every jar drawn still on wooden
planks, tap one to take it down and shake it). Jars filled before the shelf kept marbles are rebuilt
from the solve history, ordered by when each puzzle was last opened. The jar is a small physics toy:
tap it to shake it, tilt the phone to slosh it.

## Games

| Game | Rule | Twist | What the generator guarantees |
|---|---|---|---|
| **Lilypad** | One frog per row, column and pond; frogs never touch | Hold to place a frog, tap to cross out or clear, drag to cross out; clashing frogs look sad | Exactly one solution (ponds are repaired until unique) |
| **Sweet Line** | Pop candy out of mixed jars; the belt carries it to matching boxes | The belt *is* the spare space, and it is small | Solvable; belt sized by simulated play |
| **Jam Roll** | Roll over anything smaller than you; reach the target size in time | One thumb, fixed camera, picnic blanket | Enough small stuff at every size to pass the target (time is not proven) |
| **One Thread** | One line through every square, beads in order | Walls at some difficulties | At least one solution (built from a real full-board path) |
| **Glow Jars** | Turn tiles until every firefly jar is lit | Light visibly flows outward | Solvable, no loops (built from a spanning tree) |
| **Glow Hive** | Glow Jars on hexagons (6 turns per tile) | Same scene, `hex` when the id is `glow_hive` | Same spanning-tree guarantee |
| **Spark Works** | Turn tiles to light every bulb; powered magnets flip their switches | A relay chain that clicks along; trap magnets must stay off; live loose ends spark; spare tiles | Exactly one working machine from Medium up, and every answer needs the whole relay chain (solver-checked) |
| **Pairs Pyramid** | Clear three peaks of cards: take an uncovered card one rank above or below the pile's top card | Deck of draw cards laid face up below so it's all planning; kings and aces touch (option); covered cards are dimmed, not hidden | Solvable: a solver (capped by node count) finds a winning line for every deal. Hint re-solves from where you are |
| **Sticker Sheet** | Nonogram: clues count filled runs | Solving peels off a coloured sticker | Exactly one answer, reachable by line logic alone (cells given away where it sticks) |
| **Lunchbox** | Pack every snack into the box, no gaps | Drag to move, tap to turn; spare snacks and sauce cups later | Solvable with turns only (the box is cut into the pieces) |
| **Nibble** | Send nibblers to eat the picture from the outside in | Few seats; a nibbler sits until it's eaten its fill, one bite at a time | Sending lane fronts in the generator's order (waiting for the eating to stop) always clears it |
| **Fade Words** | Find hidden words in straight lines | Only lengths are shown; letters no word needs fade. From Medium, letters fall and order matters | Every letter is in a word; falling boards clear in the generator's order |
| **Tumblers** | Spin columns until every row is a word | First wheel pinned | Exactly one set of turns makes common words |
| **Rungs** | Change one letter per rung, top word to bottom | Typed on an on-screen keyboard | Ladder is a shortest one; rungs given until only one ladder of common words fits |
| **Word Thread** | One line through every square spells the words | One Thread's path, with word lengths as the clue | Built from a real full-board path |
| **Packing List** | Fit every word into a criss-cross grid, no clues | Tap a word, then its spot | Exactly one way to fit them (letters written in where needed) |
| **Ant Picnic** | Keep some cake until the last round | Every ant shows its next move; you shove them into jam, off the blanket or into each other | A beam search found a win; doing nothing loses; casual-bot win rate near the target |
| **Jam Spread** | Out-jam the blueberry bot on a hex slice of toast | Jam must touch your own; touching enemy squares flip; honey counts double | Point-symmetric board; bot strength (search depth + slop) set by difficulty |

Themes, names and art are our own; only genre-level mechanics are shared with other games.

### Sugar Loop

- Every jar hangs off one looping belt. Tapping a jar pops its top run onto the belt.
- A belt candy drops into the first jar it passes that is empty or has its own colour on top. Four of a
  colour seals the jar. Belt full with nowhere to go = jammed.
- So belt direction and jar order matter, and when a jar empties, whoever comes round first gets in.
- Generator: smallest belt a solver can manage, widened until a simulated casual player jams about as often
  as the difficulty asks. The solver models the settled game, and jar order is belt order.
- "Tightest" is found by walking down from a roomy belt; one failure gets a second look with 3x the
  search budget before it counts. It's as tight as a hard search finds, not a proof.
- Twin jars: some colours get two jars (8 candies), so a candy may have two homes. Auto adds them from
  difficulty 7; the Twin jars option forces None / Some / Half / All.
- Belt room option: Tight (= tightest), Snug (tightest + 1), Roomy, Huge, or Auto (casual-jam tuning).
  Snug is last only because option choices are append-only.
- Up to 10 jars sit inside a closed rectangle belt. More jars use a snake: lanes of up to 6 jars with
  U-turns, and the open end dives into a tunnel that comes back out at the start (dotted trail, candies
  hidden while underground). This keeps 16+ jars on a phone screen. Generator `gen` is 2.

### Pairs Pyramid (`games/pyramid`)

Cards are shared: `core/deck.gd` (a card is an int 0..51; rank, suit, seeded shuffle, `adjacent`) and `ui/card_art.gd`
(`CardArt.face`, `CardArt.back`, `CardArt.pip`, any size). Other card games should use these.

Tri-Peaks as a puzzle. Layout, solver and deal generator in `pyramid_gen.gd` (28 board cards in rows of
3/6/9/10, `spot()` gives each one's position, `cover_mask()` what sits on it). The scene keeps the round as a
list of moves (board index, or -1 for a draw); state, undo and resume are all that list.

- **Difficulty** is the stock size (23 draws down to 13). Deals are shuffled until the DFS solver (memo of
  dead states, 3000-node cap so it stays deterministic) finds a win; a very tight deal widens the stock.
- **Hint** solves from the current position; if there is no way through it says to undo.

### Spark Works (`games/spark_works`)

Glow Jars' turning tiles, wired into a relay machine. Rules and generator in `spark_board.gd`, scene in
`spark_works.gd`.

- **Parts:** wires and switches turn; the battery, bulbs and magnets are bolted down (one end each,
  except the battery). Power passes where two tile ends meet.
- **Relays:** a magnet with power flips every switch of its colour. Plain switches close; ringed ones
  open. Colours also get a glyph.
- **Run from rest:** after every turn the machine restarts with all magnets off and runs in ticks
  (power spreads, magnets that got power flip their switches, again) until it settles. Changes animate
  at the tick they settle, so a finished relay chain clicks along one stage at a time. If it never
  settles (a magnet cutting its own power) those magnets buzz and it can't be solved.
- **Solved:** settled, every bulb lit, no sparks. A spark is a live end that meets nothing; dead tiles
  may point anywhere, so not every tile is part of the answer (unlike Glow Jars).
- **What's different from Glow Jars:** spare tiles that look like the real ones, bolted-down parts,
  trap magnets whose socket faces the machine but must stay unpowered (their ringed switch sits on the
  way to some bulbs), decoy switches, and the live/dead sealing rule.
- **Generator:** grows the machine from the battery stage by stage (stage k's magnet hangs off stage k;
  its switch opens the way into stage k+1), turns dead ends into bulbs, adds traps, fills the rest with
  spare tiles drawn from the machine's own shapes, scrambles. Then a solver (tries every set of magnets,
  grows the live part tile by tile, prunes on reachability) must finish within 60k nodes and find only
  machines with exactly the intended magnets on; from Medium up there must be just one. Cramped boards
  drop a trap, then a relay, after 30 failed tries. ~0.3 s worst case at Fiendish on desktop.
- Not proven: how hard it feels to a person. Difficulty is size, relay depth, traps, spare tiles and
  decoy switches; the solver's node count (12 at Gentle to ~850 at Fiendish) is only a rough guide.
- Hint: sets the wrong machine tile nearest the battery and pins it.
- `spark_check` (below): generator stats, solver agreement, repeatability, and hint-only playthroughs.

### Clack

Untimed arcade. Fling marbles up a tray; equal numbers fuse into the next; make the goal marble. A run of
shots that fuse nothing drops a stone. A marble left below the line costs a heart. Poppers burst, rainbows
fuse with anything, fusions crack nearby stones. Seed fixes the layout and the marble queue.

### Gummy March (`games/gummy_march`)

Arcade runner with real choices. Drag to steer a squad of gummy bears up a track; they fire jelly beans.

- **Flavour:** the squad is one flavour (strawberry, blueberry, lemon, lime, grape = `Pal.CANDY` 0-4).
  Shots only properly pop fruit of that flavour; wrong-flavour shots chip (40% at Gentle, 12% at Fiendish).
- **Gate pairs span the track**, so you always walk through one. Flavour gates change what you are;
  number gates (+n, −n, ×n) change headcount. Shots that hit a number gate pump it (+1 each, getting
  dearer); flavour gates let shots through. Fire rate grows with √bears, so flavour beats headcount.
- Fruit within range of the squad walks at it; anything that reaches the line eats bears (1/3/7 by size).
- **Boss:** a big fruit with flavour layers parks, then creeps down while flavour-gate pairs keep coming.
  Be the right flavour for each layer before it reaches you.
- **Generator** (`march_gen.gd`): lays out gate pairs, waves (some switch flavour halfway) and the boss,
  then runs a coarse model over every route at once (routes merge on bears + flavour): a damage budget
  per wave for its time in range, a greedy boss fight. Toughness is binary-searched until the share of
  winning routes matches the difficulty (80% at Gentle down to 2% at Fiendish); at least one route always
  wins in the model. Aim isn't proven: the model assumes 50-80% of fire lands, and pumping gates is bonus.
- Option: Pace (applied after tuning, so Relaxed really is easier). Continue starts the level over.
- `harness -- gummy [difficulty]`: model stats, then a simple bot plays the real scene.

### Jam Stand (`games/jam_stand`)

Walk-only shop runner, about two minutes a shift. Rules in `stand_sim.gd` (no drawing), scene in `jam_stand.gd`.

- **Walk over things:** bushes / trees / vines / cane give raw items; a machine's left pad takes the
  ingredients it needs, its right pad gives what it made; the counter strip serves anyone in the queue;
  the bin takes the top item. Bushes, bin, blueprints and helper bells need you to stop on them briefly,
  so brushing past never costs anything.
- **Recipes:** Juicer (grape → juice), Lemonade stand (lemon + sugar), Jam pot (strawberry + sugar),
  Oven (jam + blueberry → tart), Freezer (lemonade + grape → sorbet). 1 machine at Gentle, 5 at Fiendish.
- **Building:** each machine is offered on two spots; stand on the coin of the one you want (the other
  vanishes, refunding anything poured in). Costs rise per build.
- **Helpers:** stand on a machine's bell to hire one. It keeps that machine's inputs topped up, fetching
  from bushes or other machines' trays, at 60% of your speed. Rising cost.
- **Weather:** changes every ~30 s with a forecast in the HUD. Rain: bushes regrow twice as fast, everyone
  walks 15% slower. Heatwave (Easy+ upward): customers lose patience 40% faster and order more drinks.
- **Stack:** up to 10 (Gentle) to 6 (Fiendish) items on your back. Option "Stack order: Top only" makes
  pads use only the top item (last in, first out): a harder way to play, applied after tuning.
- **Win / lose:** serve the target before closing; lose at too many walkouts or at closing time.
- **Generator:** lays out the field (counter at the bottom, machine spots, bushes mostly far away, ponds and
  hedges that never cut anything off), the weather and the customer schedule. A **handicapped bot** then
  plays the real rules to closing: 75% speed, a wobbly heading, ~1 s to react after every stop (+0.5 s when
  the target is off screen) and the same dwell rules. If it lets too many customers walk out, customers get
  calmer and sparser and it plays again. The target is 55% (Gentle) to 90% (Fiendish) of what it served.
  Not proven: anything about a specific human; the bot's route is greedy, not optimal.
- Map is always full width; taller maps scroll vertically, with edge arrows for off-screen finished goods
  people ordered, and for the counter when you carry something wanted.
- `harness -- stand [difficulty]`: generator stats, then the bot plays the real scene. `-- stand 8 dbg`
  logs every decision the bot makes.

### Sweet Line in detail

- Tapping a jar pops its **top run** of one colour onto free belt slots.
- The belt loops past the open boxes. A matching candy hops in by itself.
- Three candies close a box; the next one drops in. Upcoming boxes are previewed.
- Belt full and nothing on it wanted = jammed: undo one step or retry.
- The belt speeds up when there is nothing useful to tap.
- Dials: colours, jars, open boxes, belt size, wrapped mystery candies (from difficulty 6).

### Hold Out and Dig Out (`games/crumble`)

Arcade bomb survival on destructible terrain. One engine, two rule sets.

- **Hold Out:** survive a timed storm on a tower, islands, hill or bridge above lava.
- **Dig Out:** you can't dig, bombs can. Lure them down past metal shelves to the buried jar.
- **Blob:** drag back and release to fling (time slows while aiming, limited), one extra fling in the
  air, clings to walls, kicks bombs by hitting them. "Thumb controls" in the puzzle sheet swaps to
  drag-to-run / flick-to-jump.
- **Bombs:** Pop, Dart (contact), Drill, Cluster, Bouncer, Gum (adds terrain). Terrain always blocks blasts.
- **Set pieces:** the sky laser sweeps the whole screen and the nuke hits whatever it can see. Neither can
  be outrun; a SAFE / HIDE tag says whether you're covered.
- **Terrain:** 4 px signed-distance bitmap, drawn crisp by a shader, read directly by physics. Coarse blocks
  flood-fill for pieces that came loose; those fall as rigid bodies and weld back when they rest.
- Seeds fix the world and the storm (types, times, positions). Aimed bombs still follow the player.

### Fuse Feud (`games/feud`)

Turn-based blobs versus robots on Hold Out's terrain. Last team standing wins; no clock by default.

- A turn is up to 3 hops plus one item. Hops and throws are both drag-back-and-let-go, starting on your blob
  (or anywhere, with "Aim from anywhere"). Before moving you may tap another of your blobs to use it instead.
- Items: Pop and Dart (endless), Drill, Cluster, Bouncer, Gum, Sky laser, Nuke, Zip (teleport), Snack (heal).
  Laser, nuke and Zip are tap-a-spot then confirm. Crates drop every other round; barrels explode.
- Maps: Hills, Islands, Cavern, Forts in three sizes, built by `feud_map.gd`. Lava rises after round 10.
- Camera follows the action until you drag, pinch, or use the minimap; the target button toggles close / whole map.
- Bots (`feud_ai.gd`) solve throws for each foe, play them through `sim_shot` (the aim guide's own prediction)
  and score harm done minus harm taken. Difficulty sets hand shake, places considered, items, health and numbers.
- Continue restores the battle from the last moment it was calm on your turn (terrain is zstd'd, 30-70 KB).

### Ant Picnic (`games/ant_picnic`)

Telegraphed-move tactics on a 6×8 picnic blanket: ants march on a two-square cake and show every move first.

- Rules in `ant_sim.gd` (no drawing; the generator, solver, hint and scene all use it). A round: each gummy
  walks up to `move` squares, then may shove one neighbouring ant a square away. Then ants act in order,
  each doing what its arrow showed (step, or bite whatever is there). Shoved ants keep their arrow, so a
  shove can turn a bite onto another ant. Jam and the blanket's edge kill; bumping into anything solid
  costs both sides a health. Soldier ants (red, helmet) have two. New ants climb out of the marked holes.
- `ant_gen.gd` builds candidates, throws away any where resting every turn wins, then keeps the one whose
  casual-bot win rate (best of three random turns a round, judged after the ants move) is nearest the
  target, as long as a beam search (`solve`) finds a winning line. The hint runs the same search from the
  current board. Undo is per action; ending a turn is one step too.

### Jam Spread (`games/jam_spread`)

Strawberry (you) against a blueberry bot on hexagons. Drop jam on an empty square touching your own jam;
every blueberry square touching it turns strawberry. A side with no move passes; when neither can move,
the bigger total wins (honey squares count 2). `jam_board.gd` has the rules, the point-symmetric layout
(holes and honey come in mirror pairs) and the bot: alpha-beta to `depth` plies on score difference plus a
little mobility, with Gaussian slop on each root move. Undo takes back your move and the bot's reply.

### Sticker Sheet (`games/sticker_sheet`)

- Drag along a row or column to paint (the stroke locks to the first direction moved; dragging back
  un-paints). The Fill / Cross toggle sits under the board; right-click always crosses.
- Pictures: generated "critters" (lopsided blobs with eye holes, `Pixels.critter`: a mirror image whose
  right half drifts 35-60%, since a perfect mirror gives half the puzzle away) or hand-drawn treats
  (`core/pixels.gd`, shared with Nibble). Auto uses treats at 6-8.
- `nono.gd`: a DP line solver run to a fixpoint. The generator keeps the critter that leaves fewest
  unknowns (24 tries), then gives away cells until the line solver finishes. So: unique, no guessing.
- Options: pictures, critter size, point out mistakes, cross out finished lines.

### Lunchbox (`games/lunchbox`)

- `lunch_gen.gd` cuts the box (minus sauce-cup holes) into polyominoes: grow from the most hemmed-in
  free cell, fold stubs into neighbours, retry if more than a third are straight bars. Spare pieces are
  random blobs added on top. Pieces turn, never flip.
- Not checked: how many other ways a box can be packed (easier than intended, never harder).
- Hint places one piece where the generator had it and bumps anything in the way back to the tray.

### Nibble (`games/nibble`)

- Picture: nested swirls (posterized noise laid over rings, so outer bands wrap inner ones and must be
  eaten first; curated palettes whose neighbouring bands differ in hue) or a treat on sky and tablecloth
  (the two soft colours furthest from the treat's own), 10-26 cells wide (Swirl size option up to 36).
- Rules (`nibble_sim.gd`): a cell is exposed on the edge or next to an eaten cell. Time runs in steps:
  each step every seated nibbler, in arrival order, bites the exposed cell of its colour that has been
  exposed longest, until its count is used up, then leaves. All seats waiting and nobody able to bite =
  too full (undo or retry).
- The scene runs steps on a clock (Eating speed option: Normal 75 ms, Slow, Fast, Bite by bite);
  holding the picture eats 4x faster. Seats stay busy while nibblers eat, so sending fast doesn't help.
  Moves are saved as [lane, step], so Continue and undo replay to the exact moment.
- Generator plays a sim with fewer seats than the player gets, never giving the last free seat to a
  nibbler that would wait, and deals that order into 2-5 lanes. It builds up to `tries` deals and keeps
  the one a casual bot (sends a front that can eat its fill, 15% of the time any front, parks a random one
  when nothing fits) wins closest to the target: 97% at Gentle down to 32% at Fiendish.
  Measured over 16 seeds: a spammer wins ~19% at 10 and ~35% at 8; a careful greedy player ~70% at 10.
  Greedy is strong here because eating something reachable never hurts; the real decisions are which
  blocked nibbler to park.
- Hint: depth-first search over lane fronts (1500 sims) from the settled board, flashes the first lane.

### Word games (`games/words`)

- Word lists (`core/words.gd`, built by `tools/build_words.py`): `answers.txt` is ~5,900 common words
  (3-8 letters; google-10000-english minus swears and touchy words, kept only if ENABLE knows them),
  which generators build from. `accept.txt` is ENABLE (public domain), 3-8 letters, ~80k words: anything
  in it counts when the player makes it. Rebuilding either list changes puzzles, so bump `gen`.
- Wins are checked by rule, not against the stored answer: any rows / ladder / thread / filling made of
  real words counts. The generators only promise uniqueness among common words.
- **Fade Words:** still boards lay a few crossing words, then cover each uncovered square with a line
  through it (patterns matched against the list). Falling boards are grown backwards from an empty box:
  the shortest column must be filled next, and a column left 1-2 short needs room for an across word.
  Short searches (250 nodes) with many restarts; the search is heavy-tailed. "Stuck!" shows when no word
  is straight; the hint does a small search for a word that still lets the board clear.
- **Tumblers:** the count runs over every set of turns with prefix pruning; deals that already show a
  word in some row are thrown away.
- **Rungs:** one-letter-change graph per length over the common list (bucketed by wildcard). Ends come from
  the most common part of the list; `_ways` counts shortest ladders through the given rungs.
- **Word Thread:** spell check (Auto: on to Hard) refuses a step when no word of that length starts so.
- **Packing List:** grown with crossword spacing (words touch only where they cross) in a 6-9 square box,
  then trimmed. Solver picks the slot with the fewest words that fit.

## Multiplayer (`net/`, `mp/`, `ui/mp_*.gd`)

Friends and tables with no server of our own. Everything rides on public MQTT brokers over WSS (plain
`WebSocketPeer`, so web/PWA and Android behave the same). Android needs `permissions/internet=true` in the preset.

- **Transport** (`net/`): `NetTransport` is the pipe (topics in, bytes out, best effort). `MqttTransport` is a
  hand-rolled MQTT 3.1.1 client for one broker. `MultiTransport` runs all `MqttTransport.BROKERS` at once,
  publishes to every one that is up and drops repeats by message id. Failing over from one broker to the next
  split friends across brokers (found in a two-tab web test), so it is "all at once" instead.
  `LoopbackTransport` is the in-process one for tests (it can drop every n-th message).
- **Privacy** (`NetCrypt`): topics are hashes of a shared secret; payloads are AES-256-CBC + HMAC-SHA256 under keys
  from that secret. Brokers see noise. State travels as `var_to_bytes` (ints stay ints, no objects).
- **Friends** (`Net` autoload, `user://friends.cfg`): an install has a 12 hex id + a name. "Add friend" makes a code
  (my id + a fresh secret) and keeps listening on it; the friend pastes it and says hi on that channel; I add them
  back. Both online once. Presence is a hi every 20 s (online = heard in the last 55 s). Rooms are separate
  random keys sent in an invite over the friend channel, so a table of 4 is the same as a table of 2.
  Nothing connects until a screen calls `Net.acquire()`; the last `release()` closes it. No push when the app is shut.
- **Games** (`MpGame`): pure rules on a plain Dictionary: `new_state(players, seed, first, options)`, `turn` / `actors`
  (more than one seat may have something to do), `apply` (strict: hosts call it on whatever arrives, and a refused move
  changes nothing), `winner`, `standing`, `bot(level)`, `options()`, `make_view()` returning an `MpView`. Listed in
  `MpGames.all()`. Set `hidden` when seats have secrets: `view_state(s, seat)` then decides what a seat is told, and the
  host sends every guest their own copy. It must give the same answer when fed its own output.
- **Table** (`MpMatch`): host is authoritative: validates moves, runs bots, numbers states with a version. Clients
  send moves and draw what comes back. Lost messages: stale versions are ignored, the host says its version every
  3 s and a lagging client asks for a resync, a move is resent until the version moves. `PROTO` must match at both ends:
  raise it when the messages or a game's state change shape (and the game's `gen`, so kept tables are dropped).
- **Seats**: online person (or still open), bot with its own strength, another person on this device, or nobody; each has
  a colour. Who sat where is remembered per game (`Save.mp_setup`), as are the options (`mp_<id>`).
- **One device, several people**: open games just carry on with the next player. Games with secrets put up a "Pass to ..."
  cover first; one tap takes it away.
- **Table screen** (`MpTable`): laid out like a puzzle: back, title, whose turn, clock, "?", settings (Leave is in there),
  one line that says what to do. The result is a sheet: standings, marble, Rematch, Change table. A table without online
  players is kept when you leave (`Save.mp_tables`) and shows up as "Carry on" in the hub.
- **History** (`MpHistory`, `user://mp_history.dat`): the last 500 results, with a head-to-head per friend.
- **Marbles**: a win with at least one bot or online person at the table earns one in that game's colour. Saved as
  `MpGames.MARBLE + index`; look colours up with `Games.marble()`.
- **Pace**: nobody waits for decoration. Bots answer in 0.2-0.5 s and a tap on the board hurries them, animations stay
  under 0.4 s and never block input, an unanswered offer is a no after 12 s.
- **Honey Isle** (`honey_isle.gd` rules, `isle_map.gd` geometry, `isle_bot.gd`, `isle_view.gd`, `isle_art.gd`,
  `goods_row.gd`): settle, trade and build for 2-4, with our own names for everything. Trading is an offer to everyone
  (first yes gets it, those who can't pay are never asked), the bank at 4:1 and harbours at 3:1 / 2:1. Building is two
  taps: the spot, then the spot again. Options: points, shuffled or classic island, trading, fair dice, friendly ants.
  Bots see only what a player would. Hard wins about 42% against two Normals (33% would be even), in about 23 rounds.
- **Jam Wars** (`mp/jam_wars.gd`, `risk_map.gd`, `risk_view.gd`): Risk for 2-4 on 24 lands (5x5 grid, pond in the
  middle, bridge over it, four regions worth +3/+3/+4/+4). Lands are dealt evenly; turn = place income
  (max(3, lands/3) + regions) / attack freely (Roll = one round of dice, Blitz = until decided; attacker 3 dice,
  defender 2, ties to the defender; a conquest moves half in) / one move between connected lands. No cards yet.
  Last one standing wins; after 24 rounds (an option) the bigger empire wins. Dice come from a generator stored in the state so a
  move is a pure function of it. Bots (Easy/Normal/Hard) score attacks by odds, regions held and eliminations; Hard
  beats Easy 18/24 and Normal 15/24 in 2-player games (`mp_check`).
- **Not done yet:** 2v2 teams, host migration, chat,
  QR codes, Android device test, per-broker health in the UI.
- `mp_check` (below): crypto, multi-relay dedupe, rules, bots, friends + a full match over loopback with and without
  message loss, and with `-- live` over the real brokers. `-- shots <dir>` makes screenshots.

## Options

Each game lists rows in `_options()` (`Rules.row`); picks are packed 3 bits per row into one int, 0 = default.
They're part of a puzzle's identity: saves, history and codes carry them (`SU5-K3F9QX-2A`), and best scores only
compete under the same options. Rows and choices are append-only. `rules()` gives the changed ones, `tuned(params)`
lays them over a difficulty's parameters.

## Seeds, difficulty, history

- A puzzle is (game, difficulty 1-10, seed, options). Code: `LP7-K3F9QX`. See `core/puzzle.gd` for the rules
  generators must follow; bump a game's `gen` in `core/games.gd` whenever its output changes.
- Every puzzle opened is recorded (cap 2000 per game, unsolved oldest dropped first) and can be replayed
  from Past puzzles or by code. Continue restores the moves too (`_state` / `_resume`), and the last 300
  undo steps (a game returns its live stack from `_undo_stack()`), except in the bomb games and Jam Roll,
  which start the same level over.
- The header shows a play timer (games with tools; arcade games have their own HUD) and a "?" sheet
  with the rules from `core/help.gd`: every game, puzzle or table, has the same three parts (goal, how, good to know)
  and one sheet (`HelpSheet`) shows them, scrolling when they don't fit.
- Hints are locked every round: the first asks, the rest don't, and the total shows on the win sheet.
- Sticks stay where you first touch; "Sticks follow thumb" in Settings brings back the trailing kind.
- A puzzle earns its marble once. Replays keep the best time.
- Difficulty is measured, not just sized: Lilypad rates the deductions needed, Sweet Line tunes the belt
  until a simulated casual player jams 0-88% of the time, Jam Roll scales target and slack, One Thread
  and Glow Jars scale size (and walls).

## Web updates

Godot's service worker serves its saved copy first, and a new version waits until every copy of the page is closed. On a
phone that can take for ever, and Chrome never finishes its own update check while the game runs (`registration.update()`
just hangs). So we do it ourselves: `release.ps1` stamps the page and `version.txt` with the build number, and
`tools/web_update.js` compares the two at the start and whenever the app comes to the front, fetches what's new, and
`main.gd` reloads as soon as you are on the home screen. `release.ps1` also patches the exported worker so it never fills
a new cache from the browser's old one.

## Android

`export_presets.cfg` preset "Android": arm64 APK, debug-signed, no Gradle. Package id
`com.puzzlejar.app` is a placeholder; settle it before publishing. Play Store needs a Gradle AAB and a
release keystore.

```
godot --headless --path . --export-debug "Android" build/android/PuzzleJar.apk
```

## Look

- Flat, soft, rounded. Cool off-white background, deep indigo ink, one accent per game.
- Rubik Bold/Regular (SIL OFL). Nothing else.
- All art is drawn in code (`_draw`, baked primitive meshes) and all sound is synthesised, so
  everything stays sharp, tiny and easy to re-tint.
- Every candy colour also has its own glyph.

## Motion (`core/fx.gd`)

| Verb | Use | Feel |
|---|---|---|
| `pop_in` | things appearing | back-ease, 0.38 s, lightly staggered |
| `punch` | success, contact | elastic squash |
| `shake` | refused input | four quick swings |
| `hop` | win waves | quick up, bounce down |
| `slide_in` | titles, buttons | back-ease |
| `damp()` | things that chase (thread head, camera) | exponential |

Most motion is 200-400 ms and only touches transform or alpha. "Less motion" in settings shortens
everything and trims confetti.

## Layout

Base 720x1280, `canvas_items` + `expand`. Content sits in a centred column (max 680 wide). Wide
windows get a two-pane home. Notches and home bars go through `Ui.insets()`.

## Code map

```
main.gd            screen stack + circle-wipe transition
core/  deck pal games puzzle rules save sfx fx stick colours, registry, seeds + codes, options, storage, audio, motion
core/help.gd       the "?" text for each game: goal, how, more
ui/    ui icons art card_art juicy_button sheet confetti jar_view game_card game_screen step_slider history_list
       history_sheet start_sheet options_sheet choice_row home shelf help_sheet scroll_box
ui/mp_*            multiplayer hub, table and history; seat_sheet color_row standings belong to them
mp/                table games: rules, bot and view per game; mp_match runs a table, mp_history remembers it
net/               relays, encryption, friends
games/<id>/        one scene + one script per game; generators / props beside them
tools/harness      dev-only: generator checks, scripted playthroughs, screenshots
```

**Adding a game:** make a scene extending `GameScreen`, implement `_setup`, `_start`,
`_layout_play`, `_describe` (it must work off-tree), optionally `_options`, `_state`/`_resume` and
`_undo_stack`, call `win()` / `lose()`, append one entry to `core/games.gd` (LIST and HOME), a card drawing in
`ui/game_card.gd` and a help text in `core/help.gd`.

**Adding a table game:** rules in `mp/<id>.gd` (extends `MpGame`), a view (extends `MpView`), append it to
`MpGames.all()`, a help text, and checks in `tools/mp_check.gd` (options, the screens and store / resume are covered for
every game in the list already).

**Battery:** the app runs in low-processor mode, so a frame is only drawn when something changed.
Don't `queue_redraw()` every frame unconditionally: wrap it in `Fx.lively(busy)`, where `busy` is true
while something moves on its own (a sim running, pieces flying, a bot thinking). Ambient touches
(blinks, pulses, bobbing) then play for `Fx.IDLE_SECS` after the last touch and hold still after that.
Anything that really moves in the game (belt candies, walking props) is never idled.
When nothing is drawn, main.gd also drops the loop to 20 ticks a second. A property you set every frame
counts as a change even when the value is the same (`SubViewport.render_target_update_mode` did).

**Testing** (`godot` = the 4.7 binary):

```
godot --headless --path . res://tools/harness.tscn -- gen
godot --headless --path . res://tools/harness.tscn -- feud
godot --headless --path . res://tools/harness.tscn -- opts
godot --headless --path . --resolution 720x1280 res://tools/harness.tscn -- edge
godot --path . res://tools/harness.tscn -- play [game ids] [difficulty]
godot --headless --path . res://tools/proto_check.tscn     # Sticker Sheet, Lunchbox, Nibble, Glow Hive, Ant Picnic, Jam Spread
godot --headless --path . res://tools/word_check.tscn [-- seeds]   # word game generators + scene playthroughs
godot --headless --resolution 720x1280 --path . res://tools/spark_check.tscn   # Spark Works
godot --headless --resolution 720x1280 --path . res://tools/pyr_check.tscn     # Pairs Pyramid
godot --headless --path . res://tools/mp_check.tscn [-- live]                   # multiplayer: crypto, rules, bots, friends, match, every table screen
godot --headless --path . res://tools/compile_check.tscn   # every script loads
godot --headless --path . res://tools/harness.tscn -- sugarexit   # a candy never falls back into the jar it just left
godot --path . --resolution 720x1280 res://tools/spark_check.tscn -- shots <dir>   # Spark Works screenshots
godot --path . --resolution 720x1280 res://tools/word_check.tscn -- shots <dir>   # word game screenshots
```

## Next

1. Playtest the difficulty curves on real people.
2. Daily jar: one seeded level of each game per day, with a streak.
3. Ghost-finger tutorial on level 1 of each game.
4. More flavours: merge, word bites, gravity blocks.
5. Jam Roll: more maps (desk, garden), critters worth chasing.
6. Shipping: web and Android exports, store icons, haptics tuning on real devices.
7. Lunch Line (Tactics): a lane card battler against a bot. Snacks played into three lunch-tray lanes
   fight what's across from them; win two lanes.

## Friends hub, codes and relays (v2)

- **Hub** (`ui/mp_friends.gd`): game tiles (each `MpGame` draws its own `draw_icon` and has an `accent`), friends list,
  Add friend / Join a table. Text entry is `TextEntry.ask` (system keyboard; code fields normalise input).
- **Friend codes**: `Net.new_invite()` gives an 8-char code; the other side `Net.join_with_code`. The hello travels as a
  *retained* sealed message on a topic derived from the code, and the answer likewise, so neither side needs to be online
  at the same time. Links `#add=CODE` / `#join=CODE` (web) feed the same path (`Net.take_link`).
- **Table codes**: 7 chars, first char = index of the game in `NetCrypt.ALPHABET` (`MpGames.code_char/game_of_code`);
  the room key is the stretched code. Lobby shows Share/Copy; friends can be invited into it.
- **Relays**: `MultiTransport` uses every relay at once. Public MQTT brokers plus optional own relay
  (`net/relays.gd` `OWN`, server in `relay/`: Node `relay.mjs` or Cloudflare `worker.js`). Status sheet lists each one.
- **Reversi** (`mp/reversi.gd`): auto-pass, bots Easy/Normal/Hard (alpha-beta). Test: `mp_check` (also
  `-- ws://host/ws` tests an own relay).
