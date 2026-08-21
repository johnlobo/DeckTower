;; Project-level parameters consumed by reusable systems.
;; A new game may change these values without editing src/sys/.

;; See TECH.md for the full memory/banking plan (cards, enemies, sprites, events
;; in extra 128K banks; grid/graph state for the current level in normal RAM).

;; sys/text.s's sys_text_draw_small_char_number — DeckHero's recolourable
;; small-digit HUD font (assets/small_numbers.png). Width is in BYTES.
S_SMALL_NUMBERS_WIDTH  = 2
S_SMALL_NUMBERS_HEIGHT = 5

;; DeckHero's assets/small-icons.png (14 frames, 8x10px each) — status/effect
;; badges. Order 0-11 per DeckHero's own asset; frame 12 (weak) was added by
;; the user specifically for DeckTower (DeckHero's original only had 12,
;; missing exactly the one status DeckTower needed and DeckHero didn't have);
;; frame 13 (gold coin) added later, for Saqueador's "roba oro" intention:
;; 0=life 1=shield 2=force(str) 3=dexterity 4=buffer 5=blessing 6=thorns
;; 7=regen 8=confuse 9=poison 10=vulnerable 11=attack 12=weak 13=gold.
S_SMALL_ICONS_WIDTH  = 4
S_SMALL_ICONS_HEIGHT = 10
ICON_LIFE = 0
ICON_SHIELD = 1
ICON_FORCE = 2
ICON_DEXTERITY = 3
ICON_BUFFER = 4
ICON_BLESSING = 5
ICON_THORNS = 6
ICON_REGEN = 7
ICON_CONFUSE = 8
ICON_POISON = 9
ICON_VULNERABLE = 10
ICON_ATTACK = 11
ICON_WEAK = 12
ICON_GOLD = 13

;; Target-selection arrow (assets/arrow.png, 14x17px, single frame) — points
;; down at whichever enemy a single-target card will hit, only shown for
;; two-enemy encounters (see game/combat.s's combat_target_sel).
S_ARROW_WIDTH  = 7
S_ARROW_HEIGHT = 17
