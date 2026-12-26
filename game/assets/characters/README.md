# Characters

Put a model here and the game uses it instead of the simple stand-in figure. No code changes are needed.

| File | Who |
|---|---|
| `hero.glb` | The player (Kiran) |
| `sister.glb` | Maya |
| `rival.glb` | Dorje (heard, not seen on foot yet) |
| `villain.glb` | Bikram (heard, not seen on foot yet) |
| `inspector.glb` | Inspector Tamang |
| `passenger.glb` | Taxi passengers |

Each model needs:

- GLB format, about 1.7 m tall, feet at the origin, facing +Z.
- Optional animations named `idle`, `walk` and `run`. They play by themselves.
- Phones have to draw it: aim for under 8,000 triangles, one or two materials and a 1024 px texture.
- A licence that allows use in this game.

Names and all dialogue are in `game/data/story_missions.json`.
