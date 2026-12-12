import os,sys,struct,json
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from studio import *
def filters(path):
 blob=open(path,'rb').read();n=struct.unpack_from('<I',blob,12)[0]
 doc=json.loads(blob[20:20+n])
 # Exported skinned nodes must live at the scene level. Their bind matrices are in world space.
 scene=doc['scenes'][0];indices=[i for i,node in enumerate(doc['nodes']) if 'skin' in node]
 for node in doc['nodes']:
  if 'children' in node:node['children']=[i for i in node['children'] if i not in indices]
 for i in indices:
  if i not in scene['nodes']:scene['nodes'].append(i)
 for mesh in doc['meshes']:
  if 'weights' in mesh:mesh['weights']=[0.0]*len(mesh['weights'])
 for s in doc.get('samplers',[]):s.update(minFilter=9729,magFilter=9729,wrapS=33071,wrapT=33071)
 new=json.dumps(doc,ensure_ascii=False,separators=(',',':')).encode();new+=b' '*(-len(new)%4)
 chunk=struct.pack('<I4s',len(new),b'JSON')+new+blob[20+n:]
 open(path,'wb').write(blob[:8]+struct.pack('<I',12+len(chunk))+chunk)
 print('CHECK',doc.get('samplers'),[a['name'] for a in doc.get('animations',[])],[(m['name'],list(m['primitives'][0]['attributes']),m.get('extras',{})) for m in doc['meshes']],flush=True)
def build(hero,out,preview=False):
 sc=clean();a,b,f=make(hero,materials(),ao=not preview)
 rig.animate(a,hero);sc.frame_set(1)
 bpy.ops.object.select_all(action='DESELECT')
 for ob in [a,b,f]:ob.select_set(True)
 bpy.context.view_layer.objects.active=a
 dest=os.path.join(out,hero)
 bpy.ops.export_scene.gltf(filepath=dest+'.glb',export_format='GLB',use_selection=True,export_def_bones=False,export_skins=True,export_animations=True,export_animation_mode='ACTIONS',export_anim_slide_to_zero=True,export_anim_single_armature=True,export_morph=True,export_morph_animation=False,export_morph_normal=True,export_vertex_color='ACTIVE',export_all_vertex_colors=False,export_yup=True,export_apply=False,export_tangents=False)
 filters(dest+'.glb')
 for key in f.data.shape_keys.key_blocks[1:]:key.value=0.0
 rig.controls(a,hero)
 a.animation_data_create();a.animation_data.action=bpy.data.actions['Idle']
 if not a.animation_data.action_slot:a.animation_data.action_slot=a.animation_data.action.slots[0]
 bpy.context.view_layer.update()
 for area in bpy.data.screens['Layout'].areas:
  if area.type=='DOPESHEET_EDITOR':
   area.ui_type='DOPESHEET';area.spaces.active.mode='ACTION'
 sc.frame_start=1;sc.frame_end=73;sc.frame_set(1)
 light(sc);camera(sc,1440,1700,3.55,1.42,.085,.235)
 sc.render.film_transparent=True;sc.cycles.samples=48
 sc.render.filepath='//'+hero+'-Portrait.png'
 bpy.ops.object.mode_set(mode='OBJECT');bpy.ops.object.select_all(action='DESELECT')
 bpy.context.view_layer.objects.active=a;a.select_set(True);a.show_in_front=True
 for screen in bpy.data.screens:
  for area in screen.areas:
   if area.type=='VIEW_3D':
    sp=area.spaces.active
    sp.overlay.show_overlays=False;sp.shading.type='MATERIAL';sp.shading.studiolight_rotate_z=.35
    sp.region_3d.view_distance=5.1;sp.region_3d.view_location=(0,0,1.4)
    sp.region_3d.view_rotation=sc.camera.rotation_euler.to_quaternion();sp.region_3d.view_perspective='ORTHO'
 bpy.context.preferences.filepaths.save_version=0
 bpy.ops.wm.save_as_mainfile(filepath=dest+'.blend',compress=True)
if __name__=='__main__':
 args=sys.argv[sys.argv.index('--')+1:]
 os.makedirs(os.path.join(HERE,'build'),exist_ok=True)
 for h in ['Iskra','Stella','Volt']:
  if not set(args)&set(heroes) or h in args:build(h,os.path.join(HERE,'build'),'quick' in args)
