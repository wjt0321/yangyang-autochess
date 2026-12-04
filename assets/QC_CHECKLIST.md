# QC 检查单（人工判定项由人勾选，工具不自动判图）

**判定纪律**：所有「人工判定项」都必须**打开放大后的图看**，不许凭 prompt 文本或记忆勾选
（试点已因「凭 prompt 判定无流苏」误报通过一次）。

## 人工判定项

- [ ] horns_count — 角数正确（双角；麟甲羊为单角）
- [ ] horns_shape — 角型与角长自然比例，不秃不夸张
- [ ] wool_ramp — 毛色归 art_direction.neon_ramp，不向白/灰漂
- [ ] upright_biped — 红线项：非四足，拟人直立双足（512 出图会回退成四足 + 白毛，禁用 512）
- [ ] no_fake_text — 无伪文字水印
- [ ] no_hanzi — 无似字纹/汉字（尤其霜牙羊盾面）
- [ ] no_extra_fx — 无额外 FX（电弧/漂浮道具/全息旗）
- [ ] no_ground_fx — 无发光地面法阵 / 地面圆环（v3-1024 实证：prompt 没要求也会出现，属额外 FX）
- [ ] no_tassel — 无围巾流苏（判定法：必须放大到围巾末端看图；prompt 写了 no fringe / no tassel 不算数，试点已因此误报通过）
- [ ] standing — 姿态站立不坐
- [ ] no_skull_mask — 无似骷髅面甲（合规必改项）
- [ ] no_crop — 单角色无裁切
- [ ] bg_clean — 去背干净，无背景残留

## 机械校验项（工具自动判定）

- [x] target_size — 落盘尺寸 == 目标显示框尺寸
- [x] palette — 量化色数 <= 上限（保住霓虹三档）
- [x] png_magic — 真 PNG 魔数 89504e47
- [x] has_alpha — 含 alpha 通道且背景透明
- [x] import_clean — Godot 导入零报错
- [x] import_settings — .import 关键项与风格锚一致
- [x] resolve_hit — AssetResolver.resolve 命中正式路径（fallback=false / tint=WHITE）
