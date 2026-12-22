"""Shapes, poses, and scales a body from MakeHuman's CC0 base mesh.

The steps that bodies.py (the app's bodies) and tool/motion/export.py (the
gym model) share: shape a young adult with MakeHuman's own sliders, lower
the arms, scale to metres, and split quads into triangles. See README.md
beside this file.
"""

import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import mh  # noqa: E402
import muscles  # noqa: E402
import pose  # noqa: E402

# Sliders, 0..1 as in MakeHuman. 0.5 is average.
MUSCLE = float(os.environ.get("MH_MUSCLE", 1.0))
WEIGHT = float(os.environ.get("MH_WEIGHT", 0.5))
PROPORTIONS = 1.0

# Pose, in degrees.
UPPER_ARM_OUT = 13
FOREARM_OUT = 15
FOREARM_FORWARD = 6

HEIGHT_M = 1.78

# Segments that get four times the detail: where the muscles are.
REFINE = {"trunk", "upperarm", "forearm", "thigh", "shin", "neck"}


def triangulate(quads, pos):
    """Splits each quad along its shorter diagonal, so creases follow the
    surface instead of cutting across it."""
    q = np.array(quads)
    d02 = np.linalg.norm(pos[q[:, 0]] - pos[q[:, 2]], axis=1)
    d13 = np.linalg.norm(pos[q[:, 1]] - pos[q[:, 3]], axis=1)
    a = np.where(d02 <= d13)[0]
    b = np.where(d02 > d13)[0]
    t = np.concatenate(
        [
            q[a][:, [0, 1, 2]],
            q[a][:, [0, 2, 3]],
            q[b][:, [0, 1, 3]],
            q[b][:, [1, 2, 3]],
        ]
    )
    return t


def normals(pos, tri):
    fn = np.cross(pos[tri[:, 1]] - pos[tri[:, 0]], pos[tri[:, 2]] - pos[tri[:, 0]])
    n = np.zeros_like(pos)
    for k in range(3):
        np.add.at(n, tri[:, k], fn)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def body(data, sex="male", muscle=MUSCLE, weight=WEIGHT, height=HEIGHT_M):
    """The posed body in metres: positions, quads, segments, and joints."""
    base = mh.Base(data)
    v = mh.shaped(base, muscle, weight, PROPORTIONS, sex)
    v = pose.arms_down(base, v, UPPER_ARM_OUT, FOREARM_OUT, FOREARM_FORWARD)
    # The skeleton has no skin weights on its own markers, so joints are
    # read again from the posed vertices.
    quads = base.body_quads()
    used = np.array(sorted({i for f in quads for i in f}))
    remap = -np.ones(len(v), dtype=np.int64)
    remap[used] = np.arange(len(used))
    joints = {name: base.joint(v, name) for name in base.joint_verts}

    # Metres, feet on y = 0, centred left to right; z = 0 at the hips.
    lo = v[used, 1].min()
    hi = v[used, 1].max()
    s = height / (hi - lo)
    hip = (joints["upperleg01.L____head"] + joints["upperleg01.R____head"]) / 2
    origin = np.array([0.0, lo, hip[2]])
    pos = (v[used] - origin) * s
    joints = {k: (j - origin) * s for k, j in joints.items()}
    quads = [[int(remap[i]) for i in q] for q in quads]
    weights = {b: [(remap[i], w) for i, w in pairs if remap[i] >= 0] for b, pairs in base.weights.items()}
    seg = muscles.segments(len(pos), weights)
    return pos, quads, seg, joints
