import bpy, sys
bpy.ops.wm.read_factory_settings(use_empty=True)
def mat(n, c):
    m = bpy.data.materials.new(n); m.diffuse_color = c; return m
bpy.ops.mesh.primitive_cube_add(size=2, location=(1, 2, 3)); o = bpy.context.object; o.name = "Crate"; o.scale = (1, 2, 0.5); o.data.materials.append(mat("Oak", (0.6, 0.4, 0.2, 1))); b = o.modifiers.new("Soft edges", "BEVEL"); b.width = 0.125; b.segments = 4
bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, location=(-2, 0, 1)); s = bpy.context.object; s.name = "Buoy"; s.parent = o; s.data.materials.append(mat("Signal red", (0.9, 0.05, 0.05, 1)))
bpy.ops.object.light_add(type="SUN", location=(4, -4, 8)); l = bpy.context.object; l.name = "Morning sun"; l.data.energy = 3.5
bpy.ops.object.camera_add(location=(8, -8, 6)); c = bpy.context.object; c.name = "Shot A"; c.data.lens = 35; bpy.context.scene.camera = c; bpy.context.scene.name = "Harbour"
bpy.ops.wm.save_as_mainfile(filepath=sys.argv[-1], compress=False)
