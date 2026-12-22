# Chalk prototype (2026-12-22)

A working model of the whole app in the Chalk look: onboarding, Home, Workout, Meal, Analytics, and Me, in light and dark. It is for the owner to try before anything is built in Flutter. **Status: Proposed**, except the Chalk palette, which the owner accepted on 2026-12-22.

- Open it: serve this folder (`python3 -m http.server`) and open `index.html`. Opening the file directly does not load the 3D body.
- Training and food history is sample data, made in `gym.js`. Plans, targets, and formulas follow `app/lib/domain`.
- `draw.js` draws the bar, plates, food, and charts. `ui.js` is the shell and the motion. `screens.js`, `live.js`, and `start.js` are the screens.
- `foods.js` comes from the app's food list (`build_foods.py`). `bodies.bin` comes from MakeHuman's CC0 data (`build_bodies.py`, needs numpy and scipy).
- Not checked: a real phone, TalkBack or VoiceOver, and frame rate.
