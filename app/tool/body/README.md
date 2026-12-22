# Body mesh

`bodies.py` makes `app/assets/body/bodies.bin`: a male and a female body on one mesh. The app draws it wherever it shows the body (onboarding, Workout, Exercises, the exercise pages, and Me). The app reads it in `lib/features/exercises/body3d/clay_model.dart`.

`tool/motion/export.py` (the gym model) uses the same steps from `build.py`, `mh.py`, `pose.py`, `refine.py`, and `muscles.py`.

## Source

The body is MakeHuman's hm08 base mesh, its shape targets, and its default skeleton and skin weights. MakeHuman released these assets as CC0 in September 2020 (`LICENSE.ASSETS.md` in their repository, and the header of each file). The notice is in `app/assets/licenses/makehuman-CC0.txt` and shows on the licences page. MakeHuman's program code is AGPL. We do not use or ship it: these scripts only read the data files.

## Rebuild

```sh
git clone --depth 1 https://github.com/makehumancommunity/makehuman.git /tmp/mh
cd app
python3 tool/body/bodies.py /tmp/mh/makehuman/data
flutter test test/clay_body_test.dart
```

You need Python 3 with NumPy and SciPy. It takes about 20 seconds. The same inputs give the same file: on 2026-12-22 two runs gave exactly the file that ships (NumPy 2.5.3, SciPy 1.18.1, MakeHuman commit `a8bc2d5`). To compare without a change to the asset, give an output file as the second argument, then use `cmp`.

## Steps

1. **Shape** (`mh.py`): a young adult with MakeHuman's own macro sliders, ideal proportions, and an even ethnic mix. The man has muscle 0.9 and weight 0.5. The woman has muscle 0.78 and weight 0.48. The sliders mix targets the same way MakeHuman does. Both shapes move the points of one base mesh, so the app can blend from one to the other.
2. **Pose** (`pose.py`): the arms come down from the A-pose to 13° from the sides, with the forearms 15° out. Each vertex follows its bones by their skin weights, with a dual-quaternion blend so the shoulders keep their volume.
3. **Scale** (`build.py`): metres, 1.78 m and 1.68 m tall, feet on y = 0, and the hips at z = 0. Y is up, Z points out of the chest, and X points to the figure's left.
4. **Refine** (`refine.py`): MakeHuman puts most of its detail into the face, hands, and feet. Each quad of the trunk and limbs is split into four. The new points are placed on a curved surface (Phong tessellation), and the edges where split quads meet unsplit ones are fanned so there are no cracks. The result has 25,373 vertices and 50,742 triangles.
5. **Muscles** (`muscles.py`): each vertex of the male body goes to a body segment (by its skin weights), and then to a muscle by anatomical rules measured on this mesh. The female body uses the same map. The list order matches `mapMuscles` in Dart.
6. **Plain body** (`bodies.py`): the chest and the hips are smoothed, as on a shop mannequin under clothes. The app paints shorts on both bodies and a top on the female one.
7. **Shading**: grooves fade 1 cm from each seam. Each point stores the two muscles that count most there, so a lit muscle has a clean edge. Soft shadow (ambient occlusion) is baked from 120 directions for each body.
8. **Write**: one little-endian binary file. See `write()` in `bodies.py` for the layout. `ClayMesh.parse` stops at a file that is cut short or points outside itself.

## Checks

`test/clay_body_test.dart` checks the shipped file: both bodies are closed, have an adult's height and volume, and are the same width on both sides; every muscle in the browse tree is on both sides; and a tap on each muscle picks it. When you change a region, look at the body in the app from the front, the side, and the back (`test/clay_body_test.dart` cannot judge how it looks).
