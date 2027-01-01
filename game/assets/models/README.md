# Models

Put a `.glb` file here under the right name and the game uses it instead of its built-in shape. No code changes are needed. People go in `assets/characters/`.

Rules for all: real size (1 unit is 1 metre), standing on 0, facing +Z, textures inside the file, and a licence that allows use in this game.

## vehicles/ (up to 15,000 triangles, textures up to 1024 px)

| File | Used for |
|---|---|
| `taxi.glb` | Karan's taxi, driven and parked |
| `jeep.glb`, `hatchback.glb`, `sedan.glb` | The player's other cars, parked cars and traffic |
| `police_jeep.glb` | The police. The game adds the flashing lights on the roof at 1.95 m |

- About 3.7 m long and 1.55 m wide. Wheels 0.6 m across, 2.36 m between front and back and 1.48 m between left and right.
- Name the wheels `wheel_fl`, `wheel_fr`, `wheel_rl` and `wheel_rr`, so they can turn. Left is +X.
- The driver sits on the right. The driver's view is at 0.34 m to the right, 1.29 m up and 0.08 m in front of the middle.
- A material named `paint` takes the colour of each car.
- The taxi can also have materials named `roof`, `headlight`, `brake`, `reverse`, `indicator_left` and `indicator_right`, and a part named `steering_wheel` that turns.

## landmarks/ (up to 20,000 triangles, textures up to 2048 px)

`darjeeling_station.glb`, `ghum_station.glb`, `chowrasta.glb`, `batasia_loop.glb`, `peace_pagoda.glb`, `observatory_hill_gate.glb`, `darjeeling_municipality.glb`, `hmi.glb`, `zoo.glb`, `st_andrews_church.glb`, `st_pauls_school.glb`

- They stand on hillsides. Let the walls or base go 4 m below 0, so no gap shows on the low side.
- The last two are in the game. Their place is in `PLACED` in `landmark_builder.gd`.
- Without pictures of its own, a material with Stone, Roof, Paving or Lawn in its name gets the game's photos. Map the walls at 1 unit for each metre.
- Everything is solid. To use simpler shapes for that, add parts whose names end with `-colonly`.

## nature/ (up to 1,500 triangles, textures up to 512 px)

| File | Used for |
|---|---|
| `cedar.glb`, `leafy_tree.glb`, `bush.glb` | Take the place of the built-in plants |
| `pine.glb`, `tea_bush.glb`, `rock.glb` | Mixed in with them |

- About 12 m high for a cedar or pine, 6 m for a leafy tree and 1 m for a bush.
- `cedar_far.glb` and so on: a very simple version, up to 60 triangles, used from 330 m. Without it the built-in shape is used far away.

## Checking a file

```bash
godot --headless --path game --import
godot --headless --path game -s ../tools/godot/check_models.gd
```

It lists the size, triangles, textures and movements of every model, and what to fix.
