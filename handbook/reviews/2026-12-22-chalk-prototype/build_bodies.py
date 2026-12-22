"""Builds bodies.bin for the prototype: a male and a female body on one mesh.

    python3 build_bodies.py <makehuman>/makehuman/data

Needs numpy and scipy. Uses the same steps as app/tool/body/build.py. MakeHuman's male and female
shapes move the points of one base mesh, so the muscle map made on the male
body also fits the female body, and the prototype can blend between them.
MakeHuman's assets are CC0 (app/assets/licenses/makehuman-CC0.txt).
"""
import os
import struct
import sys

import numpy as np
from scipy.interpolate import RBFInterpolator

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../../../app/tool/body"))
import build  # noqa: E402
import mh  # noqa: E402
import muscles  # noqa: E402
import refine  # noqa: E402


def shaped(base, sex, muscle, weight, proportions):
    v = base.verts.copy()
    for mk, mw in mh._three(muscle).items():
        for wk, ww in mh._three(weight).items():
            w = mw * ww
            v += base.target(f"macrodetails/universal-{sex}-young-{mk}muscle-{wk}weight", w)
            v += base.target(f"macrodetails/proportions/{sex}-young-{mk}muscle-{wk}weight-idealproportions", w * proportions)
    for race in ("african", "asian", "caucasian"):
        v += base.target(f"macrodetails/{race}-{sex}-young", 1 / 3)
    return v


def smoother(tri, n):
    """Returns a function that averages each point with its neighbours."""
    e = np.unique(np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]], tri[:, [1, 0]], tri[:, [2, 1]], tri[:, [0, 2]]]), axis=0)
    count = np.bincount(e[:, 0], minlength=n)

    def mean(x):
        out = np.stack([np.bincount(e[:, 0], weights=c[e[:, 1]], minlength=n) for c in x.reshape(n, -1).T], axis=1) / count[:, None]
        return out.reshape(x.shape)

    return mean


def blur(mean, x, steps, k=0.5):
    for _ in range(steps):
        x = (1 - k) * x + k * mean(x)
    return x


def plain_chest(pos, tri, skip, at, size=1.0):
    """Makes the chest plain, as on a shop mannequin under clothes.

    On each side it looks along the outward direction at the point [at]
    (across and up, as a share of the height), takes the skin in a ring around
    it, stretches the smoothest surface over that ring, and moves the points
    inside to that surface. Points in [skip] (the arms) stay as they are.
    """
    h = pos[:, 1].max()
    nrm = build.normals(pos, tri)
    out = pos.copy()
    for side in (-1, 1):
        off = np.hypot(pos[:, 0] * side / h - at[0], pos[:, 1] / h - at[1]) + 9 * ((nrm[:, 2] < 0.2) | skip)
        c = pos[np.argmin(off)]
        near = (np.linalg.norm(pos - c, axis=1) < 0.05) & ~skip
        w = nrm[near].sum(axis=0)
        w /= np.linalg.norm(w)
        u = np.cross([0.0, 1.0, 0.0], w)
        u /= np.linalg.norm(u)
        v = np.cross(w, u)
        d = np.stack([(pos - c) @ u, (pos - c) @ v], axis=1)
        z = (pos - c) @ w
        r = np.hypot(d[:, 0], d[:, 1]) / size
        front = ~skip & (nrm @ w > 0.15) & (np.abs(z) < 0.08)
        ring = np.where(front & (r > 0.036) & (r < 0.056))[0]
        inside = np.where(front & (r < 0.046))[0]
        sheet = RBFInterpolator(d[ring], z[ring], kernel="thin_plate_spline", smoothing=1e-4)
        t = np.clip((0.046 - r[inside]) / 0.016, 0, 1)
        t = t * t * (3 - 2 * t)
        out[inside] += (t * (sheet(d[inside]) - z[inside]))[:, None] * w
    return out


def plain_hips(pos, mean):
    h = pos[:, 1].max()
    y, x = pos[:, 1] / h, np.abs(pos[:, 0]) / h
    k = np.clip((y - 0.455) / 0.02, 0, 1) * np.clip((0.555 - y) / 0.03, 0, 1) * np.clip((0.07 - x) / 0.03, 0, 1) * (pos[:, 2] > 0)
    for _ in range(60):
        pos = pos + (k * 0.5)[:, None] * (mean(pos) - pos)
    return pos


def one(data, sex, muscle, weight, height):
    mh.shaped = lambda base, *_: shaped(base, sex, muscle, weight, 1.0)
    build.HEIGHT_M = height
    pos, quads, seg, joints = build.body(data)
    pos, seg, tri = refine.refine(pos, build.normals(pos, build.triangulate(quads, pos)), quads, seg, build.REFINE)
    return pos, seg, tri, joints


data = sys.argv[1]
m, seg, tri, joints = one(data, "male", 0.9, 0.5, 1.78)
f, _, tri2, _ = one(data, "female", 0.78, 0.48, 1.68)
assert len(m) == len(f) and len(tri) == len(tri2)
nm = build.normals(m, tri)
label, weight, groove = muscles.label(m, nm, tri, joints, seg)
arm = np.isin(seg, ["upperarm", "forearm", "hand"]).astype(float)
mean = smoother(tri, len(m))
m, f = (plain_hips(plain_chest(p, tri, arm > 0, at, k), mean) for p, at, k in ((m, (0.049, 0.725), 1.0), (f, (0.064, 0.728), 1.15)))
ao = [blur(mean, muscles.occlusion(p, build.normals(p, tri), tri, dirs=120), 5) for p in (m, f)]
# The two muscles that count most at each point, after a soft blend, so
# lit muscles have clean edges.
one_hot = np.zeros((len(m), 23))
one_hot[np.arange(len(m)), np.where(label < 0, 22, label)] = 1
soft = blur(mean, one_hot, 7)
order = np.argsort(-soft[:, :22], axis=1)[:, :2]
part = np.take_along_axis(soft, order, axis=1)
groove = blur(mean, groove, 3)
lo, hi = -1.0, 1.9
q = [np.round((p - lo) / (hi - lo) * 65535).astype("<u2") for p in (m, f)]
with open(os.path.join(HERE, "bodies.bin"), "wb") as out:
    out.write(struct.pack("<II", len(m), len(tri)))
    for p in q:
        out.write(p.tobytes())
    for a in (order[:, 0], order[:, 1], label):
        out.write(a.astype(np.int8).tobytes())
    for a in (part[:, 0], part[:, 1], groove, arm, *ao):
        out.write(np.round(np.clip(a, 0, 1) * 255).astype(np.uint8).tobytes())
    if out.tell() % 2:
        out.write(b"\0")
    out.write(tri.astype("<u2").tobytes())
print(len(m), len(tri), os.path.getsize(os.path.join(HERE, "bodies.bin")))
