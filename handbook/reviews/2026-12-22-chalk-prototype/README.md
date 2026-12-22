# Chalk prototype (2026-12-22)

A working model of the whole app in the Chalk look: onboarding, Home, Workout, Meal, Analytics, and Me, in light and dark. The owner tried it before it was built in Flutter. **Status: Accepted** (owner, 2026-12-22, D-040): first the Chalk palette, then the whole prototype. The app follows its font, sizes, spacing, and motion. When the app and this prototype differ, the prototype is right, unless the handbook gives a reason.

- Open it: serve this folder (`python3 -m http.server`) and open `index.html`. Opening the file directly does not load the 3D body.
- Training and food history is sample data, made in `gym.js`. Plans, targets, and formulas follow `app/lib/domain`.
- `draw.js` draws the bar, plates, food, and charts. `ui.js` is the shell and the motion. `screens.js`, `live.js`, and `start.js` are the screens.
- `foods.js` comes from the app's food list (`build_foods.py`). `bodies.bin` comes from MakeHuman's CC0 data (`build_bodies.py`, needs numpy and scipy).
- Not checked: a real phone, TalkBack or VoiceOver, and frame rate.
