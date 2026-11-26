-- Persistent scene metadata. AppData stays with the node when the scene is saved.
global RKRoot, RKDir
global RKOwnerID = 1380664064
global RKKeyID = 1380664065
global RKRoleID = 1380664066
global RKRestID = 1380664067
global RKBaseID = 1380664068
global RKPoseID = 1380664069
global RKRoles = #("Mesh","Head","Jaw","Neck","Spine","Pelvis","Clavicle_L","UpperArm_L","Forearm_L","Thigh_L","Calf_L","Clavicle_R","UpperArm_R","Forearm_R","Thigh_R","Calf_R")
fn rkRequire flag msg = if not flag do throw msg
fn rkID = (
 rkRequire (isValidNode RKRoot) "请先指定角色根节点。"
 local id = getAppData RKRoot RKOwnerID
 rkRequire (id != undefined and getAppData RKRoot RKKeyID == "@root") "请选择已登记的角色根节点。"
 local roots=for n in objects where getAppData n RKOwnerID == id and getAppData n RKKeyID == "@root" collect n
 rkRequire (roots.count==1) "场景内存在重复角色 ID，请撤销复制并独立创建绑定。"
 id
)
fn rkCharacter n = (
 rkRequire (isValidNode n) "请选择根节点。"
 if getAppData n RKOwnerID == undefined then (
  local id=((dotNetClass "System.Guid").NewGuid()).ToString()
  setAppData n RKOwnerID id
  setAppData n RKKeyID "@root"
 )
 RKRoot=n
 rkID()
)
fn rkNodes = (local id=rkID(); for n in objects where getAppData n RKOwnerID == id collect n)
fn rkFind key = (local a=for n in rkNodes() where getAppData n RKKeyID == key collect n; if a.count>0 then a[1])
fn rkMapped role required:true = (
 local a=for n in rkNodes() where getAppData n RKRoleID == role collect n
 if a.count==0 then (if required do throw ("缺少骨位 / 对象 "+role); undefined) else a[1]
)
fn rkBind role n = (
 local id=rkID()
 rkRequire (isValidNode n) "请先选择场景节点。"
 local owner=getAppData n RKOwnerID
 rkRequire (owner==undefined or owner==id) "对象已登记到其他角色。"
 local prev=rkMapped role required:false
 local oldRole=getAppData n RKRoleID
 rkRequire (oldRole==undefined or oldRole==role) "对象已映射到其他骨位。"
 if prev!=undefined and prev!=n do (
  deleteAppData prev RKRoleID
  if getAppData prev RKKeyID==undefined do deleteAppData prev RKOwnerID
 )
 setAppData n RKOwnerID id
 setAppData n RKRoleID role
 n
)
fn rkDesc root = (local a=#(root);local i=1;while i<=a.count do (for child in a[i].children do append a child;i+=1);a)
fn rkAutoMap = (
 local tree=rkDesc RKRoot
 for role in RKRoles where role!="Mesh" and rkMapped role required:false ==undefined do (
  local parts=filterString role "_"
  local pattern=if parts.count==2 then ("* "+parts[2]+" "+parts[1]) else ("* "+role)
  local hits=for n in tree where (getAppData n RKKeyID==undefined or n==RKRoot) and (matchPattern n.name pattern:pattern or n.name==role or matchPattern n.name pattern:("*_"+role)) collect n
  if hits.count==1 do rkBind role hits[1]
 )
)
fn rkLocal n = if n.parent==undefined then n.transform else n.transform * inverse n.parent.transform
fn rkPackV v = #(v.x,v.y,v.z)
fn rkV a = [a[1],a[2],a[3]]
fn rkPackTM m = #(rkPackV m.row1,rkPackV m.row2,rkPackV m.row3,rkPackV m.row4)
fn rkTM a = matrix3 (rkV a[1]) (rkV a[2]) (rkV a[3]) (rkV a[4])
fn rkJSON x = (
 case classOf x of (
  Array: (local s="["; for i=1 to x.count do (if i>1 do s+=","; s+=rkJSON x[i]); s+"]")
  String: (
   local s=substituteString (substituteString x "\\" "\\\\") "\"" "\\\""
   "\""+(substituteString (substituteString (substituteString s "\n" "\\n") "\r" "\\r") "\t" "\\t")+"\""
  )
  default: (formattedPrint (x as double) format:".12g")
 )
)
fn rkDecode el = (
 case (el.ValueKind.ToString()) of (
  "Array": (for i=0 to el.GetArrayLength()-1 collect rkDecode (el.get_Item i))
  "Number": (el.GetDouble() as float)
  "String": (el.GetString())
  default: throw "不支持的 JSON 值。"
 )
)
fn rkParse s = (
 dotNet.loadAssembly "System.Text.Json"
 local opt=(dotNetClass "System.Activator").CreateInstance (dotNetClass "System.Text.Json.JsonDocumentOptions")
 local doc=(dotNetClass "System.Text.Json.JsonDocument").Parse s opt
 local data=rkDecode doc.RootElement
 doc.Dispose()
 data
)
fn rkRemember n tag m = setAppData n tag (rkJSON (rkPackTM m))
fn rkRecall n tag = rkTM (rkParse (getAppData n tag))
fn rkTag n key = (setAppData n RKOwnerID (rkID());setAppData n RKKeyID key;n)
fn rkFrame a b up = (
 local x=normalize (b-a)
 rkRequire (distance a b > 0.00001) "骨骼长度为零。"
 local z=if abs(dot x (normalize up))>0.98 then (if abs x.y<0.9 then [0,1,0] else [1,0,0]) else up
 local y=normalize (cross z x)
 matrix3 x y (normalize (cross x y)) a
)
fn rkPoint key parentNode tm visible:false = (
 local n=rkFind key
 if n==undefined do (
  n=point name:(if getNodeByName key==undefined then key else uniqueName key) size:(units.decodeValue "1cm") box:visible cross:(not visible)
  n.parent=parentNode
  n.transform=tm
  rkTag n key
 )
 n
)
fn rkBone key parentNode a b up = (
 local n=rkFind key
 if n==undefined do (
  local tm=rkFrame a b up
  n=bonesys.createBone a b tm.row3
  n.name=if getNodeByName key==undefined then key else uniqueName key
  n.parent=parentNode
  n.width=amax #((distance a b)*0.14,units.decodeValue "0.1cm")
  n.height=n.width
  n.boneAutoAlign=false
  rkTag n key
 )
 n
)
fn rkSkin mesh create:false = (
 local sk=undefined
 for m in mesh.modifiers where classOf m==Skin do sk=m
 if sk==undefined and create do (sk=Skin();addModifier mesh sk)
 sk
)
fn rkDeform key = key!=undefined and (matchPattern key pattern:"AUX_*" or matchPattern key pattern:"FAC_*") and not matchPattern key pattern:"*_tip" and not matchPattern key pattern:"*_Root*"
fn rkAddSkin = (
 local mesh=rkMapped "Mesh"
 local sk=rkSkin mesh create:true
 local existing=RKHost.skinBones sk
 local added=0
 for n in rkNodes() where rkDeform (getAppData n RKKeyID) and findItem existing n==0 do (RKHost.addSkinBone sk n;added+=1)
 added
)
fn rkClear = (
 local targets=for n in rkNodes() where getAppData n RKKeyID!=undefined and n!=RKRoot collect n
 for n in targets do (
  for c in n.children where findItem targets c==0 do throw ("仍有外部子节点: "+c.name)
 )
 for m in geometry do (
  local sk=rkSkin m
  if sk!=undefined do for b in RKHost.skinBones sk where findItem targets b>0 do throw ("请先处理 Skin 引用: "+b.name)
 )
 for n in rkNodes() where getAppData n RKRoleID!=undefined do (
  deleteAppData n RKPoseID
  deleteAppData n (RKPoseID+1)
  deleteAppData n RKBaseID
 )
 delete targets
)

