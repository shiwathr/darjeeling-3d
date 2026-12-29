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
- Optional animations, see below. They play by themselves.
- Phones have to draw it: up to 15,000 triangles for the three playable people and 6,000 for the others, one or two materials and a 1024 px texture.
- `tools/godot/check_models.gd` checks the files.
- A licence that allows use in this game.

## Animations

The game has no motion files of its own. The stand-in figure is posed by code, so everything works without them. A model with a skeleton needs clips inside its `.glb`, with exactly these names:

| Clip | Loops | If it is missing |
|---|---|---|
| `idle` | yes | the model stands still |
| `walk` (1.8 m/s) | yes | needed |
| `run` (5.0 m/s) | yes | `walk` |
| `sprint` (8.2 m/s) | yes | `run` |
| `walk_back` (1.6 m/s) | yes | `walk`, played backwards |
| `strafe_left`, `strafe_right` (2.6 m/s) | yes | `walk` |
| `turn` | yes | `walk` |
| `jump`, `land` | no | `fall`, `idle` |
| `fall` | yes | `jump` |
| `sit` | yes | `idle` |
| `punch` | no | nothing moves |

The clips stay in place: the game moves the person, so turn "In Place" on when downloading from Mixamo. The speed is the one at which the feet should not slide. The game speeds the clip up or down for other speeds.

How to add one:

1. In Blender, join the model and its clips on one skeleton and name each action as above. Mixamo's X Bot skeleton works.
2. Export as glTF Binary (`.glb`) with +Y up and all actions included.
3. Save it here with a name from the first table and open the project in Godot once. In the Import tab, set the looping clips to Linear loop.
4. Run `tools/godot/check_models.gd`, then play. `CharacterModel.missing_clips()` lists what the model does not have.

Names and all dialogue are in `game/data/story_missions.json`.
