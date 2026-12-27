# Characters

Put a model here and the game uses it instead of the simple stand-in figure. No code changes are needed.

| File | Who |
|---|---|
| `aarav.glb` | Aarav Rai, playable |
| `maya.glb` | Maya Tamang, playable |
| `karan.glb` | Karan Gurung, playable |
| `mira.glb`, `devendra.glb`, `aditi.glb`, `pema.glb` | Mission 1 |
| `editor.glb`, `ritesh.glb`, `resident_a.glb`, `resident_b.glb`, `buyer.glb`, `agent.glb` | Mission 2 |
| `nisha.glb`, `tenzing.glb`, `suman.glb` | Mission 3 (Tenzing is a child: make the model about 1.05 m tall) |
| `second_buyer.glb`, `businessman.glb`, `dawa.glb`, `driver.glb`, `tashi.glb` | Missions 4 and 5 |
| `sister.glb`, `father.glb`, `milan.glb`, `rohan.glb`, `watchman.glb`, `roshan.glb` | Missions 6 to 8 |
| `passenger.glb` | Taxi passengers, and the stranger in mission 3 |

Each model needs:

- GLB format, about 1.7 m tall, feet at the origin, facing +Z.
- Optional animations named `idle`, `walk`, `run` and `punch`. They play by themselves.
- Phones have to draw it: up to 15,000 triangles for the three playable people and 6,000 for the others, one or two materials and a 1024 px texture.
- `tools/godot/check_models.gd` checks the files.
- A licence that allows use in this game.

Names and all dialogue are in `game/data/story_missions.json`.
