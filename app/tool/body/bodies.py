"""Builds app/assets/body/bodies.bin: a male and a female body on one mesh.

    python3 tool/body/bodies.py <makehuman>/makehuman/data [output file]

MakeHuman's male and female shapes move the points of one base mesh, so the
muscle map made on the male body also fits the female body, and the app can
blend between them. Needs numpy and scipy. See README.md beside this file.
"""

import os
import struct
import sys

import numpy as np
from scipy.interpolate import RBFInterpolator

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import build  # noqa: E402
import muscles  # noqa: E402
import refine  # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.dirname(HERE)), "assets", "body", "bodies.bin")

# Positions are stored as 16-bit steps between these two, in metres.
# ClayMesh.parse in clay_model.dart uses the same two numbers.
LOW, HIGH = -1.0, 1.9


def smoother(tri, n):
    """Returns a function that averages each point with its neighbours."""
    e = np.unique(np.concatenate([tri[:, [a, b]] for a in range(3) for b in range(3) if a != b]), axis=0)
    count = np.bincount(e[:, 0], minlength=n)

    def mean(x):
        columns = [np.bincount(e[:, 0], weights=c[e[:, 1]], minlength=n) for c in x.reshape(n, -1).T]
        return (np.stack(columns, axis=1) / count[:, None]).reshape(x.shape)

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
    """Smooths the front of the hips, as on a shop mannequin."""
    h = pos[:, 1].max()
    y, x = pos[:, 1] / h, np.abs(pos[:, 0]) / h
    k = np.clip((y - 0.455) / 0.02, 0, 1) * np.clip((0.555 - y) / 0.03, 0, 1)
    k = k * np.clip((0.07 - x) / 0.03, 0, 1) * (pos[:, 2] > 0)
    for _ in range(60):
        pos = pos + (k * 0.5)[:, None] * (mean(pos) - pos)
    return pos


def one(data, sex, muscle, weight, height):
    pos, quads, seg, joints = build.body(data, sex, muscle, weight, height)
    pos, seg, tri = refine.refine(pos, build.normals(pos, build.triangulate(quads, pos)), quads, seg, build.REFINE)
    return pos, seg, tri, joints


def write(path, bodies, bytes_, shares, tri):
    """Little-endian. Point count and triangle count (u32 each). Then for all
    points: the male and the female position (3 u16 each, [LOW] to [HIGH]);
    the first and second muscle and the muscle a tap picks (i8 each); their
    two shares, groove, arm, and the male and female shadow (u8 each, x255).
    One zero byte if needed to reach an even length, then the triangles
    (3 u16 each)."""
    with open(path, "wb") as f:
        f.write(struct.pack("<II", len(bodies[0]), len(tri)))
        for p in bodies:
            f.write(np.round((p - LOW) / (HIGH - LOW) * 65535).astype("<u2").tobytes())
        for a in bytes_:
            f.write(a.astype(np.int8).tobytes())
        for a in shares:
            f.write(np.round(np.clip(a, 0, 1) * 255).astype(np.uint8).tobytes())
        if f.tell() % 2:
            f.write(b"\0")
        f.write(tri.astype("<u2").tobytes())


def main():
    data = sys.argv[1]
    out = sys.argv[2] if len(sys.argv) > 2 else OUT
    m, seg, tri, joints = one(data, "male", 0.9, 0.5, 1.78)
    f, _, tri2, _ = one(data, "female", 0.78, 0.48, 1.68)
    assert len(m) == len(f) and len(tri) == len(tri2)
    label, _, groove = muscles.label(m, build.normals(m, tri), tri, joints, seg)
    arm = np.isin(seg, ["upperarm", "forearm", "hand"]).astype(float)
    mean = smoother(tri, len(m))
    m = plain_hips(plain_chest(m, tri, arm > 0, (0.049, 0.725)), mean)
    f = plain_hips(plain_chest(f, tri, arm > 0, (0.064, 0.728), 1.15), mean)
    shadow = [blur(mean, muscles.occlusion(p, build.normals(p, tri), tri, dirs=120), 5) for p in (m, f)]

    # The two muscles that count most at each point, after a soft blend, so
    # lit muscles have clean edges. The last one stands for bare skin.
    skin = len(muscles.NAMES)
    share = np.zeros((len(m), skin + 1))
    share[np.arange(len(m)), np.where(label < 0, skin, label)] = 1
    share = blur(mean, share, 7)
    top = np.argsort(-share[:, :skin], axis=1)[:, :2]
    part = np.take_along_axis(share, top, axis=1)
    groove = blur(mean, groove, 3)

    write(out, (m, f), (top[:, 0], top[:, 1], label), (part[:, 0], part[:, 1], groove, arm, *shadow), tri)
    print(f"{len(m)} points, {len(tri)} triangles, {os.path.getsize(out) / 1024:.0f} KiB -> {out}")


if __name__ == "__main__":
    main()
