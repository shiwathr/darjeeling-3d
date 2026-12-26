"""Checks on the road data the taxi game drives on."""
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "python"))
import level_junctions  # noqa: E402

DATA = ROOT / "game" / "data"


def _drivable_roads():
    roads = {}
    for chunk in (DATA / "chunks").glob("*.json"):
        for road in json.loads(chunk.read_text(encoding="utf-8"))["roads"]:
            if road["drivable"]:
                # The same road is stored in every chunk it touches; all copies must agree
                assert roads.setdefault(road["id"], road["points"]) == road["points"]
    return roads


def test_roads_meet_at_the_same_height():
    graph = json.loads((DATA / "road_graph.json").read_text(encoding="utf-8"))
    roads = _drivable_roads()
    for node in graph["nodes"].values():
        heights = []
        for pts in roads.values():
            dist, t, i = min((*level_junctions._project((node[0], node[2]), pts[i], pts[i + 1]), i) for i in range(len(pts) - 1))
            if dist <= level_junctions.JOIN_RADIUS_M:
                heights.append(pts[i][1] * (1 - t) + pts[i + 1][1] * t)
        assert not heights or max(heights) - min(heights) < 0.1


def test_route_shapes_join_up():
    graph = json.loads((DATA / "road_graph.json").read_text(encoding="utf-8"))
    for edge in graph["edges"]:
        for node_id, point in ((edge["u"], edge["pts"][0]), (edge["v"], edge["pts"][-1])):
            node = graph["nodes"][node_id]
            assert math.hypot(point[0] - node[0], point[2] - node[2]) < 15.0
