-- Host-specific entry points. Each supported Max line selects its adapter here.
global RKHost
struct RKMax2026Adapter (
 year=2026,
 fn skinBones sk=skinOps.getBoneNodes sk,
 fn addSkinBone sk n=skinOps.addBone sk n 1,
 fn batchExecutable=(getDir #maxroot)+"3dsmaxbatch.exe",
 fn setFBX key val=FBXExporterSetParam key val
)
fn rkSelectHost = (
 local year=(maxVersion())[8]
 case year of (
  2026: RKHost=RKMax2026Adapter()
  default: throw ("当前支持 3ds Max 2026，检测到 "+(year as string))
 )
)
rkSelectHost()
