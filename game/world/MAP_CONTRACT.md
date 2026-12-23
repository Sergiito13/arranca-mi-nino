# Map delivery contract v1 — Muse ↔ gameplay

The world scene is content, never gameplay. Deliver a `.tscn` with the MapRoot
script and an associated MapManifest `.tres`. Route assets stay inside
`game/world/<map_id>/`; shared CC0 visuals may live under `assets/`.

```
MapRoot (Node3D, map_root.gd, identity transform)
  Geometry (Node3D)
    Terrain   (StaticBody3D layer 1 children, at least one)
    Roads     (StaticBody3D layer 2 children, at least one)
    Buildings (StaticBody3D layer 3 children, optional)
    Props     (StaticBody3D layer 4 children, optional)
  PlayerStart (Marker3D, local game metres)
  PickupMarkers (Node3D; stable snake_case Marker3D IDs)
  DeliveryMarkers (Node3D; stable snake_case Marker3D IDs)
  TrafficRoutes (Node3D; stable snake_case Path3D IDs, Curve3D >= 2 points)
```

Manifest: contract_version=1; map_id; is_geographic; origin_declared;
origin_label; origin_latitude_deg and origin_longitude_deg (WGS84/EPSG:4326);
origin_elevation_m with origin_elevation_datum; scale_factor (0 < f <= 1);
source_credits (dataset, producer, dates, licence, URL, transformation). X
east, Y up, negative Z north. Local (0,0,0) is the stated real origin after
converting to a local metric frame; one Godot unit = one **game** metre.
Uniform compression: game metres = source metres × scale_factor; e.g.
0.5 means 100 real metres become 50 game metres. Declare the factor; don't
scale the root node. A fictional test map must not claim geographic coordinates.

Collision layers: Terrain 1 (bit 1), Road 2 (bit 2), Buildings 3 (bit 4),
Props 4 (bit 8), Vehicles 5 (bit 16), Triggers 6 (bit 32). Use static bodies
with an enabled collision shape and their exact layer; decorative meshes
need no colliders. Avoid duplicate coplanar surfaces between road and terrain.
Vehicle mask 31, static camera mask 15. Gameplay spawns actors, player,
camera, triggers and HUD; no map scripts touching autoloads or mission state.
Route groups may be empty during phase 0. Credits must also be registered in
assets/LICENCIAS.md before data is included. See docs/arquitectura.md.

No geographic data is required for the synthetic practice map. The scene
loader accepts any compatible PackedScene; invalid maps are rejected before
adding them to the live tree.
