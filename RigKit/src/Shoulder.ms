global rkMirrorTM
fn rkQuat a = quat a[1] a[2] a[3] a[4]
fn rkPackQ q = #(q.x,q.y,q.z,q.w)
fn rkFeature q = (
 local swing=[1,0,0]*(q as matrix3)
 local twist=2*atan2 q.x q.w
 #(swing.x,swing.y,swing.z,cos twist,sin twist)
)
fn rkKernel a b = (
 local d=0.0
 for i=1 to 5 do d+=(a[i]-b[i])^2
 exp (-1.5*d)
)
fn rkInverseKernel feats = (
 local n=feats.count
 local rows=for i=1 to n collect (
  local r=for f in feats collect rkKernel feats[i] f
  for j=1 to n do append r (if i==j then 1.0 else 0.0)
  r
 )
 for i=1 to n do (
  local best=i
  for j=i+1 to n where abs rows[j][i]>abs rows[best][i] do best=j
  rkRequire (abs rows[best][i]>0.000001) "样本驱动角度重复或太接近。"
  swap rows[i] rows[best]
  local pivot=rows[i][i]
  for k=i to 2*n do rows[i][k]/=pivot
  for j=1 to n where j!=i do (
   local mult=rows[j][i]
   for k=i to 2*n do rows[j][k]-=mult*rows[i][k]
  )
 )
 for r in rows collect (for k=n+1 to 2*n collect r[k])
)
fn rkLiteral x = (
 if classOf x!=Array then return rkJSON x
 local s="#("
 for i=1 to x.count do (if i>1 do s+=",";s+=rkLiteral x[i])
 s+")"
)
fn rkGroup side = (
 local drv=rkMapped ("UpperArm_"+side)
 local s=getAppData drv RKPoseID
 rkRequire (s!=undefined) "先记录肩部中立姿势。"
 rkParse s
)
fn rkOutput kind side = rkFind ("AUX_"+kind+"_"+side)
fn rkNeutral side = (
 local drv=rkMapped ("UpperArm_"+side)
 rkRequire (getAppData drv RKPoseID==undefined) "该侧已有中立姿势。"
 local slots=#()
 for kind in RKShoulder do (
  local n=rkOutput kind side
  if n!=undefined do append slots #(kind,rkPackTM (rkLocal n),rkPackTM (n.transform * inverse (rkMirrorTM())))
 )
 rkRequire (slots.count>0) "请先生成至少一根肩部修型骨。"
 local parentBasis=if drv.parent==undefined then inverse (rkMirrorTM()) else drv.parent.transform * inverse (rkMirrorTM())
 local neutral=for item in slots collect rkPackTM (matrix3 1)
 local group=#(side,rkPackTM (rkLocal drv),rkPackTM parentBasis,slots,#(#("Neutral",#(0,0,0,1),neutral)),1.0)
 setAppData drv RKPoseID (rkJSON group)
 group
)
-- Time-critical controllers contain only numerical coefficients and explicit node references.
-- They also evaluate after reopening the MAX scene without opening the authoring panel.
fn rkSolve side g = (
 local poses=g[5]
 local feats=for p in poses collect rkFeature (rkQuat p[2])
 local invK=rkInverseKernel feats
 local drv=rkMapped ("UpperArm_"+side)
 for idx=1 to g[4].count do (
  local item=g[4][idx]
  local bone=rkOutput item[1] side
  rkRequire (isValidNode bone) ("找不到修型骨 "+item[1])
  local n=bone.parent
  local c=Transform_Script()
  local src=rkRelativeCtrl c drv
  c.addConstant "refQ" (rkTM g[2]).rotationpart
  c.addConstant "bindTM" (rkRecall n RKBaseID)
  local terms=for p in poses collect (
   local m=rkTM p[3][idx]
   local q=m.rotationpart
   local sign=if q.w<0 then -1 else 1
   #(m.pos.x,m.pos.y,m.pos.z,q.x*sign,q.y*sign,q.z*sign,q.w*sign-1,m.scalepart.x-1,m.scalepart.y-1,m.scalepart.z-1)
  )
  local coeff=for row in invK collect (
   for k=1 to 10 collect (
    local v=0.0
    for j=1 to poses.count do v+=row[j]*terms[j][k]
    v*g[6]
   )
  )
  c.script="(local q="+src+" * inverse refQ
local swing=[1,0,0]*(q as matrix3)
local twist=2*atan2 q.x q.w
local f=#(swing.x,swing.y,swing.z,cos twist,sin twist)
local centers="+rkLiteral feats+"
local coeff="+rkLiteral coeff+"
local v=#(0.,0.,0.,0.,0.,0.,0.,0.,0.,0.)
for i=1 to centers.count do (
 local d=0.0
 for j=1 to 5 do d+=(f[j]-centers[i][j])^2
 local w=exp (-1.5*d)
 for k=1 to 10 do v[k]+=w*coeff[i][k]
)
local rot=normalize (quat v[4] v[5] v[6] (1+v[7]))
(scaleMatrix [1+v[8],1+v[9],1+v[10]])*(rot as matrix3)*(transMatrix [v[1],v[2],v[3]])*bindTM)"
  n.transform.controller=c
 )
 setAppData drv RKPoseID (rkJSON g)
 deleteAppData drv (RKPoseID+1)
)
fn rkBeginPose side = (
 local g=rkGroup side
 local drv=rkMapped ("UpperArm_"+side)
 rkRequire (getAppData drv (RKPoseID+1)==undefined) "该侧正在编辑。"
 for item in g[4] do (
  local target=rkOutput item[1] side
  rkRequire (isValidNode target and not target.isAnimated) "请在未给肩部手调层打关键帧时编辑修型样本。"
 )
 for item in g[4] do (
  local n=rkOutput item[1] side
  local current=n.transform
  local autoNode=n.parent
  autoNode.transform.controller=PRS()
  autoNode.transform=(rkRecall autoNode RKBaseID)*autoNode.parent.transform
  n.transform=current
 )
 setAppData drv (RKPoseID+1) "editing"
)
fn rkEndPose side label cancel:false = (
 local g=rkGroup side
 local drv=rkMapped ("UpperArm_"+side)
 rkRequire (getAppData drv (RKPoseID+1)!=undefined) "请先进入姿势编辑。"
 if not cancel do (
  rkRequire (label!="" and label!="Neutral") "请输入有效样本名。"
  local q=(rkLocal drv).rotationpart * inverse (rkTM g[2]).rotationpart
  local offsets=for item in g[4] collect rkPackTM (inverse(rkTM item[2]) * rkLocal (rkOutput item[1] side))
  local names=for p in g[5] collect p[1]
  local idx=findItem names label
  local pose=#(label,rkPackQ q,offsets)
  if idx==0 then append g[5] pose else g[5][idx]=pose
 )
 rkInverseKernel (for p in g[5] collect rkFeature (rkQuat p[2]))
 for item in g[4] do (
  local n=rkOutput item[1] side
  n.transform=(rkTM item[2])*n.parent.transform
 )
 rkSolve side g
)
fn rkDeletePose side label = (
 local g=rkGroup side
 local idx=findItem (for p in g[5] collect p[1]) label
 rkRequire (idx>1) "请选择已有的非中立样本。"
 deleteItem g[5] idx
 rkSolve side g
)
fn rkReflectDelta delta fromBasis toBasis = (
 local mirror=scaleMatrix [-1,1,1]
 local a=fromBasis.rotationpart as matrix3
 local b=toBasis.rotationpart as matrix3
 b*mirror*(inverse a)*delta*a*mirror*(inverse b)
)
fn rkMirrorPose side label = (
 local dest=if side=="L" then "R" else "L"
 local src=rkGroup side, tgt=rkGroup dest
 local i=findItem (for p in src[5] collect p[1]) label
 rkRequire (i>1) "请输入已有样本名。"
 local p=src[5][i]
 local q=rkReflectDelta ((rkQuat p[2]) as matrix3) (rkTM src[2]*rkTM src[3]) (rkTM tgt[2]*rkTM tgt[3])
 local offsets=for item in tgt[4] collect (
  local j=findItem (for slot in src[4] collect slot[1]) item[1]
  rkRequire (j>0) "两侧输出骨不匹配。"
  rkPackTM (rkReflectDelta (rkTM p[3][j]) (rkTM src[4][j][3]) (rkTM item[3]))
 )
 local sample=#(label,rkPackQ q.rotationpart,offsets)
 local j=findItem (for t in tgt[5] collect t[1]) label
 if j==0 then append tgt[5] sample else tgt[5][j]=sample
 rkSolve dest tgt
)
