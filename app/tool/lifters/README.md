# Lifters: a realistic man and woman, five lifts, one gym

Status: **prototype, not in the app.** Moving 3D motion into the app is D-038, **Proposed**. Do not build this into the app until the owner accepts it.

Open `viewer/index.html` through a local web server to see it:

```bash
python3 -m http.server 8000 --directory app/tool/lifters/viewer
```

The page loads three.js 0.170 from jsdelivr, so it needs a network connection.

## What is here

| Folder | Content |
| --- | --- |
| `viewer/` | The finished page. `man.glb` and `woman.glb` hold the body, face, hair, clothes, bones, and five lifts each. `gear.glb` holds the barbell and dumbbells. `room_*` and `env.hdr` hold the gym and its light. |
| `h/` | People: skin, hair, clothes, cloth motion, faces, and the export to `.glb`. |
| `src/` | Lifts (`motion.py`, `lifts.py`), gear, gym (`room2.py`), and the preview and check tools. |

The lifts are back squat, deadlift, dumbbell curl, shoulder press, and reverse lunge.

## How it is made

1. **Body.** Meta's MHR body model gives scan-based shape and muscle change with each pose. MakeHuman's base mesh is wrapped onto it for clean texture layout (`base.py`, `reg.py`, `wrap.py`).
2. **Motion.** `src/motion.py` solves each lift from the ground up: feet stay planted, hands stay on the bar, and the load stays over the foot. Effort, breath, and brace curves drive the face, the eyes, and the ribcage (`drive.py`).
3. **Skin and hair.** `skin.py` makes pores, veins, sweat, and colour. `groom.py` and `paint.py` make hair as strands plus fine painted hairs.
4. **Clothes.** `wear.py` cuts them. `cloth.py` simulates the man's tank and shorts. The woman's outfit follows the skin and spans hollows as firm fabric does (`drape()` in `pack.py`).
5. **Export.** `pack.py` and `glb.py` turn it all into bones plus shape changes in one standard `.glb` a person.
6. **Gym.** `room2.py` renders the room in Blender with path tracing and stores the light in textures.

## Rebuild

Work in this folder. The steps need Python with `bpy`, `numpy`, `scipy`, `pillow`, `torch`, `numba`, and `mediapipe`, installed in `venv/`. They ran on 4 processor cores with no graphics card.

Downloads go in `dl/` and are not committed:

- `dl/mhr/`: the MHR model release. Set `MHR_CODE` to a clone of `facebookresearch/MHR`, or put the clone in `dl/mhr_code`.
- `dl/sys/` and `dl/pk/`: MakeHuman's system assets, `skins01`, `skins02`, and `faceunits01` packs.
- `dl/face_landmarker.task`: MediaPipe's face model. It is used only to line up the two face meshes.
- `dl/phtex/`: Poly Haven textures (`src/phget.py` fetches them).

First-time steps, in this order: `h/base.py`, `h/lmk.py`, `h/reg.py`, `h/wrap.py`. Then, for `man` and `woman`:

```bash
bash h/all.sh man b
```

```bash
venv/bin/python h/cloth.py man squat,deadlift,curl,press,lunge
```

```bash
bash h/all.sh man a
```

```bash
bash h/all.sh man c
```

The woman needs no `cloth.py` step. `gear.glb` comes from `src/gear.py`, and the gym from `src/bake2.sh`; copy their output into `viewer/`. `h/barfix.py` measures the deadlift bar against the real skin and stores a small correction; run step `b` again after it.

This order was put together from separate runs. A full rebuild from an empty folder has not been tested.

`viewer/app.js` and `viewer/index.html` are written by hand. Edit them directly.

## Checks

- `src/ui.js` clicks every button and reports page errors. Set `SITE` to the viewer folder and `VP` to a size such as `390x844`. `CSP=1` adds the rules that claude.ai pages run under.
- `src/shot.js` takes pictures of any person, lift, moment, and camera.
- `h/q1.py` checks the cloth.

Results on 2026-12-22:

- Joint positions in the exported lifts match the solved motion (0.0 mm). Hands stay on the load, with at most 0.6 mm of error in the deadlift.
- The deadlift bar clears the skin in all frames for the woman, and touches it by 0.1 mm in 1 of 264 frames for the man.
- All buttons work at phone and desktop size, with no page errors.
- One frame draws about 510,000 to 520,000 triangles in 43 calls.

## Known limits

- **Not tested on a real phone.** The frame rate is not measured. The first load is about 35 MB, and the second person adds about 24 MB. The app needs a much lighter version.
- **Not reviewed by a coach.** The numbers above prove the motion is clean, not that a coach approved the form.
- The lifters are invented people. Do not shape them after a real person or a character from a game.
- Hair is flat strips of strands. Very close views show the strips.

## Sources and licences

| Source | Used for | Licence |
| --- | --- | --- |
| [Meta MHR](https://github.com/facebookresearch/MHR) | Body shape and pose changes | Apache 2.0 (`LICENSE-MHR.txt`) |
| [MakeHuman community assets](https://static.makehumancommunity.org/assets/assetpacks.html) | Face mesh, base skins, teeth, tongue | CC0 |
| [Poly Haven](https://polyhaven.com) | Wood, concrete, and rubber textures | CC0 |

Hair, clothes, shoes, gear, gym, and motion are our own.
