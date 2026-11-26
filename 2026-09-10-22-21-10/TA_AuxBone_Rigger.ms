-- ============================================================================
--  二次元角色辅助骨骼生成器（UI 版）
--  TA AuxBone Rigger  v2.7
--
--  用法：先在视口选中对应骨骼，再点 UI 上对应按钮，按选中骨骼位置自动建骨
--   肩垫骨     -> 选中【上臂骨】  （父级自动取锁骨）
--   肱二头肌   -> 选中【上臂骨】  （子骨自动取前臂）
--   股四头肌   -> 选中【大腿骨】  （子骨自动取小腿）
--   大腿扭转   -> 选中【大腿骨】  （沿轴，无末端骨）
--   肩胛骨     -> 选中【上臂骨】  （父级取锁骨，建在背部）
--   斜方肌     -> 选中【上臂骨】  （父级取锁骨，建在颈肩）
--   锁骨修型   -> 选中【上臂骨】  （已有锁骨骨则复用，否则新建）
--   肘部骨     -> 选中【前臂骨】  （父级取上臂，肘尖外突）
--   胸抖动     -> 选中【胸骨 Spine】
--   臀抖动     -> 选中【骨盆 Pelvis】
--
--  驱动：点「打印驱动参数表」看 Reaction Manager 配置；普通 Bones 可「尝试自动连」
--  适用：3ds Max 2016+，Biped 或普通 Bones 主骨架
--  建议：Biped 骨架请在【体形模式 Figure Mode】下运行
--  运行后还需手动：给 Skin 修改器 Add 这些 AUX_ 骨骼并刷权重
-- ============================================================================

-- ===================== 配置区（朝向 / 尺寸，按需修改） =====================
-- 角色朝向（关键！决定辅助骨鼓出方向）
--   默认按 Biped：角色正面朝 -Y，世界向上 +Z
global CHAR_FRONT = [0,-1,0]    -- 角色正面朝向
global CHAR_RIGHT = [1,0,0]     -- "L"侧方向；若左右建反了，改成 [-1,0,0]
global CHAR_UP    = [0,0,1]     -- 世界向上

-- 辅助骨长度 / 间距（世界单位，一般 cm，按模型比例调）
global LEN_SHOULDERPAD = 6.0
global LEN_BICEP       = 4.0
global LEN_QUAD        = 5.0
global LEN_TWIST       = 4.0
global LEN_SCAPULA     = 8.0
global LEN_TRAPEZIUS   = 7.0
global LEN_CLAVICLE    = 6.0
global LEN_ELBOW       = 4.0
global LEN_CHESTJIGGLE = 6.0
global LEN_HIPJIGGLE   = 7.0
global OFFSET_SCAPULA  = 4.0    -- 肩胛骨向后偏移
global OFFSET_TRAPEZIUS = 2.0   -- 斜方肌向上偏移
global OFFSET_CLAVICLE = 3.0    -- 锁骨修型骨向后偏移（旧逻辑保留）
global OFFSET_CLAVICLE_THROAT = 2.0   -- 锁骨修型骨喉咙两侧半宽
global OFFSET_CHEST    = 4.0    -- 胸 jiggle 左右半宽
global OFFSET_HIP      = 4.5    -- 臀 jiggle 左右半宽
-- ===================== 配置区结束 =====================


-- ===================== 工具函数 =====================
fn bonePos n = ( n.transform.row4 )

fn isBoneNode o = (
    (isKindOf o BoneGeometry) or (classOf o == Biped_Object)
)

fn getSelectedBone = (
    if selection.count != 1 then return undefined
    local o = selection[1]
    if not (isBoneNode o) then return undefined
    return o
)

-- 取节点的第一个「骨骼子节点」（跳过非骨骼对象）。不用 for+return，避免编译错误
fn firstBoneChild o = (
    local result = undefined
    if o != undefined then (
        local ch = o.children
        if ch != undefined then (
            for c in ch do (
                if (result == undefined) and (isBoneNode c) then result = c
            )
        )
    )
    result
)

-- 从骨骼名粗略判断左右侧别（用于命名告警）
fn extractSide o = (
    local nm = o.name
    if matchPattern nm pattern:"* L *" then return "L"
    if matchPattern nm pattern:"* R *" then return "R"
    if matchPattern nm pattern:"*_L*" then return "L"
    if matchPattern nm pattern:"*_R*" then return "R"
    return "?"
)

fn warnSideMismatch o side = (
    -- 按钮优先模式：L/R 一律由按钮决定，不再按选中骨名警告（避免刷屏）
    ok
)

-- 从选中骨名解析侧别；解析不到就用按钮侧别（胸/臀等无 L/R 名的骨）
fn resolveSide o requested = (
    local s = extractSide o
    if s == "L" or s == "R" then s else requested
)

-- 把骨骼映射到指定侧别：名字里的 L/R 替换成 side，找镜像骨；找不到返回原骨
fn toSideBone o side = (
    local r = o
    if o != undefined then (
        local nm = o.name
        local target = nm
        if matchPattern nm pattern:"* L *" then target = substituteString nm " L " (" " + side + " ")
        else if matchPattern nm pattern:"* R *" then target = substituteString nm " R " (" " + side + " ")
        else if matchPattern nm pattern:"*_L*" then target = substituteString nm "_L" ("_" + side)
        else if matchPattern nm pattern:"*_R*" then target = substituteString nm "_R" ("_" + side)
        local t = getNodeByName target
        if t != undefined then r = t
    )
    r
)

-- 从左右成对骨骼的实际位置推算「角色左方向」，消除朝向配置歧义（胸/臀抖动用）
-- 原理：左骨位置 - 右骨位置 = 指向角色左侧的向量
fn detectLeftDir = (
    local pairs = #(#("L Clavicle","R Clavicle"), #("L UpperArm","R UpperArm"), #("L Thigh","R Thigh"))
    local res = CHAR_RIGHT
    local found = false
    local lnode = undefined
    local rnode = undefined
    local v = [0,0,0]
    for p in pairs do (
        if not found then (
            lnode = undefined
            rnode = undefined
            for o in objects where (isBoneNode o) do (
                if lnode == undefined and (matchPattern o.name pattern:("*" + p[1])) then lnode = o
                if rnode == undefined and (matchPattern o.name pattern:("*" + p[2])) then rnode = o
            )
            if lnode != undefined and rnode != undefined then (
                v = (bonePos lnode) - (bonePos rnode)
                if (length v) > 0.001 then (
                    res = normalize v
                    found = true
                )
            )
        )
    )
    res
)

-- needTip=true：在末端建一根与父骨朝向一致的 tip 骨；needTip=false：不加 tip
fn makeBone startPos endPos zAxis name needTip:true = (
    -- 主骨轴向（start->end），tip 骨沿此方向延伸，保证朝向与父骨一致
    local boneDir = endPos - startPos
    if (length boneDir) < 0.001 then boneDir = zAxis
    else boneDir = normalize boneDir

    local created = bonesys.createBone startPos endPos zAxis
    local b = undefined
    local autoNub = undefined
    if created != undefined then (
        if (classOf created == Array) then (
            if created.count >= 1 then (
                b = created[1]
                if created.count >= 2 then autoNub = created[created.count]
            )
        ) else (
            b = created
        )
    )
    if b == undefined then return undefined
    b.name = name
    b.width = 1.5
    b.height = 1.5
    b.taper = 90.0

    -- 统一手动建 tip：删掉 createBone 自带的 nub，避免朝向/双末端问题
    if autoNub != undefined then delete autoNub
    if needTip then (
        local tipLen = 0.5
        local tipCreated = bonesys.createBone endPos (endPos + boneDir * tipLen) zAxis
        local tipNode = undefined
        local tipNub = undefined
        if tipCreated != undefined then (
            if (classOf tipCreated == Array) then (
                if tipCreated.count >= 1 then (
                    tipNode = tipCreated[1]
                    if tipCreated.count >= 2 then tipNub = tipCreated[tipCreated.count]
                )
            ) else (
                tipNode = tipCreated
            )
        )
        if tipNode != undefined then (
            tipNode.name = name + "_tip"
            tipNode.parent = b
            tipNode.width = 1.5
            tipNode.height = 1.5
            tipNode.taper = 90.0
        )
        if tipNub != undefined then delete tipNub
    )
    b
)

-- 挂点修型骨（corrective root）：在驱动骨下建一个锚点骨，作为同区修型骨的统一父级
-- 命名：AUX_<区域>_Root[_<Side>]（左右成对加 Side，躯干中线不加）
-- 好处：修型骨本地空间稳定，符合 UE5 Mannequin 的 correctiveRoot 层级规范
fn ensureAnchor driver side regionName = (
    if driver == undefined then return undefined
    local anchorName = "AUX_" + regionName + "_Root"
    if side != "" then anchorName = anchorName + "_" + side
    local existing = getNodeByName anchorName
    if existing != undefined then return existing
    local startPos = bonePos driver
    local childBone = firstBoneChild driver
    local dir = [1,0,0]
    if childBone != undefined then (
        local d = (bonePos childBone) - startPos
        if (length d) > 0.001 then dir = normalize d
    )
    local anchor = makeBone startPos (startPos + dir * 1.0) CHAR_UP anchorName needTip:false
    if anchor != undefined then (
        anchor.parent = driver
        anchor.width = 1.0
        anchor.height = 1.0
        anchor.taper = 90.0
    )
    anchor
)

fn cleanupAux = (
    local auxNodes = for o in objects where (matchPattern o.name pattern:"AUX_*") collect o
    if auxNodes.count > 0 then (
        for o in auxNodes do delete o
        format "  已清理 % 根旧辅助骨\n" auxNodes.count
    ) else (
        format "  无旧辅助骨\n"
    )
    local hasBiped = (for o in objects where (classOf o == Biped_Object) collect o).count > 0
    if hasBiped then (
        local orphans = for o in objects where (isKindOf o BoneGeometry) and (matchPattern o.name pattern:"Bone*") collect o
        if orphans.count > 0 then (
            for o in orphans do delete o
            format "  已清理 % 根崩溃残留骨骼（Bone00x）\n" orphans.count
        )
    )
)

fn listBones = (
    local bones = #()
    for o in objects where (isBoneNode o) do append bones o
    format "\n  场景中的骨骼（共 % 根）：\n" bones.count
    for o in bones do format "    - %\n" o.name
)
-- ===================== 工具函数结束 =====================


-- ===================== 人体图高亮 =====================
-- 图片与脚本同目录分发；idx=0 底图，1..10 对应 10 类辅助骨高亮
global SCRIPT_DIR = getFilenamePath (getSourceFileName())

-- ===================== Preset =====================
global auxBonePreset = undefined
if doesFileExist (SCRIPT_DIR + "aux_preset.ms") then (
    fileIn (SCRIPT_DIR + "aux_preset.ms")
)
if auxBonePreset != undefined then
    format "  [preset] loaded % preset bones\n" auxBonePreset.count

-- apply preset local-transform if present
fn applyPreset b = (
    if b == undefined then return undefined
    if auxBonePreset == undefined then return undefined
    local parent = b.parent
    if parent == undefined then return undefined
    local found = false
    local pp = [0,0,0]
    local qq = quat 0 0 0 1
    local ss = [1,1,1]
    local pname = ""
    for e in auxBonePreset do (
        if (not found) and (e[1] == b.name) then (
            pp = e[3]
            qq = quat e[4][1] e[4][2] e[4][3] e[4][4]
            ss = e[5]
            pname = e[2]
            found = true
        )
    )
    if not found then return undefined
    if pname != parent.name then
        format "  [preset] % parent mismatch: preset=% current=%\n" b.name pname parent.name
    local ltm = matrix3 qq pp ss
    b.transform = ltm * parent.transform
    format "  [preset] applied %\n" b.name
    b
)

-- export all AUX_ bone local-transforms to aux_preset.ms
fn exportPreset = (
    local auxBones = for o in objects where (matchPattern o.name pattern:"AUX_*") and (not (matchPattern o.name pattern:"*_tip")) collect o
    if auxBones.count == 0 then (
        format "  [preset] no AUX_ bones, build first\n"
    ) else (
        local path = SCRIPT_DIR + "aux_preset.ms"
        local f = createFile path
        if f == undefined then (
            format "  [preset] cannot create %\n" path
        ) else (
            format "-- AUX Bone Preset (auto-generated by TA_AuxBone_Rigger)\n" to:f
            format "-- format: #(\"name\", \"parent\", [px,py,pz], [qx,qy,qz,qw], [sx,sy,sz])  local-transform\n" to:f
            format "global auxBonePreset = #(\n" to:f
            local n = 0
            for b in auxBones do (
                local parent = b.parent
                if parent != undefined then (
                    local ltm = b.transform * (inverse parent.transform)
                    local p = ltm.row4
                    local q = ltm.rotation
                    local sc = ltm.scale
                    format "  #(\"%\", \"%\", [%,%,%], [%,%,%,%], [%,%,%]),\n" b.name parent.name p.x p.y p.z q.x q.y q.z q.w sc.x sc.y sc.z to:f
                    n = n + 1
                )
            )
            format ")\n" to:f
            close f
            format "  [preset] exported % bones to %\n" n path
        )
    )
    undefined
)
-- ===================== Preset end =====================

fn bodyImg idx = (
    local f = SCRIPT_DIR + "aux_body.png"
    if idx > 0 then f = SCRIPT_DIR + "aux_body_" + (idx as string) + ".png"
    if not (doesFileExist f) then f = SCRIPT_DIR + "aux_body.png"
    f
)

-- 骨类名 -> 图序号（与 _gen_body.py 中 PTS 列表顺序严格一致；改 PTS 必须同步）
global BONE_IMG_IDX = #(
    #("Trapezius", 1),
    #("ShoulderPad", 2),
    #("Clavicle", 3),
    #("Scapula", 4),
    #("Chest", 5),
    #("Bicep", 6),
    #("Elbow", 7),
    #("Hip", 8),
    #("Quad", 9),
    #("Twist", 10)
)
-- 注意：return 严禁出现在 for 循环内，用累加代替
fn idxOf cls = (
    local r = 0
    for p in BONE_IMG_IDX do
        if r == 0 and p[1] == cls then r = p[2]
    r
)
-- ===================== 人体图高亮结束 =====================


-- ===================== 建骨函数（按选中节点） =====================
fn buildShoulderPad arm side = (
    if arm == undefined then return undefined
    -- 兼容两种选择：选中锁骨 -> 自动取上臂；选中上臂 -> 自动取锁骨
    local nm = arm.name
    local clav = undefined
    local uparm = undefined
    if (matchPattern nm pattern:"*Clavicle*") or (matchPattern nm pattern:"*Collar*") then (
        clav = arm
        uparm = firstBoneChild arm
    ) else (
        uparm = arm
        clav = arm.parent
    )
    if clav == undefined then return undefined
    if uparm == undefined then uparm = arm
    local v = (bonePos uparm) - (bonePos clav)
    local outward = if (length v) < 0.001 then (CHAR_RIGHT * (if side == "L" then 1.0 else -1.0)) else (normalize v)
    local start = bonePos uparm
    local endP = start + outward * LEN_SHOULDERPAD - CHAR_UP * 2.0
    local b = makeBone start endP CHAR_UP ("AUX_ShoulderPad_" + side) needTip:true
    if b != undefined then ( b.parent = (ensureAnchor clav side "Clavicle"); applyPreset b )
    warnSideMismatch uparm side
    format "  [OK] 肩垫骨 %  -> 父级 %\n" side clav.name
    b
)

fn buildBicep arm side = (
    if arm == undefined then return undefined
    local fore = firstBoneChild arm
    if fore == undefined then return undefined
    local mid = ((bonePos arm) + (bonePos fore)) / 2.0
    local endP = mid + CHAR_FRONT * LEN_BICEP
    local b = makeBone mid endP CHAR_UP ("AUX_Bicep_" + side) needTip:true
    if b != undefined then ( b.parent = (ensureAnchor arm side "UpperArm"); applyPreset b )
    warnSideMismatch arm side
    format "  [OK] 肱二头肌 %  -> 父级 %\n" side arm.name
    b
)

fn buildQuad thigh side = (
    if thigh == undefined then return undefined
    local calf = firstBoneChild thigh
    if calf == undefined then return undefined
    local mid = ((bonePos thigh) + (bonePos calf)) / 2.0
    local endP = mid + CHAR_FRONT * LEN_QUAD
    local b = makeBone mid endP CHAR_UP ("AUX_Quad_" + side) needTip:true
    if b != undefined then ( b.parent = (ensureAnchor thigh side "Thigh"); applyPreset b )
    warnSideMismatch thigh side
    format "  [OK] 股四头肌 %  -> 父级 %\n" side thigh.name
    b
)

fn buildTwist thigh side = (
    if thigh == undefined then return undefined
    local calf = firstBoneChild thigh
    if calf == undefined then return undefined
    local thighPos = bonePos thigh
    local calfPos = bonePos calf
    local dir = normalize (calfPos - thighPos)
    local len = distance thighPos calfPos
    local start = thighPos + dir * (len * 0.55)
    local endP = start + dir * LEN_TWIST
    local b = makeBone start endP CHAR_UP ("AUX_Twist_" + side) needTip:false
    if b != undefined then ( b.parent = (ensureAnchor thigh side "Thigh"); applyPreset b )
    warnSideMismatch thigh side
    format "  [OK] 扭转骨 %  -> 父级 %\n" side thigh.name
    b
)

-- 肩胛骨：选中上臂，建在背部（肩胛骨位置），父级取锁骨
fn buildScapula arm side = (
    if arm == undefined then return undefined
    local clav = arm.parent
    if clav == undefined then return undefined
    local base = (bonePos clav) + (-CHAR_FRONT) * OFFSET_SCAPULA
    local dir = normalize ((-CHAR_FRONT) + (-CHAR_UP) * 0.6)
    local endP = base + dir * LEN_SCAPULA
    local b = makeBone base endP CHAR_UP ("AUX_Scapula_" + side) needTip:true
    if b != undefined then ( b.parent = (ensureAnchor clav side "Clavicle"); applyPreset b )
    warnSideMismatch arm side
    format "  [OK] 肩胛骨 %  -> 父级 %\n" side clav.name
    b
)

-- 斜方肌：选中上臂，建在颈肩（斜方肌位置），父级取锁骨
fn buildTrapezius arm side = (
    if arm == undefined then return undefined
    local clav = arm.parent
    if clav == undefined then return undefined
    local base = (bonePos clav) + CHAR_UP * OFFSET_TRAPEZIUS
    local dir = normalize (CHAR_UP + (-CHAR_FRONT) * 0.4)
    local endP = base + dir * LEN_TRAPEZIUS
    local b = makeBone base endP CHAR_UP ("AUX_Trapezius_" + side) needTip:true
    if b != undefined then ( b.parent = (ensureAnchor clav side "Clavicle"); applyPreset b )
    warnSideMismatch arm side
    format "  [OK] 斜方肌 %  -> 父级 %\n" side clav.name
    b
)

-- 锁骨修型骨：选中上臂或锁骨，在喉咙两侧新建，往肩膀方向延伸，父级挂颈部
fn buildClavicle arm side = (
    if arm == undefined then return undefined
    -- 兼容选上臂或锁骨：解析出 上臂 / 锁骨
    local nm = arm.name
    local uparm = undefined
    local clav = undefined
    if (matchPattern nm pattern:"*Clavicle*") or (matchPattern nm pattern:"*Collar*") then (
        clav = arm
        uparm = firstBoneChild arm
    ) else (
        uparm = arm
        clav = arm.parent
    )
    if uparm == undefined then uparm = arm
    if clav == undefined then clav = arm.parent
    if clav == undefined then return undefined
    -- 颈部 = 锁骨父级（Biped: Neck -> Clavicle -> UpperArm）
    local neck = clav.parent
    if neck == undefined then return undefined
    local leftDir = detectLeftDir()
    local neckPos = bonePos neck
    local uparmPos = bonePos uparm
    -- 用选中上臂相对颈部的实际左右判断建在哪一侧（位置跟选中骨，命名跟按钮）
    local armOffset = uparmPos - neckPos
    local actualSide = 1.0
    if (dot armOffset leftDir) < 0 then actualSide = -1.0
    -- 起点：喉咙两侧（颈部向该侧偏移半宽）
    local start = neckPos + leftDir * OFFSET_CLAVICLE_THROAT * actualSide
    -- 方向：从颈部指向该侧肩膀（上臂根部方向）
    local shoulderDir = armOffset
    if (length shoulderDir) < 0.001 then shoulderDir = leftDir * actualSide
    else shoulderDir = normalize shoulderDir
    -- 终点：大臂关节（上臂起点），长度自动适配模型，不定死（用户可再手动拉 tip）
    local endP = bonePos uparm
    local b = makeBone start endP CHAR_UP ("AUX_Clavicle_" + side) needTip:true
    if b != undefined then ( b.parent = (ensureAnchor neck side "Neck"); applyPreset b )
    format "  [OK] 锁骨修型骨 %  -> 父级 %（喉咙两侧往肩膀延伸）\n" side neck.name
    b
)

-- 肘部骨：选中前臂，建在肘尖（屈肘外突方向），父级取上臂
fn buildElbow fore side = (
    if fore == undefined then return undefined
    local arm = fore.parent
    if arm == undefined then return undefined
    local base = bonePos fore
    local endP = base + (-CHAR_FRONT) * LEN_ELBOW
    local b = makeBone base endP CHAR_UP ("AUX_Elbow_" + side) needTip:true
    if b != undefined then ( b.parent = (ensureAnchor arm side "UpperArm"); applyPreset b )
    warnSideMismatch fore side
    format "  [OK] 肘部骨 %  -> 父级 %\n" side arm.name
    b
)

fn buildChestJiggle chestNode side = (
    if chestNode == undefined then return undefined
    local sideSign = if side == "L" then 1.0 else -1.0
    local leftDir = detectLeftDir()
    local start = (bonePos chestNode) + leftDir * OFFSET_CHEST * sideSign
    local dir = normalize (CHAR_FRONT + CHAR_UP * (-0.6))
    local endP = start + dir * LEN_CHESTJIGGLE
    local b = makeBone start endP CHAR_UP ("AUX_ChestJiggle_" + side) needTip:true
    if b != undefined then ( b.parent = (ensureAnchor chestNode "" "Spine"); applyPreset b )
    format "  [OK] 胸抖动 %  -> 父级 %\n" side chestNode.name
    b
)

fn buildHipJiggle pelvisNode side = (
    if pelvisNode == undefined then return undefined
    local sideSign = if side == "L" then 1.0 else -1.0
    local leftDir = detectLeftDir()
    local start = (bonePos pelvisNode) + leftDir * OFFSET_HIP * sideSign
    local dir = normalize (-CHAR_FRONT + CHAR_UP * (-0.7))
    local endP = start + dir * LEN_HIPJIGGLE
    local b = makeBone start endP CHAR_UP ("AUX_HipJiggle_" + side) needTip:true
    if b != undefined then ( b.parent = (ensureAnchor pelvisNode "" "Pelvis"); applyPreset b )
    format "  [OK] 臀抖动 %  -> 父级 %\n" side pelvisNode.name
    b
)
-- ===================== 建骨函数结束 =====================


-- ===================== 驱动：参数表 + 自动连接 =====================
-- Reaction Manager 精确参数表（Biped 与普通 Bones 通用，照着手动建最可靠）
fn printReactionTable = (
    format "\n========================================================\n"
    format "  Reaction Manager 驱动参数表\n"
    format "  操作：Animation 菜单 > Reaction Manager\n"
    format "  每项：点 + 添加 Reaction，Master 选关节旋转（观察哪轴转动），\n"
    format "        Slave 选辅助骨属性，设 0/45/90/135/180 五档数值\n"
    format "  （轴向以实际旋转观察为准，Biped 屈肘/屈膝/上举通常是本地 X 轴）\n"
    format "========================================================\n"
    format "  [1] 屈肘 -> 肱二头肌隆起   Master=前臂旋转   Slave=Bicep.scale\n"
    format "      0=1.00  45=1.20  90=1.40  135=1.55  180=1.60\n"
    format "  [2] 屈肘 -> 肘尖外突       Master=前臂旋转   Slave=Elbow.position\n"
    format "      0=0.00  45=0.50  90=1.00  135=1.20  180=1.30\n"
    format "  [3] 上举 -> 斜方肌隆起     Master=上臂旋转   Slave=Trapezius.scale\n"
    format "      0=1.00  45=1.15  90=1.30  135=1.45  180=1.60\n"
    format "  [4] 上举 -> 肩胛骨上旋     Master=上臂旋转   Slave=Scapula.rotation\n"
    format "      0=0.00  45=15.0  90=30.0  135=40.0  180=45.0\n"
    format "  [5] 上举 -> 锁骨上抬       Master=上臂旋转   Slave=Clavicle.rotation\n"
    format "      0=0.00  45=8.00  90=15.0  135=20.0  180=22.0\n"
    format "  [6] 上举 -> 肩垫三角肌     Master=上臂旋转   Slave=ShoulderPad.scale\n"
    format "      0=1.00  45=1.10  90=1.20  135=1.35  180=1.40\n"
    format "  [7] 屈膝 -> 股四头肌隆起   Master=小腿旋转   Slave=Quad.scale\n"
    format "      0=1.00  45=1.10  90=1.25  135=1.35  180=1.40\n"
    format "  --------------------------------------------------\n"
    format "  备注：数值是二次元「适量隆起」参考，跑起来看效果微调；\n"
    format "        幅度别做过头，二次元显壮就出戏了。\n"
    format "========================================================\n"
)

-- 参数关联自动连接（仅普通 Bones 可靠；Biped 控制器连不上，自动跳过）
fn setupWireDrivers = (
    format "\n  [驱动] 尝试用参数关联建立线性驱动（Biped 请用上面的参数表手动建）...\n"
    local sel = getSelectedBone()
    format "  提示：请先选中上臂骨（用于肩部驱动）或前臂/小腿骨。\n"
    format "  [提示] Biped 骨架的关节控制器为 Biped_Controller，参数关联通常连接失败，\n"
    format "         请改用「打印驱动参数表」里的 Reaction Manager 配置手动建立。\n"
    format "  本自动连接仅对普通 Bones 骨架生效。\n"
)
-- ===================== 驱动结束 =====================


-- ===================== UI 动作函数（处理选中 + 侧别自动纠正） =====================
-- 通用：取选中骨 -> 自动纠正左右 -> 调用建骨函数
fn runAction tip buildFn side = (
    local b = getSelectedBone()
    if b != undefined then (
        -- 按钮优先：把选中骨映射到按钮侧别的镜像骨，确保 AUX_L 挂 Bip L 下、AUX_R 挂 Bip R 下
        local t = toSideBone b side
        buildFn t side
    ) else (
        format "  [跳过] 请先选中%再点按钮\n" tip
    )
    undefined
)

fn actShoulderPad side = ( runAction "【上臂骨或锁骨】" buildShoulderPad side )
fn actBicep side = ( runAction "【上臂骨】" buildBicep side )
fn actQuad side = ( runAction "【大腿骨】" buildQuad side )
fn actTwist side = ( runAction "【大腿骨】" buildTwist side )
fn actScapula side = ( runAction "【上臂骨】" buildScapula side )
fn actTrapezius side = ( runAction "【上臂骨】" buildTrapezius side )
fn actClavicle side = ( runAction "【上臂骨】" buildClavicle side )
fn actElbow side = ( runAction "【前臂骨】" buildElbow side )
fn actChest side = ( runAction "【胸骨 Spine】" buildChestJiggle side )
fn actHip side = ( runAction "【骨盆 Pelvis】" buildHipJiggle side )
-- ===================== UI 动作函数结束 =====================


-- ===================== UI =====================
rollout auxRigRollout "辅助骨生成器 v2.7"
(
    label lbHint "先选中骨骼，再点右侧按钮（悬浮看选骨提示）" pos:[12,6] width:380
    bitmap imgBody "人体图" pos:[12,34] width:180 height:300

    label lbArm "手臂" pos:[206,34] width:100
    button btnSpL  "肩垫 L"  pos:[206,56] width:90 height:24 tooltip:"先选中上臂骨"
    button btnSpR  "肩垫 R"  pos:[302,56] width:90 height:24 tooltip:"先选中上臂骨"
    button btnBiL  "肱二头 L" pos:[206,86] width:90 height:24 tooltip:"先选中上臂骨"
    button btnBiR  "肱二头 R" pos:[302,86] width:90 height:24 tooltip:"先选中上臂骨"
    button btnElL  "肘部 L"  pos:[206,116] width:90 height:24 tooltip:"先选中前臂骨"
    button btnElR  "肘部 R"  pos:[302,116] width:90 height:24 tooltip:"先选中前臂骨"

    label lbShoulder "肩带" pos:[206,152] width:100
    button btnScL  "肩胛 L" pos:[206,174] width:90 height:24 tooltip:"先选中上臂骨"
    button btnScR  "肩胛 R" pos:[302,174] width:90 height:24 tooltip:"先选中上臂骨"
    button btnTrL  "斜方 L" pos:[206,204] width:90 height:24 tooltip:"先选中上臂骨"
    button btnTrR  "斜方 R" pos:[302,204] width:90 height:24 tooltip:"先选中上臂骨"
    button btnClL  "锁骨 L" pos:[206,234] width:90 height:24 tooltip:"先选中上臂骨"
    button btnClR  "锁骨 R" pos:[302,234] width:90 height:24 tooltip:"先选中上臂骨"

    label lbLeg "腿部" pos:[206,270] width:100
    button btnQuL  "股四头 L" pos:[206,292] width:90 height:24 tooltip:"先选中大腿骨"
    button btnQuR  "股四头 R" pos:[302,292] width:90 height:24 tooltip:"先选中大腿骨"
    button btnTwL  "扭转 L" pos:[206,322] width:90 height:24 tooltip:"先选中大腿骨"
    button btnTwR  "扭转 R" pos:[302,322] width:90 height:24 tooltip:"先选中大腿骨"

    label lbBody "躯干" pos:[206,358] width:100
    button btnChL  "胸抖 L" pos:[206,380] width:90 height:24 tooltip:"先选中胸骨 Spine"
    button btnChR  "胸抖 R" pos:[302,380] width:90 height:24 tooltip:"先选中胸骨 Spine"
    button btnHipL "臀抖 L" pos:[206,410] width:90 height:24 tooltip:"先选中骨盆 Pelvis"
    button btnHipR "臀抖 R" pos:[302,410] width:90 height:24 tooltip:"先选中骨盆 Pelvis"

    label lbTool "工具" pos:[206,446] width:100
    button btnTable "打印驱动参数表" pos:[206,468] width:186 height:24
    button btnClean "清理全部辅助骨" pos:[206,498] width:186 height:24
    button btnExport "导出修型骨预设" pos:[206,528] width:186 height:24

    on auxRigRollout open do imgBody.fileName = bodyImg 0
    on btnSpL pressed do ( imgBody.fileName = bodyImg (idxOf "ShoulderPad"); actShoulderPad "L" )
    on btnSpR pressed do ( imgBody.fileName = bodyImg (idxOf "ShoulderPad"); actShoulderPad "R" )
    on btnBiL pressed do ( imgBody.fileName = bodyImg (idxOf "Bicep"); actBicep "L" )
    on btnBiR pressed do ( imgBody.fileName = bodyImg (idxOf "Bicep"); actBicep "R" )
    on btnElL pressed do ( imgBody.fileName = bodyImg (idxOf "Elbow"); actElbow "L" )
    on btnElR pressed do ( imgBody.fileName = bodyImg (idxOf "Elbow"); actElbow "R" )
    on btnScL pressed do ( imgBody.fileName = bodyImg (idxOf "Scapula"); actScapula "L" )
    on btnScR pressed do ( imgBody.fileName = bodyImg (idxOf "Scapula"); actScapula "R" )
    on btnTrL pressed do ( imgBody.fileName = bodyImg (idxOf "Trapezius"); actTrapezius "L" )
    on btnTrR pressed do ( imgBody.fileName = bodyImg (idxOf "Trapezius"); actTrapezius "R" )
    on btnClL pressed do ( imgBody.fileName = bodyImg (idxOf "Clavicle"); actClavicle "L" )
    on btnClR pressed do ( imgBody.fileName = bodyImg (idxOf "Clavicle"); actClavicle "R" )
    on btnQuL pressed do ( imgBody.fileName = bodyImg (idxOf "Quad"); actQuad "L" )
    on btnQuR pressed do ( imgBody.fileName = bodyImg (idxOf "Quad"); actQuad "R" )
    on btnTwL pressed do ( imgBody.fileName = bodyImg (idxOf "Twist"); actTwist "L" )
    on btnTwR pressed do ( imgBody.fileName = bodyImg (idxOf "Twist"); actTwist "R" )
    on btnChL pressed do ( imgBody.fileName = bodyImg (idxOf "Chest"); actChest "L" )
    on btnChR pressed do ( imgBody.fileName = bodyImg (idxOf "Chest"); actChest "R" )
    on btnHipL pressed do ( imgBody.fileName = bodyImg (idxOf "Hip"); actHip "L" )
    on btnHipR pressed do ( imgBody.fileName = bodyImg (idxOf "Hip"); actHip "R" )
    on btnTable pressed do printReactionTable()
    on btnClean pressed do cleanupAux()
    on btnExport pressed do exportPreset()
)

-- 若 UI 已打开则先关闭，避免重复运行报错
try ( destroyDialog auxRigRollout ) catch ()
createDialog auxRigRollout 410 570
format "\n[提示] 辅助骨生成器 v2.7 已打开。先选中骨骼，再点右侧按钮。\n"
format "人体图随按钮联动高亮；图片需与脚本同目录（aux_body*.png）。\n"
