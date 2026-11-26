(
 local sourceDir=getFilenamePath (getSourceFileName())
 local io=dotNetClass "System.IO.File", dirs=dotNetClass "System.IO.Directory"
 local scriptsDir=getDir #userScripts, macrosDir=getDir #userMacros
 local target=scriptsDir+"\\BodyFaceRig\\"
 dirs.CreateDirectory (target+"art")
 for src in getFiles (sourceDir+"BodyFaceRig\\*.ms") do io.Copy src (target+filenameFromPath src) true
 for src in getFiles (sourceDir+"BodyFaceRig\\art\\*.png") do io.Copy src (target+"art\\"+filenameFromPath src) true
 io.Copy (sourceDir+"BodyFaceRig.mcr") (macrosDir+"\\BodyFaceRig.mcr") true
 fileIn (macrosDir+"\\BodyFaceRig.mcr")
 macros.run "BodyFace Rig" "OpenBodyFaceRig"
)
