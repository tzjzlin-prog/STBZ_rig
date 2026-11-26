-- ============================================================================
--  面部表情骨骼生成器（曲线吸附版）
--  TA Facial Rig  v1.1
--
--  用途：先用曲线(spline)在五官轮廓上摆好造型（眉/眼睑/嘴周/鼻翼等），
--        本脚本沿曲线自动铺骨骼，骨骼吸附在曲线上、方向沿切线，
--        骨骼数量可自定义，排布(均匀/密度偏移/逐段权重)参数可控。
--
--  用法：
--    1. 用 Line 等工具画好五官轮廓曲线（建议每条轮廓单独一个 shape）
--    2. 选中曲线（可多选），如需父级可先记录选中骨骼
--    3. 点「生成面部骨骼」
--
--  模式：
--    链式 Chain   —— 骨骼首尾相连成链（适合眉/眼睑/嘴周的联动驱动）
--    独立 Floater —— 每根骨骼吸附在采样点、方向沿切线（适合独立权重控制）
--
--  排布：
--    均匀     —— 权重留空、密度偏移 0
--    密度偏移 —— 0=均匀 >0起点密集 <0终点密集
--    逐段权重 —— 填逗号分隔权重(如 1,2,3,3,2,1)，按权重分配每段间距
--
--  适用：3ds Max 2016+。运行后需手动给 Skin 加这些骨骼并刷权重。
-- ============================================================================

-- ===================== 配置区 =====================
global FAC_UP          = [0,0,1]   -- 骨骼 up 轴(zAxis)，按曲线所在平面调整
global FAC_NEED_TIP    = false     -- 表情骨默认不加末端 tip（作为蒙皮驱动骨）
global FAC_PARENT_NAME = ""        -- 记录的父级骨骼名（空 = 世界坐标）
-- ===================== 配置区结束 =====================


-- ===================== 工具函数 =====================
fn bonePos n = ( n.transform.row4 )

fn isBoneNode o = (
    (isKindOf o BoneGeometry) or (classOf o == Biped_Object)
)

fn isShapeNode o = (
    (superClassOf o == shape)
)

-- 安全转 float（非法字符串返回 undefined）
fn toFloatSafe s = (
    local v = undefined
    try ( v = s as float ) catch ( v = undefined )
    v
)

-- 建骨（复用主脚本 createBone 兼容逻辑，无 tip）
fn facMakeBone startPos endPos zAxis name = (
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
    b.width = 1.0
    b.height = 1.0
    b.taper = 90.0
    if autoNub != undefined then delete autoNub
    b
)

-- 沿曲线采样：t 为 0~1 路径参数（弧长均匀），返回世界坐标
fn sampleCurveWorld shp t = (
    (interpCurve3D shp t) * shp.transform
)

-- 解析权重字符串 -> float 数组（空返回 #()）
fn parseWeights str = (
    local arr = #()
    if str == "" then return arr
    local tokens = filterString str " ,;，；"
    for tk in tokens do (
        local v = toFloatSafe tk
        if v != undefined then append arr v
    )
    arr
)

-- 生成采样点参数列表（0~1 之间，含裁剪区间映射）
--   totalPts 采样点总数
--   bias     密度偏移（权重为空时生效）
--   trimS/trimE  裁剪
--   weights  逐段权重（非空时优先）
fn buildParams totalPts bias trimS trimE weights = (
    local span = 1.0 - trimS - trimE
    if span <= 0.001 then span = 0.001
    local params = #()
    local gapCount = totalPts - 1

    if weights.count > 0 then (
        -- 自定义权重：累积弧长参数
        local wsum = 0.0
        for w in weights do wsum = wsum + w
        if wsum <= 0.0001 then (
            -- 权重全 0，回退均匀
            for i = 0 to (totalPts - 1) do (
                local u = if totalPts <= 1 then 0.0 else (i as float)/(totalPts - 1)
                append params (trimS + u * span)
            )
        ) else (
            local cum = #(0.0)
            local acc = 0.0
            for i = 1 to gapCount do (
                local wi = i
                while wi > weights.count do wi = wi - weights.count
                acc = acc + weights[wi]
                append cum (acc / wsum)
            )
            for i = 1 to totalPts do (
                append params (trimS + cum[i] * span)
            )
        )
    ) else (
        -- 密度偏移（幂函数）
        for i = 0 to (totalPts - 1) do (
            local u = if totalPts <= 1 then 0.0 else (i as float)/(totalPts - 1)
            local p = 2.0 ^ bias
            local tu = u ^ p
            append params (trimS + tu * span)
        )
    )
    params
)
-- ===================== 工具函数结束 =====================


-- ===================== 核心：沿曲线铺骨骼 =====================
fn buildFacialOnCurve shp cnt isChain bias trimS trimE prefix floatLen weights = (
    if shp == undefined then return 0
    if cnt < 2 then return 0

    -- 多子曲线警告
    local ns = 1
    if (numSplines shp) != undefined then ns = numSplines shp
    if ns > 1 then
        format "  [警告] 曲线「%」含 % 条子曲线，建议每条轮廓单独一个 shape\n" shp.name ns

    -- 取父级
    local parentBone = undefined
    if FAC_PARENT_NAME != "" then parentBone = getNodeByName FAC_PARENT_NAME

    -- 采样点：链式 cnt+1 个，独立 cnt 个
    local totalPts = if isChain then (cnt + 1) else cnt
    local params = buildParams totalPts bias trimS trimE weights
    local pts = #()
    for i = 1 to totalPts do (
        local p = sampleCurveWorld shp params[i]
        append pts p
    )

    local base = prefix
    if base == "" then base = "FAC_"
    local tag = filterString shp.name " "
    local curveBase = ""
    for w in tag do curveBase = curveBase + w

    local made = 0
    local prev = undefined

    if isChain then (
        -- 链式：第 i 根从 pts[i+1] 到 pts[i+2]
        for i = 0 to (cnt - 1) do (
            local s = pts[i + 1]
            local e = pts[i + 2]
            if (length (e - s)) > 0.0001 then (
                local seq = formattedPrint (i + 1) format:"02d"
                local nm = base + curveBase + "_" + seq
                local b = facMakeBone s e FAC_UP nm
                if b != undefined then (
                    if i == 0 then (
                        if parentBone != undefined then b.parent = parentBone
                    ) else (
                        if prev != undefined then b.parent = prev
                    )
                    prev = b
                    made = made + 1
                )
            )
        )
    ) else (
        -- 独立：每根以采样点为中心、方向沿切线
        for i = 1 to cnt do (
            local p = pts[i]
            local ia = i - 1
            local ib = i + 1
            if ia < 1 then ia = 1
            if ib > totalPts then ib = totalPts
            local tan = pts[ib] - pts[ia]
            if (length tan) < 0.0001 then tan = [1,0,0]
            else tan = normalize tan
            local half = floatLen * 0.5
            if half < 0.001 then half = 0.5
            local s = p - tan * half
            local e = p + tan * half
            local seq = formattedPrint i format:"02d"
            local nm = base + curveBase + "_" + seq
            local b = facMakeBone s e FAC_UP nm
            if b != undefined then (
                if parentBone != undefined then b.parent = parentBone
                made = made + 1
            )
        )
    )

    format "  [OK] 曲线「%」生成 % 根骨骼（%）\n" shp.name made (if isChain then "链式" else "独立")
    made
)

-- 清理面部骨（按前缀）
fn cleanupFacial prefix = (
    local pat = prefix
    if pat == "" then pat = "FAC_"
    local facNodes = for o in objects where (matchPattern o.name pattern:(pat + "*")) collect o
    if facNodes.count > 0 then (
        for o in facNodes do delete o
        format "  已清理 % 根面部骨骼（前缀 %）\n" facNodes.count pat
    ) else (
        format "  无面部骨骼可清理（前缀 %）\n" pat
    )
)
-- ===================== 核心结束 =====================


-- ===================== UI =====================
rollout facialRigRollout "面部表情骨骼生成器 v1.1" width:240
(
    label lbHint "选中曲线(spline)，点生成" width:220

    spinner spnCount "骨骼数量" range:[2,100,8] type:#integer width:100
    dropdown ddMode "骨架模式" items:#("链式 Chain","独立 Floater") width:120
    spinner spnBias  "密度偏移" range:[-1,1,0] type:#float width:100
    label lbBias " 0=均匀 >0起点密 <0终点密" width:220
    edittext etWeights "逐段权重" text:"" width:120
    label lbW " 留空=均匀 如 1,2,3,3,2,1" width:220
    spinner spnTrimS "起点裁剪" range:[0,0.5,0] type:#float width:100
    spinner spnTrimE "终点裁剪" range:[0,0.5,0] type:#float width:100
    spinner spnLen   "骨骼长度(独立)" range:[0.1,100,1.0] type:#float width:100
    edittext etPrefix "命名前缀" text:"FAC_" width:120

    label lbParent "父级：世界（无）" width:220
    button btnParent "记录选中骨骼为父级" width:220
    button btnParentClear "清除父级(回世界)" width:220

    button btnGen "生成面部骨骼" width:220 height:30
    button btnClean "清理面部骨骼(按前缀)" width:220
    button btnInfo "查看选中曲线信息" width:220

    on btnParent pressed do (
        local b = getSelectedBone()
        if b != undefined then (
            FAC_PARENT_NAME = b.name
            lbParent.text = "父级：" + b.name
            format "  [父级] 已记录 %\n" b.name
        ) else (
            format "  [跳过] 请先选中一根骨骼作为父级\n"
        )
    )

    on btnParentClear pressed do (
        FAC_PARENT_NAME = ""
        lbParent.text = "父级：世界（无）"
        format "  [父级] 已清除，骨骼将挂世界坐标\n"
    )

    on btnInfo pressed do (
        local shapes = for o in selection where (isShapeNode o) collect o
        if shapes.count == 0 then (
            format "  [提示] 当前未选中任何曲线\n"
        ) else (
            for shp in shapes do (
                local nsp = numSplines shp
                format "  [曲线] %  子曲线数=%\n" shp.name nsp
            )
        )
    )

    on btnGen pressed do (
        local shapes = for o in selection where (isShapeNode o) collect o
        if shapes.count == 0 then (
            format "  [跳过] 请先选中至少一条曲线（spline）\n"
        ) else (
            local isChain = (ddMode.selected == 1)
            local wlist = parseWeights etWeights.text
            local total = 0
            for shp in shapes do (
                local n = buildFacialOnCurve shp spnCount.value isChain spnBias.value spnTrimS.value spnTrimE.value etPrefix.text spnLen.value wlist
                total = total + n
            )
            format "  [完成] 共生成 % 根面部骨骼\n" total
        )
    )

    on btnClean pressed do (
        cleanupFacial etPrefix.text
    )
)

-- 若 UI 已打开则先关闭，避免重复运行报错
try ( destroyDialog facialRigRollout ) catch ()
createDialog facialRigRollout 240 520
format "\n[提示] 面部表情骨骼生成器已打开。选中曲线(spline)后点「生成面部骨骼」。\n"
