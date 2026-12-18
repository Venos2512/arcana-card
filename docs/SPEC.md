# Nghi Lễ Arcana: prototype spec (two battles)

Godot 4.8 (GDScript, Forward+). All player-facing text in Vietnamese with correct diacritics.
Items marked [P] are prototype decisions by the supervisor where the user left the rule open.

## 1. Architecture
- `core/`: pure rules, no nodes. `battle.gd` (RefCounted) is the only place where rules live. Every
  action mutates state and returns/appends an ordered list of event dictionaries. View replays events.
- `core/defs.gd`: data for creatures, traits, mutations, evolutions, enemy waves.
- `core/run_state.gd`: deck, kept trait, coins, battle index, reward generation.
- `core/codex.gd`: persistent Cổ thư at `user://cothu.json` (path injectable so tests never touch the real one).
- `view/`: 3D table, cards, creatures, HUD, panels. Never decides a rule; asks `battle` (`can_*`, `preview_*`).
- `tests/`: headless test runner `godot --headless --path . -s tests/run_tests.gd`, non-zero exit on failure.
- RNG is seeded and injectable.

## 2. Battle rules
- Player 12 HP, enemy 10 HP. Both battles; HP is full at the start of each [P].
- 4 lanes; lane i of the player faces lane i of the enemy. One creature per side per lane.
- Turn order: player turn (start effects, draw, act, End Turn, player creatures attack lanes 1 to 4), then
  enemy turn (start effects, telegraphed arrivals enter, enemy creatures attack lanes 1 to 4).
- Only the attacker deals damage; there is no retaliation [P]. 0-attack creatures do not attack.
- Opposing lane empty: damage hits the opposing summoner. Excess damage on a creature is lost (no overflow).
- A creature played this turn attacks at the end of this turn.
- Battle ends at once when a summoner reaches 0 HP.
- Telegraph: during every player turn the arrivals for the coming enemy turn are visible in a "queue" row
  (lane + creature + stats). If the lane is still occupied the arrival waits, still telegraphed.
- Turn 1 has no draw. From turn 2, every turn draws BOTH one main-deck card AND one free Tín Đồ card into hand.
  Empty main deck: only the Tín Đồ. No hand limit.
- Trăng Máu [P]: from round 12, the player loses 1 HP at the end of each round, so no endless stall.

### Ritual (summoning)
- Free cards (cost 0): put on any empty lane. Cost N: choose exactly N eligible sacrifices; each gives 1 blood.
- Any number of rituals per turn.
- Eligible: any living own creature, INCLUDING those summoned or spawned this turn (rule changed after playtest). Each gives 1 blood; the count per turn is finite because every ritual consumes a card.
- Sacrificed creatures, and creatures which died, leave for the rest of the battle; they return to the deck for the next.
- The target lane may be an empty one or one vacated by the sacrifices. It is RESERVED first; then death/sacrifice
  spawns fill remaining empty lanes; excess spawns vanish. Then the summoned creature enters.
- Sacrifice counts as death, so Quạ's ghosts also appear when it is sacrificed [P].
- Spawn placement [P]: own former lane first if free, then nearest empty lane, left before right.
  Combat death spawns appear after that side's whole attack phase.
- Everything is cancellable with no state change until the ritual is confirmed.

### Movement [P]
- Once per turn, move one own creature to an adjacent empty lane. Free.

### Traits
Each creature has innate trait(s) and 2 inherited slots.
- Only marked donors (Dơi, Rắn Nọc Độc) can transfer, and only an INNATE trait. Inherited traits never transfer.
- Per ritual at most one trait is transferred; the player chooses which, or none.
- Both slots full: the player chooses the slot to replace, or cancels the transfer.
- No duplicates: a trait which the recipient already has (innate or inherited) is not offered.
- Compatible pair (Hút Máu + Nọc Độc, counting innate + inherited of the recipient including the incoming one):
  immediately offers mutation Huyết Độc with a hint. Accept: the inherited members of the pair are consumed and
  Huyết Độc takes ONE inherited slot. Decline: the transfer stays as normal. With both slots full and one of the
  pair inside, accepting must work without forcing a replacement of the third trait.
- Mutations never combine further (no chaining), and never transfer.
- Undiscovered: the offer shows a riddle hint and "???" plus the affected body part. Discovered: full name + effect.
- Accepting records Huyết Độc in Cổ thư, which persists across restarts and app launches.

| Trait | Rule |
|---|---|
| Hút Máu | When this creature's ATTACK deals damage, heal your summoner 1 (max 12) [P: summoner] |
| Nọc Độc | Its attack damage applies Trúng Độc (2 turns). Works on creatures and on the summoner [P] |
| Trúng Độc (status) | At the start of the victim side's turn lose 1 HP, duration -1. Reapplying refreshes to 2, does not stack. Ignores Mai Cứng |
| Huyết Độc (mutation) | Its attack damage applies Trúng Độc from this source. Heals your summoner 1 for each damage dealt by that POISON, never for strike damage |
| Săn Mồi (Sói) | +1 attack against a creature already wounded (HP < max) |
| Mai Cứng (Rùa) | The first hit of each summon is blocked fully |
| Sinh Sôi (Chuột) | When sacrificed: spawn Chuột Con 0/1 if there is space |
| Tơ Choáng (Nhện) | Once: the creature opposite on entry, or else the first that arrives opposite, loses its next attack |
| Vong Hồn (Quạ) | On death: summon two Hồn Quạ 1/1 |
| Lây Dịch (Sói Dịch) | When its attack deals damage, enemy creatures in adjacent lanes also get Trúng Độc (from this source) |

If Huyết Độc poison replaces/refreshes a plain poison the source becomes the Huyết Độc one. A dead source still heals.

### Evolution
- Sói with Huyết Độc: after its poison has dealt damage for the first time, it evolves at the start of the next player
  turn [P] into Sói Dịch 4/5, full HP, innate Lây Dịch replaces Săn Mồi, and the mutation + other slots stay.
  Recorded in Cổ thư. Progress is shown on the creature's tooltip.

### Creatures
| id | Name | Atk/HP | Cost | Innate |
|---|---|---|---|---|
| tin_do | Tín Đồ | 0/1 | 0 | none |
| doi | Dơi | 1/2 | 1 | Hút Máu (marked) |
| soi | Sói | 3/3 | 1 | Săn Mồi |
| rua | Rùa | 0/3 | 0 | Mai Cứng |
| chuot | Chuột | 1/1 | 0 | Sinh Sôi |
| chuot_con | Chuột Con | 0/1 | token | none |
| nhen | Nhện | 2/4 | 2 | Tơ Choáng |
| qua | Quạ | 1/2 | 1 | Vong Hồn |
| hon_qua | Hồn Quạ | 1/1 | token | none |
| ran | Rắn Nọc Độc | 1/2 | 1 | Nọc Độc (marked) |
| soi_dich | Sói Dịch | 4/5 | evolution | Lây Dịch |
| xuong | Nô Lệ Xương | 1/2 | enemy | none |
| cho_muc | Chó Săn Mục | 2/2 | enemy | none |
| gac_mo | Kẻ Gác Mộ | 1/5 | enemy | none |
| nu_tu | Nữ Tu Câm | 2/3 | enemy | none |

## 3. Run
- Battle 1 vs "Kẻ Giữ Nến": Tín Đồ starts on the board (lane 2). Hand: Dơi, Sói, Rùa. Deck order: Chuột, Nhện, Quạ (shuffled).
- After the win: (a) choose one SURVIVOR and one of its inherited traits/mutations to keep on that card for free, or skip.
  All other inherited traits are lost. If no survivor has one, say so clearly and continue. (b) reward: choose 1 of 3 cards
  (Rắn Nọc Độc is always one) or 5 Đồng Cổ.
- Battle 2 vs "Giám Mục Dịch": Tín Đồ on board. Opening hand always has Sói (the copy with the kept trait), Rắn, Dơi, Rùa.
  If the player did not take Rắn, a Rắn is lent for this battle and the game says so [P]. Rest of deck shuffled.
- The intended path must work: B1 T1 sacrifice Tín Đồ → Dơi; T2 sacrifice Dơi → Sói + Hút Máu; win; keep Hút Máu on Sói;
  take Rắn; B2 T1 sacrifice Tín Đồ → Rắn; T2 sacrifice Rắn → Sói → mutation offer → Huyết Độc; later evolves to Sói Dịch.
- Waves are scripted, 1 to 2 arrivals per turn, then repeat from a seeded pool. B2's first wave must leave Rắn a safe lane.
  Tune so that the intended path wins comfortably, a careless player can lose, and evolution is normally seen before B2 ends.
- End screen (win or lose): "Chơi lại" starts a fresh run; Cổ thư is kept. Restart is also available in the pause menu.

## 4. Presentation (visual style: see ART.md, which overrides this section)
- First-person seat at a ritual table in a dark chapel: real 3D table, candles with flickering light, wax, bones, fog,
  a hooded opponent across the table whose eyes react. Subtle camera breathing. Perspective camera.
- Rows from far to near: telegraph queue, enemy row, player row, hand at the bottom.
- Cards look like worn tarot: numeral, frame, illustration, name, attack/HP/cost, trait icons.
- Creatures EMERGE from the card: the cutout figure rises upright out of the card with smoke/embers, then idles.
  Attack lunges, hit flash, floating damage numbers, death dissolve.
- Mutation visibly changes one body part (art variant) with its own VFX; evolution is a full sequence that changes the whole form.
- Sound: original, procedurally synthesised SFX + ambience; mute toggle.

## 5. Interaction
- Click a card → legal choices glow, a one-line Vietnamese prompt says the next step. Click donors (toggle), then the lane.
  Marked donors display their mark. Blood meter shows x/N. Right click or Esc cancels.
- Illegal click: short reason in Vietnamese. Hover: large readable card with full rule text and status.
- Click an own creature with no card chosen: select it to move (adjacent empty lanes glow).
- "Kết thúc lượt" button + Space. Before ending, each lane shows the expected result (threat preview) for the coming attack.
- Buttons: Cổ thư, Luật chơi, menu (tiếp tục / chơi lại / âm thanh / thoát). First-time contextual hints for the intended path,
  can be turned off. HP of both sides, turn number and deck count are always visible.
- 1920x1080 base, must also work at 1280x720; text legible at both.
