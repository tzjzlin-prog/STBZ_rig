-- Standalone skinned head fixture, generated in batch for viewable animation checks.
fileIn ((getFilenamePath (getSourceFileName()))+"..\\src\\RigKit.ms")
(
 local base=getFilenamePath (getSourceFileName())
 resetMaxFile #noPrompt
 local hero=dummy name:"FaceDemo"
 rkCharacter hero
 local head=bonesys.createBone [0,0,0] [0,0,6] [0,1,0]
 head.name="Head"
 head.parent=hero
 rkBind "Head" head
 local pivot=point name:"JawPivot" pos:[0,-0.2,0]
 pivot.parent=head
 rkBind "Jaw" pivot
 local surface=sphere radius:1 segs:48 smooth:true name:"DemoHead"
 surface.scale=[4,3,5]
 resetXForm surface
 convertToMesh surface
 surface.parent=hero
 surface.wirecolor=color 224 178 156
 rkBind "Mesh" surface
 for region in RKFaceRegions do (
  local pts=#()
  for i=0 to 4 do (
   local t=i/4.0
   local x=case region of ("LipUpper":t*1.8+0.04;"LipLower":t*1.8+0.04;"Corner":1.85+t*0.4;default:0.4+2.5*t)
   local z=case region of ("Brow":2.0+0.45*sin(180*t);"LidUpper":1.1+0.35*sin(180*t);"LidLower":1.1-0.25*sin(180*t);"LipUpper":-1.65+0.13*sin(180*t);"LipLower":-1.97+0.32*t;default:-1.65)
   local y= -3*sqrt(amax #(0.01,1.0-(x/4)^2-(z/5)^2))
   append pts [x,y,z]
  )
  for side in #("L","R") do (
   local guide=if side=="L" then pts else (for p in pts collect p*[-1,1,1])
   rkFaceLayout guide region side
  )
 )
 local sk=rkSkin surface create:true
 RKHost.addSkinBone sk head
 rkAddSkin()
 local bones=RKHost.skinBones sk
 local jaw=rkFind "FAC_Jaw", ids=#(), points=#(), regions=#()
 for i=1 to bones.count where bones[i]!=head and bones[i]!=jaw do (
  append ids i;append points bones[i].pos
 )
 for i=1 to surface.numverts do (
  local p=getVert surface i
  local jawWeight=(amax #(0.0,amin #(1.0,(-1-p.z)/2.5)))*0.85
  local weights=#(1-jawWeight,jawWeight), indices=#(findItem bones head,findItem bones jaw)
  for j=1 to points.count do (
   local w=3*exp(-2.4*(distance p points[j])^2)
   if w>0.03 do (append indices ids[j];append weights w)
  )
  local total=0.0
  for w in weights do total+=w
  skinOps.replaceVertexWeights sk i indices (for w in weights collect w/total)
 )
 local master=rkFaceMaster(), ctrl=rkJaw(), corner=rkFind "CTRL_Corner_L_01"
 animationRange=interval 0 24
 with animate on (
  at time 0 (master.blinkL=0;master.blinkR=0;ctrl.rotation=ctrl.rotation;corner.pos=corner.pos)
  at time 12 (master.blinkL=1;master.blinkR=1;rotate ctrl 18 [1,0,0])
  at time 24 (master.blinkL=0;master.blinkR=0;move corner [0.25,0,0.5])
 )
 sliderTime=0
 select surface
 max zoomext sel all
 saveMaxFile (base+"..\\examples\\FaceDemo.max") quiet:true
)
