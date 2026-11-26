global RKDir=getFilenamePath (getSourceFileName())
for module in #("Host","Core","Body","Shoulder","Face","Exchange") do fileIn (RKDir+module+".ms")
global RKPanel,RKSetupUI,RKBodyUI,RKPoseUI,RKFaceUI,RKExportUI
try(destroyDialog RKPanel)catch()
rollout RKPanel "BodyFace Rig · Max 2026" width:428 (
 label characterLabel "当前角色：未选择" align:#left
 dropdownlist page "" items:#("角色设置","身体修型","肩部姿势","面部绑定","预设 / 烘焙导出") across:2 width:215
 dropdownlist side "侧别" items:#("L","R") width:96
 subRollout area "" height:350
 label status "准备就绪" align:#left
 fn report msg=(status.text=msg;format "[BodyFace] %\n" msg)
 fn action func = (
  local held=not theHold.Holding()
  if held do theHold.Begin()
  try (
   local result=func()
   if held do theHold.Accept "BodyFace Rig"
   report (if classOf result==String then result else "已完成")
  ) catch (local reason=getCurrentException();if held do theHold.Cancel();report reason)
 )
 fn selectedNode = (rkRequire (selection.count==1) "请在视口中选中一个节点。";selection[1])
 fn activeSide=side.selected
 fn refreshPage idx = (
  local panels=#(RKSetupUI,RKBodyUI,RKPoseUI,RKFaceUI,RKExportUI)
  for p in panels do try(removeSubRollout area p)catch()
  addSubRollout area panels[idx]
  if idx==3 do try(RKPoseUI.updateList())catch(RKPoseUI.samples.items=#())
 )
 on side selected idx do if page.selection==3 do try(RKPoseUI.updateList())catch(RKPoseUI.samples.items=#())
 on RKPanel open do refreshPage 1
 on page selected i do refreshPage i
)
global RKSetupUI,RKBodyUI,RKPoseUI,RKFaceUI,RKExportUI
rollout RKSetupUI "角色与骨位" (
 button rootBtn "使用选中的角色根节点" width:260
 button autoBtn "从角色层级识别骨位"
 dropdownlist role "骨位 / 对象" items:(RKRoles+#("MirrorPlane"))
 button mapBtn "将选中节点映射到该骨位" across:2
 button locate "选中已映射节点"
 button skinBtn "将本角色变形骨加入网格 Skin"
 button clean "清理未蒙皮的本角色绑定"
 on rootBtn pressed do RKPanel.action (fn run=(rkCharacter (RKPanel.selectedNode());RKPanel.characterLabel.text="当前角色："+RKRoot.name))
 on autoBtn pressed do RKPanel.action (fn run=(rkAutoMap();local missing=for r in RKRoles where rkMapped r required:false==undefined collect r; "待映射："+(missing as string)))
 on mapBtn pressed do RKPanel.action (fn run=rkBind role.selected (RKPanel.selectedNode()))
 on locate pressed do RKPanel.action (fn run=select (rkMapped role.selected))
 on skinBtn pressed do RKPanel.action (fn run=("已添加 "+((rkAddSkin()) as string)+" 根骨骼"))
 on clean pressed do if queryBox "清理当前角色生成的节点？已蒙皮骨骼会阻止清理。" do RKPanel.action rkClear
)
rollout RKBodyUI "身体修型骨" (
 dropdownlist kind "区域" items:RKTypes
 button build "生成 / 定位该侧修型骨"
 dropdownlist joint "单轴驱动" items:#("肘部","膝部")
 button rest "1　伸直并记录参考姿势"
 button hinge "2　弯曲关节并建立驱动"
 label hint "肘部先生成 Bicep、Elbow。膝部先生成 Quad。"
 bitmap preview width:110 height:170 align:#right
 fn updateImage=(
  local ids=#(3,6,9,10,4,1,2,7,5,8)
  local path=RKDir+"art\\aux_body_"+(ids[kind.selection] as string)+".png"
  if doesFileExist path do preview.bitmap=openBitmap path
 )
 on RKBodyUI open do updateImage()
 on kind selected i do updateImage()
 on build pressed do RKPanel.action (fn run=select (rkBody kind.selected (RKPanel.activeSide())))
 on rest pressed do RKPanel.action (fn run=rkHingeReference (RKPanel.activeSide()) (joint.selection==2))
 on hinge pressed do RKPanel.action (fn run=rkHinge (RKPanel.activeSide()) (joint.selection==2))
)
rollout RKPoseUI "肩部姿势库" (
 button neutral "记录该侧中立姿势"
 edittext poseName "样本名称" text:"SideRaise"
 dropdownlist samples "已存样本" items:#()
 button refresh "刷新列表" across:2
 button edit "开始编辑当前姿势"
 button save "保存 / 覆盖样本" across:2
 button cancelBtn "取消本次编辑"
 button mirror "镜像到另一侧" across:2
 button remove "删除命名样本"
 spinner strength "修型强度" range:[0,3,1] scale:0.05
 button applyStrength "应用强度"
 fn updateList = (local g=rkGroup (RKPanel.activeSide());samples.items=for p in g[5] collect p[1];strength.value=g[6])
 on refresh pressed do RKPanel.action updateList
 on samples selected i do poseName.text=samples.items[i]
 on neutral pressed do RKPanel.action (fn run=(rkNeutral (RKPanel.activeSide());updateList()))
 on edit pressed do RKPanel.action (fn run=rkBeginPose (RKPanel.activeSide()))
 on save pressed do RKPanel.action (fn run=(rkEndPose (RKPanel.activeSide()) poseName.text;updateList()))
 on cancelBtn pressed do RKPanel.action (fn run=rkEndPose (RKPanel.activeSide()) "" cancel:true)
 on mirror pressed do RKPanel.action (fn run=rkMirrorPose (RKPanel.activeSide()) poseName.text)
 on remove pressed do RKPanel.action (fn run=(rkDeletePose (RKPanel.activeSide()) poseName.text;updateList()))
 on applyStrength pressed do RKPanel.action (fn run=(local g=rkGroup (RKPanel.activeSide());g[6]=strength.value;rkSolve (RKPanel.activeSide()) g))
)
rollout RKFaceUI "曲线与动画控制器" (
 dropdownlist region "区域" items:RKFaceRegions
 spinner countPts "每侧采样数" range:[2,64,5] type:#integer across:2
 spinner bias "密度偏移" range:[-1,1,0]
 spinner trimA "起点裁剪" range:[0,0.99,0] across:2
 spinner trimB "终点裁剪" range:[0,0.99,0]
 edittext weightText "逐段间距权重" text:""
 checkbox chain "眉部链式联动" across:2
 checkbox mirror "同时镜像另一侧" checked:true
 button build "从选中的开放曲线生成"
 button jaw "生成 / 选择下颌控制器"
 button settings "选择面部总控（修改面板内调眨眼 / 随颌）"
 on build pressed do RKPanel.action (fn run=(
  local weights=for s in filterString weightText.text " ,，" collect (s as float)
  rkFaceBuild (RKPanel.selectedNode()) region.selected (RKPanel.activeSide()) countPts.value bias.value trimA.value trimB.value weights chain.checked mirror.checked
 ))
 on jaw pressed do RKPanel.action (fn run=select (rkJaw()))
 on settings pressed do RKPanel.action (fn run=(select (rkFaceMaster());max modify mode))
)
rollout RKExportUI "数据交换" (
 local path
 dropdownlist kind "预设类型" items:#("骨骼布局","肩部姿势库")
 button save "保存 JSON" across:2
 button load "读取 JSON"
 spinner first "烘焙起始帧" type:#integer range:[-100000,100000,0] across:2
 spinner last "结束帧" type:#integer range:[-100000,100000,30]
 button bake "烘焙副本并导出 FBX"
 label note "导出使用独立的 Max 批处理。完成后显示文件路径。"
 on RKExportUI open do (first.value=animationRange.start.frame;last.value=animationRange.end.frame)
 on save pressed do (path=getSaveFileName types:"JSON (*.json)|*.json|";if path!=undefined do RKPanel.action (fn run=rkSaveData path (kind.selection==2)))
 on load pressed do (path=getOpenFileName types:"JSON (*.json)|*.json|";if path!=undefined do RKPanel.action (fn run=rkLoadData path (kind.selection==2)))
 on bake pressed do (path=getSaveFileName types:"FBX (*.fbx)|*.fbx|";if path!=undefined do try(RKPanel.report (rkExport path first.value last.value))catch(RKPanel.report (getCurrentException())))
)
fn rkOpen = (try(destroyDialog RKPanel)catch();createDialog RKPanel)
rkOpen()

