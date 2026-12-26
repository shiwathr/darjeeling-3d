"""Add each navigation edge's real road shape ("pts") to game/data/road_graph.json.

The graph built by process_gis.py only stores junctions, so a route drawn from it cuts straight
across hillsides. This copies the matching slice of the rendered road onto every edge.
Run after process_gis.py (run_pipeline.py does this).
"""
from __future__ import annotations

import json
import math
from pathlib import Path

GAME_DATA = Path(__file__).resolve().parents[2] / "game" / "data"
MAX_NODE_GAP_M = 15.0
MAX_MISMATCH_M = 60.0


def nearest_index(points: list, node: list) -> tuple[float, int]:
    return min((math.hypot(p[0] - node[0], p[2] - node[2]), i) for i, p in enumerate(points))


def main() -> None:
    path = GAME_DATA / "road_graph.json"
    graph = json.loads(path.read_text(encoding="utf-8"))
    roads: dict[str, list] = {}
    for chunk in sorted((GAME_DATA / "chunks").glob("*.json")):
        for road in json.loads(chunk.read_text(encoding="utf-8"))["roads"]:
            if road["drivable"]:
                roads.setdefault(road["id"], road["points"])

    straight = 0
    for edge in graph["edges"]:
        u, v = graph["nodes"][edge["u"]], graph["nodes"][edge["v"]]
        best_score, best_pts = MAX_MISMATCH_M, None
        for points in roads.values():
            du, iu = nearest_index(points, u)
            dv, iv = nearest_index(points, v)
            if du > MAX_NODE_GAP_M or dv > MAX_NODE_GAP_M:
                continue
            part = points[min(iu, iv): max(iu, iv) + 1]
            length = sum(math.dist(a, b) for a, b in zip(part, part[1:]))
            score = du + dv + abs(length - edge["w"])
            if score < best_score:
                best_score, best_pts = score, part if iu <= iv else part[::-1]
        if best_pts is None or len(best_pts) < 2:
            straight += 1
            best_pts = [u, v]
        edge["pts"] = [[round(c, 1) for c in p] for p in best_pts]
    path.write_text(json.dumps(graph, separators=(",", ":")), encoding="utf-8")
    print(f"Route geometry: {len(graph['edges'])} edges, {straight} left straight")


if __name__ == "__main__":
    main()
