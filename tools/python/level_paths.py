"""Make footpaths meet the roads they touch.

level_junctions.py only levels car roads. A footpath that joins, crosses or runs beside a road would
otherwise lie across it like a slab, or pass underneath. This moves the footpaths, never the roads.
Run after level_junctions.py (run_pipeline.py does this). Running it again changes nothing much.
"""
from __future__ import annotations

import json
import math
from collections import defaultdict
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.linalg import spsolve

DATA = Path(__file__).resolve().parents[2] / "game" / "data"
CELL_M = 25.0
SHOULDER_M = 0.85
# The game draws a road 0.34 m and a footpath 0.14 m above these heights. This puts the path 4 cm below the road.
PATH_ABOVE_ROAD_M = 0.16
MAX_STEP_M = 7.0  # Further apart than this they are separate levels of the hill
PATH_MAX_STEP_M = 4.0
FADE_M = 12.0
ROAD_WEIGHT = 300.0
PATH_WEIGHT = 30.0
KEEP_GAP_M = 0.8
DOOR_WEIGHT = 200.0  # A path outside a hotel or shop door stays where the door is


class Ways:
    """Finds the ways near a point."""

    def __init__(self, ways: dict[str, dict]) -> None:
        self.cells: dict[tuple[int, int], list] = defaultdict(list)
        for wid, way in ways.items():
            pts = way["points"]
            for i in range(len(pts) - 1):
                a, b = pts[i], pts[i + 1]
                for cx in range(math.floor((min(a[0], b[0]) - 10) / CELL_M), math.floor((max(a[0], b[0]) + 10) / CELL_M) + 1):
                    for cz in range(math.floor((min(a[2], b[2]) - 10) / CELL_M), math.floor((max(a[2], b[2]) + 10) / CELL_M) + 1):
                        self.cells[cx, cz].append((wid, i, a, b, way["width_m"]))

    def near(self, x: float, z: float) -> dict[str, tuple[float, float, int, float, float]]:
        """{way id: (distance, height there, segment, how far along it, width)}"""
        best: dict[str, tuple] = {}
        for wid, i, a, b, width in self.cells.get((math.floor(x / CELL_M), math.floor(z / CELL_M)), ()):
            dx, dz = b[0] - a[0], b[2] - a[2]
            lsq = dx * dx + dz * dz
            t = 0.0 if lsq == 0 else max(0.0, min(1.0, ((x - a[0]) * dx + (z - a[2]) * dz) / lsq))
            dist = math.hypot(a[0] + dx * t - x, a[2] + dz * t - z)
            if wid not in best or dist < best[wid][0]:
                best[wid] = (dist, a[1] + (b[1] - a[1]) * t, i, t, width)
        return best


def road_height(roads: Ways, x: float, y: float, z: float, path_width: float) -> float | None:
    """The height a footpath needs at this point because a road is there, or None."""
    found = [
        (abs(h - y), h) for dist, h, _i, _t, width in roads.near(x, z).values()
        if dist <= (width + path_width) / 2 + SHOULDER_M and abs(h - y) <= MAX_STEP_M
    ]
    return min(found)[1] + PATH_ABOVE_ROAD_M if found else None


def add_edge_points(path: dict, roads: Ways) -> list[list[float]]:
    """Adds a point wherever the path comes onto a road or leaves it, so only that part has to be level."""
    pts = path["points"]
    out = [list(pts[0])]
    for a, b in zip(pts, pts[1:]):
        steps = max(1, math.ceil(math.hypot(b[0] - a[0], b[2] - a[2]) / 0.5))
        line = [[a[k] + (b[k] - a[k]) * s / steps for k in range(3)] for s in range(steps + 1)]
        on = [road_height(roads, *p, path["width_m"]) is not None for p in line]
        for s in range(1, steps):
            if on[s] != on[s - 1] or (on[s] and s % 8 == 0):
                p = line[s]
                if min(math.hypot(p[0] - q[0], p[2] - q[2]) for q in (out[-1], b)) >= KEEP_GAP_M:
                    out.append([round(v, 2) for v in p])
        out.append(list(b))
    return out


def solve(paths: dict[str, dict], roads: Ways, doors: list[list[float]]) -> dict[str, list[float]]:
    offset, total = {}, 0
    for pid, path in paths.items():
        offset[pid] = total
        total += len(path["points"])
    old = np.array([p[1] for path in paths.values() for p in path["points"]])
    rows, cols, vals, rhs = [], [], [], []

    def add(terms: list[tuple[int, float]], target: float, weight: float) -> None:
        for c, v in terms:
            rows.append(len(rhs))
            cols.append(c)
            vals.append(v * weight)
        rhs.append(target * weight)

    grid = Ways(paths)
    for pid, path in paths.items():
        pts, first = path["points"], offset[pid]
        for k, p in enumerate(pts):
            at_door = any(math.hypot(p[0] - d[0], p[2] - d[2]) < 3.0 for d in doors)
            add([(first + k, 1.0)], 0.0, DOOR_WEIGHT if at_door else 0.3)
            if k:
                gap = max(0.5, math.hypot(p[0] - pts[k - 1][0], p[2] - pts[k - 1][2]))
                add([(first + k, 1.0), (first + k - 1, -1.0)], 0.0, FADE_M / gap)
            wanted = road_height(roads, *p, path["width_m"])
            if wanted is not None:
                add([(first + k, 1.0)], wanted - p[1], ROAD_WEIGHT)
                continue
            for other, (dist, there, i, t, width) in grid.near(p[0], p[2]).items():
                if other != pid and dist <= (width + path["width_m"]) / 2 and abs(there - p[1]) <= PATH_MAX_STEP_M:
                    a = offset[other] + i
                    add([(first + k, 1.0), (a, t - 1), (a + 1, -t)], there - p[1], PATH_WEIGHT)
    m = coo_matrix((vals, (rows, cols)), shape=(len(rhs), total)).tocsr()
    new = np.round(old + spsolve((m.T @ m).tocsc(), m.T @ np.array(rhs)), 2)
    return {pid: new[offset[pid]: offset[pid] + len(path["points"])].tolist() for pid, path in paths.items()}


def main() -> None:
    chunks = {p: json.loads(p.read_text(encoding="utf-8")) for p in sorted((DATA / "chunks").glob("*.json"))}
    ways = {r["id"]: r for c in chunks.values() for r in c["roads"] if len(r["points"]) > 1}
    roads = Ways({i: r for i, r in ways.items() if r["drivable"]})
    paths = {i: {"width_m": r["width_m"], "points": r["points"]} for i, r in ways.items() if not r["drivable"]}
    before = sum(len(p["points"]) for p in paths.values())
    for path in paths.values():
        path["points"] = add_edge_points(path, roads)
    doors = [d["road"] for d in json.loads((DATA / "doors.json").read_text(encoding="utf-8"))]
    heights = solve(paths, roads, doors)
    for path, chunk in chunks.items():
        dirty = False
        for r in chunk["roads"]:
            if r["id"] in paths:
                points = [[p[0], y, p[2]] for p, y in zip(paths[r["id"]]["points"], heights[r["id"]])]
                dirty = dirty or points != r["points"]
                r["points"] = points
        if dirty:
            path.write_text(json.dumps(chunk, separators=(",", ":")), encoding="utf-8")
    print(f"Levelled {len(paths)} footpaths, {sum(map(len, heights.values())) - before} points added")


if __name__ == "__main__":
    main()
