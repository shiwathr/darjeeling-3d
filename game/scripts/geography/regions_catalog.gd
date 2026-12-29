class_name RegionsCatalog
extends RefCounted
## Geographical & Cultural Catalog for DARJEELING 3D.
## Covers Darjeeling, Kalimpong, Kurseong, Mirik, Siliguri, and the Eastern Himalayas.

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
	{
		"id": "kalimpong",
		"name": "Kalimpong",
		"elevation_m": 1250,
		"coords": "27.0594° N, 88.4695° E",
		"summary": "Historic Himalayan trading ridge east of the Teesta River, famed for Zang Dhok Palri Monastery, Deolo Hill, orchid nurseries, and colonial bungalows like Morgan House.",
		"in_local_3d": false,
		"world_xz": [1250.0, -400.0],
		"bearing_note": "East across Teesta Valley (~20 km aerial east from Darjeeling ridge)",
	},
	{
		"id": "kurseong",
		"name": "Kurseong",
		"elevation_m": 1458,
		"coords": "26.8821° N, 88.2789° E",
		"summary": "Land of the White Orchids — midway hill station on Hill Cart Road & the DHR railway, surrounded by Makaibari & Castleton tea gardens and Dow Hill cloud forests.",
		"in_local_3d": false,
		"world_xz": [180.0, 1450.0],
		"bearing_note": "South along Hill Cart Road (~18 km south of Darjeeling)",
	},
	{
		"id": "mirik",
		"name": "Mirik",
		"elevation_m": 1495,
		"coords": "26.8866° N, 88.1873° E",
		"summary": "Serene mountain valley centred on Sumendu Lake, framed by pine-clad ridges, Bokar Ngedon Chokhor Ling Monastery, and sweeping orange & tea slopes.",
		"in_local_3d": false,
		"world_xz": [-1100.0, 1200.0],
		"bearing_note": "Southwest ridge (~19 km southwest of Darjeeling)",
	},
	{
		"id": "siliguri",
		"name": "Siliguri",
		"elevation_m": 122,
		"coords": "26.7271° N, 88.3953° E",
		"summary": "Gateway to the Eastern Himalayas at the Terai foothills along the Mahananda & Teesta rivers, where plains meet the Sevoke Gorge and Hill Cart Road.",
		"in_local_3d": false,
		"world_xz": [700.0, 1800.0],
		"bearing_note": "South-southeast Terai foothills (~36 km from Darjeeling)",
	},
	{
		"id": "eastern_himalayas",
		"name": "Eastern Himalayas",
		"elevation_m": 8586,
		"coords": "27.7025° N, 88.1475° E",
		"summary": "The Singalila–Kanchenjunga alpine range, Teesta river basin, and Rhododendron & alpine conifer cloud forests spanning Sikkim and northern West Bengal.",
		"in_local_3d": false,
		"world_xz": [-450.0, -1400.0],
		"bearing_note": "North-northwest horizon overlooking the Singalila & Kanchenjunga massif",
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
	{
		"id": "poi_kalimpong_deolo",
		"name": "Deolo Hill & Zang Dhok Palri",
		"region": "kalimpong",
		"category": "Regional Ridge",
		"elevation_m": 1704,
		"coords": "27.0812° N, 88.5015° E",
		"architecture": "Tiered Tibetan Buddhist monastery (Durpin) and stone ridge promenade above the Teesta gorge.",
		"description": "Highest point of Kalimpong overlooking the confluence of the Teesta and Relli rivers.",
	},
	{
		"id": "poi_kurseong_eagles_crag",
		"name": "Eagle's Crag & Makaibari",
		"region": "kurseong",
		"category": "Tea & Viewpoint",
		"elevation_m": 1480,
		"coords": "26.8834° N, 88.2825° E",
		"architecture": "Cliffside observation terrace above historic terraced tea estates and DHR switchbacks.",
		"description": "Commands sweeping views across the Balason valley down to the Siliguri plains.",
	},
	{
		"id": "poi_mirik_sumendu",
		"name": "Sumendu Lake & Bokar Monastery",
		"region": "mirik",
		"category": "Lake & Monastery",
		"elevation_m": 1495,
		"coords": "26.8855° N, 88.1852° E",
		"architecture": "1.25 km mountain lake with arched footbridge, Dhupi pine forest, and Karma Kagyu monastery.",
		"description": "Scenic valley basin nestled between tea gardens and misty cedar ridges.",
	},
	{
		"id": "poi_siliguri_sevoke",
		"name": "Coronation Bridge (Sevoke)",
		"region": "siliguri",
		"category": "Foothills Gateway",
		"elevation_m": 165,
		"coords": "26.8839° N, 88.4728° E",
		"architecture": "1937 reinforced-concrete parabolic arch bridge spanning the emerald Teesta River gorge.",
		"description": "Historic gateway linking Siliguri's Terai plains to Darjeeling, Kalimpong, and Sikkim.",
	},
	{
		"id": "poi_himalayas_kanchenjunga",
		"name": "Kanchenjunga & Singalila Panorama",
		"region": "eastern_himalayas",
		"category": "Alpine Massif",
		"elevation_m": 8586,
		"coords": "27.7025° N, 88.1475° E",
		"architecture": "World's third-highest mountain massif (8,586 m) visible across the northern Darjeeling skyline.",
		"description": "Dominates the northern horizon at sunrise and clear winter mornings from Observatory Hill and Tiger Hill.",
	},
]


static func get_regions() -> Array:
	return REGIONS


static func get_region(region_id: String) -> Dictionary:
	for r in REGIONS:
		if String(r["id"]) == region_id:
			return r
	return REGIONS[0]


static func get_all_pois(region_filter: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in CURATED_POIS:
		if region_filter.is_empty() or String(p["region"]) == region_filter:
			var item: Dictionary = p.duplicate(true)
			# Resolve 3D world position from WorldDatabase landmarks if available
			if item.has("landmark_key") and WorldDatabase != null and WorldDatabase.is_loaded:
				var key := String(item["landmark_key"])
				for lm in WorldDatabase.landmarks:
					if String(lm.get("id", "")) == key or String(lm.get("name", "")).to_lower().contains(key.replace("_", " ")):
						item["world_pos"] = lm.get("pos", [0.0, 2.0, 0.0])
						break
			if not item.has("world_pos"):
				var reg := get_region(String(item["region"]))
				var xz: Array = reg.get("world_xz", [0.0, 0.0])
				item["world_pos"] = [float(xz[0]), 6.0, float(xz[1])]
			out.append(item)

	if (region_filter.is_empty() or region_filter == "darjeeling") and WorldDatabase != null and WorldDatabase.is_loaded:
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
				"description": String(lm.get("description", "Notable Darjeeling landmark and cultural point of interest.")),
				"world_pos": lm.get("pos", [0.0, 2.0, 0.0]),
			})
	return out


static func search_locations(query: String, region_filter: String = "") -> Array[Dictionary]:
	var q := query.strip_edges().to_lower()
	var pois := get_all_pois(region_filter)
	if q.is_empty():
		return pois
	var matches: Array[Dictionary] = []
	for p in pois:
		var hay := "%s %s %s %s" % [
			String(p.get("name", "")),
			String(p.get("category", "")),
			String(p.get("region", "")),
			String(p.get("description", "")),
		]
		if hay.to_lower().contains(q):
			matches.append(p)
	# Also include OSM places from WorldDatabase if Darjeeling or All
	if (region_filter.is_empty() or region_filter == "darjeeling") and WorldDatabase != null and WorldDatabase.is_loaded:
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
