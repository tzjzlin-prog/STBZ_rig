-- ============================================================================
--  二次元角色 胸部压缩/拉伸 Morph 自动生成器
--  TA ChestMorph  v1.0
--
--  用途：为胸部顶点自动生成 squash（压缩）与 stretch（拉伸）两个 Morph 目标，
--        配合引擎 Spring Bone 的位移抖动，叠出「摆动 + 压缩」的完整胸抖。
--
--  用法：
--    1. 选中带 Skin 修改器的身体 mesh
--    2. 点「生成胸抖 Morph」——脚本自动找 ChestJiggle 骨、收集胸部顶点、建目标
--    3. 生成的两个目标 mesh（AUX_Chest_Squash / AUX_Chest_Stretch）保留在场景，
--       已自动挂 Morpher 修改器（通道 1=Squash，2=Stretch）；失败则手动加载
--
--  说明：
--    - 自动生成的 morph 是「沿上下轴均匀压缩/拉伸」的初始近似，供美术在此基础上
--      refine（手动 sculpt 会更自然）
--    - 运行时驱动：用身体加速度驱动 Morpher 通道权重（0~100），或烘焙成动画
--  适用：3ds Max 2016+
-- ============================================================================

-- ===================== 配置区 =====================
global CHAR_UP = [0,0,1]          -- 压缩轴（上下方向）
global SQUASH_FACTOR = 0.15       -- 压缩强度（顶点向中心收拢比例）
global STRETCH_FACTOR = 0.15      -- 拉伸强度（顶点向两端延伸比例）
global WEIGHT_THRESHOLD = 0.1     -- 判定为胸部顶点的蒙皮权重阈值
global BONE_KEYWORD = "ChestJiggle"  -- 胸部 jiggle 骨命名关键字
-- ===================== 配置区结束 =====================


-- ===================== 工具函数 =====================
fn findSkin node = (
    local skin = undefined
    if node != undefined then skin = node.modifiers[#Skin]
    skin
)

-- 找名字含关键字的骨骼 id（不用 exit，用标志变量）
fn findBoneId skin keyword = (
    local id = -1
    if skin != undefined then (
        local nb = skinOps.getNumberBones skin
        for i = 1 to nb do (
            if id < 0 then (
                local bn = skinOps.getBoneName skin i 0
                if matchPattern bn pattern:("*" + keyword + "*") then id = i
            )
        )
    )
    id
)

-- 收集某骨骼权重 > 阈值的顶点索引
fn collectVertsByBone skin boneId threshold = (
    local vlist = #()
    if skin != undefined and boneId >= 0 then (
        local nv = skinOps.getNumberVertices skin
        for v = 1 to nv do (
            local w = skinOps.getVertexWeight skin v boneId
            if w > threshold then append vlist v
        )
    )
    vlist
)

-- 计算顶点集合的中心（平均位置）
fn vertCenter node verts = (
    local c = [0,0,0]
    local n = verts.count
    if n < 1 then return c
    for v in verts do (
        c = c + (polyop.getVert node v)
    )
    c / n
)

-- 生成一个 morph 目标：顶点沿 axis 偏移 factor 倍
fn makeMorphTarget node verts axis center factor = (
    local tgt = snapshot node
    convertToPoly tgt
    for v in verts do (
        local p = polyop.getVert tgt v
        local t = dot (p - center) axis
        local np = p - axis * (t * factor)
        polyop.setVert tgt v np
    )
    tgt
)
-- ===================== 工具函数结束 =====================


-- ===================== 主函数 =====================
fn buildChestMorph = (
    if selection.count != 1 then (
        format "  [跳过] 请先选中带 Skin 修改器的身体 mesh\n"
    ) else (
        local node = selection[1]
        if not (isKindOf node GeometryClass) then (
            format "  [跳过] 选中对象不是几何体 mesh\n"
        ) else (
            local skin = findSkin node
            local boneId = -1
            local verts = #()
            if skin != undefined then (
                boneId = findBoneId skin BONE_KEYWORD
            )
            if boneId >= 0 then (
                verts = collectVertsByBone skin boneId WEIGHT_THRESHOLD
                format "  [OK] 找到胸抖骨（id=%），收集到 % 个胸部顶点\n" boneId verts.count
            ) else (
                format "  [警告] 未找到 Skin 或胸抖骨，改用全部顶点（% 个）作为近似\n" (polyop.getNumVerts node)
                for v = 1 to (polyop.getNumVerts node) do append verts v
            )
            if verts.count < 1 then (
                format "  [跳过] 没有可操作的顶点\n"
            ) else (
                local axis = normalize CHAR_UP
                local center = vertCenter node verts
                local tSquash = makeMorphTarget node verts axis center SQUASH_FACTOR
                local tStretch = makeMorphTarget node verts axis center (-STRETCH_FACTOR)
                tSquash.name = "AUX_Chest_Squash"
                tStretch.name = "AUX_Chest_Stretch"
                tSquash.wirecolor = color 255 128 128
                tStretch.wirecolor = color 128 128 255
                format "  [OK] 已生成两个 morph 目标：AUX_Chest_Squash / AUX_Chest_Stretch\n"
                -- 挂 Morpher 修改器
                local mor = Morpher()
                addModifier node mor
                local ok = false
                try (
                    WM3_MC_BuildFromNode mor 1 tSquash
                    WM3_MC_BuildFromNode mor 2 tStretch
                    ok = true
                ) catch ()
                if ok then (
                    format "  [OK] 已挂 Morpher：通道 1=Squash，通道 2=Stretch（权重 0~100）\n"
                ) else (
                    format "  [提示] Morpher 自动加载失败，请手动把两个目标加载到 Morpher 通道\n"
                )
                format "  [提示] 运行时用身体加速度驱动通道权重，或烘焙成动画；再手动 sculpt 细化\n"
            )
        )
    )
)

-- 仅选中胸部顶点（方便手动 sculpt morph 前先选中区域）
fn selectChestVerts = (
    if selection.count != 1 then (
        format "  [跳过] 请先选中身体 mesh\n"
    ) else (
        local node = selection[1]
        local skin = findSkin node
        local boneId = -1
        local verts = #()
        if skin != undefined then boneId = findBoneId skin BONE_KEYWORD
        if boneId >= 0 then verts = collectVertsByBone skin boneId WEIGHT_THRESHOLD
        if verts.count < 1 then (
            format "  [跳过] 未找到胸抖骨，请检查 BONE_KEYWORD 配置\n"
        ) else (
            if (classOf node.baseObject) == Editable_Poly then (
                node.EditablePoly.SetSelection #Vertex verts
                format "  [OK] 已选中 % 个胸部顶点（进入 Vertex 子物体可 sculpt）\n" verts.count
            ) else (
                format "  [提示] mesh 需为 Editable Poly 才能直接选顶点，请先塌陷或加 Edit Poly\n"
            )
        )
    )
)
-- ===================== 主函数结束 =====================


-- ===================== UI =====================
rollout chestMorphRollout "胸抖 Morph 生成器 v1.0"
(
    label lbHint "1. 选中带 Skin 的身体 mesh" width:220
    button btnBuild "生成胸抖 Morph" width:220
    button btnSelVerts "仅选中胸部顶点" width:220

    on btnBuild pressed do buildChestMorph()
    on btnSelVerts pressed do selectChestVerts()
)

try ( destroyDialog chestMorphRollout ) catch ()
createDialog chestMorphRollout 240 150
format "\n[提示] 胸抖 Morph 生成器已打开。选中身体 mesh 后点「生成胸抖 Morph」。\n"
