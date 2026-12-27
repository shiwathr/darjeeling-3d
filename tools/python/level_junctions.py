"""Make roads meet at the same height.

Each road's heights are sampled and smoothed on its own, so where two roads join they can differ by
several metres, which cars hit as a wall or fall off. This solves for small height corrections that make
every drivable road agree at each junction, fading out along the road so that slopes stay gentle.

Runs straight after process_gis.py has written fresh heights. It can also be run again on its own result.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.linalg import spsolve

DATA = Path(__file__).resolve().parents[2] / "game" / "data"
JOIN_RADIUS_M = 1.5  # A road this close to a junction node passes through it
FADE_M = 60.0  # How far along the road a correction fades out
JOIN_WEIGHT = 1e4
OVERLAP_WEIGHT = 40.0  # Where two roads run into each other at a shallow angle, their surfaces overlap for a while
LANDING_WEIGHT = 100.0
MAX_GRADE = 0.25
EASE_ROUNDS = 6
OVERLAP_MAX_STEP_M = 3.5  # Further apart than this they are separate levels of the hill


def _project(p: tuple[float, float], a: list[float], b: list[float]) -> tuple[float, float]:
    """Distance from p to segment ab on the map, and how far along ab the nearest point is (0..1)."""
    dx, dz = b[0] - a[0], b[2] - a[2]
    lsq = dx * dx + dz * dz
    t = 0.0 if lsq == 0 else max(0.0, min(1.0, ((p[0] - a[0]) * dx + (p[1] - a[2]) * dz) / lsq))
    return math.hypot(a[0] + dx * t - p[0], a[2] + dz * t - p[1]), t


def add_landings(roads: dict[str, list[list[float]]], widths: dict[str, float]) -> dict[tuple[str, int], int]:
    """Where a road ends on another road, add a point just outside that road's edge.

    Without it a steep side road is still below the other road's surface at its edge, which leaves a kerb.
    Returns {(road id, landing point index): end point index}; the two must end up level.
    """
    landings = {}
    for rid, pts in roads.items():
        for at_start in (True, False):
            end, inner = (pts[0], pts[1]) if at_start else (pts[-1], pts[-2])
            need = 0.0
            for other, opts in roads.items():
                if other != rid:
                    gap = min(_project((end[0], end[2]), a, b)[0] for a, b in zip(opts, opts[1:]))
                    # Ends that merely continue as the next road need no landing
                    at_end = min(math.hypot(end[0] - q[0], end[2] - q[2]) for q in (opts[0], opts[-1])) < 3.0
                    if gap <= widths[other] / 2 and not at_end:
                        need = max(need, widths[other] / 2 + 1.0)
            run = math.hypot(inner[0] - end[0], inner[2] - end[2])
            if need > 0.0 and abs(run - need) < 0.15:  # Added by an earlier run
                landings[(rid, 1 if at_start else len(pts) - 2)] = 0 if at_start else len(pts) - 1
                continue
            if need == 0.0 or run < need + 2.0:
                continue
            t = need / run
            point = [round(end[k] + (inner[k] - end[k]) * t, 2) for k in range(3)]
            if at_start:
                pts.insert(1, point)
                landings = {(i, k + 1 if i == rid else k): (e + 1 if i == rid else e) for (i, k), e in landings.items()}
                landings[(rid, 1)] = 0
            else:
                pts.insert(len(pts) - 1, point)
                landings[(rid, len(pts) - 2)] = len(pts) - 1
    return landings


def solve_heights(
    roads: dict[str, list[list[float]]],
    widths: dict[str, float],
    nodes: dict[str, list[float]],
    landings: dict[tuple[str, int], int],
) -> tuple[dict, dict]:
    """Returns new heights per road id and per node id."""
    offset: dict[str, int] = {}
    total = 0
    for rid, pts in roads.items():
        offset[rid] = total
        total += len(pts)
    node_col = {nid: total + i for i, nid in enumerate(nodes)}
    size = total + len(nodes)
    old = np.zeros(size)
    for rid, pts in roads.items():
        old[offset[rid] : offset[rid] + len(pts)] = [p[1] for p in pts]
    for nid, p in nodes.items():
        old[node_col[nid]] = p[1]

    rows, cols, vals, rhs = [], [], [], []

    def add(terms: list[tuple[int, float]], target: float, weight: float) -> None:
        r = len(rhs)
        for c, v in terms:
            rows.append(r)
            cols.append(c)
            vals.append(v * weight)
        rhs.append(target * weight)

    # Unknowns are height corrections: keep them small, and keep them changing slowly along each road
    for rid, pts in roads.items():
        for i in range(len(pts)):
            add([(offset[rid] + i, 1.0)], 0.0, 1.0)
            if i:
                gap = max(0.5, math.hypot(pts[i][0] - pts[i - 1][0], pts[i][2] - pts[i - 1][2]))
                add([(offset[rid] + i, 1.0), (offset[rid] + i - 1, -1.0)], 0.0, FADE_M / gap)
    for nid in nodes:
        add([(node_col[nid], 1.0)], 0.0, 1e-3)

    for nid, n in nodes.items():
        for rid, pts in roads.items():
            best = min(((*_project((n[0], n[2]), pts[i], pts[i + 1]), i) for i in range(len(pts) - 1)))
            if best[0] > JOIN_RADIUS_M:
                continue
            _, t, i = best
            a, b = offset[rid] + i, offset[rid] + i + 1
            # road height here + its correction == node height + its correction
            here = old[a] * (1 - t) + old[b] * t
            add([(a, 1 - t), (b, t), (node_col[nid], -1.0)], old[node_col[nid]] - here, JOIN_WEIGHT)

    for rid, pts in roads.items():
        for other, opts in roads.items():
            if other == rid:
                continue
            reach = (widths[rid] + widths[other]) / 2 + 0.5
            for k, p in enumerate(pts):
                near = [
                    i for i in range(len(opts) - 1)
                    if min(opts[i][0], opts[i + 1][0]) - reach <= p[0] <= max(opts[i][0], opts[i + 1][0]) + reach
                    and min(opts[i][2], opts[i + 1][2]) - reach <= p[2] <= max(opts[i][2], opts[i + 1][2]) + reach
                ]
                if not near:
                    continue
                dist, t, i = min((*_project((p[0], p[2]), opts[i], opts[i + 1]), i) for i in near)
                there = opts[i][1] * (1 - t) + opts[i + 1][1] * t
                if dist <= reach and abs(there - p[1]) <= OVERLAP_MAX_STEP_M:
                    a = offset[other] + i
                    add([(offset[rid] + k, 1.0), (a, t - 1), (a + 1, -t)], there - p[1], OVERLAP_WEIGHT)

    for (rid, k), end in landings.items():
        a, b = offset[rid] + k, offset[rid] + end
        add([(a, 1.0), (b, -1.0)], old[b] - old[a], LANDING_WEIGHT)

    # Solve, then ease any stretch that came out too steep and solve again
    for _ in range(EASE_ROUNDS):
        m = coo_matrix((vals, (rows, cols)), shape=(len(rhs), size)).tocsr()
        fix = spsolve((m.T @ m).tocsc(), m.T @ np.array(rhs))
        for rid, pts in roads.items():
            for i in range(1, len(pts)):
                a, b = offset[rid] + i, offset[rid] + i - 1
                gap = math.hypot(pts[i][0] - pts[i - 1][0], pts[i][2] - pts[i - 1][2])
                rise = old[a] + fix[a] - old[b] - fix[b]
                if abs(rise) > MAX_GRADE * max(gap, 0.5):
                    wanted = math.copysign(MAX_GRADE * max(gap, 0.5), rise)
                    add([(a, 1.0), (b, -1.0)], wanted - (old[a] - old[b]), 40.0 / max(gap, 0.5))
    new = np.round(old + fix, 2)
    return (
        {rid: new[offset[rid] : offset[rid] + len(pts)].tolist() for rid, pts in roads.items()},
        {nid: float(new[c]) for nid, c in node_col.items()},
    )


def main() -> None:
    chunks = {p: json.loads(p.read_text(encoding="utf-8")) for p in sorted((DATA / "chunks").glob("*.json"))}
    graph_path = DATA / "road_graph.json"
    graph = json.loads(graph_path.read_text(encoding="utf-8"))
    roads = {r["id"]: r["points"] for c in chunks.values() for r in c["roads"] if r["drivable"]}
    widths = {r["id"]: r["width_m"] for c in chunks.values() for r in c["roads"] if r["drivable"]}
    # Work on copies: the same road is stored in every chunk it touches
    roads = {rid: [list(p) for p in pts] for rid, pts in roads.items()}
    landings = add_landings(roads, widths)
    road_y, node_y = solve_heights(roads, widths, graph["nodes"], landings)

    changed = 0
    for path, chunk in chunks.items():
        dirty = False
        for r in chunk["roads"]:
            if r["id"] in roads:
                points = [[p[0], y, p[2]] for p, y in zip(roads[r["id"]], road_y[r["id"]])]
                dirty = dirty or points != r["points"]
                r["points"] = points
        if dirty:
            path.write_text(json.dumps(chunk, separators=(",", ":")), encoding="utf-8")
            changed += 1
    for nid, p in graph["nodes"].items():
        p[1] = node_y[nid]
    graph_path.write_text(json.dumps(graph, separators=(",", ":")), encoding="utf-8")
    print(f"Levelled junctions on {len(roads)} roads, {len(landings)} landings; {changed} chunk files updated")


if __name__ == "__main__":
    main()
