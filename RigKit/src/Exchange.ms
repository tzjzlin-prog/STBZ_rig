fn rkUnits = units.decodeValue "1cm"
fn rkWrite path data = (
 local io=dotNetClass "System.IO.File"
 local temp=path+"."+((dotNetClass "System.Guid").NewGuid()).ToString()+".tmp"
 io.WriteAllText temp (rkJSON data)
 io.Move temp path true
)
fn rkParentKey n = (
 if n==undefined then return ""
 local k=getAppData n RKKeyID
 if k!=undefined then k else (local r=getAppData n RKRoleID; if r==undefined then "" else r)
)
fn rkSaveData path poses = (
 local rows=#()
 if not poses do (
  for n in rkNodes() where getAppData n RKRoleID!=undefined do append rows #("@mapping",getAppData n RKRoleID,n.name)
 )
 if poses then (
  for side in #("L","R") do (
   local drv=rkMapped ("UpperArm_"+side) required:false
   if drv!=undefined and getAppData drv RKPoseID!=undefined do append rows (rkGroup side)
  )
 ) else (
  for n in rkNodes() where (getAppData n RKKeyID!=undefined and n!=RKRoot) do (
   local k=getAppData n RKKeyID
   local rest=getAppData n RKBaseID
   if not matchPattern k pattern:"ANGLE_*" do append rows #(k,rkParentKey n.parent,(if rest==undefined then rkPackTM (rkLocal n) else rkParse rest),if classOf n==BoneGeometry then n.length else 0)
  )
 )
 rkWrite path #("BodyFaceRig",1,if poses then "poses" else "layout",rkUnits(),rows)
)
fn rkLoadData path poses = (
 local data=rkParse ((dotNetClass "System.IO.File").ReadAllText path)
 rkRequire (data.count==5 and data[1]=="BodyFaceRig" and data[2]==1 and data[3]==(if poses then "poses" else "layout")) "预设类型或版本不匹配。"
 rkRequire (abs(data[4]-rkUnits())<0.00001) "请将场景系统单位与预设统一。"
 if poses then (
  for g in data[5] do (
   rkMapped ("UpperArm_"+g[1])
   for item in g[4] do rkRequire (isValidNode (rkOutput item[1] g[1])) ("先生成 "+item[1])
   rkInverseKernel (for p in g[5] collect rkFeature (rkQuat p[2]))
  )
  for g in data[5] do rkSolve g[1] g
 ) else (
  local pending=#(), tree=rkDesc RKRoot
  for row in data[5] do (
   if row[1]=="@mapping" then (
    if rkMapped row[2] required:false==undefined do (
     local options=for n in tree where n.name==row[3] collect n
     if options.count==1 do rkBind row[2] options[1]
    )
   ) else append pending row
  )
  for row in pending do (
   local node=rkFind row[1]
   if node!=undefined do rkRequire (not node.isAnimated and classOf node.transform.controller==PRS) ("请在安装动画驱动前读取布局："+row[1])
  )
  local done=#()
  while pending.count>0 do (
   local before=pending.count
   for i=pending.count to 1 by -1 do (
    local row=pending[i], key=row[1], parentKey=row[2]
    local parentNode=rkFind parentKey
    if parentNode==undefined do parentNode=rkMapped parentKey required:false
    if parentNode!=undefined and (getAppData parentNode RKKeyID==undefined or parentNode==RKRoot or findItem done parentKey>0) do (
     local tm=(rkTM row[3])*parentNode.transform
     local n=rkFind key
     if n!=undefined do rkRequire (n.parent==parentNode) ("布局父级不匹配："+key)
     if row[4]>0 then (
      n=rkBone key parentNode tm.pos (tm.pos+normalize(tm.row1)*row[4]) tm.row3
      n.length=row[4]
     ) else n=rkPoint key parentNode tm visible:(matchPattern key pattern:"CTRL_*")
     n.transform=tm
     if matchPattern key pattern:"DRV_*" or matchPattern key pattern:"FOLLOW_*" or key=="CTRL_Jaw" do rkRemember n RKBaseID (rkLocal n)
     append done key
     deleteItem pending i
    )
   )
   rkRequire (pending.count<before) ("布局缺少父骨位或层级循环："+(if pending.count>0 then pending[1][2] else ""))
  )
  -- Reconnect the same lip and lid controllers using the restored guide locations.
  for side in #("L","R") do for region in RKFaceRegions do (
   local pts=#(), i=1, parentNode, linked=false
   while (parentNode=rkFind ("FOLLOW_"+region+"_"+side+"_"+formattedPrint i format:"02d"))!=undefined do (
    append pts parentNode.transform.pos
    if i==2 do linked=parentNode.parent!=rkMapped "Head"
    i+=1
   )
   if pts.count>0 do (
    if pts.count==1 do append pts (pts[1]+[1,0,0])
    rkFaceLayout pts region side chain:linked
   )
  )
 )
)
fn rkFBXParam key val = (
 local result=RKHost.setFBX key val
 rkRequire (result!= "unsupplied" and result!=false) ("FBX 参数不可用: "+key)
)
-- Runs only in a disposable scene copy. Keep the original mesh and its Skin bone references.
fn rkBakeCopy dest first last = (
 rkRequire (first<=last) "帧段无效。"
 local mesh=rkMapped "Mesh", keep=#(RKRoot,mesh)
 local sk=rkSkin mesh
 rkRequire (sk!=undefined) "请先给角色网格添加 Skin。"
 local candidates=RKHost.skinBones sk
 local id=rkID()
 for n in rkDesc RKRoot where getAppData n RKKeyID=="@root" and getAppData n RKOwnerID!=id do throw "角色根节点下包含另一个已登记的角色，请分开层级后导出。"
 for n in rkDesc RKRoot where classOf n==BoneGeometry or classOf n==Biped_Object do appendIfUnique candidates n
 for n in rkNodes() where rkDeform (getAppData n RKKeyID) do appendIfUnique candidates n
 for n in candidates do (
  local p=n
  while p!=undefined do (
   local k=getAppData p RKKeyID
   if k==undefined or k=="@root" or matchPattern k pattern:"FAC_*" or matchPattern k pattern:"AUX_*" do appendIfUnique keep p
   if p==RKRoot then p=undefined else p=p.parent
  )
 )
 local times=for i=first to last collect i
 local tracks=for n in keep collect (for f in times collect (at time f (copy n.transform)))
 -- Keep Biped's own controllers; FBX bakes these through the host exporter.
 for i=1 to keep.count do (
  local n=keep[i], p=n.parent
  while p!=undefined and findItem keep p==0 do p=p.parent
  if n.parent!=p do n.parent=p
  if classOf n!=Biped_Object do (
   n.transform.controller=PRS()
   local parentIndex=findItem keep p
   with animate on for j=1 to times.count do at time times[j] (
    local localTM=if parentIndex==0 then tracks[i][j] else tracks[i][j]*inverse tracks[parentIndex][j]
    n.transform.controller.value=localTM
   )
  )
 )
 -- Remove authoring-only children in the export copy, after all tracks have been sampled.
 for n in rkNodes() where findItem keep n==0 and isValidNode n do delete n
 for n in keep do (
  local key=getAppData n RKKeyID
  if key!=undefined and key!="@root" do n.name=key
 )
 animationRange=interval first last
 pluginManager.loadClass FBXEXP
 FBXExporterSetParam "ResetExport"
 rkFBXParam "Animation" true
 rkFBXParam "Skin" true
 rkFBXParam "BakeAnimation" true
 rkFBXParam "BakeFrameStart" first
 rkFBXParam "BakeFrameEnd" last
 rkFBXParam "BakeFrameStep" 1
 rkFBXParam "Cameras" false
 rkFBXParam "Lights" false
 select keep
 rkRequire (exportFile dest #noPrompt selectedOnly:true using:FBXEXP) "FBX 导出失败。"
)
fn rkWorker jobFile = (
 local io=dotNetClass "System.IO.File"
 local job=rkParse (io.ReadAllText jobFile)
 local report=jobFile+".result"
 try (
  rkRequire (loadMaxFile job[1] quiet:true) "无法打开导出副本。"
  local roots=for n in objects where getAppData n RKKeyID=="@root" and getAppData n RKOwnerID==job[2] collect n
  rkRequire (roots.count==1) "副本中的角色根节点不唯一。"
  rkCharacter roots[1]
  rkBakeCopy job[3] (job[4] as integer) (job[5] as integer)
  io.WriteAllText report "OK"
 ) catch (io.WriteAllText report (getCurrentException() as string))
)
fn rkExport dest first last = (
 local id=rkID(), mesh=rkMapped "Mesh"
 rkRequire (first<=last and rkSkin mesh!=undefined) "请检查起止帧和网格 Skin。"
 local folder=(dotNetClass "System.IO.Path").Combine (getDir #temp) ("RK_"+((dotNetClass "System.Guid").NewGuid()).ToString())
 makeDir folder
 local snapshot=folder+"\\source.max", jobFile=folder+"\\job.json", worker=folder+"\\worker.ms"
 local io=dotNetClass "System.IO.File"
 local tempFBX=getFilenamePath dest+(getFilenameFile dest)+"."+((dotNetClass "System.Guid").NewGuid()).ToString()+".fbx"
 local nodes=rkDesc RKRoot
 for n in rkNodes() do appendIfUnique nodes n
 rkRequire (saveNodes nodes snapshot quiet:true) "无法保存导出副本。"
 rkWrite jobFile #(snapshot,id,tempFBX,first,last)
 io.WriteAllText worker ("fileIn "+rkJSON (RKDir+"Host.ms")+"\nfileIn "+rkJSON (RKDir+"Core.ms")+"\nfileIn "+rkJSON (RKDir+"Exchange.ms")+"\nrkWorker "+rkJSON jobFile)
 local info=dotNetObject "System.Diagnostics.ProcessStartInfo"
 info.FileName=RKHost.batchExecutable()
 info.Arguments="\""+worker+"\""
 info.UseShellExecute=false
 info.CreateNoWindow=true
 local proc=(dotNetClass "System.Diagnostics.Process").Start info
 proc.WaitForExit()
 rkRequire (io.Exists (jobFile+".result")) ("批处理未完成，诊断目录 "+folder)
 local result=io.ReadAllText (jobFile+".result")
 rkRequire (result=="OK" and io.Exists tempFBX) (result+"  "+folder)
 io.Move tempFBX dest true
 (dotNetClass "System.IO.Directory").Delete folder true
 dest
)
