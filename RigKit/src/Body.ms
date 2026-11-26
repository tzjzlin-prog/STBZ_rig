global RKShoulder=#("ShoulderPad","Scapula","Trapezius","Clavicle")
global RKTypes=#("ShoulderPad","Bicep","Quad","Twist","Scapula","Trapezius","Clavicle","Elbow","ChestJiggle","HipJiggle")
global RKShoulder=#("ShoulderPad","Scapula","Trapezius","Clavicle")
fn rkBody kind side = (
 local suffix="_"+side
 local key="AUX_"+kind+suffix
 local old=rkFind key
 if old!=undefined then return old
 if findItem RKShoulder kind>0 do (
  local driver=rkMapped ("UpperArm"+suffix) required:false
  rkRequire (driver==undefined or getAppData driver RKPoseID==undefined) "该侧已记录中立姿势。请在采样前生成需要参与求解的肩部骨骼。"
 )
 local cm=units.decodeValue "1cm"
 local front= -(normalize RKRoot.transform.row2)
 local up=normalize RKRoot.transform.row3
 local outward=(normalize RKRoot.transform.row1)*(if side=="L" then 1 else -1)
 local region, src, a, b, endNode
 case kind of (
  "ShoulderPad": (region="Clavicle";src=rkMapped (region+suffix);a=(rkMapped ("UpperArm"+suffix)).transform.pos;b=a+6*cm*outward-2*cm*up)
  "Scapula": (region="Clavicle";src=rkMapped (region+suffix);a=src.transform.pos-4*cm*front;b=a+8*cm*normalize(-front-0.6*up))
  "Trapezius": (region="Clavicle";src=rkMapped (region+suffix);a=src.transform.pos+2*cm*up;b=a+7*cm*normalize(up-0.4*front))
  "Clavicle": (region="Neck";src=rkMapped region;a=src.transform.pos+2*cm*outward;b=(rkMapped ("UpperArm"+suffix)).transform.pos)
  "Bicep": (region="UpperArm";src=rkMapped (region+suffix);endNode=rkMapped ("Forearm"+suffix);a=(src.transform.pos+endNode.transform.pos)/2;b=a+4*cm*front)
  "Elbow": (region="UpperArm";src=rkMapped (region+suffix);a=(rkMapped ("Forearm"+suffix)).transform.pos;b=a-4*cm*front)
  "Quad": (region="Thigh";src=rkMapped (region+suffix);endNode=rkMapped ("Calf"+suffix);a=(src.transform.pos+endNode.transform.pos)/2;b=a+5*cm*front)
  "Twist": (region="Thigh";src=rkMapped (region+suffix);local d=(rkMapped ("Calf"+suffix)).transform.pos-src.transform.pos;a=src.transform.pos+0.55*d;b=a+4*cm*normalize d)
  "ChestJiggle": (region="Spine";src=rkMapped region;a=src.transform.pos+4*cm*outward;b=a+6*cm*normalize(front-0.6*up))
  "HipJiggle": (region="Pelvis";src=rkMapped region;a=src.transform.pos+4.5*cm*outward;b=a+7*cm*normalize(-front-0.7*up))
  default: throw "未知修型区域。"
 )
 local center=findItem #("Spine","Pelvis") region>0
 local anchorKey="AUX_"+region+"_Root"+(if center then "" else suffix)
 local anchor=rkBone anchorKey src src.transform.pos (src.transform.pos+cm*up) front
 local autoNode=rkPoint ("DRV_"+kind+suffix) anchor (rkFrame a b up)
 rkRemember autoNode RKBaseID (rkLocal autoNode)
 local bone=rkBone key autoNode a b up
 rkRemember bone RKRestID (rkLocal bone)
 rkBone (key+"_tip") bone b (b+cm*0.5*normalize(b-a)) up
 bone
)
fn rkRelativeCtrl ctrl driver = (
 ctrl.addNode "src" driver
 if driver.parent!=undefined do ctrl.addNode "base" driver.parent
 if driver.parent==undefined then "src.transform.rotationpart" else "(src.transform * inverse base.transform).rotationpart"
)
-- Capture the hinge axis from a bend in the same local space as the rest sample.
fn rkHingeReference side knee = (
 local master=rkMapped ((if knee then "Calf_" else "Forearm_")+side)
 rkRemember master RKBaseID (rkLocal master)
)
fn rkHinge side knee = (
 local master=rkMapped ((if knee then "Calf_" else "Forearm_")+side)
 rkRequire (getAppData master RKBaseID!=undefined) "请先记录伸直姿势，再弯曲至少 5 度。"
 local ref=(rkRecall master RKBaseID).rotationpart
 local delta=(rkLocal master).rotationpart * inverse ref
 rkRequire ((amin #(delta.angle,360-delta.angle))>5) "请先弯曲关节再校准。"
 local axis=delta.axis * (if delta.w<0 then -1 else 1)
 local kinds=if knee then #("Quad") else #("Bicep","Elbow")
 local outputs=for kind in kinds collect rkFind ("DRV_"+kind+"_"+side)
 rkRequire (findItem outputs undefined==0) "请先生成该关节的修型骨（手臂需要 Bicep 和 Elbow）。"
 local proxy=rkPoint ("ANGLE_"+(if knee then "Knee_" else "Elbow_")+side) RKRoot RKRoot.transform
 local c=Float_Script()
 local source=rkRelativeCtrl c master
 c.addConstant "restQ" ref
 c.addConstant "hinge" axis
 c.script="(local q="+source+" * inverse restQ; local v=dot [q.x,q.y,q.z] hinge; amax #(0.0,amin #(180.0,2*atan2 (v*(if q.w<0 then -1 else 1)) (abs q.w))))"
 proxy.size.controller=c
 for i=1 to kinds.count do (
  local kind=kinds[i], n=outputs[i]
  local isElbow=kind=="Elbow"
  local vals=case kind of ("Bicep":#(1,1.2,1.4,1.55,1.6);"Quad":#(1,1.1,1.25,1.35,1.4);default:#(0,0.5,1,1.2,1.3))
  local r=if isElbow then Position_Reactor() else Scale_Reactor()
  reactTo r c
  while getReactionCount r>1 do deleteReaction r (getReactionCount r)
  for j=1 to 5 do (
   local known=for k=1 to getReactionCount r collect getReactionName r k
   if j>1 do createReaction r
   local idx=1
   if j>1 do for k=1 to getReactionCount r where findItem known (getReactionName r k)==0 do idx=k
   local label=("bend_"+(j as string)) as name
   setReactionName r idx label
   setReactionValue r idx ((j-1)*45.0)
   for k=1 to getReactionCount r where getReactionName r k==label do idx=k
   local rest=rkRecall n RKBaseID
   local value=if isElbow then rest.pos+normalize(rest.row1)*vals[j]*(units.decodeValue "1cm") else [1,1,1]*vals[j]
   setReactionState r idx value
   setReactionInfluence r idx 45.0
  )
  if isElbow then n.position.controller=r else n.scale.controller=r
 )
)

