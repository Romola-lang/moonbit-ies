# MoonBit 开源大赛项目申报说明：`moonbit-ies`（`Romola-lang/ies@0.2.2`）

## 1. 项目名称

**`moonbit-ies`（`Romola-lang/ies@0.2.2`）** — 纯 MoonBit 1.0 工业级 **ANSI/IESNA LM-63（`.ies`）与欧洲 EULUMDAT（`.ldt`）** 光度编解码器、球面光通量积分审计器、WebGL/WebGPU 球面配光纹理 LUT 引擎、多灯具水平照度阵列计算器与配光极坐标/等照度可视化库。

---

## 2. 项目简介

本项目以**完整覆盖 ANSI/IESNA LM-63（1991 / 1995 / 2002 / 2019）与欧洲 EULUMDAT（`.ldt`）核心规范**为工程目标，采用纯 MoonBit 1.0（强制 **`moonc >= 1.0.0-rc3`**，已于 **`moonc v1.0.0-rc3+59b6157b9`** 全量验证，现代 `moon.mod` + `moon.pkg` DSL，零 C FFI、零第三方运行时依赖、全仓非测试 `.mbt` 零 `.unwrap()` / 零 `panic()` / 零 `abort()` / 零 `Err(_) => ()` / 零 `_ => ()`，仅依赖 `moonbitlang/core`）净室实现了：

1. **严格失败闭环（Fail-Closed）`.ies` / `.ldt` 双标准编解码与无损双向互转**：原生纯 MoonBit 严格字节解码器 `decode_photometry_bytes`（统一支持 UTF-8、UTF-8 BOM 及 Windows 工程软件常见的 **UTF-16 LE / UTF-16 BE BOM**，对截断字节与孤立代理项零容忍）、完整覆盖 LM-63 四代版本头、全部关键字与 `[MORE]` 续行元数据、`TILT=NONE` 与 `TILT=INCLUDE`（外部 `TILT=<filename>` 显式诊断拒绝）、绝对光度（`lumens_per_lamp = -1`）、C/B/A 三类光度坐标系（含 Type B/A 纵向半对称与真实水平/垂直光束角与视场角）、英尺/米物理单位归一（`0.00e+00 m` 单位不变性）、全部 5 种水平对称约定（含非均匀 `90°–270°` 转 EULUMDAT 自动回退 `ISYM=0`）以及 EULUMDAT 全 26+ 头记录（`ISYM=0..4`、多灯组、10 项直接比、`cd/klm`）。
2. **精确球面光通量积分、工程光学分级与 3D 渲染器 LUT 引擎**：采用分段线性解析立体角积分 $\Phi = \int_0^{2\pi}\int_0^\pi I(\gamma, C)\sin\gamma\,d\gamma\,dC$（及 Type B/A $\iint I\cos\alpha\,d\alpha\,d\beta$），输出总/下射/上射光通量、DFF/UFF/LOR/DLOR/ULOR、光效（lm/W）、光束角（50%）/视场角（10%）、距高比（SC）、CIE 光通量编码（`N1..N5`）、IES TM-15 BUG 10 分区评级（含官方 TM-15 8 八分体 ±10% 四象限对称判定），以及面向 WebGL/WebGPU/Three.js PBR 渲染器的 2D 球面配光纹理采样表 `generate_spherical_lut`。
3. **多灯具 2D 水平工作面阵列照度计算、独立审计证书与纯 MoonBit SVG/HTML 可视化**：提供标准半间距房间阵列排布 `generate_rectangular_layout` 与点对点平方反比余弦照度网格（$E_{\min}/E_{\text{avg}}/E_{\max}/U_0/U_d$）、绑定纯 MoonBit SHA-256 摘要的独立守恒审计证书 `IesAuditCertificate`（支持非零 `tilt_deg` 审计与程序化倍率校验）、跨文件光度回归对比 `diff_photometry`，以及零外部依赖的 C0–C180 / C90–C270 极坐标配光 SVG、2D 等照度热力图 SVG 与离线 HTML5 光度报告。
4. **三后端一致验证与工程化交付**：在 `js`、`wasm-gc`、`native` 三后端全部通过 `--deny-warn` 类型检查、**47/47** 单元测试（含 `README.mbt.md` 中 6 个可执行文档测试）与发布构建，并提供 Node.js CJS 导出（`js/`）、契约化 CLI（`tools/ies.cjs`，**33/33** 子进程测试，含 `lut` 与 `--cols`/`--rows` 阵列命令）及独立外部消费端验证（`examples/public_consumer`）。

---

## 3. 项目方向与通用性说明

### 3.1 领域方向与通用抽象

建筑照明设计（DIALux / AGI32 / Radiance）、LED 灯具制造出厂质检（分布光度计测试数据核验）、市政道路照明眩光合规（IES TM-15 BUG）以及 Web/Wasm 3D 实时渲染器（光源 IES Profile 采样）均依赖 **ANSI/IESNA LM-63（`.ies`）** 与 **欧洲 EULUMDAT（`.ldt`）** 两种国际通用工业光度标准。本项目抽象为不绑定单一业务场景的基础科学工程内核：

- 统一光度数据模型 `IesDocument` / `LdtDocument`、纯 MoonBit UTF-8/UTF-16 字节解码器 `parse_ies_bytes` / `parse_ldt_bytes`、双线性球面光强采样器 `sample_candela` 与 3D PBR 纹理采样表 `generate_spherical_lut`；
- 解析精确球面积分与标准分类器 `analyze_ies` / `analyze_ldt`（覆盖 Type C/B/A 与 EULUMDAT）；
- 通用多灯具房间阵列排布 `generate_rectangular_layout` 与水平照度求解器 `compute_illuminance_grid`；
- 独立物理守恒审计门禁 `audit_ies` / `audit_ldt` 与版本回归比较器 `diff_photometry`；
- 随库附带 8 份覆盖解析基准、Type B 泛光灯与典型工业构型的原创合成/工程测试算例（`examples/isotropic_reference.ies`、`examples/lambertian_downlight.ies`、`examples/roadway_asymmetric.ies`、`examples/pendant_tilt_include.ies`、`examples/downlight_feet.ies`、`examples/downlight_meters.ies`、`examples/floodlight_type_b.ies`、`examples/office_panel.ldt`）。

### 3.2 带日期的生态查重结论与相邻包对比（2026-12-28）

于 **2026-12-28** 对 `mooncakes.io` 全量索引（共 **4,936** 个已发布包）及 GitHub `language:MoonBit` 实时检索开展概念与同义词级别查重，检索词涵盖 `ies, iesna, ldt, eulumdat, photometry, candela, luminaire, lm-63, goniophotometer`。检索结果：**`mooncakes.io` 上对应光度/配光 `.ies`/`.ldt` 包数量为 0，GitHub `language:MoonBit` 同类包数量为 0**。

下表列出当前 Mooncakes 生态中概念最相邻的光学、色彩与光谱相关包，明确工程边界与互补协同关系：

| 相邻 Mooncakes 包（版本） | 既有定位与核心能力 | 与 `Romola-lang/ies@0.2.2` 的本质差异 | 潜在生态衔接与协同方向 |
|---|---|---|---|
| `3azy666-ship-it/optics@0.3.1` | Zemax `.zmx` 序列成像镜头光线追迹、赛德尔像差与衍射 MTF 分析 | 聚焦近场/成像光学镜头设计；不解析 `.ies`/`.ldt` 远场灯具分布光度表，不计算球面光通量、TM-15 BUG 或工作面照度网格 | 光学透镜二次配光完成后，可将远场配光导出为 `.ies`/`.ldt` 交由 `Romola-lang/ies` 执行灯具级光通量审计与照度仿真 |
| `moonbitstack/moonrgba@0.2.1` | CSS / sRGB / Oklab 色彩空间转换与调色操作 | 聚焦颜色表示与混合；不包含分布光度计坎德拉矩阵、立体角积分或灯具物理照度计算 | 在 Web/Wasm 建筑照明可视化前端中结合 `moonrgba` 色温/伪彩映射与 `Romola-lang/ies` 照度网格生成定制渲染图层 |
| `Qjoy127/moonspectralprep@0.2.0` | 实验室光谱预处理（基线校正、平滑、导数与归一化） | 处理一维波长-吸光度/反射率光谱信号；不涉及二维球面角度 $(\gamma, C)$ 配光分布及建筑照明规范 | 光源光谱功率分布（SPD）预处理与空间配光文件审计在 LED 质检平台中形成上下游互补 |
| `zbhzs1/moonjcamp@0.4.0` | IUPAC JCAMP-DX 化学/物理光谱数据格式解析 | 面向化学分析仪器光谱交换格式；与照明工程 ANSI/IESNA LM-63 / EULUMDAT 及水平照度建模属于不同标准体系 | 同为科学仪器工业文本格式纯 MoonBit 净室解析库，共同完善 MoonBit 科学工程标准生态 |

### 3.3 MoonBit 生态实际落地场景

1. **Web / Wasm-GC 建筑照明 CAD 与 3D 渲染器灯具预览**：直接编译至 `wasm-gc` 或 `js` 在浏览器端零后端延迟解析 `.ies`/`.ldt` 文件（兼容 Windows 工具导出的 UTF-16 LE/BE BOM 编码）、实时生成 C0–C180 / C90–C270 极坐标配光曲线 SVG，并通过 `generate_spherical_lut` / `node tools/ies.cjs lut` 为 WebGL/WebGPU 渲染器直接输出规范化 2D 球面配光纹理采样表。
2. **LED 灯具制造企业自动化 QA 流水线**：在 CI / 产线检验脚本中调用 `tools/ies.cjs` 核验实验室导出的 `.ies` 与欧洲客户要求的 `.ldt` 转换前后光通量一致性、标称光效与光输出比（LOR），发现零通量、C0/C360 闭合断裂或超物理 LOR 时以退出码 `3` 自动阻断发布。
3. **室内办公与市政道路照度合规预检**：基于多灯具坐标与旋转角计算水平工作面照度分布、平均照度 $E_{\text{avg}}$、均匀度 $U_0/U_d$ 及 IES TM-15 BUG 眩光分级，并导出离线可归档的 HTML5 光度规格书。

---

## 4. 预期使用场景（3 个端到端可复现案例）

### 场景 1：LED 道路灯具制造商北美 `.ies` → 欧洲 `.ldt` 无损转换与 TM-15 BUG 质量门禁

- **解决谁的问题**：照明出口厂商需将北美绝对光度 `.ies`（LM-63-2019）转换为欧洲 DIALux/RELUX 标准 `.ldt`（EULUMDAT），同时确保暗天空上射光 `U0` 与光通量守恒不发生漂移。
- **可复现命令与输入**：基于 `examples/roadway_asymmetric.ies`（95 W 全截光非对称 LED 道路灯）：
  ```bash
  node tools/ies.cjs audit examples/roadway_asymmetric.ies
  node tools/ies.cjs convert --to ldt --out roadway.ldt --exclusive examples/roadway_asymmetric.ies
  node tools/ies.cjs convert --to ies --out roadway_back.ies --exclusive roadway.ldt
  node tools/ies.cjs diff --max-rel-diff 1e-11 --max-flux-diff 1e-11 examples/roadway_asymmetric.ies roadway_back.ies
  ```
- **实测输出**：`audit` 返回退出码 `0`（`certified: true`，总光通量 **`15007.73 lm`**，光效 **`157.98 lm/W`**，峰值光强 **`7958.23 cd`**，`BUG = B3-U0-G3`）；双向 `.ies` ↔ `.ldt` 往返后 `diff` 返回退出码 `0`，光通量相对漂移 **`0.00e+00`**，空间坎德拉最大相对误差 **`1.14e-16`**，`bug_changed: false`。

### 场景 2：跨区域工程项目英制（Feet）与公制（Meters）光度文件物理不变性审计

- **解决谁的问题**：国际工程总包（EPC）常收到同一灯具的英制（`UnitsType=1`）和公制（`UnitsType=2`）双版本 `.ies` 文件，若解析器忽略单位指令或换算错误将导致灯具发光面几何与审计失真。
- **可复现命令与输入**：基于 `examples/downlight_feet.ies`（`2.0 x 4.0 x 0.25 ft`）与 `examples/downlight_meters.ies`（`0.6096 x 1.2192 x 0.0762 m`）：
  ```bash
  node tools/ies.cjs inspect examples/downlight_feet.ies
  node tools/ies.cjs inspect examples/downlight_meters.ies
  node tools/ies.cjs diff --max-rel-diff 1e-12 --max-flux-diff 1e-12 examples/downlight_feet.ies examples/downlight_meters.ies
  ```
- **实测输出**：两者内部 SI 米尺寸均精确归一为 `width=0.6096 m, length=1.2192 m, height=0.0762 m`（几何漂移 **`0.00e+00 m`**），总光通量均为 **`4223.89766 lm`**（`LOR = 88.00%`，`117.33 lm/W`，`CIE = 47 78 95 100 88`），`diff` 退出码 `0`（最大坎德拉绝对差 `< 1e-12`）。

### 场景 3：办公空间照明照度均匀度核算与离线 HTML5 光度报告归档

- **解决谁的问题**：建筑电气工程师在施工图审查前需快速评估多灯具阵列在 `z = 0.75 m` 工作面上的照度分布及均匀度，并生成可离线浏览的配光与等照度报告。
- **可复现命令与输入**：运行纯 MoonBit 演示程序及 CLI 阵列照度/LUT/渲染命令（含 `examples/office_panel.ldt`、`examples/pendant_tilt_include.ies` 与 `examples/floodlight_type_b.ies`）：
  ```bash
  moon run cmd/main --target js
  node tools/ies.cjs illuminance --cols 2 --rows 2 --x-min 0 --x-max 6 --y-min 0 --y-max 6 --z-plane 0.75 --mount-z 2.8 --nx 9 --ny 9 examples/downlight_meters.ies
  node tools/ies.cjs lut --width 36 --height 19 examples/roadway_asymmetric.ies
  node tools/ies.cjs audit --min-efficacy 100 examples/office_panel.ldt
  node tools/ies.cjs audit examples/floodlight_type_b.ies
  node tools/ies.cjs render-svg --mode polar --out pendant_polar.svg examples/pendant_tilt_include.ies
  node tools/ies.cjs render-html --out roadway_report.html examples/roadway_asymmetric.ies
  ```
- **实测输出**：4 盏 2x4 嵌入格栅灯在 `[0.5, 5.5] x [0.5, 5.5] m` 任务区（`MF=0.85`）的实测照度为 $E_{\min} = \mathbf{153.98\text{ lx}}$、$E_{\text{avg}} = \mathbf{265.60\text{ lx}}$、$E_{\max} = \mathbf{368.66\text{ lx}}$、均匀度 $U_0 = \mathbf{0.580}$；`examples/office_panel.ldt` 9/9 审计项全部通过（`3682.25 lm`，`LOR = 87.67%`，`108.30 lm/W`，`B2-U0-G0`）；`examples/floodlight_type_b.ies` 通过 Type B 审计（`8336.32 lm`，`83.36 lm/W`，水平/垂直光束角 `49.8° × 37.3°`、视场角 `91.6° × 66.7°`）；`cmd/render_report` 在 JS/Wasm-GC/Native 三后端输出完全一致的离线 HTML5 规格书（含内嵌极坐标 SVG、2D 等照度热力图 SVG、TM-15 BUG 10 分区表与审计证书）。

---

## 5. 拟实现的核心功能与验证边界

### 5.1 规范内核心范围（In-Spec Core Scope — 已全部实现并验证）

| 模块文件 | 核心公开 API / 能力 | 实测验证结果 |
|---|---|---|
| `types.mbt` | 完整强类型数据模型（`IesVersion`、`PhotometricType`、`UnitsType`、`HorizontalSymmetry`、`TiltData`、`IesDocument`、`LdtSymmetry`、`LdtDocument`、`PhotometryError` 含 `InvalidEncoding`、`PhotometryMetrics`、`BugRating`、`CieFluxCode`、`SphericalLut`、`IlluminanceGridResult`、`IesAuditCertificate`、`PhotometryDiffReport`） | 全部实现 `#derive(Debug, Eq, ToJson)`，零警告 |
| `sha256.mbt` | 纯 MoonBit FIPS 180-4 SHA-256（`sha256_bytes_hex`、`sha256_string_hex`） | 通过 NIST 标准向量白盒测试（`invariants_wbtest.mbt`） |
| `ies_codec.mbt` | 失败闭环 `decode_photometry_bytes`、`parse_ies_bytes`、`parse_ies` 与无损 `serialize_ies`（LM-63-1991/1995/2002/2019、UTF-8/UTF-8 BOM/**UTF-16 LE/BE BOM**、CRLF/LF、`[MORE]` 续行、`TILT=NONE`/`TILT=INCLUDE`、Type C/B/A、Feet/Meters 归一、5 种水平对称、绝对光度 `-1`、精确 1-based 行号诊断） | 完整覆盖 `ies_codec_test.mbt` 与 `boundaries_test.mbt`（UTF-16 LE/BE BOM 零漂移） |
| `ldt_codec.mbt` | 失败闭环 `parse_ldt_bytes`、`parse_ldt`、`serialize_ldt` 及无损双向转换 `ies_to_ldt` / `ldt_to_ies` / `analyze_ldt`（`ISYM=0..4`、多灯组、绝对光度负灯数、`cd/klm`、非均匀 `90°–270°` 自动安全回退 `ISYM=0`） | 双向转换光通量相对误差 **`0.00e+00`**（`< 1e-11`） |
| `photometry.mbt` | 球面双线性插值 `sample_candela`、2D WebGL/WebGPU 球面纹理 `generate_spherical_lut`、精确分段线性解析积分 `zonal_flux_ies`、完整分析 `analyze_ies`（总/上下射通量、LOR/DLOR/ULOR/DFF/UFF、光效、Type C/B/A 光束角/视场角、SC、CIE `N1..N5`、TM-15 BUG 含 8 八分体 ±10% 对称规则、18 个 10° 环带） | 8 算例（含 Type B 泛光灯 `6.55e-16`）相对 Python+SciPy `scipy.integrate.quad` 最大误差 **`1.94e-15`**；各向同性解析误差 **`1.81e-16`**；朗伯体 CIE `44 75 94 100 100` & SC `1.287` |
| `illuminance.mbt` | 标准半间距房间阵列布灯 `generate_rectangular_layout`、多灯具点照度 `compute_point_illuminance` 与 2D 水平工作面网格 `compute_illuminance_grid`（支持旋转角与维护系数） | 相对独立 Python 求解器最大绝对误差 **`1.07e-14 lx`** |
| `audit.mbt` | 独立守恒审计 `audit_ies`（支持 `tilt_deg` 参数与正倍率校验） / `audit_ldt`（含零通量拒绝、半球/环带/BUG 三重守恒、C0/C360 闭合、LOR 物理界限、LDT 头一致校验、光效门禁）与快照回归 `diff_photometry` | 全部负面用例准确拒绝，不吞没任何子错误 |
| `viz.mbt` | 零依赖纯 MoonBit `render_polar_svg`（C0–C180 & C90–C270 极坐标曲线）、`render_isolux_svg`（2D 等照度热力图）、`render_report_html`（离线 HTML5 规格书） | 三后端输出字节级一致（`public_consumer` HTML `29462B` 三端完全相同） |
| `fixtures.mbt` + `cmd/*` + `examples/public_consumer` | 8 个原创算例（含 Type B 泛光灯）、`cmd/main`、`cmd/audit_suite`、`cmd/render_polar`、`cmd/render_report` 及独立外部消费端 | `moon test` 三后端 **47/47 PASS**（41 单元测试 + 6 `README.mbt.md` 文档测试）；`tools/ci-public-consumer.py` 三后端完全一致 |
| `js/` + `tools/ies.cjs` + CI 工具 | 零 `.unwrap()` CJS 导出、`tools/ies.cjs` 9 大子命令（含 `lut` 与 `--cols`/`--rows` 阵列、支持 `--stdin`、`-`、`--out --exclusive` 原子写、严格 UTF-8 与 UTF-16 LE/BE BOM、退出码 `0/2/3`）、`tools/bench_perf.py`、`tools/ci-consumers.py`、`tools/ci-package.py`、`verification/verify_oracle.py` | **33/33** CLI 契约测试通过；**10/10** 恶意篡改压缩包变异体（含 `verification/` 泄漏拦截）全部拒绝；Release 端到端 5 次中位耗时（`cmd/audit_suite` 8 算例）：`js 118.70 ms` / `wasm-gc 55.94 ms` / `native 19.20 ms` |

### 5.2 规范外非目标边界（Out-of-Spec Non-Goals）

以下功能明确属于 **ANSI/IESNA LM-63 / EULUMDAT 核心光度规范之外的外部应用层或扩展领域**，不在本核心库范围内，以避免与 §2–§3 声明产生任何矛盾：

- **室内外三维互反射全局光照（Radiosity / Monte Carlo 光线追迹）**：本库提供精确直射水平工作面照度引擎（inverse-square cosine law）；复杂三维建筑网格遮挡、墙面漫反射辐射度求解属于下游三维照明渲染/仿真应用层。
- **外部文件系统依赖的 `TILT=<filename>` 关联文件加载**：为保证核心库在纯计算、Wasm-GC 浏览器沙箱中零文件 I/O 依赖，解析器遇到 `TILT=<filename>` 外部路径时严格以 `UnsupportedExternalTilt(line, path)` 失败闭环拒绝（内嵌规范 `TILT=INCLUDE` 与 `TILT=NONE` 已完整支持）。
- **光谱色度扩展（IES TM-30 / LM-63 外部 XML 光谱附录）与私有商业二进制格式（如 DIALux `.uld`/`.dlx`、AGI32 项目文件）**：属于独立于 LM-63 / EULUMDAT 空间分布光度表的外部专有或光谱标准。
- **桌面 GUI 交互式灯具编辑器**：本项目定位为可嵌入多端（JS / Wasm-GC / Native）的基础编解码与科学计算库，可视化交付为离线标准 SVG 与 HTML5 报告。

---

## 6. 项目原创性说明

- 本项目全部 MoonBit 源码（`types.mbt`、`sha256.mbt`、`ies_codec.mbt`、`ldt_codec.mbt`、`photometry.mbt`、`illuminance.mbt`、`audit.mbt`、`viz.mbt`、`fixtures.mbt`、`js/api.mbt`、`cmd/*`、`examples/public_consumer/main.mbt` 及全部测试文件）均为 **100% 独立净室原创（Clean-Room Implementation）**，未抄袭、未搬运任何开源或闭源 C/C++/Python/Rust 光度库源码。
- 核心解析器、纯 MoonBit UTF-8/UTF-16 字节解码器、对称展开、分段线性解析立体角积分算法、CIE/BUG 分级引擎、3D 球面 LUT、多灯具矩形布灯与照度网格、独立审计证书及 SVG/HTML 渲染器完全由原生 MoonBit 1.0 实现并拥有核心计算权；Node.js 包装层 `tools/ies.cjs` 仅负责命令行参数解析、严格 UTF-8 / UTF-16 LE/BE 文件与标准输入输出、原子落盘与退出码映射。

---

## 7. 依赖与参考项目说明

1. **运行时依赖**：**零第三方依赖**，仅依赖 MoonBit 官方标准库 `moonbitlang/core`（`moonbitlang/core/math`、`moonbitlang/core/string`）。
2. **规范与测试数据三级溯源（详见 `SOURCES.md` 与 `NOTICE`）**：
   - **第一级（原创作品）**：全部 MoonBit 源码与 8 份测试算例（`examples/isotropic_reference.ies`、`examples/lambertian_downlight.ies`、`examples/roadway_asymmetric.ies`、`examples/pendant_tilt_include.ies`、`examples/downlight_feet.ies`、`examples/downlight_meters.ies`、`examples/floodlight_type_b.ies`、`examples/office_panel.ldt`）均由解析公式或工程模型原创生成，未拷贝任何厂商私有光度文件。
   - **第二级（公有领域规范）**：`sha256.mbt` 依据美国联邦标准 NIST FIPS PUB 180-4（17 U.S.C. § 105 公有领域）实现。
   - **第三级（技术标准事实互操作重编码）**：ANSI/IESNA LM-63-1991/1995/2002/2019、EULUMDAT（Stockmar 1990 / Ashdown 1998）、IES TM-15-11/20 BUG 阈值表及 CIE Publication 40 光通量编码公式均为公开技术标准中的非版权事实与数学定义，由本项目独立净室实现。
3. **离线对照工具声明**：独立数值对照脚本 `verification/verify_oracle.py` 仅在本地开发与 `.github/workflows/ci.yml` 离线验证阶段调用外部 Python 3、NumPy（BSD-3-Clause）与 SciPy（BSD-3-Clause，`scipy.integrate.quad`），已通过 `.moonignore` 从实发 Mooncakes 压缩包中彻底排除并由 `tools/verify-package.py` 强制门禁校验，**未链接、未拷贝、未随 MoonBit 发布包分发**。
4. **许可证完整性**：本项目采用 **Apache-2.0** 许可证，`LICENSE` 文件通过官方 OSI 原文脚本逐字节安装（11,358 字节，LF 换行，`.gitattributes` 锁定 `LICENSE text eol=lf`），精确 SHA-256 为 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`，并由 `tools/verify-package.py` 与 `verification/verify_oracle.py` 在每次 CI 中强制校验。

---

## 8. GitHub 仓库、Mooncakes 包与提交记录

- **GitHub 仓库**：`https://github.com/Romola-lang/moonbit-ies`
- **Mooncakes.io 实发包（已上线 HTTP 200）**：`https://mooncakes.io/docs/Romola-lang/ies`（最新确切版本 `Romola-lang/ies@0.2.2`，支持 `moon add Romola-lang/ies@0.2.2`，校验和 `8aff4157499e87a1cdba24e0d8db1cb8ba2e10db2237c5786723f55d33602247`，`yanked: false`，已通过 `.moonignore` 排除 `verification/` 并由 `hackathon_preflight.py --stage pre-acceptance --check-live` 实时验收核验）。
- **GitHub Actions CI 绿灯记录**：`https://github.com/Romola-lang/moonbit-ies/actions/runs/52773310332`（Run `52773310332`，Ubuntu 24.04 + 强制 `moonc >= 1.0.0-rc3`，含三后端 debug + `--release` 全部 19 个步骤全绿通过；前期版本亦连续 6 次全绿通过 Run `52289125330` / `52289593523` / `52330745617` / `52331271778` / `52667953657` / `52668372916`）。
- **提交记录与 CI 覆盖**：仓库按工程阶段拆分为 **19 次清晰可追溯的阶段性提交**（脚手架与 OSI 许可 → 核心类型/SHA-256/LM-63 编解码 → 球面积分与 EULUMDAT 双向互转 → 照度/审计/SVG+HTML 引擎 → 完整测试集 → 示例与外部消费端 → Node CJS 与 CLI → CI/打包/SciPy 对照脚本 → README 与 VALIDATION → PROPOSAL 申报文档 → `moonc v1.0.0-rc3` 兼容升级与三后端 Release 性能基准 → 正式命名空间 `Romola-lang/ies` 与仓库地址绑定 → 回填 `0.1.0` 实发证据 → `v0.2.0` 规范完整度深度强化 → 回填 `0.2.0` 实发证据 → `v0.2.1` 开源许可与分发权利合规加固 → 回填 `0.2.1` 实发证据 → `v0.2.2` 强制 `moonc >= 1.0.0-rc3`、三后端 `--release` 测试与全仓零 `unwrap()`/`_ => ()` 洁净度升级 → 回填 `0.2.2` 实发证据与绿灯 CI Run ID）；`.github/workflows/ci.yml` 全量覆盖 `moonc >= 1.0.0-rc3` 版本门禁、`moon fmt --check`、`.mbti` 冻结比对、`moon check --target all --deny-warn`、三后端 47 项 debug 与 `--release` 测试、三后端 Release 构建与性能基准（`tools/bench_perf.py`）、10 变异体打包门禁（含 `verification/` 排除校验）、33 项 CLI 契约测试、三后端独立消费端验证以及独立 Python+SciPy 数值对照验证。
