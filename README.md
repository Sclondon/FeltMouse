# Mouse in the House

A little felt mouse who lives in a mug of cocoa (recreated from a photo of a real one) in a kitchen decorated for
Christmas: a whole room to explore, star cookies to find, a cat to keep away from. Godot 4.7, GL Compatibility, phones
first (upright or sideways). It was called Felt Mouse until 2026-12-01 (the user: "It should be called mouse in the
house"); the folder, the repo and the web link keep that name so that nothing breaks (Claude's pick).
On the arcade as "Mouse in the House", open to everyone and in Featured, no scores; web build in `build/`, served from
github.com/Sclondon/FeltMouse. After a change: export (`--export-release "Web" build/index.html`), push, and bump the
cart's `?v=` in the site's games.tsx. The reference photo and concept art (`art_src/`) are kept out of the public repo.

- **What happens**: he pops out of the cocoa foam and hops down onto the counter, among the Christmas things (a kettle, a
  rolling pin, a little tree, a gingerbread house, a plate of cookies, candy canes, a nutcracker, presents, candles; a
  garland of lights and a frosty window behind). A plank goes from the counter to the table, another to the chair and
  another to the floor, and he can walk back up them all. Star cookies hang all round the room; the count is at the top.
  With the last one he dances and tosses his candy, the picture closes, and it starts again. No scores, lives or timer.
- **The cat** naps in its bed and gets up for strolls, and never leaves the floor. If it sees him in the open it hops,
  puffs up its tail, mews and stares for `WARNING` seconds (a cat's head with a "!" shows over it, or at the edge of
  the screen if it is out of view: amber, then red) and then runs at him, faster than he can run. It gives up when he is
  under the stove, the fridge, the table, the chair or the tree, in the mouse hole or up off the floor, or when it is out of puff;
  then it takes no notice for a while and goes to the place furthest from him. If it catches him it bats him in the
  air, the picture closes, and he pops out of his mug with his cookies kept; the cat goes to bed. It cannot have him in
  his mug, popping out or dancing.
- **Controls, all on screen**: the stick (bottom left) walks him, with a bounce in his step and a trail of dust puffs;
  the jump button hops him (onto the rolling pin, the presents or the cookie plate too; landing on his mug takes him
  home); the interact button shows what it will do: beside his mug a mug (go home: he sits down into the foam, ducks
  under and pops out again), beside the nutcracker a split walnut (he cracks it); anywhere else his candy (he brings it out and tosses it). Drag anywhere else to look
  about, pinch or wheel to come closer. He stops at the edge of a long drop; only a jump takes him over. Keys as extras: WASD or arrows, Space to jump, E to interact.
- **Run**: `godot --path C:/Projects/FrontRangeInstituteGames/FeltMouse`.

## Decision: a real body among fixed shapes (2026-12-01, Claude's pick)

He used to be kept out of circles and boxes on one flat counter. With a whole room he needed heights, slopes, things to
walk under and a camera that keeps out of the furniture. He is now a `CharacterBody3D` (a capsule) moved with
`move_and_slide` among `StaticBody3D` boxes and cylinders (Jolt), which is how Godot's manual does a walking
character; the camera casts a small ball through the same shapes, as a `SpringArm3D` does. Added to that: a small
step-up for plates and plank ends, a short ray that stops him at long drops, and being drawn between physics ticks.
Turned down: more layers of hand-made circles and boxes (slopes and ceilings would all be ours to get right), and mesh
collision (dearer, and catches on small things). The cat walks on an `AStarGrid2D` of the floor, not a navigation mesh:
the floor is one flat rectangle.

## how it is made

- **The rest of the kitchen** is built in Blender by `tools/build_room.py` (editable `tools/room.blend`,
  `models/room.glb`), written in Godot's coordinates, the parts joined by area and material so each area is a few
  draws. The counter is not touched by it. It also writes `data/room.json`: the solid boxes, cylinders and planks, the
  places the cat cannot go, the hiding places (each with the spot the camera looks in from), the strings of bulbs, the
  candles, the cookies, and the cat's bed and stroll. `scripts/room.gd` puts it all in the game. Every new light is a
  bulb string, a candle or the floor tree (GameCommon's, as on the counter).
- **The cat and the star cookie** are built by `tools/build_cat.py` (`tools/cat.blend`, `tools/cookie.blend`). The
  cat hangs from pivots, as the mouse does; its stripes are one 512 pixel picture worn on the same felt shader
  (`paint`), with fewer layers of fuzz (`CAT_SHELLS`). `scripts/cat.gd` is all it does and how it moves: its middle
  keeps to its way and it faces a point further on, so its head leads it round corners; its whole body (`BODY`, circles
  along its length) is pushed clear of anything solid, it picks the way round that has room to turn, and its tail goes
  up when something is behind it. It is drawn at `SIZE` 0.8 of its model: at full size the kitchen had almost nowhere
  for it to turn round. Its stopping places (`cat_way`, `cat_turn` in `data/room.json`) must all have that room:
  `tests/play_test.gd` part 5 checks. Low rails on the table and the chair keep it out and let him in. `scripts/cookies.gd` is
  the cookies (one draw, no fuzz). The two sounds are made by `tools/make_sounds.mjs`.
- **The camera** (`_place_camera`): on the counter it is as it was. In the room it goes right round, turns gently after
  him, keeps out of the furniture and walls, tips up when there is no room behind, and looks into hiding places from
  outside. Table legs and the chair fade when they are between it and him (`Room.fade_between`).

- **the kitchen** is built in blender by `tools/build_kitchen.py` (editable `tools/kitchen.blend`, `models/kitchen.glb`),
  after `art_src/concept_kitchen_counter.jpg` (gemini). the same script writes `data/kitchen.json`: the counter's edges
  and a circle round each thing (made solid by `_build_body` in `scripts/main.gd`). empties
  named `lamp_glow_<colour>_...` become real lights in the game. shape helpers shared by both build scripts:
  `tools/shapes.py`.

- **The model** is built in Blender by `tools/build_mouse.py`, which saves the editable `tools/mouse.blend` and
  exports `models/mouse.glb` (33 parts: mug, handle, stitched snowflake, two folds of cream, body, head, ears, bead
  eyes, pompom nose, the one stiff whisker, scarf, wire arms with pink hands, a three-layer felt candy, the wafer
  straw with its spiral). One unit is about the mug's width.
  `blender -b --factory-startup --python tools/build_mouse.py`, then `godot --headless --path . --import`.
- **The felt** is `shaders/felt.gdshader`: one program for every felt part. `scripts/main.gd` reads each part's
  material name (`felt_*`, `fleece_*`) and draws it as a matte skin plus 14 shells of fuzz; `LOOKS` in that script
  sets fuzz length, fibre density and loose fibres per material (the mug is the hairiest). `bead_*` parts are shiny
  plastic, `thread_*` plain thread.
- **The animation** is all in `scripts/main.gd`: what he is doing is `act` (pop, hop down, free, toss, hop up, sit), the
  set pieces are `_show_pose` and `_toss_pose` on the `T_*` times at the top, walking is `_walk_about`. The on-screen
  controls are drawn by `scripts/hud.gd`.
  He hangs from `MouseRoot` in the model, each leg from a `LegPivot`, the tail from `TailPivot`, each arm from an
  `ArmPivot` and the candy from `CandyPivot`. The foam moves in
  the felt shader (the `foam_*` settings, zero on every other part). Legs and tail are not in the photo: Claude designed
  them in the toy's own manner (wrapped-wire limbs, pink felt ends).
- **The kitchen's layout** was read off the concept picture; the window's frost and the candy canes' stripes are
  pictures painted by the build script, and the cane jar is clear glass.
- **The presents** are a heap from GameCommon's presents component (`presents/`, `kit.sh install godot/presents`), made
  smaller than life; the game turns the heap's footprints into things he walks round or jumps onto.
- **The little tree** is GameCommon's Christmas tree (`christmas_tree/`, `kit.sh install godot/christmas-tree`, which uses
  `godot/pine-tree`, `godot/christmas-lights` and `godot/ornaments`): the tabletop kind in its pot, dressed, kept short
  (`TREE_HEIGHT`) to stand under the cabinets. He walks round the pot and under the boughs.
- **The gingerbread house** is GameCommon's cottage (`gingerbread_house/`, `kit.sh install godot/gingerbread-house`) on its
  cake board, windows glowing (painted, no light); its own collision (`collision`) keeps him out of its walls, and the
  doorway is left open for him.
- **The nutcracker** is GameCommon's soldier (`nutcracker/`, `kit.sh install godot/nutcracker`), smaller than life, a
  walnut in his jaw; beside him the interact button shows a split walnut and has him crack it.
- **The candle** is GameCommon's candle component (`candle/`, `kit.sh install godot/candle`): a cream pillar ringed with
  holly, with its own flame and flickering light, stood at the place the kitchen build writes to `data/kitchen.json`.
- **The sink** under the window is a basin let into the counter (the counter top is in pieces round it) with a tap; he
  cannot walk into it (`boxes` in `data/kitchen.json`). The counter ends at tiled side walls, which are one-sided so
  the camera can swing outside them. The props that stood under the window in the concept moved to make room.
- **The look** is a cosy night with the overhead light off: every light in the room sits on a bulb string, the tree's string or a candle flame (three candles: the holly pillar, a taper at the left end, a tea light on the sill), with almost no fill, and on computers they throw the shadows
  (`_build_stage` in `scripts/main.gd`). Nothing is left flat: `DETAIL` there lays a grey picture (`textures/*.png`:
  paper, felt, glaze, sugar, grain, dots, stripes, made by the kitchen build script) over every plain-coloured thing.
  The window is a real opening onto a painted snowy night, with snow blown between the glass and the painting and
  frost on the panes (`textures/frost_cover.png`).
- **The walls** are painted plaster (a picture the kitchen build paints); the tile is only a backsplash on the back wall,
  from the counter up to the cabinets, with a cap along its top.
- **The upper cabinets** hang low enough to be in view either side of the window (`CAB_B` in the kitchen build); the
  garland and its lights run along the front of their bottom edge.
- **The garland** is GameCommon's pine tree (`scripts/pine_tree.gd`, `kit.sh install godot/pine-tree`): its needle fronds
  grown along each swag by `PineTree.garland` (added to the component for this), from the lines in
  `data/kitchen.json`. The Blender build makes the rope and the berries, and the line of a light string that loops loosely under it;
  the wire and the C9 bulbs on that line are GameCommon's Christmas lights (`christmas_lights/`,
  `kit.sh install godot/christmas-lights`), set up in `_build_stage`.
- **His head** turns on a `HeadPivot` in the model. `_head_look` in `scripts/main.gd` picks what he looks at every few
  seconds (a thing on the counter near him, now and then the player), and standing still he breathes, shifts his
  weight, turns to face what he is watching and every so often sniffs the air (`SNIFF_TIME`).
- **Dust** is GameCommon's cloud puffs (`scripts/cloud_puffs.gd`, `kit.sh install godot/cloud-dust`, Ringtail's foot dust made
  generic): a ring at each footfall, at take-off and on landing, called from `_walk_about`. Things he can stand on have
  a height in `data/kitchen.json` (the fourth number of an obstacle).
- **The candy** is only in his hands in the mug, for a toss and on the way home (`_hold` in `scripts/main.gd`).
- **Rogue strings and loops** are real hair-thin geometry (`fibre_*` materials), scattered over the felt parts by `shed()`
  at the end of `tools/build_mouse.py`: each call gives a part its number of loose strings and of pulled loops.

## Checking

- `tests/walk_test.gd`: he walks down to the floor, into every hiding place and back up. `tests/play_test.gd`: every
  cookie, the cat's warning, a catch, an escape to each hiding place, and five minutes of the cat, its real posed model (not
  its whiskers) measured against the furniture and its bed (`-- --only=1` to `5` for one part; the whole run takes some minutes on a busy PC, so run the parts apart).
  Both headless: `godot --headless --path . --audio-driver Dummy --fixed-fps 60 -s res://tests/play_test.gd`
- `tests/room_shots.gd` takes a picture of each area, `tests/cat_poses.gd` each of the cat's poses from four sides
  , `tests/game_shots.gd` the cookies, the cat's warning, a catch
  and the dance, and `tests/attract.gd` makes the arcade's film. `tests/heaviest.gd` finds and times the heaviest
  view, `tests/perf.gd` a few fixed ones. All need a window (`--position 400,1500`), and `-- --phone` gives any of
  them the phone settings. `tests/shots.gd` and `tests/walk_strip.gd` are older: they step the game by hand, which
  no longer walks him.
- Faces turned inward: `blender -b tools/cat.blend --python tools/inside_out.py` (and `room`, `cookie`).
- Model from six sides: `blender -b tools/mouse.blend --python tools/look.py -- <out dir>`
