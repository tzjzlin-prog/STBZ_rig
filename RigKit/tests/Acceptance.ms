-- Run in 3dsmaxbatch. Fixtures and logs go to the test output directory.
global RKTestDir=(getFilenamePath (getSourceFileName()))
fileIn (RKTestDir+"..\\src\\RigKit.ms")
global RKOut=((dotNetClass "System.Environment").GetEnvironmentVariable "RK_TEST_OUT")
if RKOut==undefined or RKOut=="" do RKOut=sysInfo.tempdir+"\\BodyFace-Acceptance"
makeDir RKOut all:true
fn rkCheck flag msg = (if not flag do throw ("FAILED: "+msg);format "PASS %\n" msg)
fn rkTestCurve pts = (
 local n=splineShape()
 addNewSpline n
 for p in pts do addKnot n 1 #corner #line p
 updateShape n
 n
)
fn rkCheckTM a b eps = (
 for i=1 to 4 do if distance a[i] b[i]>eps do throw ("TM mismatch "+(a as string)+" <> "+(b as string))
)
fn rkVertices n = (local m=snapshotAsMesh n;for i=1 to m.numverts collect (getVert m i)*n.transform)
fn rkSourceBone role pos parentNode = (
 local n=bonesys.createBone pos (pos+[1,0,0]) [0,0,1]
 n.name=role
 n.parent=parentNode
 rkBind role n
)
fn rkAcceptance = (
 resetMaxFile #noPrompt
 local originalCount=objects.count
 rkOpen()
 rkCheck (objects.count==originalCount) "opening the panel leaves the scene unchanged"
 for i=1 to 5 do RKPanel.refreshPage i
 local hero=dummy name:"Hero"
 rkCharacter hero
 local neck=rkSourceBone "Neck" [0,0,6] hero
 local head=rkSourceBone "Head" [0,0,8] neck
 rkSourceBone "Jaw" [0,-1,8] head
 local clav=rkSourceBone "Clavicle_L" [1,0,6] neck
 local arm=rkSourceBone "UpperArm_L" [3,0,6] clav
 local fore=rkSourceBone "Forearm_L" [7,0,6] arm
 for k in #("ShoulderPad","Bicep","Elbow") do rkBody k "L"
 local shoulder=rkOutput "ShoulderPad" "L"
 rkCheck (rkBody "ShoulderPad" "L"==shoulder) "rebuilding preserves bone identity"
 local spare=rkSourceBone "Thigh_L" [0,0,-1] hero
 spare.name="Bone001"
 local second=dummy name:"HeroB"
 rkCharacter second
 rkBind "Pelvis" (dummy parent:second)
 rkBody "HipJiggle" "L"
 rkClear()
 rkCheck (isValidNode shoulder and isValidNode spare) "cleanup is isolated to the active character"
 rkCharacter hero
 local upper=rkTestCurve #([0,0,0],[1,0,0],[2,0,0])
 upper.transform=(scaleMatrix [2,1,1])*(rotateZMatrix 25)*(transMatrix [1,-2,9])
 local pts=rkCurvePoints upper 4 0 0 0 #(1,2)
 rkCheck (distance pts[1] upper.transform.pos<0.0001 and distance pts[4] ([2,0,0]*upper.transform)<0.0001) "transformed spline is sampled once in world space"
 rkFaceBuild upper "LidUpper" "L" 4 0 0 0 #(1,2) false true
 move upper [0,0,-1]
 rkFaceBuild upper "LidLower" "L" 4 0 0 0 #(1,2) false true
 rkFaceBuild upper "LipUpper" "L" 4 0 0 0 #() false true
 rkFaceBuild upper "LipLower" "L" 4 0 0 0 #() false true
 rkFaceBuild upper "Corner" "L" 2 0 0 0 #() false true
 rkFaceBuild upper "Brow" "L" 3 0 0 0 #() true true
 local layout=RKOut+"\\layout.json"
 rkSaveData layout false
 local eyePos=(rkFind "FAC_LidUpper_L_01").pos
 rkClear()
 rkLoadData layout false
 rkCheck (distance (rkFind "FAC_LidUpper_L_01").pos eyePos<0.0001) "JSON rebuilds the face and body layout"
 shoulder=rkOutput "ShoulderPad" "L"
 local master=rkFaceMaster(), jaw=rkJaw()
 master.blinkL=1
 rotate head 25 [0,0,1]
 rkCheck (distance (rkFind "FAC_LidUpper_L_01").pos (rkFind "FAC_LidLower_L_01").pos<0.001) "left eyelids meet after head rotation"
 rkCheck (distance (rkFind "FAC_LidUpper_R_01").pos (rkFind "FAC_LidLower_R_01").pos>0.3) "right eyelid remains open"
 master.blinkL=0
 local corner=rkFind "CTRL_Corner_L_01", right=rkFind "FAC_Corner_R_01"
 rotate jaw 20 [1,0,0]
 local rightPos=right.pos
 move corner [1,0,1]
 rkCheck (distance right.pos rightPos<0.001) "smile stays unilateral while the jaw is open"
 rkHingeReference "L" false
 local foreRef=fore.transform, armRef=arm.transform
 rotate fore 90 [0,0,1]
 rkHinge "L" false
 rkCheck (abs ((rkFind "DRV_Bicep_L").scale.controller.value.x-1.4)<0.001) "90-degree elbow sample"
 fore.transform=foreRef
 rkNeutral "L"
 local ref=rkLocal shoulder
 for axis in #([0,0,1],[0,1,0]) do (
  arm.transform=armRef
  rotate arm 60 axis
  rkBeginPose "L"
  move shoulder (axis*2)
  local edited=shoulder.transform
  rkEndPose "L" (if axis.z==1 then "前举" else "侧举")
  rkCheckTM edited shoulder.transform 0.002
 )
 arm.transform=armRef
 rkCheckTM (rkLocal shoulder.parent) (rkRecall shoulder.parent RKBaseID) 0.002
 local poses=RKOut+"\\poses.json"
 rkSaveData poses true
 rkDeletePose "L" "前举"
 rkLoadData poses true
 rkCheck ((rkGroup "L")[5].count==3) "named shoulder library round trip"
 local meshNode=box name:"SkinMesh" width:4 length:4 height:2
 meshNode.parent=hero
 rkBind "Mesh" meshNode
 rkAddSkin()
 local sk=rkSkin meshNode
 local bones=skinOps.getBoneNodes sk
 local a=findItem bones shoulder, b=findItem bones (rkFind "FAC_Corner_L_01")
 for v=1 to skinOps.getNumberVertices sk do skinOps.replaceVertexWeights sk v #(a,b) #(0.55,0.45)
 rkCheck (rkAddSkin()==0) "Skin registration is repeatable"
 local blocked=false
 try(rkClear())catch(blocked=true)
 rkCheck (blocked and isValidNode shoulder) "weighted bones survive cleanup"
 with animate on (
  at time 0 (arm.transform=armRef;master.blinkL=0)
  at time 2 (rotate arm 60 [0,0,1];master.blinkL=1;move corner [0,1,0])
 )
 local faceBone=rkFind "FAC_Corner_L_01"
 local tracks=for f=0 to 2 collect (at time f #(shoulder.transform,faceBone.transform,rkVertices meshNode))
 local scene=RKOut+"\\Bones-and-face.max"
 saveMaxFile scene quiet:true
 loadMaxFile scene quiet:true
 rkCharacter (getNodeByName "Hero")
 shoulder=rkOutput "ShoulderPad" "L"
 for f=0 to 2 do at time f (rkCheckTM shoulder.transform tracks[f+1][1] 0.002)
 local dest=RKOut+"\\Bones-and-face.fbx"
 rkExport dest 0 2
 rkCheck (classOf shoulder.parent.transform.controller==Transform_Script) "isolated FBX export preserves live source controllers"
 resetMaxFile #noPrompt
 importFile dest #noPrompt using:FBXIMP
 local meshBack=getNodeByName "SkinMesh"
 rkCheck (rkSkin meshBack!=undefined and getNodeByName "CTRL_Face"==undefined) "FBX contains Skin and omits authoring controls"
 for f=0 to 2 do at time f (
  rkCheckTM (getNodeByName "AUX_ShoulderPad_L").transform tracks[f+1][1] 0.003
  rkCheckTM (getNodeByName "FAC_Corner_L_01").transform tracks[f+1][2] 0.003
  local verts=rkVertices meshBack
  rkCheck (verts.count==tracks[f+1][3].count) "mesh vertex count"
  for v=1 to verts.count do rkRequire (distance verts[v] tracks[f+1][3][v]<0.005) ("skin vertex mismatch at "+(f as string))
 )
 resetMaxFile #noPrompt
 local bip=biped.createNew 170 0 [0,0,0]
 rkCharacter bip
 rkAutoMap()
 for side in #("L","R") do for k in RKTypes do rkBody k side
 for side in #("L","R") do rkNeutral side
 local src=rkMapped "UpperArm_L"
 biped.setTransform src #rotation ((quat 40 [0,0,1])*src.transform.rotationpart) false
 rkBeginPose "L"
 move (rkOutput "ShoulderPad" "L") [0,1,2]
 rkEndPose "L" "raise"
 rkMirrorPose "L" "raise"
 rkCheck ((rkGroup "R")[5].count==2) "Biped bilateral shoulder sample"
 local calf=rkMapped "Calf_L"
 rkHingeReference "L" true
 biped.setTransform calf #rotation ((quat 50 [0,0,1])*calf.transform.rotationpart) false
 rkHinge "L" true
 rkCheck ((rkFind "DRV_Quad_L").scale.controller.value.x>1.02) "Biped knee reaction"
 rkBind "Mesh" (box name:"BipMesh")
 rkAddSkin()
 local before=(rkOutput "ShoulderPad" "L").transform
 saveMaxFile (RKOut+"\\Biped.max") quiet:true
 rkExport (RKOut+"\\Biped.fbx") 0 2
 resetMaxFile #noPrompt
 importFile (RKOut+"\\Biped.fbx") #noPrompt using:FBXIMP
 rkCheckTM (getNodeByName "AUX_ShoulderPad_L").transform before 0.005
 rkCheck (rkSkin (getNodeByName "BipMesh")!=undefined) "Biped FBX round trip"
)
try(rkAcceptance();(dotNetClass "System.IO.File").WriteAllText (RKOut+"\\Acceptance.result") "PASS")
catch((dotNetClass "System.IO.File").WriteAllText (RKOut+"\\Acceptance.result") (getCurrentException()+"\n"+getCurrentExceptionStackTrace());throw())

