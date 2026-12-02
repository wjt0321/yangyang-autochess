# R05 · 本地 AI 资产生产工具链盘点（E:\AI）

> 盘点日期：2026-12-02 ｜ 方式：只读盘点（未运行任何生成任务，未修改 E:\AI 任何文件）
> 范围：E:\AI 全目录顶层 + ComfyUI 模型/工作流/产出 + 各工具目录文档；另核对了 D:\mydev\games\Vampire-Hunter-Roguelite\tools 与 .workbuddy\comfy 中调用本机 ComfyUI 的资产脚本（它们是 E:\AI 产线的"操作记录"）。
> 硬件（nvidia-smi 单命令 + 主人实测文档）：**RTX 3070 8GB（sm86 Ampere）/ 32GB RAM / i5-12400F / torch 2.11.0+cu130**。
> ComfyUI 内核：`comfyui_version.py` 现为 **0.45.2**（`E:\AI\ComfyUI\comfyui_version.py`；`output\video\_smoke_0.45.2` 有冒烟产出）；工作流索引与实测档案主要写于 0.37→0.42.4 时代（2026-10-23），引用时注意版本口径。

---

## 一、结论速览：能力矩阵

**总判定：这套环境已经不是"能不能生成"的问题，而是"已经给两款游戏批量交付过资产"的成熟产线。** 吸血鬼猎人（VampireHunter）的像素精灵、特效序列帧、UI、成就图标、全套 BGM/SFX 都经本机 ComfyUI 产出并入库；羊年主题（dingwei2027 / sheep2027，2026-11-28）已有羊英雄主视觉 + 6 个春节音效 + 国风 BGM 的本地试产。对本作（羊羊自走棋，C01 正交俯视像素基准已定版，见 GDD §3.2/§美术规格）而言，**角色/卡面/精灵表/特效/UI/BGM/音效/配音全部有已验证管线可直接复用**，主要缺口是"可爱牧场风 + 正交俯视"的风格锚需要重建，以及无 ControlNet 导致的姿势级动画控制缺失。

| 资产类型 | 可用管线（本机） | 成熟度 | 关键证据 |
|---|---|---|---|
| 像素角色立绘 / 卡面 | Qwen-Image 2.1（Turbo 8步）t2i → 品红抠底 → NEAREST 缩格 → 调色板量化 | ★★★★★ 已交付 | `output\vhr_sprites`、`vhr_iter`、`vhr_priestess`；`tools\gen_iteration_sprites.py` |
| 角色三视图 / 转面锁定 | Qwen Turbo 编辑链（定妆照→正/侧/背）+ ArcFace 身份验证 | ★★★★ 已验证 | `E:\AI\_diag\sheet_strict.py`、`output\sheet_strict`（2040×1152 拼板） |
| 精灵表 / 动画帧 | 姿势网格 t2i + 程序化错帧；特效走 N 格 Edit 逐帧重画 | ★★★★ 已交付（错帧≠真姿势控制） | `tools\gen_pose_grid.py`、`gen_effect_sheets.py`、`.workbuddy\comfy\reskin_pipeline.py` |
| 技能特效序列帧 | Qwen-Image-Edit 2511 多格重画 → 切格拼横条（64/96/128px 单格） | ★★★★ 已交付 | `tools\gen_effect_sheets.py`、`output\vhr_edit` |
| 场景 / 棋盘背景 | Qwen t2i 场景概念工作流；Z-Image Turbo 备选 | ★★★★ 工作流+产出齐 | `图片_场景概念图.json`、`output\xiuxian_probe2\04_scene_dongfu` |
| UI（按钮/图标/成就/背景） | Qwen t2i + Edit（双参考：风格锚+造型锚） | ★★★★★ 已交付 | `output\vhr_ui`、`vhr_new`（ach_* 成就图标）、`vhr_reskin` |
| 宣传 PV / 动态卡面视频 | MiniMax H3 本地量化（4步 turbo，原生音画同步，5–15s） | ★★★★★ 深度实测 | `0_现役_出片_*` 六条、`h3_proof\H3_8秒_原生音画同步_验证片.mp4` |
| 视频备选 / 草稿 | Wan2.2 TI2V 5B + Turbo LoRA（无原生音频） | ★★★ 跑通有样片 | `output\video\WANTEST\draft/final_00001_.mp4` |
| BGM（纯器乐） | ACE-Step 1.5（60s/3min）；YuE2 3B 器乐 LoRA（120s≈155s） | ★★★★★ 已交付+调性验证 | `output\audio\VampireHunter\final\bgm_*`、`audition_20261113`（ace vs yue2 AB） |
| 歌曲（带唱，PV 用） | YuE2 官方链路（词+风格→整歌） | ★★★★ 完整项目跑通 | `E:\AI\我爱你中国-轻快女声\`（make_song.py + 成品 mp3） |
| 短音效 SFX | Stable Audio 3 small SFX（3/8/20s 工作流，0.2–1s 游戏音效批量） | ★★★★★ 已交付 | `output\audio\VampireHunter\final\sfx_*`、`output\dingwei2027\sfx\*.flac` |
| 环境音 / 氛围底 | SA3 / H3 键式 soundscape | ★★★ 有测试产出 | `output\audio\TEST_茶馆内景_环境_00001.flac` 等、`_diag\ambience_probe.py` |
| 配音 TTS / 音色克隆 | IndexTTS-2（零样本克隆+情感控制）；VoxCPM 2.0.3（音色描述/克隆） | ★★★★ 部署+系统试音 | `index-tts\outputs`、`output\audio\IndexTTS-WenetSpeech4TTS`、`VoxCPM\USAGE.md` |
| 放大 / 补帧 / 修复 | SeedVR2 视频超分（1.5×推荐）、RealESRGAN/4x-UltraSharp、RIFE v4.25 lite | ★★★ 视频超分实测；RIFE 未见实跑记录 | `后期_视频超分_推荐_1.5倍.json`、`models\frame_interpolation\rife_v4.25_lite` |
| 像素风专用 LoRA | **无**（靠提示词+后处理量化实现，已验证） | 缺口 | `models\loras\` 全清单（见 §二） |
| ControlNet / 姿势控制 | **无权重**（目录为空；H3 FunControlNet 需另下 ~6.8GiB） | 缺口 | `models\controlnet\` 仅占位文件 |

---

## 二、生图能力

### 2.1 底模清单（`E:\AI\ComfyUI\models\`，dir 实测大小）

| 模型 | 文件 | 大小 | 状态 |
|---|---|---|---|
| **Qwen-Image 2.1**（主力） | `diffusion_models\qwen_image_2.1_int8_convrot.safetensors` | 6.76 GB | ✅ 深度实测 |
| **Qwen-Image 2.1 Turbo**（8步快出） | `diffusion_models\qwen_image_2.1_turbo_int8_convrot.safetensors` | 6.76 GB | ✅ 实测，热启动 12.1s/张 |
| Qwen 文本编码器 | `text_encoders\qwen3vl_8b_int8_convrot.safetensors`（8.71 GB）；备选 `qwen3vl_8b_w4a8`（5.88 GB，未测） | | ✅ |
| Qwen VAE | `vae\qwen_image_2.1_vae_bf16.safetensors` | 644 MB | ✅ |
| **Qwen-Image-Edit 2511**（改图/锁脸/逐帧重画） | `diffusion_models\qwen_image_edit_2511_int8_convrot.safetensors` + `text_encoders\qwen_2.5_vl_7b_fp8_scaled.safetensors`（8.74 GB）+ `vae\qwen_image_vae.safetensors` | 19.09 GB | ✅ 游戏资产生产线在用 |
| Z-Image Turbo（写实快出） | `diffusion_models\z_image_turbo_int8_convrot.safetensors` + `qwen_3_06b_base` TE | 5.78 GB | ✅ 45.1s 出图实测 |
| Anima base v1.0（二次元 tag 流） | `diffusion_models\anima-base-v1.0.safetensors` + `loras\anima-turbo-lora-v0.2.safetensors`（142 MB） | 3.89 GB | ⚠️ 工作流已建，**提示词清单自述"没逐条实跑"**，output 未见 anima 产物 |
| SDXL base 1.0（老基础款） | `checkpoints\sd_xl_base_1.0.safetensors` + sdxl VAE | 6.46 GB | 有 smoketest 工作流；ControlNet 生态但**本机 controlnet 目录为空** |
| Krea-2-Turbo（GGUF） | `unet\Krea-2-Turbo-Q4_K_M-4.93bpw.gguf` + `qwen3vl_4b_int8_convrot` TE + qwen_image_vae | 7.35 GB | 用于 sheet_ab 对照（PNG 内嵌工作流证实）；**无图像编辑能力**（`sheet_strict.py` 注释） |
| FLUX.2 Klein 4B（蒸馏版） | `diffusion_models\flux-2-klein-4b.safetensors` + `qwen_3_4b_fp4_flux2` TE + `flux2-vae` | 7.22 GB | 已实测但**用户终判弃用**：「生图还是千问独一档，flux 不合适」（技术资产_ComfyUI.md §一） |
| MiniMax H3 图像分支 | `diffusion_models\minimax_h3_image_pruned_w4a8.safetensors` + 32B TE | 11.69 GB | 被 `gen_vhr_assets.py` 用作 t2i 路线之一 |
| YuE2 / ACE-Step / SA3 | 见 §四、§五 | | |

**LoRA 全清单**（`models\loras\`）：anima-turbo（142MB）、`qwen_modern_anime_v2`（562MB，现代动漫）、`qwen_guofeng_watercolor_15`（225MB，国风水彩）、Wan2.2 5B Turbo（317MB）、H3 系 turbo/motion/temporal 共 7 个、YuE2 器乐 `ar_lora_inst_v3abc`（203MB）+ `nar_lora_joint_v4`（102MB）。**没有任何像素风专用 LoRA。**

**辅助模型**：InsightFace buffalo_l（ArcFace 身份验证，`_diag\face_probe.py` 在用）、`ultralytics\bbox\face_yolov8m.pt`、`upscale_models\4x-UltraSharp.pth` + `RealESRGAN_x4plus.pth`（各 63.9MB）、`diffusion_models\seedvr2_3b_int8_convrot`（3.22GB，视频/图像修复放大）、`frame_interpolation\rife_v4.25_lite`（21.5MB）。`controlnet\`、`background_removal\`、`embeddings\`、`optical_flow\` 均为空占位。

### 2.2 实测性能与硬规则（证据：`ComfyUI\Qwen-Image-2.1-参数与实测.md`、`短剧成片体系\技术资产_ComfyUI.md`）

- Qwen 2.1 标准版：1024² **42s** / 1536² 66s / **2048²（原生2K）184s**；显存峰值 7.3–7.7GB 稳，**系统内存峰值 24.4–24.9GB / 32GB 才是瓶颈**（跑大图别开浏览器；主人已计划升 64GB）。
- **Turbo 8 步**：1344×768 冷 45.1s / **热 12.1s**；必须用 ManualSigmas 固定串 `1.0, 0.978453, …, 0.414568, 0`（8档），cfg=1，euler。
- 图像编辑/换装：75s，身份保真验证通过（脸型/肤色/发型/姿势/背景一致）。API 参考图必须 `"images.image_1": ["节点",0]` 点号平铺写法，否则静默退化成纯文生图。
- **伪汉字陷阱**：Qwen 对中式街市有"必挂招牌"强先验，否定式约束完全无效；解法是正面改构图（BARE/BLANK/大光圈虚化三件套）。对本作含义：**棋盘/ UI 上不要指望模型写对中文文字，文字一律引擎侧渲染**。
- 默认出 1024² 方图，横版必须 EmptyLatentImage 显式钉尺寸。

### 2.3 像素风可行性（对本作最关键）

**没有像素 LoRA，但像素风已被完整交付验证**——路线是"提示词风格 + 程序化后处理"：

- 风格提示词（vhr 已验收）：`dark gothic fantasy pixel art, chunky visible pixels, limited 32-color palette, crisp 2px black outline…` + 反幼态比例约束（`NOT chibi, NOT super-deformed`）。证据：`tools\gen_iteration_sprites.py` L49–65。
- 后处理链（`.workbuddy\comfy\reskin_pipeline.py`，被迭代脚本复用）：**品红底生成 → 品红抠底 → 紫边清理 → NEAREST 缩到 56px 单格 → 提亮 → 32 色量化 → 程序化错帧**（`build_pose_strips.py`）。
- 风格一致性靠 **Qwen-Edit 双参考**：image_1=用户认可的 1024 风格图标（风格锚），image_2=旧精灵（造型锚），逐张串行重绘。证据：`reskin_pipeline.py` 头注 + `output\vhr_reskin`。
- 产出实证：`output\vhr_sprites`（bat_fly/boss_attack1-3/boss_death/boss_enraged/exploder/gargoyle…）、`vhr_iter`（每敌人 idle/death）、`vhr_priestess`（attack/death/hurt/idle/run/shield 六姿）、`vhr_raw`（deathgrid 带 seed 批产）。全部 1024×1024 RGBA 原图（PIL 实测），成品缩格入 `assets\sprites\enemies\`。
- **羊年试产已在跑**：`output\dingwei2027\ram-hero-master_00001_.png`（1600×1296，PNG 内嵌工作流证实 = Qwen 2.1 int8 / 25步 / cfg1 / euler / simple）、arch-night-master 及 preview/v2/v3 迭代（2026-11-28）。GDD 的"春节红金点缀"与该批产出（红包/烟花/灯笼音效）同主题。

> 对本作的直接含义：**把 vhr 的"暗哥特"风格锚换成已定版的 C01 正交俯视可爱牧场风基准图**，整条抠底/缩格/量化/错帧管线原样可用；正交俯视视角需要在提示词里显式声明（vhr 是正面全身像，视角不同），并重新验收调色板。

---

## 三、视频能力

### 3.1 MiniMax H3（本地量化权重，主力，原生音画同步）

**这不是云端 API——权重全部在本机**（`models\diffusion_models\`）：

| 文件 | 大小 | 用途 |
|---|---|---|
| `minimax_h3_fused_refdelta_r1024_turbo8_mystic07_int8_convrot` | 19.54 GB | **现役主力**（内嵌 turbo8，不再叠 LoRA） |
| `minimax_h3_fl2va_pruned_int8_convrot` / `_w4a8_convrot_pruned` | 19.53 / 11.68 GB | 首尾帧生视频 |
| `minimax_h3_hybrid_fl2va_ref2va_b25-49-int8` | 19.53 GB | 混合分支 |
| `minimax_h3_image_pruned_w4a8` | 11.69 GB | 图像分支（被游戏资产脚本当 t2i 用） |
| TE：`qwen3vl_32b_minimax_h3_int8_convrot`（25.28 GB）/ `…32b_heretic…nvfp4`（14.61 GB）/ `qwen3vl_4b_int8`（4.52 GB） | | 32B 为主力 |
| VAE：video int8（2.95 GB）/ image fp16（1.09 GB）/ **audio fp32（577 MB）** / LightVAE lite 解码 int8（795 MB）/ 3D 潜空间放大器（658 MB）/ taeh3 预览 | | 音画同一次前向出，32kHz 同一 mp4 |

**实测档位**（证据：`user\default\workflows\00-工作流中文索引.md`、`ComfyUI\H3优化-2026-09-29-实测报告.md`、`_diag\H3放大档实测_2026-10-23.md`）：

- 1344×768 / 124帧 / 5.17s / 4步：**冷 210–290s，热 130–150s**；显存峰值 7919/8192 MiB。
- **15s 长片**：832×480 / 362帧采样 261.5s → 3D 潜空间放大到 1344×768 共 **282.4s**，铺满 1080p 锐度达原生 80.2%。
- 多镜头链（`0_现役_长片_多镜头链_1344x768_124帧x3段_4步.json`）：3 段≈15.4s，画面+音频跨镜续接自动拼片，约 16–20 分钟；243帧/段（960×544）可容台词，3镜 30.29s 约 22 分钟。
- **硬红线**：单段 帧数×MP ≤ **1.45 亿**（1024×576/362帧会直接崩进程）；帧数落 `17k+5` 网格；分辨率 32 倍数；SLA 0.9/64 稀疏注意力必须保留（去掉慢 2.5×）；参考图预压 0.25MP。
- **音频关不掉**：要精确控声用 `easy minimaxH3AudioLock`（remix_strength=1.0，实测音轨包络相关 0.9971）；提示词必须官方三段式（integrated_multimodal_description / overall_soundscape / non_diegetic_music）+ **零否定词**（CFG 恒 1，写 no voice 等于加权"说话"）。
- 身份锁定：**只给一张近景正脸**；四视图遮脸无效（脸 64px→VAE 后 4×5 token）；15s 漂移靠 H3Keyframes 每 25% 重锚（-0.30→+0.146）。
- 修小脸：`0_现役_修小脸_Ref2VA成片专用_接出片_4步.json`（+15.6% 清晰度，读硬盘成片路径，音频沿用）。
- 原生音画同步验证证据：`E:\AI\h3_proof\H3_8秒_原生音画同步_验证片.mp4`（2026-10-07 结项）。

### 3.2 Wan2.2 TI2V 5B（备选，无原生音频）

`wan2.2_ti2v_5B_fp16`（9.31 GB）+ `wan2.2_vae`（1.31 GB）+ `umt5_xxl_fp8` TE（6.27 GB）+ `Wan22_TI2V_5B_Turbo_lora_rank_64`（317 MB）。四条工作流（草稿 t2v/i2v、精修 i2v、高质 t2v），样片 `output\video\WANTEST\draft_00001_.mp4`、`final_00001_.mp4`。

### 3.3 后期

- 视频超分：SeedVR2（`后期_视频超分_推荐_1.5倍.json`，实测 1.5×≈16 分钟/5s 段；**2× 在 8GB 爆显存**，仅 ≤24 帧可试）。
- 补帧：RIFE v4.25 lite 权重在位（`models\frame_interpolation\`），**未见实跑记录**——用作精灵动画补帧前需先验证。
- 去绳/快动作修补：`H3视频_去绳4+4_快动作修补.json`（5s 段约 7 分钟）。
- H3 ControlNet（Canny/Depth/Pose/V2V）：官方工作流在（`H3视频_官方_控制CannyDepthPose.json`），**需另下 ~6.8GiB 控制分支权重，本机未下**。

> 对本作含义：H3 适合做**宣传 PV、动态卡面、技能演出短视频**（5–15s 带原生音效），不适合直接产精灵帧；游戏内动画仍走 §二 的逐帧管线。

---

## 四、音乐能力（BGM / 歌曲）

| 模型 | 文件（大小） | 验证状态 |
|---|---|---|
| **YuE2 3B**（歌曲/器乐） | `checkpoints\yue2_3b_int8_convrot.safetensors`（3.69 GB）+ 器乐 LoRA `ar_lora_inst_v3abc`（203 MB）+ `nar_lora_joint_v4`（102 MB） | ✅ 两条现役标准工作流 + 完整歌曲项目 |
| **ACE-Step v1.5**（base + turbo） | `diffusion_models\acestep_v1.5_base / _turbo.safetensors`（各 4.46 GB）+ `vae\ace_1.5_vae`（321 MB）+ TE `qwen_0.6b/1.7b/4b_ace15` | ✅ 60s/3min 工作流 + 复杂度测试 + 游戏 BGM 交付 |
| Stable Audio 3（也测过音乐） | `checkpoints\stable_audio_3_small_sfx.safetensors`（2.11 GB）+ `t5gemma_b_b_ul2` TE | 音乐为对照测试（`bgm_cn_sa3_music*`），主力定位是音效 |

**已验证要点**（证据：`00-工作流中文索引.md` §音乐、`技术资产_ComfyUI.md` §三、`我爱你中国-轻快女声\tools\make_song.py`）：

- YuE2 器乐 BGM：`音乐_YuE2_背景乐_纯器乐.json`，**120s 全流程 155s**（另一口径 80s 音乐≈55s 生成）；歌词必须锁 `[instrumental]`；32步/cfg1/dpm_2/sgm_uniform；`seconds` 输出必须接回 Empty Latent（否则时长报错）。
- YuE2 带唱歌曲：`音乐_YuE2_歌曲_带唱.json`，46s 出片人声主导；完整项目 `E:\AI\我爱你中国-轻快女声\`（歌词+英文风格描述→整歌，成品 `audio\我爱你中国_轻快女声版.mp3`，含 receipts/last-workflow 留档）。**版权注意**：脚本自述生成产物公开发布前留意原词原曲版权。
- **调性可控且可验证**：光写 MAJOR KEY 不够，须四句大调锁 + 删小调触发词（serene/gentle/dreamy 等），用 `bh_key.py`（Krumhansl-Schmuckler）验 r>0.85。实测只写 D major 仍出 E 小调 r=0.903，写全四句→C 大调 r=0.951。**这对"牧场可爱风 BGM 必须明亮大调"是现成方法论。**
- ACE-Step：60s/3min 纯音乐工作流 + `workflows\ace_complexity_tests\`（复杂管弦悬疑/国风混合电影/三段科幻高潮）全部有产出（`output\audio\ACE-Step-complexity\` + 试听母带）。**提示词禁写 traditional/pentatonic/五声**（会被推成小调五声）。
- **游戏 BGM 已交付**：`output\audio\VampireHunter\final\bgm_boss/menu/shop/victory/defeat`，`iteration\bgm_floor_1..5/abyss/battle`；选型试音 `audition_20261113\ace_battle_01/02 vs yue2_battle_01/02`（ACE 与 YuE2 同题 AB）。
- **羊年 BGM 已试产**：`output\audio\sheep2027\guofeng_00001.flac`（15.8 MB，2026-11-28）。

---

## 五、音效 / TTS 能力

### 5.1 音效（Stable Audio 3 small SFX）

- 权重：`checkpoints\stable_audio_3_small_sfx.safetensors`（2.11 GB）+ `text_encoders\t5gemma_b_b_ul2.safetensors`（1.11 GB）。
- 工作流：`音效_StableAudio3_3秒/8秒/20秒.json`（= `workflows\sa3_sfx_3s/8s/20s.json`）。
- **批量游戏音效方法论已验证**（`tools\make_iteration_audio_manifest.py`）：39 个 SFX 按"每个武器/敌人/材质各自写提示词"，统一尾缀 `Isolated single game sound effect on a silent background, no speech, no music.`，逐条规划时长（0.24–0.95s）、峰值 dB（-9~-13）、seed；BGM 提示词写 `Leave space for game sound effects, no dramatic ending, no fade-out`（给音效留频域空间）。
- 交付实证：`output\audio\VampireHunter\final\sfx_button_click/chest_open/explosion/heal/hit_enemy/holy_wand/knife_throw/blood_burst/boss_attack/door_open/enemy_death/flame_thrower/hover…`；`iteration\sfx_death_<每种敌人>`。
- **羊年音效已试产**：`output\dingwei2027\sfx\firework-bloom/firework-launch/lantern-release/packet-open/ram-knock/seal-stamp_00001.flac`（2026-11-28）；`output\audio\sheep2027\s1–s4_00001.flac`。
- 环境音：`output\audio\TEST_茶馆内景_环境/雨夜老宅_环境/空房间_底噪.flac`、`_diag\ambience_probe.py`；H3 键式 soundscape 一轮实测 47 个声音事件（索引 §多镜头链）。

### 5.2 TTS / 配音

| 工具 | 位置 | 能力 | 证据 |
|---|---|---|---|
| **IndexTTS-2**（pyproject 2.0.0，README 已到 2.5 口径） | `E:\AI\index-tts\` | 零样本声音克隆（单参考音频）、情感/语速/发音控制；checkpoints：gpt.pth 3.26 GB（另有 v2.0.bak 3.48 GB）、codec.pth 607 MB、bigvgan、w2v-bert-2.0、semantic_codec、qwen0.6bemo4-merge（情感模块） | `outputs\spk_*.wav`；`output\audio\IndexTTS-WenetSpeech4TTS\`（technical_report.json + seen/unseen 系统试音）；`SOP-Voice-Library\SSB*_试听.wav` |
| **VoxCPM 2.0.3** | `E:\AI\VoxCPM\`（uv venv，CUDA） | `voxcpm design`（**文字描述音色**，如"年轻女性，温柔，语速慢"）/ `voxcpm clone`（参考音频克隆，可带逐字稿高保真）；一键 `run_demo.cmd` / `run_clone_from_ref.cmd` | `AGENTS.md`、`USAGE.md`、`demos\`、`outs\` |
| H3 原生人声 | ComfyUI 内 | 视频自带台词/音色（`<d>[English]…</d>`，243帧/段起），非独立 TTS | `output\audio\H3语音测试\voice_AB_ref_vs_gen.wav` |

> 对本作含义：羊角色"咩系"可爱配音可用 VoxCPM design 描述音色批量试音，或 IndexTTS 克隆定版音色；两者都在本机、都有试音产出留档。

---

## 六、已验证工作流 / 脚本清单（名称 + 用途 + 证据路径）

### 6.1 ComfyUI 界面工作流（`E:\AI\ComfyUI\user\default\workflows\`，中文索引 `00-工作流中文索引.md`）

| 工作流 | 用途 | 验证证据 |
|---|---|---|
| `图片_Qwen-Image2.1_文生图.json` / `_图像编辑.json` | **生图主力**（= `workflows\qwen21_t2i/image_edit_official.json`） | 参数与实测.md 全档；vhr/dingwei PNG 内嵌工作流 |
| `图片_Z-ImageTurbo_int8出图.json` | 写实快出（8步级） | 0.42.4 升级实测 45.1s（`output\upgrade_check_0424_00001_.png`） |
| `图片_角色四视图出图.json` / `_角色四视图设定.json` / `_场景概念图.json` / `_角色+场景概念图.json` | Z-Image 系四视图/概念图 | 索引 §出图；Anima 提示词清单 A 节对接四视图流程 |
| `动漫_Anima出图.json` | 二次元（挂 turbo LoRA） | ⚠️ 建好未实跑（提示词清单自述 + output 无产物） |
| `图片_SDXL基础出图.json` | 老基础款 | `workflows\dsh_sdxl_smoketest.json` |
| `0_现役_出片_I2V快出_单帧图生视频_16x9_768p.json` | H3 单图起片 | 09-29/30 两次复测 213.8s/213.6s |
| `0_现役_出片_甜品区_3参考锁脸_1344x768_124帧_4步.json` | H3 主力参考生视频 | 10-03 复测 290.3s |
| `0_现役_出片_长时长15秒_放大1344_362帧_4步.json` | **15s+高清首选** | 282.4s，锐度 80.2%（`_diag\H3放大档实测_2026-10-23.md`） |
| `0_现役_长片_多镜头链_1344x768_124帧x3段_4步.json` | 一条链出多镜+自动拼片 | 10-06 国风 15.42s；10-07 MCP 远程复跑 A/V 差 0.055s |
| `0_现役_修小脸_Ref2VA成片专用_接出片_4步.json` | 远景小脸修复 | 10-03 两次跑通，+15.6% |
| `H3视频_运动配方_推荐.json` / `H3视频_去绳4+4_快动作修补.json` | 运镜配方 / 快动作修补 | 索引 §出片主力 |
| `视频_Wan2.2-5B_草稿/精修/高质_*.json`（4条） | Wan 备选视频 | `output\video\WANTEST\` |
| `后期_视频超分_推荐_1.5倍.json`（SeedVR2） | 视频修复放大 | 实测 16 分钟/5s 段；2× 爆显存 |
| `音乐_YuE2_背景乐_纯器乐.json` / `_歌曲_带唱.json` | BGM / 整歌 | 120s→155s；46s 出片；`我爱你中国-轻快女声\` |
| `音乐_ACE-Step_60秒纯音乐.json` / `_3分钟纯音乐.json` | ACE BGM | `output\audio\grand_ace*`、`ACE-Step-complexity\` |
| `音效_StableAudio3_3秒/8秒/20秒.json` | SFX | VH final sfx_*、dingwei2027\sfx |

### 6.2 资产生产脚本（游戏侧，调用本机 ComfyUI API 127.0.0.1:8188）

| 脚本 | 用途 | 证据 |
|---|---|---|
| `D:\mydev\games\Vampire-Hunter-Roguelite\tools\gen_vhr_assets.py` | 三路线出图（H3 image / Qwen t2i / Qwen Edit），UI+图标+精灵 | `output\vhr_ui`、`vhr_new`、`vhr_edit` |
| `…\.workbuddy\comfy\reskin_pipeline.py` | **双参考风格重制**（风格锚+造型锚）+ 抠底/紫边/缩格/提亮 | `output\vhr_reskin`；头注自述"用户认可的 1024 图标" |
| `…\tools\gen_iteration_sprites.py` | 像素精灵条：t2i→品红抠底→NEAREST 56px→32色→程序化错帧 | `output\vhr_iter`；成品入 `assets\sprites\enemies\` |
| `…\tools\gen_effect_sheets.py` | **特效序列帧**：N 格品红卡片→Edit 逐格重画→切格拼横条（64/96/128px） | `output\vhr_edit`；manifest 留档 |
| `…\tools\gen_pose_grid.py` / `gen_enemy_death_grid.py` / `gen_legacy_death.py` | 姿势网格 / 死亡网格批产 | `output\vhr_raw\vhr_deathgrid_*_s<seed>` |
| `…\tools\make_iteration_audio_manifest.py` / `package_game_audio.py` | 39 SFX + 6 BGM  manifest（时长/峰值/seed 规划）→ 打包 | `output\audio\VampireHunter\iteration\` |
| `…\tools\audit_icons.py` / `audit_alpha_detail.py` | 图标/透明底质量审计 | `audit_icons_report.json` |
| `E:\AI\_diag\sheet_strict.py`（+`sheet_identity.py`、`bust_ab.py`） | **严格同人三视图**：Qwen Turbo 定妆照→编辑正/侧/背→PIL 拼板→ArcFace 验证 | `output\sheet_strict\board_strict.png`（2040×1152）、`sheet_ab`（Krea vs Qwen 同 seed 对照） |
| `E:\AI\_diag\manga_shizi.py` | 60s 漫剧样片：LoRA 三向对照 + 定妆照 + 9 镜编辑链锁脸 | `_manga_char.log`（9.2s/张）、`_manga_shot.log`（9 镜完成，9.0s/镜）；`_manga_lora.log` 尾部有 HTTP 400（LoRA 对照部分报错） |
| `E:\AI\我爱你中国-轻快女声\tools\make_song.py` | YuE2 整歌（词+风格→flac→mp3） | `audio\我爱你中国_轻快女声版.mp3`、`receipts.json` |

### 6.3 自动化通道

- **comfy-mcp**（官方 PyPI）装在独立 venv `E:\AI\comfy-mcp-env\`（comfy.exe / comfy-mcp.exe），39 个工具；`server_info → validate_workflow → run_workflow → fetch_outputs`；**批量生产用 `list_workflow_slots → set_workflow_slot → vary_workflow`**（钉住工作流只变 prompt/seed）。2026-10-07 握手验证 + 远程跑通多镜头链。证据：`技术资产_ComfyUI.md` §十。
- 启动口径：`start-E-lowram.bat`（`--lowvram --enable-manager --preview-method taesd --disable-pinned-memory`）；**ComfyUI 须先手动启动**，MCP 不代起 GPU 进程。
- 外部 API 补充路线：`E:\AI\角色三视图\`（2026-11-12）是**外部图像 API** 批请求（prompt + 3 张参考图 url + 4:3 + 4K），5 轮迭代出 4736×3552 三视图 jpg（`image-request-v5.json` + `character_three_view_v5.jpg`）。请求体无模型字段；此路线非本机算力，作 4K 精修补充。

### 6.4 其他目录定性（顶层 + 文档，限 2 层）

| 目录 | 定性 |
|---|---|
| `短剧成片体系\` | 视频生产 SOP（G0–G6 闸 + review_gate.py），知识库 `技术资产_H3.md`（1027 行）/`技术资产_ComfyUI.md`；**只读参考，不可修改** |
| `seek库\` | 外部采集数据集：6227 作品 / 59747 提示词 / 154 社区工作流 / 119 官方工作流 / 30 成片 / 1135 抽帧（根 AGENTS.md 记载），与体系解耦、显式授权才可访问 |
| `tygg-ai-film-studio\` | Claude Skill v3.2.7：**Blender 预演**（简化人物+圆滑镜头）→ 参考视频 + Seedance 提示词；`E:\AI\Blender5.2\blender.exe` 在位 |
| `h3_proof\` | H3 原生音画同步验证留档（8s 验证片 + 抽帧 + 脚本） |
| `claude动效视频\` | 下载的动效参考片（showreel 合集，含 `08_achxvi_pixel_fox.mp4` 像素参考）——**素材参考，非生成工具** |
| `comfy-drama-pipeline\` | **已废弃**（2026-09-22 封版，根 AGENTS.md 明示不可作当前方案依据） |
| `index-tts\` / `VoxCPM\` | 见 §五 TTS |
| `ffmpeg\` / `Blender5.2\` / `_tools\` | 装配工具（ffprobe 实测可用；Blender 5.2 安装器与程序在位） |

---

## 七、对本作（羊羊自走棋）的管线建议

GDD 已定版 **C01 正交俯视像素风**（`羊羊自走棋_GDD.md` L69/314/355：棋子与场景基准、`assets/sprites/<ID>/sheet.png`、春节红金点缀）。dingwei2027 的 ram-hero-master 已是本地 Qwen 试产。建议全部走本机已验证链路：

### 7.1 角色（立绘 / 卡面 / 精灵表 / 动画帧）

1. **定风格锚**：用 Qwen 2.1 Turbo t2i 出 C01 基准羊（正交俯视、可爱牧场风、限定调色板），主人验收 1 张 1024 图作**风格锚**（复刻 reskin_pipeline 的"用户认可图标"机制）。提示词需显式 `orthographic top-down view` + 可爱比例（与 vhr 的反幼态约束**相反**，本作要 chibi 友好）；像素感沿用 `chunky visible pixels, limited N-color palette, crisp outline`。
2. **卡面/立绘**：Qwen t2i 1024²（42s）或 Turbo 8 步（热 12s），"出 5 挑 1"成本极低；卡面文字一律 Godot 侧渲染（伪汉字陷阱）。
3. **批量棋子**：Qwen-Edit 2511 双参考（image_1=C01 风格锚，image_2=该棋子造型草图/旧图）逐张串行 → 品红抠底 → NEAREST 缩格（按 GDD 精灵规格）→ 调色板量化。直接复用 `gen_iteration_sprites.py` + `reskin_pipeline.py`，改风格常量与缩格尺寸即可。
4. **动画帧**：
   - 待机/行走/睡眠：姿势网格 t2i（`gen_pose_grid.py`）+ 程序化错帧（`build_pose_strips.py`）——vhr 已验收的低成本路线；
   - 攻击/受击/死亡：N 格品红卡片 → Qwen-Edit 逐格重画（`gen_effect_sheets.py` 路线，保持同缩放同落点，动作真的渐进）；
   - 需要更顺滑中间帧时先小样验证 RIFE（权重在位、未实跑）；**姿势级精确控制缺 ControlNet，别指望模型直接出标准 walk cycle**，预留 Aseprite 手修。
5. **三视图/转面**（若做立绘旋转展示）：`sheet_strict.py` 编辑链 + ArcFace 验证可直接套用（把人脸身份验证换成造型一致性人工验收）。

### 7.2 特效 / 场景 / UI

- 技能特效：`gen_effect_sheets.py` 已验证（64/96/128px 单格横条）；MVP 占位可叠 GDD 提到的 Pixelfx（MIT，视角中性粒子）。
- 棋盘/牧场场景：`图片_场景概念图.json` 路线，Qwen t2i 横版显式钉尺寸；春节红金点缀参考 dingwei2027 产出。
- UI：`gen_vhr_assets.py` 的按钮三态/图标/成就路线原样复用（`output\vhr_ui`、`vhr_new` 为证）。

### 7.3 BGM / 音效 / 配音

- **BGM**：ACE-Step 1.5（60s/3min 工作流）为主，YuE2 器乐 LoRA 备选——VH 已做过同题 AB（`audition_20261113`）。可爱牧场风 = 明亮大调：**照抄四句大调锁 + 删小调触发词 + bh_key.py 验 r>0.85**；提示词禁写 pentatonic/五声；写 `Leave space for game sound effects, no fade-out` 便于循环。
- **SFX**：SA3 3s 工作流 + manifest 方法论（按对象写提示词、规划时长/峰值/seed、统一 isolated 尾缀）。羊系音效（咩叫/弹跳/剪毛/红包/烟花）dingwei2027 已试产 6 个，直接续批。
- **配音**：VoxCPM design 描述音色（"可爱幼态女声/软萌童声"）批量试音 → 定版后 IndexTTS 克隆保持一致性；PV 台词也可走 H3 原生人声（243帧/段起）。
- **PV/动态卡面**：H3 现役 15s 放大档（282s/条）+ 三段式提示词 + 音轨硬锁；或 Wan2.2 草稿快速预览。

### 7.4 批量生产组织

用 comfy-mcp 槽位机制：钉住「Qwen t2i」「Qwen Edit」「SA3 sfx」「ACE-Step」四个槽位，每资产只变 prompt/seed（`vary_workflow`）；跑前 `validate_workflow` 预检省显存；产出统一落 `output\sheep2027\`（已有目录）再入库 `assets\`。

---

## 八、缺口与风险

| # | 缺口/风险 | 影响 | 对策 |
|---|---|---|---|
| 1 | **无像素风 LoRA**（loras 目录全清单核实） | 像素感全靠提示词+后处理量化；可爱风与 vhr 暗哥特风差异大 | 已验证路线可迁移；先出 C01 风格锚再批产；必要时后续补像素 LoRA（非必需） |
| 2 | **ControlNet 目录为空**；H3 FunControlNet 需另下 ~6.8GiB | 无姿势/深度/边缘控制 → 标准 walk cycle、多帧姿势一致性弱 | 用程序化错帧 + Edit 逐格重画 + 手修；真要姿势控制再下权重 |
| 3 | **无抠图模型**（background_removal 空；Qwen 官方抠图模板未测） | 依赖品红底生成+程序抠底，偶发紫边 | 沿用已验证紫边清理；透明底需求高时补 RMBG 权重 |
| 4 | **8GB 显存 + 32GB 内存硬约束** | H3 帧×MP≤1.45亿；Qwen 2K 峰值内存 24.9GB；视频 2× 超分 OOM | 按档位表跑；大图任务关浏览器；主人已计划升 64GB（文档明示对路） |
| 5 | **Anima 未实跑**；FLUX.2 Klein 被用户终判弃用；Krea-2 无编辑能力 | 别在这三条上花时间 | 生图只走 Qwen 系（用户原话"千问独一档"） |
| 6 | **商用授权需逐项核对**：Anima 图片可商用但**权重不得嵌入售卖产品**、不得做收费生成服务（提示词清单 §六）；YuE2 歌曲产物公开发布留意词曲版权（make_song.py 自述）；ACE-Step / SA3 / IndexTTS / VoxCPM 的商用条款**本机文档未见记载** | 游戏正式发售含 AI 资产时的合规风险 | 发布前逐模型核对许可证；BGM 优先器乐（避开歌词版权）；素材包备选路线 GDD 已列 |
| 7 | H3 **音频关不掉**、会自发生成人声 | PV 音轨不可控 | 三段式+零否定+AudioLock 硬锁；游戏内音频一律走专用音乐/音效模型 |
| 8 | Qwen **伪汉字强先验**，否定式无效 | 棋盘/UI 出现乱码招牌 | 正面改构图三件套；文字引擎侧渲染 |
| 9 | RIFE 补帧、SeedVR2 图像放大、多参考图（3–10张）编辑**均未实跑**（文档待办明示） | 动画补帧/高清卡面路线不确定性 | 先小样验证再批量 |
| 10 | 索引/档案写于 0.42.4，内核已 0.45.2 | 升级可能覆盖本地补丁（H3 first_frame "center" 行，文档明示每次升级必查） | 引用参数前以当前 object_info 预检（validate_workflow） |
| 11 | 正交俯视 + 可爱风是**新风格域**，vhr 验收的是正面全身暗哥特 | 首批产出可能视角/比例跑偏 | 先 5 张挑 1 定锚，再批产；把 C01 基准图作为 Edit 风格锚贯穿全线 |

---

## 附：本次盘点触碰的关键证据路径索引

- 操作文档：`E:\AI\AGENTS.md`、`E:\AI\ComfyUI\Anima-提示词清单.md`、`E:\AI\ComfyUI\Qwen-Image-2.1-参数与实测.md`、`E:\AI\ComfyUI\user\default\workflows\00-工作流中文索引.md`、`E:\AI\短剧成片体系\技术资产_ComfyUI.md`、`技术资产_H3.md`、`E:\AI\ComfyUI\H3优化-2026-09-29-实测报告.md`、`E:\AI\VoxCPM\AGENTS.md`/`USAGE.md`、`E:\AI\index-tts\README.md`
- 模型清单：`E:\AI\ComfyUI\models\`（119 个文件，dir 实测大小见 §二–§五）
- 游戏资产实证：`E:\AI\ComfyUI\output\vhr_*`、`dingwei2027\`、`audio\sheep2027\`、`audio\VampireHunter\{final,iteration,audition_20261113}\`、`sheet_strict\`、`sheet_ab\`；`D:\mydev\games\Vampire-Hunter-Roguelite\tools\gen_*.py`、`.workbuddy\comfy\reskin_pipeline.py`
- 羊年试产 PNG 内嵌工作流（PIL 元数据提取）：ram-hero-master / arch-night-master / vhr bat_idle 均为 `qwen_image_2.1_int8_convrot + qwen3vl_8b_int8 + 25步/cfg1/euler/simple`；sheet_ab krea 为 `UnetLoaderGGUF + Krea-2-Turbo-Q4_K_M + qwen3vl_4b_int8`
- 本作基准：`D:\mydev\games\羊羊自走棋\羊羊自走棋_GDD.md`（C01 正交俯视像素、春节红金、素材包/Pixelfx 备选）

> 安全说明：全程未读取 .env/密钥/凭据文件；`角色三视图\image-request*.json` 仅提取结构与提示词字段（参考图仅查键名，未输出 URL 值）；未修改 E:\AI 任何文件；未提交任何生成任务。