-- ============================================================================
--  修型骨骼 Reaction 驱动初始化（List 控制器叠加 + 三通道 + 烘焙）
--  TA ReactionInit  v1.1
--
--  功能：
--    1. 给 AUX_ 修型骨套 List 控制器：默认控制器(手动层) + Reaction(反应层)
--       Scale List 相乘 / Position List 相加 / Rotation List 复合
--       手动摆位不被反应关系接管，两层叠加得到最终结果
--    2. 三通道(位移/旋转/缩放)都先建 Reaction，后续按需裁剪
--    3. MUSCLE_STRENGTH 强度系数：二次元 1.0，写实大肌肉 1.5~2.0
--    4. 可烘焙：把 Reaction 结果烘焙成关键帧，导出 FBX 或离线动画
--
--  用法：
--    1. 先跑 TA_AuxBone_Rigger.ms 生成修型骨（含挂点）
--    2. initAll()         一键套 List + 挂三通道 Reaction（实时预览）
--       bakeAuxBones s e  把 s~e 帧烘焙成关键帧
--       clearAll()        恢复默认控制器
--
--  适用：3ds Max 2016+，普通 Bones 全自动；Biped 的 Reaction master 需手动选
-- ============================================================================

-- ===================== 配置 =====================
-- 肌肉隆起强度系数：二次元 1.0（适量），写实格斗大肌肉 1.5~2.0
global MUSCLE_STRENGTH = 1.0
-- ===================== 配置结束 =====================

-- ===================== 工具函数 =====================
fn rBonePos n = ( n.transform.row4 )

fn rIsBone o = ( (isKindOf o BoneGeometry) or (classOf o == Biped_Object) )

-- 修型骨（排除 tip 末端和 Root 挂点）
fn rAuxBones = (
    for o in objects where (matchPattern o.name pattern:"AUX_*") \
        and (not (matchPattern o.name pattern:"*_tip")) \
        and (not (matchPattern o.name pattern:"*_Root_*")) collect o
)

-- 取驱动骨：修型骨 -> 挂点(AUX_*_Root_*) -> 驱动骨
fn rGetDriver auxBone = (
    if auxBone == undefined then return undefined
    local p = auxBone.parent
    if p == undefined then return undefined
    if (matchPattern p.name pattern:"*_Root_*") then p = p.parent
    p
)

-- 取驱动骨的第一个骨骼子节点（跳过 AUX_ 辅助骨）
fn rFirstBoneChild o = (
    local result = undefined
    if o != undefined then (
        local ch = o.children
        if ch != undefined then (
            for c in ch do (
                if (result == undefined) and (rIsBone c) and (not (matchPattern c.name pattern:"AUX_*")) then result = c
            )
        )
    )
    result
)

-- 取驱动骨的第 N 跳骨骼子节点（1=第一子骨，2=第二子骨）
fn rNthBoneChild o depth = (
    local cur = o
    for i = 1 to depth do (
        if cur == undefined then exit
        cur = rFirstBoneChild cur
    )
    cur
)
-- ===================== 工具函数结束 =====================


-- ===================== List 控制器封装 =====================
fn wrapScaleList obj = (
    if obj == undefined then return undefined
    if (classOf obj.scale.controller) != Scale_List then
        obj.scale.controller = Scale_List()
    obj.scale.controller
)
fn wrapPositionList obj = (
    if obj == undefined then return undefined
    if (classOf obj.pos.controller) != Position_List then
        obj.pos.controller = Position_List()
    obj.pos.controller
)
fn wrapRotationList obj = (
    if obj == undefined then return undefined
    if (classOf obj.rotation.controller) != Rotation_List then
        obj.rotation.controller = Rotation_List()
    obj.rotation.controller
)

fn addScaleReactor obj = (
    local list = wrapScaleList obj
    if list == undefined then return undefined
    if (classOf list[list.count]) == Scale_Reactor then return list[list.count]
    list.Available.controller = Scale_Reactor()
    list[list.count]
)
fn addPositionReactor obj = (
    local list = wrapPositionList obj
    if list == undefined then return undefined
    if (classOf list[list.count]) == Position_Reactor then return list[list.count]
    list.Available.controller = Position_Reactor()
    list[list.count]
)
fn addRotationReactor obj = (
    local list = wrapRotationList obj
    if list == undefined then return undefined
    if (classOf list[list.count]) == Rotation_Reactor then return list[list.count]
    list.Available.controller = Rotation_Reactor()
    list[list.count]
)
-- ===================== List 封装结束 =====================


-- ===================== Reaction 挂接 =====================
fn rGetMasterRot masterBone = (
    if masterBone == undefined then return undefined
    local c = undefined
    try (
        c = masterBone.rotation.controller
        if (classOf c) == Euler_XYZ then c = c[1]
        if (classOf c) == TCB_Rotation then c = c
        if (classOf c) == Rotation_List then c = c[1]
    ) catch ( c = undefined )
    c
)

-- 值类型转换：scale -> 绝对缩放(乘) / rotation -> Quat / position -> 增量位移(加)
fn rSlaveValue chan val = (
    case chan of (
        #scale: [val, val, val]
        #rotation: (quat val [1,0,0])
        #position: [0, -val, 0]
        default: val
    )
)

-- 单通道建 Reaction
fn rBuildReaction auxBone chan masterBone states vals = (
    if auxBone == undefined or masterBone == undefined then return false
    local masterCtrl = rGetMasterRot masterBone
    if masterCtrl == undefined then return false

    local reactor = undefined
    case chan of (
        #scale: reactor = addScaleReactor auxBone
        #position: reactor = addPositionReactor auxBone
        #rotation: reactor = addRotationReactor auxBone
    )
    if reactor == undefined then return false

    reactTo reactor masterCtrl
    setReactionValue reactor 1 0.0
    setReactionState reactor 1 (rSlaveValue chan vals[1])

    for i = 2 to states.count do (
        createReaction reactor
        setReactionValue reactor i states[i]
        setReactionState reactor i (rSlaveValue chan vals[i])
    )

    for i = 1 to states.count do (
        setReactionInfluence reactor i 100.0
        setReactionStrength reactor i 1.0
        setReactionFalloff reactor i 1.0
    )
    setReactionName reactor 1 (auxBone.name + "_bind")
    true
)

-- 三通道都建 Reaction（应用强度系数）
fn rBuildAllChannels auxBone masterBone sVals pVals rVals = (
    local states = #(0,45,90,135,180)
    local sAdj = for v in sVals collect (1.0 + (v - 1.0) * MUSCLE_STRENGTH)
    local pAdj = for v in pVals collect (v * MUSCLE_STRENGTH)
    local rAdj = for v in rVals collect (v * MUSCLE_STRENGTH)
    local ok = 0
    if (rBuildReaction auxBone #scale masterBone states sAdj) then ok += 1
    if (rBuildReaction auxBone #position masterBone states pAdj) then ok += 1
    if (rBuildReaction auxBone #rotation masterBone states rAdj) then ok += 1
    ok
)
-- ===================== Reaction 挂接结束 =====================


-- ===================== 三通道驱动模板 =====================
-- 每项：#(修型骨模式, master跳数, scale5档, pos5档, rot5档)
--   master跳数：1=驱动骨第一子骨(上臂->前臂/锁骨->上臂/大腿->小腿)
--               2=驱动骨第二子骨(颈->锁骨->上臂，锁骨修型骨专用)
--   scale=绝对缩放(乘, 基准1.0)  pos=增量位移(加, 基准0)  rot=角度(度, 基准0)
--   恒值通道=暂不驱动（后续要驱动改档位即可，通道已就位）
global REACTION_TEMPLATES = #(
    #("AUX_Bicep_*",      1, #(1.00,1.20,1.40,1.55,1.60), #(0.00,0.00,0.00,0.00,0.00), #(0,0,0,0,0)),
    #("AUX_Elbow_*",      1, #(1.00,1.00,1.00,1.00,1.00), #(0.00,0.50,1.00,1.20,1.30), #(0,0,0,0,0)),
    #("AUX_Trapezius_*",  1, #(1.00,1.15,1.30,1.45,1.60), #(0.00,0.00,0.00,0.00,0.00), #(0,0,0,0,0)),
    #("AUX_Scapula_*",    1, #(1.00,1.00,1.00,1.00,1.00), #(0.00,0.00,0.00,0.00,0.00), #(0,15,30,40,45)),
    #("AUX_Clavicle_*",   2, #(1.00,1.00,1.00,1.00,1.00), #(0.00,0.00,0.00,0.00,0.00), #(0,8,15,20,22)),
    #("AUX_ShoulderPad_*",1, #(1.00,1.10,1.20,1.35,1.40), #(0.00,0.00,0.00,0.00,0.00), #(0,0,0,0,0)),
    #("AUX_Quad_*",       1, #(1.00,1.10,1.25,1.35,1.40), #(0.00,0.00,0.00,0.00,0.00), #(0,0,0,0,0)),
    #("AUX_Twist_*",      1, #(1.00,1.00,1.00,1.00,1.00), #(0.00,0.00,0.00,0.00,0.00), #(0,0,0,0,0)),
    #("AUX_ChestJiggle_*",1, #(1.00,1.00,1.00,1.00,1.00), #(0.00,0.00,0.00,0.00,0.00), #(0,0,0,0,0)),
    #("AUX_HipJiggle_*",  1, #(1.00,1.00,1.00,1.00,1.00), #(0.00,0.00,0.00,0.00,0.00), #(0,0,0,0,0))
)
-- ===================== 模板结束 =====================


-- ===================== 主流程 =====================
fn initWrap = (
    local cnt = 0
    for b in rAuxBones() do (
        wrapScaleList b
        wrapPositionList b
        wrapRotationList b
        cnt = cnt + 1
    )
    format "\n  [List] 已给 % 根修型骨套 List 控制器（手动层+反应层）\n" cnt
    cnt
)

fn initReactions = (
    local okCnt = 0
    local skipCnt = 0
    for b in rAuxBones() do (
        local nm = b.name
        local driver = rGetDriver b
        local matched = false
        for t in REACTION_TEMPLATES do (
            if (not matched) and (matchPattern nm pattern:t[1]) then (
                matched = true
                local masterBone = rNthBoneChild driver t[2]
                local ok = rBuildAllChannels b masterBone t[3] t[4] t[5]
                if ok > 0 then (
                    format "  [OK] %  三通道 Reaction 挂接 %/3\n" nm ok
                    okCnt = okCnt + 1
                ) else (
                    format "  [跳过] %  驱动端取不到（Biped 请手动在 Reaction Manager 选 master）\n" nm
                    skipCnt = skipCnt + 1
                )
            )
        )
    )
    format "\n  [Reaction] 成功 % 根（每根三通道），跳过 % 根\n" okCnt skipCnt
    if skipCnt > 0 then (
        format "  Biped 注意：master 需手动选关节旋转轨道，参数参考 printReactionTable()。\n"
    )
    okCnt
)

fn initAll = (
    format "\n========================================================\n"
    format "  TA ReactionInit v1.1：List + 三通道 Reaction + 强度系数 %\n" MUSCLE_STRENGTH
    format "========================================================\n"
    initWrap()
    initReactions()
    format "  [完成] 退出 Biped 体形模式后旋转上臂/前臂/小腿验证修型。\n"
    format "  烘焙：bakeAuxBones 起始帧 结束帧   清理：clearAll()\n"
)

-- 烘焙：把 Reaction 结果固化成关键帧（导出 FBX / 离线动画用）
fn bakeAuxBones startT endT = (
    local bones = rAuxBones()
    for b in bones do (
        local sk = #()
        local pk = #()
        local rk = #()
        for t = startT to endT do (
            at time t (
                append sk #(t, b.scale.value)
                append pk #(t, b.pos.value)
                append rk #(t, b.rotation.value)
            )
        )
        b.scale.controller = ScaleXYZ()
        b.pos.controller = PositionXYZ()
        b.rotation.controller = Euler_XYZ()
        with animate on (
            for k in sk do at time k[1] ( b.scale.value = k[2] )
            for k in pk do at time k[1] ( b.pos.value = k[2] )
            for k in rk do at time k[1] ( b.rotation.value = k[2] )
        )
    )
    format "\n  [烘焙] 已把 % 根修型骨 %~% 帧烘焙成关键帧\n" bones.count startT endT
    bones.count
)

-- 恢复默认控制器（清掉 List + Reaction，保留手动摆位值）
fn clearAll = (
    local cnt = 0
    for b in rAuxBones() do (
        try (
            local sv = b.scale.value
            local pv = b.pos.value
            local rv = b.rotation.value
            b.scale.controller = ScaleXYZ()
            b.pos.controller = PositionXYZ()
            b.rotation.controller = Euler_XYZ()
            b.scale.value = sv
            b.pos.value = pv
            b.rotation.value = rv
            cnt = cnt + 1
        ) catch ()
    )
    format "\n  [清理] 已恢复 % 根修型骨默认控制器\n" cnt
)

fn printReactionTable = (
    format "\n  [1] 屈肘 -> 肱二头肌隆起   Bicep.scale     0=1.00 45=1.20 90=1.40 135=1.55 180=1.60\n"
    format "  [2] 屈肘 -> 肘尖外突       Elbow.position  0=0.00 45=0.50 90=1.00 135=1.20 180=1.30\n"
    format "  [3] 上举 -> 斜方肌隆起     Trapezius.scale 0=1.00 45=1.15 90=1.30 135=1.45 180=1.60\n"
    format "  [4] 上举 -> 肩胛骨上旋     Scapula.rotation 0=0 45=15 90=30 135=40 180=45\n"
    format "  [5] 上举 -> 锁骨上抬       Clavicle.rotation 0=0 45=8 90=15 135=20 180=22\n"
    format "  [6] 上举 -> 肩垫三角肌     ShoulderPad.scale 0=1.00 45=1.10 90=1.20 135=1.35 180=1.40\n"
    format "  [7] 屈膝 -> 股四头肌隆起   Quad.scale      0=1.00 45=1.10 90=1.25 135=1.35 180=1.40\n"
)
-- ===================== 主流程结束 =====================

initAll()
