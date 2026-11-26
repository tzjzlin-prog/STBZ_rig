global RKFaceRegions=#("Brow","LidUpper","LidLower","LipUpper","LipLower","Corner")
global RKFaceCA=attributes RKFacialChannels attribID:#(0x3e2b2851,0x116a1507) (
 parameters main rollout:settings (
  blinkL type:#float animatable:true default:0 ui:sBlinkL
  blinkR type:#float animatable:true default:0 ui:sBlinkR
  upperFollow type:#float animatable:true default:0.15 ui:sUpper
  lowerFollow type:#float animatable:true default:0.85 ui:sLower
  cornerFollow type:#float animatable:true default:0.5 ui:sCorner
 )
 rollout settings "面部通道" (
  spinner sBlinkL "左眨眼" range:[0,1,0] scale:0.01
  spinner sBlinkR "右眨眼" range:[0,1,0] scale:0.01
  spinner sUpper "上唇随颌" range:[0,1,0.15] scale:0.01
  spinner sLower "下唇随颌" range:[0,1,0.85] scale:0.01
  spinner sCorner "嘴角随颌" range:[0,1,0.5] scale:0.01
 )
)
fn rkFaceMaster = (
 local h=rkMapped "Head"
 local ctrl=rkPoint "CTRL_Face" h h.transform visible:true
 if not isProperty ctrl #blinkL do custAttributes.add ctrl RKFaceCA
 ctrl
)
fn rkJaw = (
 local h=rkMapped "Head", pivot=rkMapped "Jaw"
 local ctrl=rkPoint "CTRL_Jaw" h pivot.transform visible:true
 local tipSize=units.decodeValue "3cm"
 rkBone "FAC_Jaw" ctrl pivot.transform.pos (pivot.transform.pos-normalize(h.transform.row2)*tipSize) h.transform.row3
 ctrl
)
fn rkCurvePoints shapeNode count bias trimA trimB weights = (
 rkRequire (isValidNode shapeNode and superClassOf shapeNode==shape) "请选择一条轮廓曲线。"
 rkRequire (numSplines shapeNode==1 and not isClosed shapeNode 1) "每个区域使用一条开放曲线。"
 rkRequire (count>=2 and trimA>=0 and trimB>=0 and trimA+trimB<1) "采样数或裁剪范围无效。"
 local gaps=count-1, lengths=#(), total=0.0
 for i=1 to gaps do (
  local v=if weights.count==0 then 1.0 else weights[1+mod (i-1) weights.count]
  rkRequire (v>0) "间距权重必须大于零。"
  append lengths v
  total+=v
 )
 local u=0.0, pts=#()
 for i=1 to count do (
  local fraction=if weights.count==0 then (u/total)^(2.0^bias) else u/total
  local t=trimA+fraction*(1-trimA-trimB)
  local p=in coordsys world (interpCurve3D shapeNode 1 t pathParam:false)
  append pts p
  if i<=gaps do u+=lengths[i]
 )
 pts
)
fn rkMirrorTM = (
 local plane=rkMapped "MirrorPlane" required:false
 if plane==undefined do plane=RKRoot
 plane.transform
)
fn rkFaceLayout pts region side chain:false = (
 local h=rkMapped "Head"
 local master=rkFaceMaster()
 local lip=findItem #("LipUpper","LipLower","Corner") region>0
 local lid=findItem #("LidUpper","LidLower") region>0
 local jaw=if lip then rkJaw() else undefined
 local count=if region=="Corner" then 1 else pts.count
 local mask="FAC_"+region+"_"+side+"_*"
 local existing=for n in rkNodes() where getAppData n RKKeyID!=undefined and matchPattern (getAppData n RKKeyID) pattern:mask collect n
 rkRequire (existing.count==0 or existing.count==count) "该区域已有不同数量的骨骼。请先在未蒙皮的角色上调整布局。"
 if lid do (
  local partner=if region=="LidUpper" then "LidLower" else "LidUpper"
  local other=for n in rkNodes() where getAppData n RKKeyID!=undefined and matchPattern (getAppData n RKKeyID) pattern:("FAC_"+partner+"_"+side+"_*") collect n
  rkRequire (other.count==0 or other.count==count) "同侧上下眼睑的采样数必须一致。"
 )
 local previous=undefined
 for i=1 to count do (
  local tag=region+"_"+side+"_"+(formattedPrint i format:"02d")
  local key="FAC_"+tag
  local tangent=if i==pts.count then pts[i]-pts[i-1] else pts[i+1]-pts[i]
  local tm=rkFrame pts[i] (pts[i]+tangent) h.transform.row3
  local parentNode=if chain and previous!=undefined then previous else h
  local autoNode=rkPoint ("FOLLOW_"+tag) parentNode tm
  local rest=if getAppData autoNode RKBaseID==undefined then (rkRemember autoNode RKBaseID (rkLocal autoNode);rkLocal autoNode) else rkRecall autoNode RKBaseID
  if lip and parentNode==h do (
   local c=Transform_Script()
   c.addNode "jaw" jaw
   c.addNode "head" h
   c.addNode "settings" master
   if getAppData jaw RKBaseID==undefined do rkRemember jaw RKBaseID (rkLocal jaw)
   c.addConstant "rest" rest
   c.addConstant "refTM" (rkRecall jaw RKBaseID)
   local prop=case region of ("LipUpper":"upperFollow";"LipLower":"lowerFollow";default:"cornerFollow")
   c.script="(local f=settings."+prop+";local m=jaw.transform*inverse head.transform;local rot=slerp refTM.rotationpart m.rotationpart f;local blend=(rot as matrix3)*transMatrix (refTM.pos+(m.pos-refTM.pos)*f);rest*inverse refTM*blend)"
   autoNode.transform.controller=c
  )
  local ctrl=rkPoint ("CTRL_"+tag) autoNode tm visible:true
  local b=rkBone key ctrl tm.pos (tm.pos+tm.row1*units.decodeValue "0.75cm") h.transform.row3
  previous=b
 )
 -- Upper and lower eyelids share a closure point at 75 percent of their separation.
 if lid do (
  for i=1 to count do (
   local suffix="_"+side+"_"+(formattedPrint i format:"02d")
   local upper=rkFind ("FOLLOW_LidUpper"+suffix), lower=rkFind ("FOLLOW_LidLower"+suffix)
   if upper!=undefined and lower!=undefined do (
    rkRequire (upper.parent==h and lower.parent==h) "眼睑请使用独立骨模式。"
    local u=rkRecall upper RKBaseID, l=rkRecall lower RKBaseID
    local closeAt=u.pos+0.75*(l.pos-u.pos)
    for n in #(upper,lower) do (
     local rest=rkRecall n RKBaseID
     local c=Position_Script()
     c.addNode "settings" master
     c.addConstant "openAt" rest.pos
     c.addConstant "closedAt" closeAt
     c.script="openAt+(closedAt-openAt)*settings.blink"+side
     n.position.controller=c
    )
   )
  )
 )
)
fn rkFaceBuild shp region side count bias trimA trimB weights chain mirror = (
 rkRequire (not chain or region=="Brow") "链式联动适用于眉部，其余区域使用独立骨。"
 local pts=rkCurvePoints shp count bias trimA trimB weights
 rkFaceLayout pts region side chain:chain
 if mirror do (
  local m=rkMirrorTM()
  local mirrored=for p in pts collect ((p*inverse m)*[-1,1,1])*m
  rkFaceLayout mirrored region (if side=="L" then "R" else "L") chain:chain
 )
)

