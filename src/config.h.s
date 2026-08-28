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

;; assets/topbar_icons.png (user-authored, 4 frames, 6x8px each) — replaces
;; game/combat.s's old text-label topbar ("GOLD:n LVL:n STEP:n/n DECK:n")
;; with icon+number segments. Order given by the user: heart, coin, stairs,
;; card. LVL is dropped (no icon assigned it, and it's always 1 until level
;; progression exists — see CLAUDE.md's "what's not built") — the stairs
;; icon covers map progress (STEP) instead, which is the more informative
;; number while only one level is reachable.
S_TOPBAR_ICONS_WIDTH  = 3   ;; bytes (6px, mode 0)
S_TOPBAR_ICONS_HEIGHT = 8
TOPBAR_ICON_LIFE = 0
TOPBAR_ICON_GOLD = 1
TOPBAR_ICON_STEP = 2
TOPBAR_ICON_DECK = 3

;; sys/compression.s's shared ZX7B unpack scratch buffer. Holds one whole
;; decompressed sprite pack (BOTH frames of a two-icon menu screen) at a
;; time — sized for the largest pack in use: market_pack = 2 frames *
;; S_MARKET_WIDTH(16)*S_MARKET_HEIGHT(41) = 1312 bytes (game/market.h.s).
;; rest_pack is smaller (2*19*31 = 1178). Bump if a bigger pack is added.
ZX7_SCRATCH_SIZE = 1312
