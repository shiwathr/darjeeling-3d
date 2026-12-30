class_name RegionsCatalog
extends RefCounted
## Geographical & Cultural Catalog for DARJEELING 3D.
## Focuses exclusively on the currently available playable Darjeeling Town map.

const REGIONS := [
	{
		"id": "darjeeling",
		"name": "Darjeeling",
		"elevation_m": 2042,
		"coords": "27.0410° N, 88.2663° E",
		"summary": "Queen of the Hills — UNESCO Darjeeling Himalayan Railway, Victorian colonial heritage, Buddhist monasteries, and steep terraced tea ridges overlooking Kanchenjunga.",
		"in_local_3d": true,
		"world_xz": [0.0, 0.0],
	},
]

const CURATED_POIS := [
	{
		"id": "poi_capital_hall",
		"name": "Capital Hall (Darjeeling Municipality)",
		"region": "darjeeling",
		"category": "Colonial Heritage",
		"elevation_m": 2075,
		"coords": "27.0436° N, 88.2647° E",
		"architecture": "Victorian Gothic stone masonry, double-arch portico, crenellated bay window, and 28.5m clock tower.",
		"description": "Iconic civic landmark built in the colonial era overlooking Chowrasta and the Mall Road promenade.",
		"landmark_key": "darjeeling_municipality",
	},
	{
		"id": "poi_chowrasta",
		"name": "Chowrasta (The Mall)",
		"region": "darjeeling",
		"category": "Cultural Hub",
		"elevation_m": 2112,
		"coords": "27.0448° N, 88.2672° E",
		"architecture": "Historic four-road pedestrian promenade framed by Victorian storefronts, bookshops, and ridge benches.",
		"description": "The cultural heart of Darjeeling where Mall Road encircles Observatory Hill.",
		"landmark_key": "chowrasta",
	},
	{
		"id": "poi_railway_station",
		"name": "Darjeeling Railway Station (DHR)",
		"region": "darjeeling",
		"category": "UNESCO Heritage",
		"elevation_m": 2076,
		"coords": "27.0397° N, 88.2623° E",
		"architecture": "Timber-framed hill station terminal with corrugated pitched roofs and narrow-gauge steam tracks.",
		"description": "Terminus of the UNESCO World Heritage Darjeeling Himalayan Railway (1881).",
		"landmark_key": "darjeeling_station",
	},
	{
		"id": "poi_peace_pagoda",
		"name": "Japanese Peace Pagoda",
		"region": "darjeeling",
		"category": "Spiritual Landmark",
		"elevation_m": 2135,
		"coords": "27.0289° N, 88.2591° E",
		"architecture": "White-plastered stupa with golden finials and four Buddha reliefs on Jalapahar ridge.",
		"description": "Built under Nichidatsu Fujii to unite people of all creeds overlooking the town and Kanchenjunga.",
		"landmark_key": "peace_pagoda",
	},
	{
		"id": "poi_batasia_loop",
		"name": "Batasia Loop & War Memorial",
		"region": "darjeeling",
		"category": "Engineering & Memorial",
		"elevation_m": 2165,
		"coords": "27.0183° N, 88.2481° E",
		"architecture": "Spiral railway embankment gardens with central granite Gorkha War Memorial obelisk.",
		"description": "Ingenious 360° spiral railway loop offering panoramic views of Darjeeling and the snow peaks.",
		"landmark_key": "batasia_loop",
	},
]


static func get_regions() -> Array:
	return REGIONS


static func get_region(region_id: String = "darjeeling") -> Dictionary:
	for r in REGIONS:
		if String(r["id"]) == region_id:
			return r
	return REGIONS[0]


static func get_all_pois(_region_filter: String = "darjeeling") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in CURATED_POIS:
		var item: Dictionary = p.duplicate(true)
		if item.has("landmark_key") and WorldDatabase != null and WorldDatabase.is_loaded:
			var key := String(item["landmark_key"])
			for lm in WorldDatabase.landmarks:
				if String(lm.get("id", "")) == key or String(lm.get("name", "")).to_lower().contains(key.replace("_", " ")):
					item["world_pos"] = lm.get("pos", [0.0, 2.0, 0.0])
					break
		if not item.has("world_pos"):
			item["world_pos"] = [0.0, 6.0, 0.0]
		out.append(item)

	if WorldDatabase != null and WorldDatabase.is_loaded:
		var seen := {}
		for o in out:
			seen[String(o["name"]).to_lower()] = true
		for lm in WorldDatabase.landmarks:
			var nm := String(lm.get("name", ""))
			if nm.is_empty() or seen.has(nm.to_lower()):
				continue
			seen[nm.to_lower()] = true
			out.append({
				"id": "lm_" + String(lm.get("id", nm.to_lower().replace(" ", "_"))),
				"name": nm,
				"region": "darjeeling",
				"category": String(lm.get("category", "Darjeeling Landmark")).capitalize(),
				"elevation_m": int(lm.get("elevation_m", 2050)),
				"coords": "Darjeeling Town",
				"architecture": "Verified OpenStreetMap / Darjeeling Heritage Structure.",
				"description": String(lm.get("description", "Notable Darjeeling landmark and point of interest.")),
				"world_pos": lm.get("pos", [0.0, 2.0, 0.0]),
			})
	return out


static func search_locations(query: String, _region_filter: String = "darjeeling") -> Array[Dictionary]:
	var q := query.strip_edges().to_lower()
	var pois := get_all_pois("darjeeling")
	if q.is_empty():
		return pois
	var matches: Array[Dictionary] = []
	for p in pois:
		var hay := "%s %s %s" % [String(p.get("name", "")), String(p.get("category", "")), String(p.get("description", ""))]
		if hay.to_lower().contains(q):
			matches.append(p)
	if WorldDatabase != null and WorldDatabase.is_loaded:
		for pl in WorldDatabase.places:
			var pnm := String(pl.get("name", ""))
			if pnm.to_lower().contains(q):
				var pp: Array = pl.get("pos", [0.0, 2.0, 0.0])
				matches.append({
					"id": "osm_" + pnm.to_lower().replace(" ", "_"),
					"name": pnm,
					"region": "darjeeling",
					"category": String(pl.get("kind", "Place")).capitalize(),
					"elevation_m": int(float(pp[1]) + 2000.0) if pp.size() >= 2 else 2042,
					"coords": "Darjeeling OSM",
					"architecture": "Mapped Darjeeling locality / neighbourhood.",
					"description": "OpenStreetMap locality within Darjeeling Town.",
					"world_pos": pp,
				})
			if matches.size() >= 40:
				break
	return matches
