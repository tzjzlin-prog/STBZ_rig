-- ============================================================================
--  肌肉修型骨自动驱动装配器  v2.0
--  TA Muscle Drivers — Script Controller 方案
--
--  原理：给 AUX_ 辅助骨挂 Script Controller，实时读主骨夹角，动态驱动 scale。
--        弯曲关节 -> 肌肉骨隆起 / 肘尖外突。
--
--  v2.0 关键修复（解决"挂了没反应"）：
--    Biped 骨骼的旋转走的是 Biped 自己的动画系统，不会触发标准
--    dependsOn 场景节点依赖通知，导致旧版 controller 挂载后永不重算，
--    表现为"旋转骨骼肌肉没反应"。
--    本版【去掉 dependsOn】，让 Script Controller 在每次求值时实时
--    getNodeByName 查找并计算，骨骼一动视图刷新即重算，保证有反应。
--
--  用法：
--    1. 先用 TA_AuxBone_Rigger.ms 建好辅助骨（AUX_ 前缀）。
--    2. 运行本脚本（Run Script），自动扫描 AUX_ 骨并挂驱动，打印结果+诊断。
--    3. 退出 Biped 体形模式，旋转上臂/前臂/大腿，观察肌肉骨是否隆起。
--    4. 诊断列里每根骨的近端/关节/远端应为 [√]；出现 [×] 说明该骨骼名找不到。
--    5. 想清除：在 MAXScript Listener 里输入  drvClearAll()
--
--  本版本交付 5 个 scale 类驱动（核心，最可靠）：
--    屈肘 -> 肱二头肌隆起 / 肘尖外突
--    上举 -> 肩垫三角肌 / 斜方肌隆起
--    屈膝 -> 股四头肌隆起
-- ============================================================================

-- 角色世界向上（与主脚本一致；如不同请改）
global DRV_UP = [0,0,1]

-- ===================== 工具函数 =====================
fn drvBonePos n = ( n.transform.row4 )

fn drvIsBone o = (
    (isKindOf o BoneGeometry) or (classOf o == Biped_Object)
)

fn drvFirstBoneChild o = (
    local result = undefined
    if o != undefined then (
        local ch = o.children
        if ch != undefined then (
            for c in ch do (
                if (result == undefined) and (drvIsBone c) then result = c
            )
        )
    )
    result
)

-- 诊断：验证 Script Controller 里 getNodeByName 能否找到这三根骨骼
fn drvVerify nm n1 n2 n3 = (
    local ok1 = (getNodeByName n1) != undefined
    local ok2 = (getNodeByName n2) != undefined
    local ok3 = (getNodeByName n3) != undefined
    format "    [诊断] % : 近端[%] 关节[%] 远端[%]\n" nm (if ok1 then "√" else "×") (if ok2 then "√" else "×") (if ok3 then "√" else "×")
    if (not ok1) or (not ok2) or (not ok3) then
        format "           找不到的骨骼名 -> % | % | %\n" n1 n2 n3
)

-- 诊断（2 槽位）：验证上举驱动所需的上臂/前臂能否找到
fn drvVerify2 nm n1 n2 = (
    local ok1 = (getNodeByName n1) != undefined
    local ok2 = (getNodeByName n2) != undefined
    format "    [诊断] % : 上臂[%] 前臂[%]\n" nm (if ok1 then "√" else "×") (if ok2 then "√" else "×")
    if (not ok1) or (not ok2) then
        format "           找不到的骨骼名 -> % | %\n" n1 n2
)

-- ===================== Script Controller 脚本生成 =====================
-- 屈肘/屈膝角驱动 scale：n1=近端根 n2=关节 n3=远端，maxK=最大隆起系数
-- 注意：不声明 dependsOn（Biped 不触发依赖通知），每次求值实时计算
fn drvSetAngleScale obj n1 n2 n3 maxK = (
    if obj == undefined then return undefined
    local s = ""
    s += "local aN = $'" + n1 + "'\n"
    s += "local bN = $'" + n2 + "'\n"
    s += "local cN = $'" + n3 + "'\n"
    s += "if aN == undefined or bN == undefined or cN == undefined then [1,1,1] else (\n"
    s += "  local p1 = aN.transform.row4\n"
    s += "  local p2 = bN.transform.row4\n"
    s += "  local p3 = cN.transform.row4\n"
    s += "  local u = p2 - p1\n"
    s += "  local v = p3 - p2\n"
    s += "  if (length u) < 0.0001 or (length v) < 0.0001 then [1,1,1] else (\n"
    s += "    local ang = acos (dot (normalize u) (normalize v))\n"
    s += "    local t = ang / 1.5708\n"
    s += "    if t > 1.0 then t = 1.0\n"
    s += "    if t < 0.0 then t = 0.0\n"
    s += "    local k = 1.0 + " + (maxK as string) + " * t\n"
    s += "    [k,1,1]\n"
    s += "  )\n"
    s += ")\n"
    local c = Scale_Script()
    c.script = s
    obj.scale.controller = c
    obj
)

-- 上举角驱动 scale：n1=上臂 n2=前臂，maxK=最大隆起系数
fn drvSetRaiseScale obj n1 n2 maxK = (
    if obj == undefined then return undefined
    local s = ""
    s += "local aN = $'" + n1 + "'\n"
    s += "local bN = $'" + n2 + "'\n"
    s += "if aN == undefined or bN == undefined then [1,1,1] else (\n"
    s += "  local p1 = aN.transform.row4\n"
    s += "  local p2 = bN.transform.row4\n"
    s += "  local u = p2 - p1\n"
    s += "  local d = [0,0,-1]\n"
    s += "  if (length u) < 0.0001 then [1,1,1] else (\n"
    s += "    local ang = acos (dot (normalize u) d)\n"
    s += "    local t = ang / 3.14159\n"
    s += "    if t > 1.0 then t = 1.0\n"
    s += "    if t < 0.0 then t = 0.0\n"
    s += "    local k = 1.0 + " + (maxK as string) + " * t\n"
    s += "    [k,1,1]\n"
    s += "  )\n"
    s += ")\n"
    local c = Scale_Script()
    c.script = s
    obj.scale.controller = c
    obj
)

-- ===================== 主入口：扫描 AUX_ 骨并挂驱动 =====================
fn drvSetupAll = (
    format "\n========================================================\n"
    format "  [驱动 v2.0] 扫描 AUX_ 辅助骨，自动挂 Script Controller...\n"
    format "  （已去除 dependsOn，解决 Biped 旋转不重算的问题）\n"
    format "========================================================\n"
    local cnt = 0
    for o in objects where (matchPattern o.name pattern:"AUX_*") and (not (matchPattern o.name pattern:"*_tip")) do (
        local nm = o.name
        local p = o.parent
        if p != undefined then (
            -- 肱二头肌 / 肘部骨：父级=上臂，子骨=前臂，再子=手
            if (matchPattern nm pattern:"AUX_Bicep_*") or (matchPattern nm pattern:"AUX_Elbow_*") then (
                local fore = drvFirstBoneChild p
                if fore != undefined then (
                    local hand = drvFirstBoneChild fore
                    if hand != undefined then (
                        local mk = 0.5
                        if (matchPattern nm pattern:"AUX_Elbow_*") then mk = 1.0
                        drvSetAngleScale o p.name fore.name hand.name mk
                        format "  [OK] %  屈肘驱动 (隆起系数 %)\n" nm mk
                        drvVerify nm p.name fore.name hand.name
                        cnt = cnt + 1
                    ) else (
                        format "  [跳过] %  找不到手骨(远端)\n" nm
                    )
                ) else (
                    format "  [跳过] %  找不到前臂骨(子骨)\n" nm
                )
            )
            -- 肩垫 / 斜方肌：父级=锁骨，子骨=上臂，再子=前臂
            if (matchPattern nm pattern:"AUX_ShoulderPad_*") or (matchPattern nm pattern:"AUX_Trapezius_*") then (
                local arm = drvFirstBoneChild p
                if arm != undefined then (
                    local fore = drvFirstBoneChild arm
                    if fore != undefined then (
                        local mk = 0.4
                        if (matchPattern nm pattern:"AUX_Trapezius_*") then mk = 0.6
                        drvSetRaiseScale o arm.name fore.name mk
                        format "  [OK] %  上举驱动 (隆起系数 %)\n" nm mk
                        drvVerify2 nm arm.name fore.name
                        cnt = cnt + 1
                    ) else (
                        format "  [跳过] %  找不到前臂骨\n" nm
                    )
                ) else (
                    format "  [跳过] %  找不到上臂骨(子骨)\n" nm
                )
            )
            -- 股四头肌：父级=大腿，子骨=小腿，再子=脚
            if (matchPattern nm pattern:"AUX_Quad_*") then (
                local calf = drvFirstBoneChild p
                if calf != undefined then (
                    local foot = drvFirstBoneChild calf
                    if foot != undefined then (
                        drvSetAngleScale o p.name calf.name foot.name 0.4
                        format "  [OK] %  屈膝驱动 (隆起系数 0.4)\n" nm
                        drvVerify nm p.name calf.name foot.name
                        cnt = cnt + 1
                    ) else (
                        format "  [跳过] %  找不到脚骨(远端)\n" nm
                    )
                ) else (
                    format "  [跳过] %  找不到小腿骨(子骨)\n" nm
                )
            )
        )
    )
    format "--------------------------------------------------------\n"
    format "  [完成] 共挂 % 个驱动。\n" cnt
    format "  验证步骤：\n"
    format "    1. 若 Biped 处于体形模式(Figure Mode)，请先退出。\n"
    format "    2. 选中上臂/前臂/大腿，用旋转工具弯曲关节。\n"
    format "    3. 肌肉骨应实时隆起；视图不刷新可拖动一下时间轴。\n"
    format "    4. 诊断列全为[√]仍无反应 -> 把 Listener 输出发给技美。\n"
    format "  清除：MAXScript Listener 输入  drvClearAll()\n"
    format "========================================================\n"
)

-- 清除所有辅助骨的 Script Controller，恢复默认 scale 控制器
fn drvClearAll = (
    local cnt = 0
    for o in objects where (matchPattern o.name pattern:"AUX_*") and (not (matchPattern o.name pattern:"*_tip")) do (
        local oldVal = o.scale.value
        try (
            o.scale.controller = ScaleXYZ()
            o.scale.value = oldVal
            cnt = cnt + 1
        ) catch ()
    )
    format "\n  [清除] 已恢复 % 个辅助骨的 scale 控制器\n" cnt
)

-- ===================== 自动执行 =====================
drvSetupAll()

-- ============================================================================
--  备注：
--  1. 本版去掉 dependsOn 是为绕过 Biped 不触发依赖通知的坑；Script Controller
--     会在每次视图刷新/时间改变时重新求值，骨骼一动即重算。代价是轻微性能
--     开销，但对十几根肌肉骨可忽略。
--  2. rotation 类（锁骨上抬 / 肩胛上旋 / 大腿扭转）未自动挂载：轴向随骨架
--     朝向不同，自动判定易错，建议用主脚本「打印驱动参数表」手动建 Reaction。
-- ============================================================================
