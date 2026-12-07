"""Builds assets/words/{answers,accept}.txt for the word games.

Sources (download them next to each other, then pass that folder):
  enable1.txt  ENABLE word list, public domain
               https://raw.githubusercontent.com/dolph/dictionary/master/enable1.txt
  common.txt   google-10000-english-usa-no-swears.txt (most common words, swears removed)
               https://github.com/first20hours/google-10000-english

  python tools/build_words.py <folder>

answers.txt: common words, 3-8 letters, that ENABLE also knows, in frequency order.
             Generators build puzzles from these.
accept.txt:  every ENABLE word of 3-8 letters, sorted. Anything here counts when a player makes it.
Changing either file changes generated puzzles: bump "gen" for the word games in core/games.gd.
"""
import os
import sys

# Common words we'd rather not hand out as answers.
SKIP_PARTS = ("sex", "porn", "nude", "naked", "rape", "nazi", "slave", "drug", "erotic", "fetish",
              "kill", "murder", "suicide", "dead", "death", "gun", "bomb", "weapon", "terror", "abuse",
              "breast", "penis", "vagina", "gay", "lesbian", "hitler", "jesus", "christ", "bible", "god")
SKIP = {"ass", "hell", "damn", "sexy", "xxx", "fat", "ugly", "die", "dies", "died", "dying", "war",
        "wars", "nigeria", "cock", "cocks", "tits", "piss", "crap", "screw", "scum", "slut", "whore",
        "anal", "oral", "bra", "bras", "thong", "nipple", "escort", "escorts", "viagra", "cialis",
        "casino", "casinos", "poker", "beer", "wine", "vodka", "whisky", "booze", "drunk", "cigar",
        "tobacco", "smoking", "cancer", "tumor", "shit", "fuck"}


def main(folder: str) -> None:
    enable = {w.strip() for w in open(os.path.join(folder, "enable1.txt")) if w.strip()}
    common = [w.strip().lower() for w in open(os.path.join(folder, "common.txt")) if w.strip()]
    out = os.path.join(os.path.dirname(__file__), "..", "assets", "words")
    os.makedirs(out, exist_ok=True)
    seen = set()
    answers = []
    for w in common:
        if not (3 <= len(w) <= 8 and w.isalpha() and w in enable) or w in seen:
            continue
        if w in SKIP or any(p in w for p in SKIP_PARTS):
            continue
        seen.add(w)
        answers.append(w)
    accept = sorted(w for w in enable if 3 <= len(w) <= 8 and w.isalpha())
    with open(os.path.join(out, "answers.txt"), "w", newline="\n") as f:
        f.write("\n".join(answers) + "\n")
    with open(os.path.join(out, "accept.txt"), "w", newline="\n") as f:
        f.write("\n".join(accept) + "\n")
    print(f"answers {len(answers)}, accept {len(accept)}")


if __name__ == "__main__":
    main(sys.argv[1])
