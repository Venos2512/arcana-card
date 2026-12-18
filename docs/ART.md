# Approved art direction: ROOM of T3-C; CARDS and MONSTERS in stylized 3D hand-painted style (see below)

Open the two originals before any visual work. They are read-only; never edit or overwrite anything in docs/concept/gemini.
- ROOM, table, lanes, lighting, opponent: `docs/concept/gemini/T3-C.png`
- CARDS and MONSTERS: the approved 3D hand-painted masters in `docs/concept/midjourney/handpainted/`:
  `mj3d_wolf_0.png`, `mj3d_raven_0.png`, `mj3d_bat_3.png` (style references for everything else). Wolf turnaround and a first
  3D model: `docs/concept/codex_wolf3d/`. The earlier 2D painted passes (card_sheet_*, beasts_* etc.) are kept only for
  creature design ideas. T3-A.png keeps only creature design quirks and the battle 2 bone mask.
(A.png, B.png, C.png, T3-B.png are NOT approved.) This replaces the old chapel and gold-engraving direction.
Where this file and SPEC.md section 4 disagree, this file wins. Rules in SPEC.md are unchanged.

## Room (T3-C)
- A den inside giant twisted tree roots: thick curling root trunks left and right framing the view, meeting overhead; faceted
  dark blue-violet rocks between them; moss in patches; near-black blue-green depth with violet low haze.
- Glowing teal mushrooms: a big and a small one left and right (key accent light, about #4FE0B0).
- Two low side tables behind the opponent, each with a carved wooden wolf statue with teal eyes, a closed book, ivory candles.
- Hanging from branches: ankh on a cord, dreamcatcher with feathers, small carved masks, dried herbs, rope garland.
- Opponent: seated hooded shade, face is pure black with two glowing teal eyes, huge mossy antlers with hanging moss,
  ragged layered cloak with moss on the shoulders, cord pendants, hands resting under the table edge.
- Table: long wide rough planks with dark gaps and broken ends, warm red-brown, moss patches at corners, dry twigs left front.
- Lanes: 4 columns x 2 rows of raised carved wooden frames, chipped edges, thin faint green inlay line that glows when legal.
- Ivory candles with drips: two on the right of the table, warm light; teal fill from the mushrooms; cool dark depth.
- Painted look: broad brush facets, no photo textures, no noise-grain realism. Everything must look hand-painted and chunky.

## Card and monster style: STYLIZED 3D HAND-PAINTED (locked 2026-12-17, replaces the 2D painted pass)
Looks like a game model textured in 3D-Coat with a fully hand-painted diffuse texture (WoW-like), shown as a turntable asset.
- Chunky low-poly forms with big clear volumes; the silhouette reads at hand size. Few, big shapes; no small repeating detail.
- Lighting is painted into the texture: gradients, painted ambient occlusion in crevices, soft painted highlights on top edges.
  No realistic specular, no photoreal fur or rock.
- Palette: dark charcoal/slate bodies, pale bone-coloured shards and horns, teal glow (#4FE0B0 family) for eyes and cracks,
  dried crimson for claws, tongues and feather or wing tips. Little or no green moss on creatures.
- Display: creature on a round hand-painted wooden stump base (enemies: stone base), plain dark grey background.
- Midjourney v9 prompt start: `stylized 3D hand-painted game asset, model textured in 3D-Coat with hand-painted diffuse
  texture, chunky low-poly forms, big clear volumes, painted gradients and painted ambient occlusion, soft painted edge
  highlights, no realistic specular`. Add the three approved masters as Style references (Styles panel, not Attachments).
- Rejected: the first snake and tortoise pass (bright moss, brick-like small scales, too realistic) and all 2D variants.

## Cards
- Aged tan parchment card with torn chipped edges, carved twisted root and bone frame, roman numeral centred at the top.
- Illustration: one creature in the art window, painted in the style above, may break the frame slightly.
- Lower part: name plaque, trait sigils, attack (claw) bottom left, HP (heart) bottom right, cost as blood drops.
  Numeral, name and numbers are drawn by the game, never baked into the generated art. Must stay legible in hand and on hover.
- On the board the card lies in the lane frame, attack left and HP right in view.

## Monsters
- Painted in the style above, standing on a simple irregular base (dark stone for enemies).
- Design quirks are kept: wolf with a jagged blade-like mane; raven with big angular beak; snake with two big curved horns and pale
  belly; tortoise with two big horns and a shell of big shard plates; bat with huge ears and torn crimson wings.
- Same language for every other creature. Enemies: colder ash/bone palette, sickly yellow-green eyes.
- They emerge, idle, attack, get hit, die. Motion is animal-like (living carvings), with wood chips/dust and teal or blood VFX.
- Mutation Huyết Độc: serpent-bat fangs, swollen split throat with glowing green and crimson cracks between the facets.
- Evolved forms of Rắn and Rùa (art only, no rule yet): `mj3d_snake_v2_0`, `mj3d_tortoise_v2_1`. The base forms are smaller and
  simpler, with stubby horns, few spikes and a smooth shell: `mj3d_snake_base_0`, `mj3d_tortoise_base_1`.
- Enemy ghoul master: `mj3d_ghoul_0` (cracked bone skull mask, ash grey, yellow-green eyes, stone base).
- Evolution Sói Dịch: much bigger, different silhouette: split jaw, spine blades, glowing fungal sacs like the room's mushrooms.

## Opponents
Battle 1: the T3-C antlered shade. Battle 2: the same seated shade wearing T3-A's cracked beaked bone mask, eyes sickly yellow-green.

## Image generation
Cards and monsters: Midjourney v9 in the T3 browser (midjourney.com/imagine, signed in). Download with fetch() inside the
page plus an anchor download; plain curl gets 403. Room work may still use Gemini in the T3 browser (gemini.google.com).
Turnarounds and 3D models: Codex CLI with model gpt-6.3-astra (`codex exec -m gpt-6.3-astra -i <master.png>`). No new model downloads. Never erase or paint out Gemini's watermark; lay Gemini sheets out so that assets don't sit
in the bottom right corner.
