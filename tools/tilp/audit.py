"""Read-only Blender topology audit. All coordinates are relative to root."""
from collections import defaultdict
from math import isfinite

import bpy


def _topology(mesh):
    """Audit the evaluated mesh before releasing Blender's temporary copy."""
    mesh.calc_loop_triangles()
    xyz = [v.co.copy() for v in mesh.vertices]
    # Match coincident polygons even if vertices were split or winding reversed.
    keys = [tuple(round(c, 7) for c in p) for p in xyz]
    edges = defaultdict(list)
    seen = set()
    degenerate = set()
    duplicates = []
    for face in mesh.polygons:
        ids = tuple(face.vertices)
        key = tuple(sorted(keys[i] for i in ids))
        if key in seen:
            duplicates.append(face.index)
        seen.add(key)
        if (len(set(key)) < len(ids) or not isfinite(face.area)
                or face.area < 1e-12 or face.normal.length_squared < 0.5):
            degenerate.add(face.index)
        for a, b in zip(ids, ids[1:] + ids[:1]):
            edges[min(a, b), max(a, b)].append((face.index, a < b))

    adjacency = [[] for _ in mesh.polygons]
    boundary = set()
    counts = dict(open_edges=0, non_manifold=0, inconsistent_normals=0)
    for uses in edges.values():
        if len(uses) != 2:
            counts["open_edges" if len(uses) == 1 else "non_manifold"] += 1
            boundary.update(f for f, _ in uses)
            continue
        (a, forward), (b, other) = uses
        adjacency[a].append(b)
        adjacency[b].append(a)
        if forward == other:
            counts["inconsistent_normals"] += 1

    # A separate volume per connected shell prevents a large good solid
    # masking an inside-out small one. Use a nearby origin to limit cancellation.
    triangles = [[] for _ in mesh.polygons]
    for tri in mesh.loop_triangles:
        triangles[tri.polygon_index].append(tuple(tri.vertices))
        if not isfinite(tri.area) or tri.area < 1e-12:
            degenerate.add(tri.polygon_index)
    unvisited = set(range(len(adjacency)))
    volumes = []
    while unvisited:
        first = unvisited.pop()
        stack = [first]
        component = []
        while stack:
            f = stack.pop()
            component.append(f)
            for other in adjacency[f]:
                if other in unvisited:
                    unvisited.remove(other)
                    stack.append(other)
        if not boundary.isdisjoint(component):
            continue
        origin = xyz[mesh.polygons[first].vertices[0]]
        volume = 0.0
        for f in component:
            for i, j, k in triangles[f]:
                a, b, c = xyz[i] - origin, xyz[j] - origin, xyz[k] - origin
                volume += a.dot(b.cross(c)) / 6.0
        volumes.append(volume)
    counts.update(degenerate_faces=len(degenerate), duplicate_faces=len(duplicates),
                  empty_geometry=int(not mesh.polygons))
    return xyz, len(mesh.polygons), len(mesh.loop_triangles), counts, volumes, [tuple(p.vertices) for p in mesh.polygons]


def audit(root):
    """Return JSON-safe geometry counts, exact transformed bounds and issue names.

    objects counts root and its descendants. mesh_objects counts evaluated
    geometry occurrences, including instanced collections and converted text.
    instances counts those beyond the first use of a shared geometry datablock.
    Pivots may intentionally sit outside a mesh, e.g. a hinge or wheel centre.
    Only singular or non-finite transforms are invalid.
    """
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    members = [root, *root.children_recursive]
    owners = {obj.as_pointer() for obj in members}
    inverse = root.evaluated_get(graph).matrix_world.inverted_safe()
    issues = {key: [] for key in (
        "inconsistent_normals", "inverted_volume", "degenerate_faces",
        "duplicate_faces", "open_edges", "non_manifold", "invalid_pivot",
        "empty_geometry",
    )}
    result = dict(objects=len(members), mesh_objects=0, instances=0,
                  unique_meshes=0, faces=0, triangles=0, unique_triangles=0,
                  bounds=None, pivots={}, issues=issues, details={})
    cache = {}
    faces_world = {}
    result["coincident_faces"] = []
    low, high = [float("inf")] * 3, [-float("inf")] * 3

    def visit(obj, world, name):
        transform = inverse @ world
        det = transform.to_3x3().determinant()
        valid = all(isfinite(x) for row in transform for x in row) and abs(det) > 1e-15
        result["pivots"][name] = list(transform.translation) if valid else None
        if not valid:
            issues["invalid_pivot"].append(name)
        if obj.type not in {"MESH", "FONT", "CURVE", "SURFACE", "META"}:
            return
        result["mesh_objects"] += 1
        source = obj.original
        # Modifiers can produce different topology on linked objects.
        key = (source.data.as_pointer(), source.as_pointer() if source.modifiers else 0)
        if key not in cache:
            mesh = obj.to_mesh()
            if mesh is None:
                issues["empty_geometry"].append(name)
                return
            try:
                cache[key] = _topology(mesh)
            finally:
                obj.to_mesh_clear()
            result["unique_triangles"] += cache[key][2]
        else:
            result["instances"] += 1
        xyz, faces, triangles, counts, volumes, polygons = cache[key]
        result["faces"] += faces
        result["triangles"] += triangles
        if valid:
            for point in xyz:
                for i, x in enumerate(transform @ point):
                    low[i] = min(low[i], x)
                    high[i] = max(high[i], x)
        if valid:
            points = [tuple(round(c,5) for c in transform @ point) for point in xyz]
            for polygon in polygons:
                k = tuple(sorted(points[i] for i in polygon))
                if k in faces_world and faces_world[k] != name:
                    result["coincident_faces"].append([name,faces_world[k]])
                faces_world[k] = name
        counts = counts.copy()
        counts["inverted_volume"] = sum(v * det < -1e-12 for v in volumes)
        if source.name.startswith(("Glass_", "Label_")) or obj.type == "FONT":
            # Boundaries are valid for glazing and flat lettering. Keep
            # checking winding, duplicate polygons and any closed solids.
            counts.pop("open_edges")
        for problem, count in counts.items():
            if count:
                issues[problem].append(name)
                result["details"].setdefault(name, {})[problem] = count

    for source in members:
        obj = source.evaluated_get(graph)
        visit(obj, obj.matrix_world, source.name)
    # Instance records belong to the depsgraph iterator and must be consumed
    # in place. Ignore all emitters outside the supplied hierarchy.
    for item in graph.object_instances:
        if not item.is_instance or not item.parent or item.parent.original.as_pointer() not in owners:
            continue
        # A text object also lists itself as an evaluated glyph generator.
        if item.object.original == item.parent.original:
            continue
        suffix = ".".join(str(i) for i in item.persistent_id if i != 2147483647)
        name = f"{item.parent.original.name}/{item.object.original.name}#{suffix}"
        visit(item.object, item.matrix_world, name)
    result["unique_meshes"] = len(cache)
    if all(isfinite(v) for v in low + high):
        result["bounds"] = dict(min=low, max=high, size=[b - a for a, b in zip(low, high)])
    result["ok"] = result["bounds"] is not None and not any(issues.values()) and not result['coincident_faces']
    return result
