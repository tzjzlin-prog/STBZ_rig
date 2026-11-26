-- Exercise the packaged installer and toolbar action in empty script directories.
global RKPanel
(
 local io=dotNetClass "System.IO.File"
 local tmp=(dotNetClass "System.IO.Path").Combine sysInfo.tempdir "BodyFaceInstall-"+((dotNetClass "System.Guid").NewGuid()).ToString()
 local scripts=tmp+"\\scripts", macrosPath=tmp+"\\macros"
 makeDir scripts all:true
 makeDir macrosPath
 local oldScripts=getDir #userScripts, oldMacros=getDir #userMacros, failure=undefined
 try (
  setDir #userScripts scripts
  setDir #userMacros macrosPath
  if (getDir #userScripts)!=scripts or (getDir #userMacros)!=macrosPath do throw "Cannot isolate script directories."
  local before=objects.count
  fileIn ((getFilenamePath (getSourceFileName()))+"..\\dist\\BodyFaceRig-1.0.mzp")
  if not io.Exists (scripts+"\\BodyFaceRig\\RigKit.ms") do throw "Package did not install the scripts."
  if not io.Exists (macrosPath+"\\BodyFaceRig.mcr") do throw "Toolbar macro missing."
  destroyDialog RKPanel
  macros.run "BodyFace Rig" "OpenBodyFaceRig"
  if not RKPanel.open or objects.count!=before do throw "Toolbar launch failed."
 ) catch (failure=getCurrentException())
 setDir #userScripts oldScripts
 setDir #userMacros oldMacros
 if failure!=undefined do throw failure
 local outDir=(dotNetClass "System.Environment").GetEnvironmentVariable "RK_TEST_OUT"
 if outDir!=undefined do io.WriteAllText (outDir+"\\Install.result") "PASS"
 format "PASS MZP installation and toolbar launch\n"
)
