#!/usr/bin/env python3
"""Blender 4.0 Studio — Full Enterable 2-Story Luxury Mansion Estate with Scalable
Wrought-Iron Perimeter Fence, Courtyard Fountain, Grand Staircase, and Complete Interior Furniture
(Living Room, Formal Dining Room, Chef's Kitchen, Master Bedroom, Executive Study, Balconies).
Exports: assets/blender_studio/studio_mansion.glb
"""
import os
import math
import bpy
import bmesh
from mathutils import Vector, Euler

REPO = os.getcwd()
TEX_DIR = os.path.join(REPO, "assets", "blender_studio", "textures")
OUT_DIR = os.path.join(REPO, "assets", "blender_studio")
os.makedirs(OUT_DIR, exist_ok=True)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name, diff=None, nor=None, rough=None, tint=(1, 1, 1, 1),
             metallic=0.0, rough_val=0.72, emit=(0, 0, 0), emit_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = tint
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = rough_val
    if emit_strength > 0.0:
        bsdf.inputs["Emission Color"].default_value = (emit[0], emit[1], emit[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emit_strength

    tc = nt.nodes.new("ShaderNodeTexCoord")

    def load_img(f, non_color=False):
        p = os.path.join(TEX_DIR, f)
        if not os.path.exists(p):
            return None
        img = bpy.data.images.load(p, check_existing=True)
        if non_color:
            img.colorspace_settings.name = "Non-Color"
        return img

    if diff:
        img = load_img(diff, False)
        if img:
            tx = nt.nodes.new("ShaderNodeTexImage")
            tx.image = img
            nt.links.new(tc.outputs["UV"], tx.inputs["Vector"])
            if tint != (1, 1, 1, 1):
                mx = nt.nodes.new("ShaderNodeMix")
                mx.data_type = "RGBA"
                mx.blend_type = "MULTIPLY"
                mx.inputs["Factor"].default_value = 1.0
                mx.inputs["B"].default_value = tint
                nt.links.new(tx.outputs["Color"], mx.inputs["A"])
                nt.links.new(mx.outputs["Result"], bsdf.inputs["Base Color"])
            else:
                nt.links.new(tx.outputs["Color"], bsdf.inputs["Base Color"])
    if rough:
        img = load_img(rough, True)
        if img:
            tx = nt.nodes.new("ShaderNodeTexImage")
            tx.image = img
            nt.links.new(tc.outputs["UV"], tx.inputs["Vector"])
            nt.links.new(tx.outputs["Color"], bsdf.inputs["Roughness"])
    if nor:
        img = load_img(nor, True)
        if img:
            tx = nt.nodes.new("ShaderNodeTexImage")
            tx.image = img
            nt.links.new(tc.outputs["UV"], tx.inputs["Vector"])
            nm = nt.nodes.new("ShaderNodeNormalMap")
            nm.inputs["Strength"].default_value = 0.85
            nt.links.new(tx.outputs["Color"], nm.inputs["Color"])
            nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def box_uv(obj, scale=0.28, fit_01=False):
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    uv = bm.loops.layers.uv.verify()
    if fit_01:
        xs = [v.co.x for v in bm.verts]
        ys = [v.co.y for v in bm.verts]
        zs = [v.co.z for v in bm.verts]
        dx = max(1e-4, max(xs) - min(xs))
        dy = max(1e-4, max(ys) - min(ys))
        dz = max(1e-4, max(zs) - min(zs))
        mx, my, mz = min(xs), min(ys), min(zs)
        for f in bm.faces:
            n = f.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            for lp in f.loops:
                c = lp.vert.co
                if az >= ax and az >= ay:
                    lp[uv].uv = ((c.x - mx) / dx, (c.y - my) / dy)
                elif ax >= ay:
                    lp[uv].uv = ((c.y - my) / dy, (c.z - mz) / dz)
                else:
                    lp[uv].uv = ((c.x - mx) / dx, (c.z - mz) / dz)
    else:
        for f in bm.faces:
            n = f.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            for lp in f.loops:
                c = lp.vert.co
                if az >= ax and az >= ay:
                    lp[uv].uv = (c.x * scale, c.y * scale)
                elif ax >= ay:
                    lp[uv].uv = (c.y * scale, c.z * scale)
                else:
                    lp[uv].uv = (c.x * scale, c.z * scale)
    bm.to_mesh(me)
    bm.free()


def add_box(name, center, size, mat, rot=(0, 0, 0), bevel_w=0.0, uv_scale=0.28, fit_01=False):
    me = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel_w > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel_w, segments=2, affect="EDGES", clamp_overlap=True)
    bm.to_mesh(me)
    bm.free()
    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    box_uv(obj, uv_scale, fit_01)
    return obj


def add_cyl(name, center, r1, depth, mat, segs=16, rot=(0, 0, 0), r2=None):
    me = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segs,
        radius1=r1, radius2=r2 if r2 is not None else r1, depth=depth
    )
    bm.to_mesh(me)
    bm.free()
    obj.location = Vector(center)
    obj.rotation_euler = Euler(rot, "XYZ")
    obj.data.materials.append(mat)
    box_uv(obj, 0.35)
    return obj


def build_mansion():
    reset_scene()

    # Rich PBR Material Palette
    M = {
        "plaster": make_mat("M_Plaster", "mansion_plaster_diff.jpg", "mansion_plaster_nor.jpg", "mansion_plaster_rough.jpg", (0.94, 0.91, 0.85, 1)),
        "interior": make_mat("M_Interior", "mansion_plaster_diff.jpg", "mansion_plaster_nor.jpg", "mansion_plaster_rough.jpg", (0.88, 0.84, 0.77, 1)),
        "stone": make_mat("M_Stone", "wall_concrete_diff.jpg", "wall_concrete_nor.jpg", "wall_concrete_rough.jpg", (0.76, 0.74, 0.69, 1)),
        "marble": make_mat("M_Marble", "mansion_marble_diff.jpg", "mansion_marble_nor.jpg", "mansion_marble_rough.jpg", rough_val=0.22),
        "hardwood": make_mat("M_Hardwood", "mansion_hardwood_diff.jpg", "mansion_hardwood_nor.jpg", "mansion_hardwood_rough.jpg", rough_val=0.35),
        "mahogany": make_mat("M_Mahogany", "mansion_mahogany_diff.jpg", "mansion_mahogany_nor.jpg", "mansion_mahogany_rough.jpg", rough_val=0.32),
        "leather": make_mat("M_Leather", "mansion_leather_diff.jpg", "mansion_leather_nor.jpg", "mansion_leather_rough.jpg", rough_val=0.40),
        "rug": make_mat("M_Rug", "mansion_rug_diff.jpg", "mansion_rug_nor.jpg", "mansion_rug_rough.jpg", rough_val=0.92),
        "roof": make_mat("M_Roof", "mansion_roof_diff.jpg", "mansion_roof_nor.jpg", "mansion_roof_rough.jpg", rough_val=0.72),
        "iron": make_mat("M_WroughtIron", "armor_metal_diff.jpg", "armor_metal_nor.jpg", "armor_metal_rough.jpg", (0.12, 0.13, 0.14, 1), metallic=0.82, rough_val=0.38),
        "brass": make_mat("M_Brass", None, None, None, (0.82, 0.66, 0.28, 1), metallic=0.88, rough_val=0.25),
        "steel": make_mat("M_Stainless", None, None, None, (0.76, 0.78, 0.80, 1), metallic=0.88, rough_val=0.22),
        "glass": make_mat("M_Glass", None, None, None, (0.55, 0.72, 0.80, 1), metallic=0.15, rough_val=0.06),
        "tv_screen": make_mat("M_TV", None, None, None, (0.04, 0.05, 0.07, 1), metallic=0.2, rough_val=0.10),
        "linen": make_mat("M_Linen", None, None, None, (0.88, 0.86, 0.82, 1), rough_val=0.88),
        "navy_throw": make_mat("M_Navy", None, None, None, (0.12, 0.18, 0.32, 1), rough_val=0.85),
        "hedge": make_mat("M_Hedge", "grass_ground_diff.jpg", "grass_ground_nor.jpg", "grass_ground_rough.jpg", (0.65, 0.88, 0.58, 1), rough_val=0.88),
        "water": make_mat("M_Water", None, None, None, (0.14, 0.44, 0.58, 1), metallic=0.1, rough_val=0.08),
        "lamp_glow": make_mat("M_LampGlow", None, None, None, (1.0, 0.90, 0.68, 1), rough_val=0.2, emit=(1.0, 0.82, 0.45), emit_strength=2.2),
        "ember": make_mat("M_Ember", None, None, None, (0.95, 0.32, 0.05, 1), rough_val=0.5, emit=(1.0, 0.35, 0.06), emit_strength=2.8),
        "painting": make_mat("M_Painting", "mansion_painting_diff.jpg", None, None, rough_val=0.5),
        "book_red": make_mat("M_BookR", None, None, None, (0.48, 0.12, 0.12, 1), rough_val=0.75),
        "book_blue": make_mat("M_BookB", None, None, None, (0.12, 0.22, 0.42, 1), rough_val=0.75),
        "book_green": make_mat("M_BookG", None, None, None, (0.14, 0.34, 0.18, 1), rough_val=0.75),
    }

    # ==========================================================================
    # 1. ESTATE COURTYARD SLAB, FOUNDATION PLINTH & SCALABLE PERIMETER FENCE
    # ==========================================================================
    # Deep stone courtyard foundation pad (40m x 36m, Z=-1.4..+0.04) -> ZERO terrain clip!
    add_box("Estate_Apron", (0, -3.0, -0.68), (40.4, 36.4, 1.44), M["stone"], uv_scale=0.18)
    # Grand paved driveway & front terrace walkway
    add_box("Courtyard_Path", (0, -14.8, 0.06), (7.6, 12.2, 0.06), M["marble"], uv_scale=0.35)
    # Main Mansion House Foundation Plinth (26.6m x 18.6m, Z=-1.5..+0.20)
    add_box("Mansion_Plinth", (0, 0, -0.65), (26.6, 18.6, 1.70), M["stone"], bevel_w=0.04)
    # Portico entrance stairs (3 gentle broad marble steps at Y=-11.8..-12.8)
    for si in range(3):
        add_box(f"PorticoStep_{si}", (0, -11.4 - si * 0.42, 0.16 - si * 0.06), (5.8 + si * 0.5, 0.46, 0.10), M["marble"])

    # --- WROUGHT-IRON ESTATE PERIMETER FENCE (Scalable everywhere, height 1.75m!) ---
    # Front fence Y = -21.0, Back fence Y = +15.0, Left X = -20.0, Right X = +20.0
    def add_fence_segment(name, p1, p2, low_breach=False):
        v1, v2 = Vector(p1), Vector(p2)
        mid = (v1 + v2) * 0.5
        diff = v2 - v1
        length = diff.length
        ang = math.atan2(diff.y, diff.x)
        # Low stone curb wall (0.64m high -> easy to step/vault!)
        add_box(f"{name}_Base", (mid.x, mid.y, 0.34), (length, 0.42, 0.68), M["stone"], rot=(0, 0, ang), bevel_w=0.03)
        if not low_breach:
            # Top & bottom horizontal iron rails (total fence height = 1.72m -> scalable with Jump/Vault!)
            add_box(f"{name}_RailB", (mid.x, mid.y, 0.78), (length, 0.08, 0.08), M["iron"], rot=(0, 0, ang))
            add_box(f"{name}_RailT", (mid.x, mid.y, 1.68), (length, 0.08, 0.08), M["iron"], rot=(0, 0, ang))
            n_pickets = max(3, int(length / 0.42))
            for k in range(1, n_pickets):
                t = k / n_pickets
                px = v1.x + diff.x * t
                py = v1.y + diff.y * t
                add_box(f"{name}_P_{k}", (px, py, 1.24), (0.045, 0.045, 0.94), M["iron"])

    def add_fence_pier(name, x, y, tall=False):
        h = 2.55 if tall else 2.05
        add_box(f"{name}_Body", (x, y, h * 0.5), (0.76, 0.76, h), M["stone"], bevel_w=0.03)
        add_box(f"{name}_Cap", (x, y, h + 0.08), (0.94, 0.94, 0.16), M["plaster"], bevel_w=0.02)
        if tall:
            add_box(f"{name}_Lamp", (x, y, h + 0.34), (0.34, 0.34, 0.38), M["lamp_glow"])
            add_box(f"{name}_LampTop", (x, y, h + 0.56), (0.44, 0.44, 0.08), M["iron"])

    # Front fence piers & segments (leaves grand double gate at X in [-3.4, +3.4])
    front_xs = [-20.0, -14.0, -8.5, -3.4, 3.4, 8.5, 14.0, 20.0]
    for i, fx in enumerate(front_xs):
        add_fence_pier(f"PierF_{i}", fx, -21.0, tall=(abs(fx) < 4.0 or abs(fx) > 19.0))
    for a, b in [(-20.0, -14.0), (-14.0, -8.5), (-8.5, -3.4), (3.4, 8.5), (8.5, 14.0), (14.0, 20.0)]:
        add_fence_segment(f"FenceF_{a}", (a, -21.0, 0), (b, -21.0, 0))

    # Front Ornamental Iron Gates — partially swung open inward at 48 deg so you can either
    # scale the perimeter fence OR breach through the gatehouse driveway!
    for side in [-1, 1]:
        hinge = Vector((side * 3.3, -21.0, 0))
        ang = math.radians(-52 * side)
        gx = hinge.x - side * math.cos(ang) * 1.55
        gy = hinge.y + math.sin(abs(ang)) * 1.55
        add_box(f"GateFrame_{side}", (gx, gy, 1.35), (3.0, 0.08, 2.2), M["iron"], rot=(0, 0, ang))
        add_box(f"GateTrim_{side}", (gx, gy, 2.48), (3.05, 0.12, 0.10), M["brass"], rot=(0, 0, ang))

    # Left, Right, and Rear Perimeter Fences (with climbable crate/planter steps outside!)
    side_ys = [-21.0, -14.0, -7.0, 0.0, 7.5, 15.0]
    for side, sx in [("L", -20.0), ("R", 20.0)]:
        for i in range(len(side_ys) - 1):
            add_fence_pier(f"Pier{side}_{i}", sx, side_ys[i + 1], tall=(i == len(side_ys) - 2))
            # Make one flank section a low breached stone wall for ultra-fast tactical vaulting!
            add_fence_segment(f"Fence{side}_{i}", (sx, side_ys[i], 0), (sx, side_ys[i + 1], 0), low_breach=(i == 2))
    back_xs = [-20.0, -12.0, -4.0, 4.0, 12.0, 20.0]
    for i in range(len(back_xs) - 1):
        if i > 0:
            add_fence_pier(f"PierB_{i}", back_xs[i], 15.0)
        add_fence_segment(f"FenceB_{i}", (back_xs[i], 15.0, 0), (back_xs[i + 1], 15.0, 0))

    # Tactical scaling step crates / stone planter ledges right outside the front fence
    # so players can sprint up and scale right over the wrought-iron fence!
    for cx, cy in [(-11.2, -21.7), (11.2, -21.7), (-20.7, -10.5), (20.7, -10.5)]:
        add_box(f"ScaleCrate_{cx}_{cy}", (cx, cy, 0.45), (1.35, 0.95, 0.90), M["mahogany"], bevel_w=0.03)

    # --- COURTYARD MARBLE FOUNTAIN & MANICURED HEDGES ---
    add_cyl("Fountain_Rim", (0, -15.6, 0.36), 2.55, 0.64, M["marble"], segs=24)
    add_cyl("Fountain_Water", (0, -15.6, 0.56), 2.25, 0.28, M["water"], segs=24)
    add_cyl("Fountain_Pedestal", (0, -15.6, 1.05), 0.42, 1.35, M["marble"], segs=16, r2=0.28)
    add_cyl("Fountain_Bowl1", (0, -15.6, 1.65), 1.15, 0.22, M["marble"], segs=20, r2=0.65)
    add_cyl("Fountain_Spire", (0, -15.6, 2.20), 0.22, 0.95, M["marble"], segs=12, r2=0.08)
    # Courtyard manicured boxwood hedges
    for hx in [-10.5, 10.5]:
        add_box(f"Hedge_F_{hx}", (hx, -17.5, 0.55), (6.5, 1.2, 1.05), M["hedge"], bevel_w=0.14)
        add_box(f"Hedge_S_{hx}", (hx * 1.45, -13.0, 0.55), (1.2, 6.5, 1.05), M["hedge"], bevel_w=0.14)

    # ==========================================================================
    # 2. GROUND FLOOR SHELL & INTERIORS (Z = 0.20 .. 4.40)
    # ==========================================================================
    # Distinct Room Floor Surfaces (sitting cleanly at Z = 0.22)
    add_box("Floor_Foyer_Marble", (0.0, 0.0, 0.22), (9.6, 18.0, 0.06), M["marble"], uv_scale=0.35)
    add_box("Floor_Living_Wood", (-8.9, 0.0, 0.22), (8.2, 18.0, 0.06), M["hardwood"], uv_scale=0.35)
    add_box("Floor_Dining_Wood", (8.9, -4.0, 0.22), (8.2, 10.0, 0.06), M["hardwood"], uv_scale=0.35)
    add_box("Floor_Kitchen_Marble", (8.9, 5.0, 0.22), (8.2, 8.0, 0.06), M["marble"], uv_scale=0.40)

    # Front Grand Portico (Y = -9.0 .. -11.6, X = -5.2 .. +5.2)
    add_box("Portico_Slab", (0, -10.3, 0.14), (10.6, 2.8, 0.28), M["marble"])
    for cx in [-4.7, -2.1, 2.1, 4.7]:
        add_box(f"ColBase_{cx}", (cx, -11.3, 0.42), (0.78, 0.78, 0.36), M["stone"])
        add_cyl(f"ColShaft_{cx}", (cx, -11.3, 2.35), 0.31, 3.85, M["plaster"], segs=18, r2=0.27)
        add_box(f"ColCap_{cx}", (cx, -11.3, 4.32), (0.82, 0.82, 0.24), M["stone"])

    # Ground Floor Front Wall (Y = -8.9): Grand Open Double Entry X in [-2.1, +2.1] + 4 Tall Windows
    add_box("GF_Front_L1", (-11.6, -8.9, 2.30), (2.8, 0.42, 4.2), M["plaster"])
    add_box("GF_Front_L2", (-4.2, -8.9, 2.30), (4.2, 0.42, 4.2), M["plaster"])
    add_box("GF_Front_LWinLo", (-8.2, -8.9, 0.72), (4.2, 0.42, 1.05), M["plaster"])
    add_box("GF_Front_LWinHi", (-8.2, -8.9, 3.85), (4.2, 0.42, 1.10), M["plaster"])
    add_box("GF_Front_R1", (11.6, -8.9, 2.30), (2.8, 0.42, 4.2), M["plaster"])
    add_box("GF_Front_R2", (4.2, -8.9, 2.30), (4.2, 0.42, 4.2), M["plaster"])
    add_box("GF_Front_RWinLo", (8.2, -8.9, 0.72), (4.2, 0.42, 1.05), M["plaster"])
    add_box("GF_Front_RWinHi", (8.2, -8.9, 3.85), (4.2, 0.42, 1.10), M["plaster"])
    add_box("GF_Front_Lint", (0.0, -8.9, 3.92), (4.4, 0.46, 0.96), M["stone"])
    # Heavy carved mahogany double front doors swung open inward!
    add_box("FrontDoor_L", (-2.1, -7.75, 1.92), (0.14, 1.95, 3.40), M["mahogany"], rot=(0, 0, math.radians(-12)))
    add_box("FrontDoor_R", (2.1, -7.75, 1.92), (0.14, 1.95, 3.40), M["mahogany"], rot=(0, 0, math.radians(12)))

    # Ground Floor Back Wall (Y = +8.9): Rear Patio Double Door X in [-1.8, +1.8] + Windows
    add_box("GF_Back_L1", (-11.6, 8.9, 2.30), (2.8, 0.42, 4.2), M["plaster"])
    add_box("GF_Back_L2", (-4.1, 8.9, 2.30), (4.6, 0.42, 4.2), M["plaster"])
    add_box("GF_Back_LWinLo", (-8.3, 8.9, 0.72), (4.0, 0.42, 1.05), M["plaster"])
    add_box("GF_Back_LWinHi", (-8.3, 8.9, 3.85), (4.0, 0.42, 1.10), M["plaster"])
    add_box("GF_Back_R1", (11.6, 8.9, 2.30), (2.8, 0.42, 4.2), M["plaster"])
    add_box("GF_Back_R2", (4.1, 8.9, 2.30), (4.6, 0.42, 4.2), M["plaster"])
    add_box("GF_Back_RWinLo", (8.3, 8.9, 0.72), (4.0, 0.42, 1.05), M["plaster"])
    add_box("GF_Back_RWinHi", (8.3, 8.9, 3.85), (4.0, 0.42, 1.10), M["plaster"])
    add_box("GF_Back_Lint", (0.0, 8.9, 3.92), (3.8, 0.46, 0.96), M["stone"])

    # Side Walls (X = -12.9 West, X = +12.9 East) with wide flanking doors & windows
    for side, sx in [("W", -12.9), ("E", 12.9)]:
        add_box(f"GF_{side}_F", (sx, -5.6, 2.30), (0.42, 6.4, 4.2), M["plaster"])
        add_box(f"GF_{side}_B", (sx, 5.6, 2.30), (0.42, 6.4, 4.2), M["plaster"])
        add_box(f"GF_{side}_Lint", (sx, 0.0, 3.90), (0.46, 5.0, 1.0), M["stone"])
        # Open flanking side doorway Y in [-1.4, +1.4] + flanking pilasters
        add_box(f"GF_{side}_PF", (sx, -2.0, 2.30), (0.42, 1.2, 4.2), M["plaster"])
        add_box(f"GF_{side}_PB", (sx, 2.0, 2.30), (0.42, 1.2, 4.2), M["plaster"])

    # Interior Grand Archway Columns separating Foyer from Living Room (X=-4.8) & Dining/Kitchen (X=+4.8)
    for ix in [-4.8, 4.8]:
        add_box(f"IntWallF_{ix}", (ix, -6.8, 2.30), (0.36, 4.0, 4.2), M["interior"])
        add_box(f"IntWallB_{ix}", (ix, 6.8, 2.30), (0.36, 4.0, 4.2), M["interior"])
        add_box(f"IntArchTop_{ix}", (ix, 0.0, 3.95), (0.38, 9.8, 0.90), M["interior"])
        add_cyl(f"IntCol1_{ix}", (ix, -2.2, 2.05), 0.24, 3.7, M["marble"], segs=16)
        add_cyl(f"IntCol2_{ix}", (ix, 2.2, 2.05), 0.24, 3.7, M["marble"], segs=16)

    # --- GRAND FOYER STAIRCASE (Wide 3.4m climbable marble steps up to 2nd Floor!) ---
    # Starts at Y = -1.2 ascending smoothly to Y = +5.6, Z = 0.25 .. 4.48
    n_steps = 16
    for i in range(n_steps):
        t = (i + 0.5) / n_steps
        sy = -1.0 + t * 6.8
        sz = 0.25 + t * 4.22
        add_box(f"GrandStep_{i}", (0.0, sy, sz - 0.12), (3.4, 0.50, 0.28), M["marble"])
        # Crimson carpet runner down the center of the grand staircase!
        add_box(f"StairRunner_{i}", (0.0, sy, sz + 0.03), (1.7, 0.52, 0.03), M["rug"])
    # Mahogany staircase balustrades
    slope_ang = math.atan2(4.22, 6.8)
    for rx in [-1.72, 1.72]:
        add_box(f"StairRail_{rx}", (rx, 2.4, 3.35), (0.14, 8.1, 0.14), M["mahogany"], rot=(slope_ang, 0, 0))
        add_box(f"StairNewelB_{rx}", (rx, -1.1, 0.85), (0.24, 0.24, 1.25), M["mahogany"])
        add_box(f"StairNewelT_{rx}", (rx, 5.9, 5.05), (0.24, 0.24, 1.25), M["mahogany"])

    # Hanging Grand Crystal & Brass Chandelier above Foyer (Z = 6.9)
    add_cyl("Chand_Chain", (0, -4.2, 7.8), 0.04, 1.6, M["brass"], segs=8)
    add_cyl("Chand_Hub", (0, -4.2, 6.85), 0.24, 0.45, M["brass"], segs=12)
    for ci in range(8):
        ang = ci * math.tau / 8.0
        cx, cy = math.cos(ang) * 1.15, -4.2 + math.sin(ang) * 1.15
        add_box(f"ChandArm_{ci}", (cx * 0.5, -4.2 + math.sin(ang) * 0.58, 6.80), (1.15, 0.05, 0.05), M["brass"], rot=(0, 0, ang))
        add_cyl(f"ChandBulb_{ci}", (cx, cy, 7.05), 0.09, 0.26, M["lamp_glow"], segs=10)

    # ==========================================================================
    # 3. GROUND FLOOR LUXURY FURNITURE
    # ==========================================================================
    # --- WEST WING: LIVING ROOM (X in [-12.6, -5.0]) ---
    # Grand Persian Rug
    add_box("Living_Rug", (-8.8, -1.5, 0.26), (5.6, 6.8, 0.03), M["rug"], fit_01=True)
    # Stone Fireplace + Mantle + Glowing Embers + Oil Painting on West Wall (X=-12.3, Y=-4.5)
    add_box("Fireplace_Base", (-12.25, -4.5, 0.35), (0.95, 2.8, 0.26), M["stone"])
    add_box("Fireplace_L", (-12.30, -5.55, 1.15), (0.85, 0.65, 1.65), M["stone"])
    add_box("Fireplace_R", (-12.30, -3.45, 1.15), (0.85, 0.65, 1.65), M["stone"])
    add_box("Fireplace_Top", (-12.30, -4.5, 2.05), (0.88, 2.8, 0.45), M["stone"])
    add_box("Fireplace_Mantle", (-12.20, -4.5, 2.34), (1.05, 3.05, 0.14), M["mahogany"], bevel_w=0.02)
    add_box("Fireplace_Flue", (-12.40, -4.5, 3.35), (0.72, 2.2, 1.95), M["stone"])
    add_box("Fireplace_Fire", (-12.35, -4.5, 0.62), (0.45, 1.15, 0.34), M["ember"])
    # Framed Landscape Painting over Fireplace
    add_box("PaintFrame_Fire", (-12.02, -4.5, 3.25), (0.08, 1.85, 1.25), M["brass"])
    add_box("PaintCanvas_Fire", (-11.97, -4.5, 3.25), (0.04, 1.65, 1.05), M["painting"], fit_01=True)

    # L-Shaped Tufted Leather Sectional Sofa (facing fireplace & TV)
    add_box("Sofa_Base1", (-7.8, -4.2, 0.46), (1.05, 3.4, 0.44), M["leather"], bevel_w=0.06)
    add_box("Sofa_Back1", (-7.42, -4.2, 0.90), (0.28, 3.4, 0.72), M["leather"], bevel_w=0.05)
    add_box("Sofa_Arm1", (-7.8, -5.85, 0.68), (1.05, 0.24, 0.56), M["leather"], bevel_w=0.04)
    add_box("Sofa_Base2", (-9.4, -2.55, 0.46), (2.4, 1.05, 0.44), M["leather"], bevel_w=0.06)
    add_box("Sofa_Back2", (-9.4, -2.18, 0.90), (2.4, 0.28, 0.72), M["leather"], bevel_w=0.05)
    # Matching Leather Armchair
    add_box("Armchair_Base", (-9.6, -6.2, 0.46), (1.05, 1.05, 0.44), M["leather"], rot=(0, 0, math.radians(-28)), bevel_w=0.06)
    add_box("Armchair_Back", (-9.6, -6.58, 0.88), (1.05, 0.26, 0.68), M["leather"], rot=(0, 0, math.radians(-28)), bevel_w=0.05)
    # Mahogany & Glass Coffee Table
    add_box("CoffeeTable_Top", (-9.6, -4.3, 0.64), (1.45, 2.05, 0.08), M["mahogany"], bevel_w=0.02)
    add_box("CoffeeTable_Glass", (-9.6, -4.3, 0.69), (1.15, 1.75, 0.03), M["glass"])
    for lx in [-10.2, -9.0]:
        for ly in [-5.2, -3.4]:
            add_box(f"CTLeg_{lx}_{ly}", (lx, ly, 0.42), (0.09, 0.09, 0.40), M["mahogany"])

    # Media Console + Large Flat-Screen TV on Rear Living Room Wall (Y = +8.2, X = -8.8)
    add_box("TV_Console", (-8.8, 8.15, 0.56), (3.4, 0.68, 0.68), M["mahogany"], bevel_w=0.03)
    add_box("TV_Frame", (-8.8, 8.32, 1.75), (2.75, 0.12, 1.55), M["iron"])
    add_box("TV_Screen", (-8.8, 8.24, 1.75), (2.58, 0.04, 1.40), M["tv_screen"])
    # Tall Mahogany Bookcase with Colored Books along West Back Wall (X=-12.3, Y=+4.8)
    add_box("Bookcase_Body", (-12.35, 4.8, 1.65), (0.58, 2.6, 2.85), M["mahogany"], bevel_w=0.02)
    bcols = [M["book_red"], M["book_blue"], M["book_green"], M["mahogany"]]
    for shelf in range(4):
        sz = 0.62 + shelf * 0.62
        add_box(f"BookShelf_{shelf}", (-12.22, 4.8, sz), (0.50, 2.4, 0.05), M["mahogany"])
        for bi in range(9):
            by = 3.85 + bi * 0.24
            add_box(f"Book_{shelf}_{bi}", (-12.22, by, sz + 0.18), (0.28, 0.14, 0.30 + (bi % 3) * 0.04), bcols[(shelf + bi) % 4])
    # Brass Floor Lamp
    add_cyl("FloorLamp_Base", (-6.4, -5.8, 0.28), 0.28, 0.08, M["brass"], segs=12)
    add_cyl("FloorLamp_Pole", (-6.4, -5.8, 1.15), 0.035, 1.75, M["brass"], segs=8)
    add_cyl("FloorLamp_Shade", (-6.4, -5.8, 2.02), 0.32, 0.36, M["lamp_glow"], segs=14, r2=0.18)

    # --- EAST WING: FORMAL DINING ROOM (Y in [-8.5, +1.0]) & CHEF'S KITCHEN (Y in [+1.5, +8.5]) ---
    # Dining Room Rug + Long Mahogany Dining Table + 6 Chairs
    add_box("Dining_Rug", (8.8, -4.0, 0.26), (4.6, 6.2, 0.03), M["rug"], fit_01=True)
    add_box("Dining_Top", (8.8, -4.0, 1.02), (1.75, 4.2, 0.10), M["mahogany"], bevel_w=0.03)
    for lx in [8.1, 9.5]:
        for ly in [-5.8, -2.2]:
            add_box(f"DLeg_{lx}_{ly}", (lx, ly, 0.60), (0.12, 0.12, 0.78), M["mahogany"])
    # 6 Dining Chairs (3 per side)
    for side in [-1, 1]:
        for cy in [-5.3, -4.0, -2.7]:
            cx = 8.8 + side * 1.12
            add_box(f"ChairSeat_{side}_{cy}", (cx, cy, 0.68), (0.56, 0.56, 0.08), M["leather"], bevel_w=0.02)
            add_box(f"ChairBack_{side}_{cy}", (cx + side * 0.24, cy, 1.08), (0.08, 0.54, 0.78), M["mahogany"], bevel_w=0.02)
            add_box(f"ChairLegs_{side}_{cy}", (cx, cy, 0.44), (0.48, 0.48, 0.42), M["mahogany"])
    # Sideboard Credenza & Wall Painting along East Wall (X=+12.3, Y=-4.0)
    add_box("Credenza", (12.25, -4.0, 0.66), (0.72, 3.2, 0.88), M["mahogany"], bevel_w=0.03)
    add_box("PaintFrame_Din", (12.60, -4.0, 2.25), (0.08, 2.1, 1.35), M["brass"])
    add_box("PaintCanvas_Din", (12.55, -4.0, 2.25), (0.04, 1.9, 1.15), M["painting"], fit_01=True)

    # Chef's Kitchen: Marble-Top Center Island + Perimeter Cabinets + Fridge + Stove
    add_box("Kitchen_IslandBase", (8.6, 4.6, 0.66), (1.35, 3.4, 0.88), M["mahogany"], bevel_w=0.03)
    add_box("Kitchen_IslandTop", (8.6, 4.6, 1.14), (1.52, 3.58, 0.09), M["marble"], bevel_w=0.02)
    for sy in [3.5, 4.6, 5.7]:
        add_cyl(f"Barstool_{sy}", (7.45, sy, 0.68), 0.22, 0.08, M["leather"], segs=12)
        add_cyl(f"BarstoolLeg_{sy}", (7.45, sy, 0.45), 0.05, 0.45, M["steel"], segs=8)
    # Rear Kitchen Counter & Upper Cabinets (Y=+8.2)
    add_box("Kitchen_Counter", (9.2, 8.15, 0.66), (6.4, 0.85, 0.88), M["mahogany"])
    add_box("Kitchen_CounterTop", (9.2, 8.15, 1.13), (6.5, 0.92, 0.08), M["marble"])
    add_box("Kitchen_UpperCab", (9.2, 8.35, 2.55), (6.4, 0.52, 0.95), M["mahogany"])
    # Stainless Steel Double-Door Fridge & Range Stove along East Wall (X=+12.1)
    add_box("Kitchen_Fridge", (12.15, 6.9, 1.38), (0.95, 1.25, 2.30), M["steel"], bevel_w=0.03)
    add_box("Kitchen_Stove", (12.18, 4.5, 0.68), (0.90, 1.15, 0.92), M["steel"], bevel_w=0.02)
    add_box("Kitchen_Hood", (12.22, 4.5, 2.45), (0.85, 1.25, 0.65), M["steel"])

    # ==========================================================================
    # 4. SECOND FLOOR SLAB, GALLERY, BALCONY & WALLS (Z = 4.45 .. 8.55)
    # ==========================================================================
    # Floor 2 Deck — leaving a dramatic double-height Foyer stairwell void at X in [-3.4, +3.4], Y in [-6.8, +5.4]
    add_box("F2_WestWing", (-8.9, 0.0, 4.45), (8.4, 18.0, 0.28), M["hardwood"], uv_scale=0.35)
    add_box("F2_EastWing", (8.9, 0.0, 4.45), (8.4, 18.0, 0.28), M["hardwood"], uv_scale=0.35)
    add_box("F2_GalleryRear", (0.0, 7.2, 4.45), (9.8, 3.6, 0.28), M["marble"], uv_scale=0.35)
    add_box("F2_GalleryFront", (0.0, -7.8, 4.45), (9.8, 2.4, 0.28), M["marble"], uv_scale=0.35)
    add_box("F2_GalleryL", (-4.1, 0.0, 4.45), (1.6, 14.0, 0.28), M["marble"], uv_scale=0.35)
    add_box("F2_GalleryR", (4.1, 0.0, 4.45), (1.6, 14.0, 0.28), M["marble"], uv_scale=0.35)

    # Interior Gallery Overlook Railings (waist high so you can shoot down into the foyer!)
    add_box("GalRail_F", (0.0, -6.65, 5.10), (6.8, 0.14, 0.98), M["mahogany"])
    add_box("GalRail_L", (-3.35, -0.6, 5.10), (0.14, 12.0, 0.98), M["mahogany"])
    add_box("GalRail_R", (3.35, -0.6, 5.10), (0.14, 12.0, 0.98), M["mahogany"])

    # Grand Front Portico Balcony Deck (Y = -9.0 .. -11.8, X = -5.2 .. +5.2)
    add_box("FrontBalc_Slab", (0.0, -10.4, 4.48), (10.6, 2.9, 0.28), M["stone"], bevel_w=0.03)
    add_box("FrontBalc_RailF", (0.0, -11.75, 5.14), (10.6, 0.24, 1.05), M["plaster"])
    add_box("FrontBalc_RailL", (-5.18, -10.4, 5.14), (0.24, 2.7, 1.05), M["plaster"])
    add_box("FrontBalc_RailR", (5.18, -10.4, 5.14), (0.24, 2.7, 1.05), M["plaster"])

    # Second Floor Outer Walls (Z = 4.60 .. 8.55)
    # Front wall with open balcony double doorway X in [-1.9, +1.9] + tall windows
    add_box("F2_Front_L1", (-11.6, -8.9, 6.58), (2.8, 0.40, 3.95), M["plaster"])
    add_box("F2_Front_L2", (-4.1, -8.9, 6.58), (4.4, 0.40, 3.95), M["plaster"])
    add_box("F2_Front_LWinLo", (-8.3, -8.9, 5.10), (4.0, 0.40, 1.00), M["plaster"])
    add_box("F2_Front_LWinHi", (-8.3, -8.9, 8.05), (4.0, 0.40, 1.00), M["plaster"])
    add_box("F2_Front_R1", (11.6, -8.9, 6.58), (2.8, 0.40, 3.95), M["plaster"])
    add_box("F2_Front_R2", (4.1, -8.9, 6.58), (4.4, 0.40, 3.95), M["plaster"])
    add_box("F2_Front_RWinLo", (8.3, -8.9, 5.10), (4.0, 0.40, 1.00), M["plaster"])
    add_box("F2_Front_RWinHi", (8.3, -8.9, 8.05), (4.0, 0.40, 1.00), M["plaster"])
    add_box("F2_Front_Lint", (0.0, -8.9, 8.10), (4.0, 0.44, 0.90), M["stone"])

    # Back wall 2nd floor with windows
    add_box("F2_Back_Lo", (0.0, 8.9, 5.12), (26.2, 0.40, 1.05), M["plaster"])
    add_box("F2_Back_Hi", (0.0, 8.9, 8.05), (26.2, 0.40, 1.00), M["plaster"])
    for bx in [-11.5, -4.5, 4.5, 11.5]:
        add_box(f"F2_BackP_{bx}", (bx, 8.9, 6.60), (3.2, 0.40, 1.95), M["plaster"])

    # Side walls 2nd floor with windows
    for side, sx in [("W", -12.9), ("E", 12.9)]:
        add_box(f"F2_{side}_Lo", (sx, 0.0, 5.12), (0.40, 18.0, 1.05), M["plaster"])
        add_box(f"F2_{side}_Hi", (sx, 0.0, 8.05), (0.40, 18.0, 1.00), M["plaster"])
        for by in [-7.2, 0.0, 7.2]:
            add_box(f"F2_{side}P_{by}", (sx, by, 6.60), (0.40, 3.6, 1.95), M["plaster"])

    # Interior 2nd-floor partition walls with wide 2.8m open bedroom/study doorways
    for ix in [-4.8, 4.8]:
        add_box(f"F2_PartF_{ix}", (ix, -5.2, 6.58), (0.32, 7.4, 3.95), M["interior"])
        add_box(f"F2_PartB_{ix}", (ix, 6.8, 6.58), (0.32, 4.2, 3.95), M["interior"])
        add_box(f"F2_PartLint_{ix}", (ix, 1.6, 8.08), (0.34, 6.2, 0.94), M["interior"])

    # ==========================================================================
    # 5. SECOND FLOOR FURNITURE: MASTER BEDROOM (WEST) & EXECUTIVE STUDY (EAST)
    # ==========================================================================
    # --- MASTER BEDROOM (X in [-12.6, -5.0], Z = 4.60) ---
    add_box("Bed_Rug", (-9.0, -1.0, 4.61), (5.2, 6.4, 0.03), M["rug"], fit_01=True)
    # King-Size Mahogany Bed against West Wall (X = -11.1, Y = -1.2)
    add_box("Bed_Frame", (-10.9, -1.2, 4.86), (2.7, 2.5, 0.44), M["mahogany"], bevel_w=0.04)
    add_box("Bed_Headboard", (-12.22, -1.2, 5.55), (0.20, 2.65, 1.75), M["leather"], bevel_w=0.05)
    add_box("Bed_Mattress", (-10.85, -1.2, 5.20), (2.52, 2.34, 0.34), M["linen"], bevel_w=0.06)
    add_box("Bed_Throw", (-10.05, -1.2, 5.26), (0.98, 2.40, 0.28), M["navy_throw"], bevel_w=0.04)
    for py in [-1.75, -0.65]:
        add_box(f"Pillow_{py}", (-11.75, py, 5.48), (0.48, 0.82, 0.22), M["linen"], bevel_w=0.06)
    # Twin Nightstands + Warm Lamps
    for ny in [-2.95, 0.55]:
        add_box(f"Nightstand_{ny}", (-11.95, ny, 4.95), (0.68, 0.72, 0.68), M["mahogany"], bevel_w=0.02)
        add_cyl(f"BedLampB_{ny}", (-11.95, ny, 5.46), 0.10, 0.32, M["brass"], segs=10)
        add_cyl(f"BedLampS_{ny}", (-11.95, ny, 5.74), 0.22, 0.28, M["lamp_glow"], segs=12, r2=0.14)
    # Grand Wardrobe Armoire & Dresser
    add_box("Wardrobe", (-9.0, 8.15, 5.85), (2.8, 0.85, 2.45), M["mahogany"], bevel_w=0.03)
    add_box("Dresser", (-8.8, -8.10, 5.12), (2.4, 0.72, 1.02), M["mahogany"], bevel_w=0.03)
    add_box("PaintFrame_Bed", (-8.8, -8.48, 6.45), (1.8, 0.08, 1.25), M["brass"])
    add_box("PaintCanvas_Bed", (-8.8, -8.43, 6.45), (1.6, 0.04, 1.05), M["painting"], fit_01=True)

    # --- EXECUTIVE STUDY / WAR ROOM (X in [+5.0, +12.6], Z = 4.60) ---
    add_box("Study_Rug", (8.8, -1.2, 4.61), (5.0, 6.0, 0.03), M["rug"], fit_01=True)
    # Executive Mahogany Desk + Leather Boss Chair
    add_box("ExecDesk_Top", (9.2, -2.5, 5.36), (1.35, 2.85, 0.10), M["mahogany"], bevel_w=0.02)
    add_box("ExecDesk_PedL", (9.2, -3.55, 4.96), (1.18, 0.62, 0.72), M["mahogany"])
    add_box("ExecDesk_PedR", (9.2, -1.45, 4.96), (1.18, 0.62, 0.72), M["mahogany"])
    add_box("ExecChair_Seat", (10.35, -2.5, 5.08), (0.72, 0.72, 0.14), M["leather"], bevel_w=0.04)
    add_box("ExecChair_Back", (10.68, -2.5, 5.65), (0.18, 0.68, 1.08), M["leather"], bevel_w=0.04)
    add_cyl("ExecChair_Stem", (10.35, -2.5, 4.82), 0.08, 0.42, M["brass"], segs=10)
    # Twin Study Bookshelves along Rear Wall (Y=+8.2)
    for bx in [7.2, 10.6]:
        add_box(f"StudyBook_{bx}", (bx, 8.20, 5.95), (2.4, 0.56, 2.65), M["mahogany"], bevel_w=0.02)
    # Lounge Armchairs & Map Table in South Study Corner
    add_box("MapTable", (8.8, 3.6, 5.26), (1.8, 1.4, 0.10), M["mahogany"])
    add_box("MapTable_Base", (8.8, 3.6, 4.92), (1.3, 0.9, 0.62), M["mahogany"])

    # ==========================================================================
    # 6. LUXURY PITCHED SLATE ROOF, CORNICE, PEDIMENT & CHIMNEYS (Z = 8.55..11.8)
    # ==========================================================================
    add_box("Roof_Ceiling", (0.0, 0.0, 8.62), (27.0, 19.0, 0.28), M["stone"], bevel_w=0.04)
    # Pitched roof slopes (front & back)
    add_box("Roof_SlopeF", (0.0, -5.0, 10.15), (27.6, 11.2, 0.34), M["roof"], rot=(math.radians(17.5), 0, 0))
    add_box("Roof_SlopeB", (0.0, 5.0, 10.15), (27.6, 11.2, 0.34), M["roof"], rot=(math.radians(-17.5), 0, 0))
    add_box("Roof_Ridge", (0.0, 0.0, 11.72), (27.8, 0.65, 0.36), M["stone"])
    # Side gable triangles filled cleanly with plaster
    for sx in [-12.9, 12.9]:
        add_box(f"Gable_Lo_{sx}", (sx, 0.0, 9.55), (0.42, 13.8, 1.65), M["plaster"])
        add_box(f"Gable_Hi_{sx}", (sx, 0.0, 10.75), (0.42, 6.8, 1.35), M["plaster"])
    # Grand Portico Classical Roof Pediment above Front Balcony
    add_box("Portico_Roof", (0.0, -10.4, 8.65), (11.2, 3.4, 0.32), M["stone"], bevel_w=0.04)
    add_box("Portico_Pediment", (0.0, -11.7, 9.45), (10.2, 0.48, 1.35), M["plaster"], bevel_w=0.03)
    # Twin Stone Chimneys
    add_box("Chimney_W", (-12.3, -4.5, 11.4), (1.35, 2.1, 3.2), M["stone"], bevel_w=0.03)
    add_box("Chimney_E", (12.3, 4.5, 11.4), (1.35, 1.8, 3.2), M["stone"], bevel_w=0.03)

    # Make glass semi-transparent reflective window panes
    M["glass"].blend_method = "BLEND"
    M["glass"].node_tree.nodes.get("Principled BSDF").inputs["Alpha"].default_value = 0.28

    # ==========================================================================
    # 7. REAL FRAMED GLASS WINDOWS (SILLS, MULLIONS, GLASS) & HINGED DOORS
    # ==========================================================================
    def add_window(name, center, width, height, axis="Y"):
        x, y, z = center
        if axis == "Y":
            # Sill + outer mahogany frame + center mullions + reflective glass pane
            add_box(f"{name}_Sill", (x, y, z - height * 0.5 - 0.04), (width + 0.22, 0.54, 0.10), M["stone"])
            add_box(f"{name}_Top", (x, y, z + height * 0.5 - 0.04), (width, 0.16, 0.09), M["mahogany"])
            add_box(f"{name}_Bot", (x, y, z - height * 0.5 + 0.04), (width, 0.16, 0.09), M["mahogany"])
            add_box(f"{name}_L", (x - width * 0.5 + 0.05, y, z), (0.10, 0.16, height), M["mahogany"])
            add_box(f"{name}_R", (x + width * 0.5 - 0.05, y, z), (0.10, 0.16, height), M["mahogany"])
            add_box(f"{name}_MullV", (x, y, z), (0.07, 0.10, height), M["mahogany"])
            add_box(f"{name}_MullH", (x, y, z + 0.15), (width, 0.10, 0.07), M["mahogany"])
            add_box(f"{name}_Glass", (x, y, z), (width - 0.14, 0.03, height - 0.14), M["glass"])
        else:
            add_box(f"{name}_Sill", (x, y, z - height * 0.5 - 0.04), (0.54, width + 0.22, 0.10), M["stone"])
            add_box(f"{name}_Top", (x, y, z + height * 0.5 - 0.04), (0.16, width, 0.09), M["mahogany"])
            add_box(f"{name}_Bot", (x, y, z - height * 0.5 + 0.04), (0.16, width, 0.09), M["mahogany"])
            add_box(f"{name}_L", (x, y - width * 0.5 + 0.05, z), (0.16, 0.10, height), M["mahogany"])
            add_box(f"{name}_R", (x, y + width * 0.5 - 0.05, z), (0.16, 0.10, height), M["mahogany"])
            add_box(f"{name}_MullV", (x, y, z), (0.10, 0.07, height), M["mahogany"])
            add_box(f"{name}_MullH", (x, y, z + 0.15), (0.10, width, 0.07), M["mahogany"])
            add_box(f"{name}_Glass", (x, y, z), (0.03, width - 0.14, height - 0.14), M["glass"])

    # Ground floor front & rear windows
    for wx in [-8.2, 8.2]:
        add_window(f"Win_GF_F_{wx}", (wx, -8.9, 2.28), 3.9, 2.05, "Y")
        add_window(f"Win_GF_B_{wx}", (wx, 8.9, 2.28), 3.8, 2.05, "Y")
    # 2nd floor front, rear & side windows
    for wx in [-8.3, 8.3]:
        add_window(f"Win_F2_F_{wx}", (wx, -8.9, 6.58), 3.9, 1.95, "Y")
    for wx in [-8.0, 0.0, 8.0]:
        add_window(f"Win_F2_B_{wx}", (wx, 8.9, 6.60), 3.8, 1.95, "Y")
    for sx in [-12.9, 12.9]:
        for wy in [-3.6, 3.6]:
            add_window(f"Win_F2_S_{sx}_{wy}", (sx, wy, 6.60), 3.6, 1.95, "X")

    # Hinged wooden doors with brass handles (swung open inward so every room is 100% enterable!)
    def add_open_door(name, hinge_pos, width, height, open_deg):
        ang = math.radians(open_deg)
        cx = hinge_pos[0] + math.cos(ang) * (width * 0.5)
        cy = hinge_pos[1] + math.sin(ang) * (width * 0.5)
        cz = hinge_pos[2] + height * 0.5
        add_box(f"{name}_Leaf", (cx, cy, cz), (width, 0.09, height), M["mahogany"], rot=(0, 0, ang), bevel_w=0.015)
        hx = hinge_pos[0] + math.cos(ang) * (width * 0.85)
        hy = hinge_pos[1] + math.sin(ang) * (width * 0.85)
        add_box(f"{name}_Handle", (hx, hy, hinge_pos[2] + 1.05), (0.14, 0.16, 0.05), M["brass"], rot=(0, 0, ang))

    # Front door brass handles (on existing swung-open double front doors)
    add_box("FrontHandle_L", (-1.92, -6.95, 1.25), (0.18, 0.08, 0.24), M["brass"])
    add_box("FrontHandle_R", (1.92, -6.95, 1.25), (0.18, 0.08, 0.24), M["brass"])
    # Rear patio double doors, West & East side doors, 2nd-floor balcony & Master/Study doors
    add_open_door("RearDoor_L", (-1.8, 8.8, 0.25), 1.65, 3.2, -75)
    add_open_door("RearDoor_R", (1.8, 8.8, 0.25), 1.65, 3.2, -105)
    add_open_door("SideDoor_W", (-12.7, -1.3, 0.25), 1.45, 3.1, 15)
    add_open_door("SideDoor_E", (12.7, -1.3, 0.25), 1.45, 3.1, 165)
    add_open_door("BalcDoor_L", (-1.8, -8.8, 4.60), 1.65, 3.0, 75)
    add_open_door("BalcDoor_R", (1.8, -8.8, 4.60), 1.65, 3.0, 105)
    add_open_door("MasterDoor", (-4.8, 0.3, 4.60), 1.35, 2.9, 160)
    add_open_door("StudyDoor", (4.8, 0.3, 4.60), 1.35, 2.9, 20)

    # Join all architectural & furniture parts into ONE clean multi-material mesh
    # (1 MeshInstance3D + 1 exact trimesh collider in Godot -> huge mobile FPS boost!)
    mesh_objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in mesh_objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = mesh_objs[0]
    bpy.ops.object.join()
    bpy.context.view_layer.objects.active.name = "LuxuryMansionEstateMesh"

    out_path = os.path.join(OUT_DIR, "studio_mansion.glb")
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=False,
        export_apply=True,
        export_texcoords=True,
        export_normals=True,
        export_materials="EXPORT",
        export_image_format="JPEG",
        export_jpeg_quality=85,
    )
    print(f"[BLENDER] Exported studio_mansion.glb ({os.path.getsize(out_path)/1024:.1f} KB, 1 joined mesh, {len(mesh_objs)} parts)")


if __name__ == "__main__":
    build_mansion()
