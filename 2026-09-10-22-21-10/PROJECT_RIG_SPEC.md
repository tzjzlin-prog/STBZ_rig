# 二次元角色修型绑定 · 项目开发规则与流程规范

> 版本 v1.0 ｜ 2026-11-07 ｜ 适用：3ds Max 2018（GBK）+ UE5（Pose Driver）
> 本文是整套修型体系的唯一权威规范，脚本、命名、参数均以此为准。

---

## 一、整体架构：数据同源、解算分离

修型绑定分「载体」和「驱动」两层，各司其职：

| 层 | 在哪做 | 做什么 | 产出 |
|---|---|---|---|
| **载体** | 3ds Max | 建修型骨（含挂点）+ 蒙皮权重 + 摆姿势 | FBX（骨骼+蒙皮） |
| **预览驱动** | 3ds Max | Reaction 实时预览，验证修型对不对 | 绑定期可视反馈 |
| **烘焙** | 3ds Max | 把 Reaction 结果固化成语关键帧 | 可导出 FBX / 离线动画 |
| **最终驱动** | UE5 | Pose Driver 运行时解算 | 游戏内实时生效 |

> **Max 侧既可预览也可烘焙**：`bakeAuxBones 起始帧 结束帧` 把 Reaction 结果烘焙成关键帧，满足导出 FBX 或做离线动画的需求；不进引擎的纯 Max 渲染流程也能用。

核心原则：

1. **数据同源** —— 姿势快照（驱动骨旋转 + 修型骨本地变换）在 Max 里摆一次，两边共享。Max 预览与 UE 最终用同一份姿势数据，不重复摆姿势。
2. **解算分离** —— Max 用 Reaction/RBF（MAXScript），UE 用 Pose Driver（内置 RBF 节点）。算法同为 RBF、概念一致，但实现各自独立，互不冲突。
3. **修型驱动放 UE，不放 Max 的烘焙** —— Max 里的 Reaction/RBF 驱动逻辑 FBX 导出时带不出去（除非烘焙成静态关键帧，会失去灵活性且无法响应 IK/混合后姿势）。UE Pose Driver 处理的是 IK/动画混合后的最终姿势，永远正确、实时可调参。

---

## 二、骨骼命名规范

统一前缀 `AUX_`，左右成对加 `_L` / `_R`，躯干中线不加侧别。

### 2.1 挂点修型骨（corrective root）

挂点是「驱动骨下、同区修型骨的统一父级锚点」，命名 `AUX_<区域>_Root[_<L/R>]`：

| 挂点 | 挂载位置 | 下辖修型骨 |
|---|---|---|
| `AUX_Clavicle_Root_L/R` | 锁骨（Clavicle）下 | 肩垫、肩胛、斜方 |
| `AUX_UpperArm_Root_L/R` | 上臂（UpperArm）下 | 肱二头、肘部 |
| `AUX_Thigh_Root_L/R` | 大腿（Thigh）下 | 股四头、扭转 |
| `AUX_Neck_Root_L/R` | 颈（Neck）下 | 锁骨修型 |
| `AUX_Spine_Root` | 胸骨（Spine）下 | 胸抖 |
| `AUX_Pelvis_Root` | 骨盆（Pelvis）下 | 臀抖 |

### 2.2 修型骨

命名 `AUX_<类型>_<L/R>`：

| 修型骨 | 命名 | 驱动通道 |
|---|---|---|
| 肩垫 | `AUX_ShoulderPad_L/R` | scale |
| 肱二头 | `AUX_Bicep_L/R` | scale |
| 股四头 | `AUX_Quad_L/R` | scale |
| 扭转 | `AUX_Twist_L/R` | rotation |
| 肩胛 | `AUX_Scapula_L/R` | rotation |
| 斜方 | `AUX_Trapezius_L/R` | scale |
| 锁骨 | `AUX_Clavicle_L/R` | rotation |
| 肘部 | `AUX_Elbow_L/R` | position |
| 胸抖 | `AUX_ChestJiggle_L/R` | scale |
| 臀抖 | `AUX_HipJiggle_L/R` | scale |

末端骨统一 `_tip` 后缀：`AUX_<类型>_<L/R>_tip`。

### 2.3 完整层级

```
驱动骨（Bip/普通骨架）
  └── AUX_<区域>_Root_<L/R>          ← 挂点锚点（对齐驱动骨起点，短骨）
        └── AUX_<类型>_<L/R>           ← 修型骨
              └── AUX_<类型>_<L/R>_tip  ← 末端
```

---

## 三、修型骨参数

### 3.1 朝向基准

- `CHAR_FRONT = [0,-1,0]`（角色正面朝 -Y，Biped 默认）
- `CHAR_RIGHT = [1,0,0]`（L 侧方向，左右反了改成 `[-1,0,0]`）
- `CHAR_UP = [0,0,1]`（世界向上）

### 3.2 长度（世界单位 cm，按模型比例调）

| 参数 | 值 | 用途 |
|---|---|---|
| `LEN_SHOULDERPAD` | 6.0 | 肩垫 |
| `LEN_BICEP` | 4.0 | 肱二头 |
| `LEN_QUAD` | 5.0 | 股四头 |
| `LEN_TWIST` | 4.0 | 扭转 |
| `LEN_SCAPULA` | 8.0 | 肩胛 |
| `LEN_TRAPEZIUS` | 7.0 | 斜方 |
| `LEN_CLAVICLE` | 6.0 | 锁骨 |
| `LEN_ELBOW` | 4.0 | 肘部 |
| `LEN_CHESTJIGGLE` | 6.0 | 胸抖 |
| `LEN_HIPJIGGLE` | 7.0 | 臀抖 |

> **长度不定死**：锁骨修型骨已锚点化（喉咙两侧 → 大臂关节），长度随模型自动，`LEN_CLAVICLE` 已弃用；其余修型骨保留默认长度作初始值，创建后可拖动 tip 骨（`AUX_*_tip`）手动拉长度和摆位置，适配不同模型。

### 3.3 偏移（cm）

| 参数 | 值 | 用途 |
|---|---|---|
| `OFFSET_SCAPULA` | 4.0 | 肩胛向后 |
| `OFFSET_TRAPEZIUS` | 2.0 | 斜方向上 |
| `OFFSET_CLAVICLE_THROAT` | 2.0 | 锁骨喉咙两侧半宽 |
| `OFFSET_CHEST` | 4.0 | 胸抖左右半宽 |
| `OFFSET_HIP` | 4.5 | 臀抖左右半宽 |

### 3.4 父级关系（修型骨 → 挂点 → 驱动骨）

| 修型骨 | 挂点 | 驱动骨 |
|---|---|---|
| 肩垫 | Clavicle_Root | 锁骨 |
| 肱二头 | UpperArm_Root | 上臂 |
| 股四头 | Thigh_Root | 大腿 |
| 扭转 | Thigh_Root | 大腿 |
| 肩胛 | Clavicle_Root | 锁骨 |
| 斜方 | Clavicle_Root | 锁骨 |
| 锁骨 | Neck_Root | 颈 |
| 肘部 | UpperArm_Root | 上臂 |
| 胸抖 | Spine_Root | 胸骨 |
| 臀抖 | Pelvis_Root | 骨盆 |

---

## 四、驱动参数（7 条 Reaction 模板）

驱动档位统一 5 档（0/45/90/135/180 度），二次元「适量隆起」，跑起来再微调，幅度别做过头（二次元显壮就出戏）。

| # | 驱动 | 修型骨 | 通道 | 0° | 45° | 90° | 135° | 180° |
|---|---|---|---|---|---|---|---|---|
| 1 | 屈肘 | 肱二头 | scale | 1.00 | 1.20 | 1.40 | 1.55 | 1.60 |
| 2 | 屈肘 | 肘尖 | position | 0.00 | 0.50 | 1.00 | 1.20 | 1.30 |
| 3 | 上举 | 斜方 | scale | 1.00 | 1.15 | 1.30 | 1.45 | 1.60 |
| 4 | 上举 | 肩胛 | rotation | 0 | 15 | 30 | 40 | 45 |
| 5 | 上举 | 锁骨 | rotation | 0 | 8 | 15 | 20 | 22 |
| 6 | 上举 | 肩垫 | scale | 1.00 | 1.10 | 1.20 | 1.35 | 1.40 |
| 7 | 屈膝 | 股四头 | scale | 1.00 | 1.10 | 1.25 | 1.35 | 1.40 |

master 取法（驱动端）：

- 屈肘/屈膝：驱动骨第一子骨（上臂→前臂、大腿→小腿），master 跳数 1
- 上举：锁骨区驱动骨第一子骨（锁骨→上臂），master 跳数 1
- 锁骨修型：颈驱动骨第二子骨（颈→锁骨→上臂），master 跳数 2

### 4.1 三通道（位移/旋转/缩放都先加）

每个修型骨的 **Position / Rotation / Scale 三通道都先建 Reaction**，后续按需裁剪。List 控制器叠加语义：

- **Scale List 相乘** → scale 档位用绝对缩放（基准 1.0，1.0 表示不隆起）
- **Position List 相加** → position 档位用增量位移（基准 0）
- **Rotation List 复合** → rotation 档位用角度（基准 0°）

恒值通道（暂不驱动）无副作用：scale 恒 `[1,1,1]`、position 恒 `[0,0,0]`、rotation 恒 `0`。后续要驱动某通道，只需改 `REACTION_TEMPLATES` 里对应档位值重跑，通道已就位。

### 4.2 肌肉强度系数（兼容写实）

全局 `MUSCLE_STRENGTH` 系数：

- **二次元**：`1.0`（适量隆起，见上表档位）
- **写实格斗大肌肉**：`1.5 ~ 2.0`（肌肉隆起更明显）

应用规则：scale 档位 = `1.0 + (档位-1.0) × 强度`；position/rotation 档位 = `档位 × 强度`。

---

## 五、脚本清单与开发方案

| 脚本 | 版本 | 职责 | 状态 |
|---|---|---|---|
| `TA_AuxBone_Rigger.ms` | v2.7 | 建修型骨 + 挂点 + UI + preset（锁骨锚点化） | ✅ 已更新 |
| `TA_ReactionInit.ms` | v1.1 | List + 三通道 Reaction + 烘焙 + 强度系数 | ✅ 已更新 |
| `TA_PoseExport.ms` | v1.0 | 姿势快照导出（喂 UE） | ✅ 新写 |
| `TA_MuscleDrivers.ms` | v2.1 | Script Controller 驱动（scale 类，旧方案） | 保留备用 |
| `TA_ChestMorph.ms` | — | 胸抖 squash/stretch Morph | 保留 |
| `TA_FacialRig.ms` | 草稿 | 面部表情绑定 | 暂停 |

### 5.1 各脚本工作流

```
TA_AuxBone_Rigger.ms  → 选骨 → 点按钮建修型骨（自动建挂点）
        ↓
TA_ReactionInit.ms    → initAll() 套 List + 挂 Reaction（实时预览）
        ↓
TA_PoseExport.ms      → 摆 T-Pose → exportPoseData() 导出快照
        ↓
UE5                   → 导入 FBX + 生成 Pose Asset + Pose Driver 配驱动
```

### 5.2 UE Pose Driver 配置要点

- **Source Bones**：驱动骨（上臂/前臂/小腿等）
- **Only Drive Bones**：被驱动的修型骨
- **Distance Method**：肩膀用 `Swing Angle`（去 twist，只算 YZ 两轴），手腕用 `Twist Angle`
- **RBF Function**：插值型 `Interpolative`（比叠加型 Additive 更流畅）
- **Drive Output**：驱动修型骨用 pose，驱动 blendshape 用 curves

---

## 六、规范要求（MAXScript 硬限制）

1. **编码**：所有 `.ms` 脚本必须 **GBK 无 BOM**（3ds Max 2018 按 GBK 解码，UTF-8 中文在 rollout 块编译期崩溃）。
2. **return 严禁出现在 for 循环内**，用标志变量累加替代。
3. **Biped_Object 无 `.pos`**，用 `.transform.row4` 取位置。
4. **变量名大小写不敏感**，局部变量别与全局（如 `CHAR_UP`）撞名。
5. **同一文件的多处 Edit 必须串行**，并行写入会竞态丢失。
6. Reaction Manager 脚本化 API 用全局函数形式：`reactTo` / `createReaction` / `setReactionState`（被驱动值）/ `setReactionValue`（驱动值）/ `setReactionInfluence` / `setReactionStrength` / `setReactionFalloff` / `setReactionName` / `deleteReaction` / `getReactionCount`。**没有** `setFloatState`/`setVectorState`/`setRotationState` 这种强类型方法。
7. **状态点 index 顺序会变**：`reactTo` 后默认 state 1，之后每个 `createReaction` 紧跟 `setReactionState`/`setReactionValue`，不要攒到最后批量设。
8. **List 控制器叠加**：修型骨套 `Scale_List`/`Position_List`/`Rotation_List`，默认控制器留第 1 层（手动），`Available.controller = xxx_Reactor()` 加第 2 层（反应），两层相加、互不接管。

---

## 七、标准工作流程（一次性跑通）

1. **建载体**：`TA_AuxBone_Rigger.ms` → 选骨点按钮，生成修型骨 + 挂点；锁骨自动锚定到模型，其余拖 tip 拉长度。
2. **套驱动**：`TA_ReactionInit.ms` → `initAll()`，List 控制器 + 三通道 Reaction 叠加，实时预览修型。
3. **验证**：退出 Biped 体形模式，旋转上臂/前臂/小腿，看修型骨是否按 5 档隆起/旋转。
4. **微调**：幅度不满意，改 `REACTION_TEMPLATES` 档位值重跑；写实大肌肉改 `MUSCLE_STRENGTH = 1.5~2.0`；或手动摆修型骨（手动层与反应层叠加）。
5. **烘焙（可选）**：需导出 FBX 或做离线动画时，`bakeAuxBones 起始帧 结束帧` 把 Reaction 结果固化成关键帧。
6. **导出快照**：摆 T-Pose，`TA_PoseExport.ms` → `exportPoseData()`，拿姿势快照。
7. **进 UE**：FBX 导入 → 按快照生成 Pose Asset → Pose Driver 配驱动（Swing Angle 肩膀 / Twist 手腕）。
8. **运行时**：游戏内 IK/混合后姿势由 Pose Driver 实时解算，修型正确生效。

---

## 八、已知限制与待办

- **Biped 的 Reaction master**：Biped 旋转控制器特殊，`TA_ReactionInit.ms` 的 `rGetMasterRot` 取不到时降级为手动步骤（打印提示）；普通 Bones 全自动。
- **肩部多维耦合**：Reaction 是逐轴叠加的近似；真正的多维耦合（肩绕三轴综合驱动肩垫）用 UE Pose Driver 的 Swing Angle 才是标准解。Max 侧若需更精确，可自研轻量 RBF（解线性方程组即可），作为预览增强。
- **preset 兼容**：加入挂点后，旧 `aux_preset.ms` 的 parent 名对不上，需重新导出。
- **待办**：资产预算规范表、卡通 Shader（Ramp+描边）、DCC 导入校验脚本（见历史讨论）。
