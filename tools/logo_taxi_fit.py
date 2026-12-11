"""Solves the camera that sees the 3D logo taxi the way the reference picture does.

Pinhole camera over the whole 2000 x 690 reference frame (principal point in the middle),
unknowns: position (3), yaw/pitch/roll (Godot Euler YXZ), focal length in px (log), and the
model's width/height/length scale (kept near 1). Gauss-Newton on
the "fit_points" of tools/logo_taxi3d.json (3D point -> reference pixel). Writes "camera" back.
python tools/logo_taxi_fit.py
"""
import json
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
PATH = os.path.join(HERE, "logo_taxi3d.json")
W, H = 2000.0, 690.0
LOOK_DOWN = 0.10     # rad: at least this much downward pitch


def basis(yaw, pitch, roll):
    cy, sy = math.cos(yaw), math.sin(yaw)
    cx, sx = math.cos(pitch), math.sin(pitch)
    cz, sz = math.cos(roll), math.sin(roll)
    ry = [[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]
    rx = [[1, 0, 0], [0, cx, -sx], [0, sx, cx]]
    rz = [[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]]
    mul = lambda a, b: [[sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]
    return mul(mul(ry, rx), rz)


def project(p, cam):
    px, py, pz, yaw, pitch, roll, lf = cam[:7]
    f = math.exp(lf)
    if len(cam) > 7:      # the model's own proportions: width, height, length scale
        p = (p[0] * cam[7], p[1] * cam[8], p[2] * cam[9])
    b = basis(yaw, pitch, roll)
    d = (p[0] - px, p[1] - py, p[2] - pz)
    c = [sum(b[k][i] * d[k] for k in range(3)) for i in range(3)]     # B^T d
    return (W / 2 + f * c[0] / -c[2], H / 2 - f * c[1] / -c[2])


def residuals(cam, pts):
    r = []
    for _, p3, p2 in pts:
        u, v = project(p3, cam)
        r += [u - p2[0], v - p2[1]]
    # proportions may drift (the reference is a chunky cartoon car), gently: 1 px per 3 %
    r += [(cam[7] - 1) * 33, (cam[8] - 1) * 33, (cam[9] - 1) * 33]
    r += [cam[5] * 200]     # the horizon nearly level
    # and the camera a little above the roof, looking down (we see the roof and the deck)
    r += [max(0.0, LOOK_DOWN + cam[4]) * 400]
    return r


def solve(a, b):
    n = len(b)
    m = [row[:] + [b[i]] for i, row in enumerate(a)]
    for c in range(n):
        piv = max(range(c, n), key=lambda r: abs(m[r][c]))
        m[c], m[piv] = m[piv], m[c]
        for r in range(n):
            if r != c and m[c][c]:
                k = m[r][c] / m[c][c]
                m[r] = [x - k * y for x, y in zip(m[r], m[c])]
    return [m[i][n] / m[i][i] for i in range(n)]


def main():
    data = json.load(open(PATH, encoding="utf-8"))
    pts = data["fit_points"]
    best = None
    # a few starts round the car (behind-left / behind-right, high / low) and keep the best
    for yaw0 in (-0.3, -0.6, -0.9, -1.2):
        for dist in (8.0, 14.0, 24.0):
            for h in (2.0, 5.0):
                cam = [math.sin(yaw0) * dist, h, math.cos(yaw0) * dist, yaw0, -math.atan2(h - 0.8, dist), 0.0, math.log(1400.0), 1, 1, 1]
                lam = 1e-2
                err = sum(x * x for x in residuals(cam, pts))
                for _ in range(300):
                    r = residuals(cam, pts)
                    J = []
                    for j in range(10):
                        e = 1e-5 * max(1.0, abs(cam[j]))
                        c2 = cam[:]; c2[j] += e
                        r2 = residuals(c2, pts)
                        J.append([(x2 - x1) / e for x1, x2 in zip(r, r2)])
                    A = [[sum(J[i][k] * J[j][k] for k in range(len(r))) + (lam * sum(J[i][k] ** 2 for k in range(len(r))) if i == j else 0)
                          for j in range(10)] for i in range(10)]
                    g = [-sum(J[i][k] * r[k] for k in range(len(r))) for i in range(10)]
                    try:
                        step = solve(A, g)
                    except ZeroDivisionError:
                        break
                    c2 = [c + s for c, s in zip(cam, step)]
                    e2 = sum(x * x for x in residuals(c2, pts))
                    if e2 < err:
                        cam, err, lam = c2, e2, lam * 0.4
                    else:
                        lam *= 4
                    if lam > 1e8:
                        break
                # the car must be in front of the camera
                if all(-sum(basis(*cam[3:6])[k][2] * (p[k] - cam[k]) for k in range(3)) > 0 for _, p, _ in pts):
                    if best is None or err < best[1]:
                        best = (cam, err)
    cam, err = best
    rms = math.sqrt(sum(x * x for x in residuals(cam, pts)[:2 * len(pts)]) / (2 * len(pts)))
    print(f"rms {rms:.2f} px  pos ({cam[0]:.2f}, {cam[1]:.2f}, {cam[2]:.2f})  yaw {math.degrees(cam[3]):.1f}"
          f"  pitch {math.degrees(cam[4]):.1f}  roll {math.degrees(cam[5]):.1f}  f {math.exp(cam[6]):.0f}  scale w/h/l {cam[7]:.2f}/{cam[8]:.2f}/{cam[9]:.2f}")
    for (name, p3, p2) in pts:
        u, v = project(p3, cam)
        print(f"  {name:32s} ref ({p2[0]}, {p2[1]})  model ({u:.1f}, {v:.1f})")
    data["camera"] = {"pos": cam[:3], "yaw": cam[3], "pitch": cam[4], "roll": cam[5],
                      "fov": math.degrees(2 * math.atan(H / 2 / math.exp(cam[6]))), "rms": rms,
                      "scale": cam[7:10]}
    with open(PATH, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, indent=1)


if __name__ == "__main__":
    main()
