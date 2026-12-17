"""Finds limbs that move like a rag doll's: turn speed (deg/s) and jerkiness of every limb part, seen from the chest
(arms) or the world (legs), at 30 fps. Prints, per scene and part, the moments over the limit (seconds into the scene).

    python tools/limb_check.py run.log [more.log]

The log comes from temporary code in the game (delete it by its PROBE mark afterwards). In hand_aim.gd:
  `var probe := Callable()   # PROBE`, and at the end of _process_modification: `if probe.is_valid(): probe.call(sk)   # PROBE`
In cutscenes.gd, once the person's HandAim exists: `print("[jt] scene board")   # PROBE` and `<its HandAim>.probe = _probe_joints   # PROBE`, and:

var _probe_last := -1.0   # PROBE
func _probe_joints(s: Skeleton3D) -> void:   # PROBE
	if _t == _probe_last or not _person.visible:   # PROBE
		return   # PROBE
	_probe_last = _t   # PROBE
	var at := func(b: String) -> Vector3: return s.global_transform * s.get_bone_global_pose(s.find_bone(b)).origin   # PROBE
	var line := "[jt] %.3f" % _t   # PROBE
	for n: String in ["Chest", "Head", "Hips"]:   # PROBE
		var q := (s.global_transform.basis.orthonormalized() * s.get_bone_global_pose(s.find_bone(n)).basis.orthonormalized()).get_rotation_quaternion()   # PROBE
		line += " %.4f,%.4f,%.4f,%.4f" % [q.x, q.y, q.z, q.w]   # PROBE
	for h: String in ["L", "R"]:   # PROBE
		for b: String in ["UpperArm.", "LowerArm.", "Wrist.", "Middle1.", "Index1.", "Middle4.", "UpperLeg.", "LowerLeg.", "Foot."]:   # PROBE
			var p: Vector3 = at.call(b + h)   # PROBE
			line += " %.4f,%.4f,%.4f" % [p.x, p.y, p.z]   # PROBE
	print(line)   # PROBE

Run: Godot --headless --path . --fixed-fps 30 --quit-after 1760 -- --new-game --auto-traits --test-fare --pax-acting=PARTIER
--lang=en --acting-parts=NONE --pax-sex=m --pax-model=1 --pax-seed=1 > run.log
"""
import sys, math
FPS = 30.0
def sub(a, b): return [x - y for x, y in zip(a, b)]
def add(a, b): return [x + y for x, y in zip(a, b)]
def mul(a, k): return [x * k for x in a]
def dot(a, b): return sum(x * y for x, y in zip(a, b))
def cross(a, b): return [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]]
def norm(a): return math.sqrt(dot(a, a))
def unit(a): return mul(a, 1 / max(norm(a), 1e-6))
def rot_inv(q, v):
    u = [-q[0], -q[1], -q[2]]; w = q[3]
    return add(v, mul(cross(u, add(cross(u, v), mul(v, w))), 2))
def ang(a, b): return math.degrees(math.acos(max(-1, min(1, dot(a, b)))))
LIM = {"upper arm": (420, 4200), "forearm": (520, 5200), "elbow side": (300, 3000), "hand bend": (330, 3600),
       "thigh": (420, 5200), "shin": (520, 6500), "chest": (170, 1900), "head": (200, 2300)}
def carried(a, b):
    """a = (arm way, elbow way): how far the elbow turned round the arm between the two frames"""
    if a[1] is None or b[1] is None: return 0.0
    ax = cross(a[0], b[0]); s = norm(ax); c = dot(a[0], b[0]); o = a[1]
    if s > 1e-6:
        k = mul(ax, 1 / s); o = add(add(mul(o, c), mul(cross(k, o), s)), mul(k, dot(k, o) * (1 - c)))
    return ang(unit(o), unit(b[1]))
def load(f):
    scenes = []
    for l in open(f, errors="ignore"):
        if "[jt] scene" in l: scenes.append([l.split("scene")[1].strip(), [], []]); continue
        if not l.startswith("[jt]") or not scenes: continue
        p = l.split(); scenes[-1][1].append(float(p[1])); scenes[-1][2].append([[float(c) for c in x.split(",")] for x in p[2:]])
    return scenes[:2]
def parts_of(rows):
    parts = {}
    put = lambda n, v: parts.setdefault(n, []).append(v)
    for r in rows:
        chest = r[0]
        for i, h in enumerate("LR"):
            j = r[3 + i * 9: 12 + i * 9]
            c = lambda v: rot_inv(chest, unit(v))
            ua, fa, ha = c(sub(j[1], j[0])), c(sub(j[2], j[1])), c(sub(j[3], j[2]))
            al = unit(sub(j[2], j[0])); e = sub(j[1], j[0]); off = sub(e, mul(al, dot(al, e)))
            put(h + " upper arm", ua); put(h + " forearm", fa)
            put(h + " elbow side", (c(al), c(off) if norm(off) > 0.035 else None))
            put(h + " hand bend", (fa, ha)); put(h + " thigh", unit(sub(j[7], j[6]))); put(h + " shin", unit(sub(j[8], j[7])))
        put("chest", chest); put("head", r[1])
    return parts
if __name__ == "__main__":
    for f in sys.argv[1:]:
        for name, ts, rows in load(f):
            print("=====", f[-9:], name, "frames", len(ts))
            for n, v in parts_of(rows).items():
                kind = n[2:] if n[1] == " " else n
                sp = []
                for a, b in zip(v, v[1:]):
                    if kind in ("chest", "head"): d = math.degrees(2 * math.acos(min(1, abs(dot(a, b)))))
                    elif kind == "elbow side": d = carried(a, b)
                    elif kind == "hand bend": d = abs(ang(*b) - ang(*a))
                    else: d = ang(a, b)
                    sp.append(d * FPS)
                ac = [abs(y - x) * FPS for x, y in zip(sp, sp[1:])] + [0]
                lv, la = LIM[kind]; bad = [sp[i] > lv or ac[i - 1 if i else 0] > la for i in range(len(sp))]
                hits = []; i = 0
                while i < len(sp):
                    if bad[i]:
                        k = i
                        while k < len(sp) and any(bad[k:k + 3]): k += 1
                        hits.append("%.2f-%.2f:%d" % (ts[i] - ts[0], ts[min(k, len(ts) - 1)] - ts[0], max(sp[i:k + 1]))); i = k
                    i += 1
                n_hits = len(hits); hits = hits[:13]
                if kind == "hand bend":
                    b = [ang(*x) for x in v]; hits.append("| most bent %d at %.2f" % (max(b), ts[b.index(max(b))] - ts[0]))
                print("%-13s max %4d n=%2d  %s" % (n, max(sp), n_hits, "  ".join(hits)))
