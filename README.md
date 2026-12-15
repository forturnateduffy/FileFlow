# FileFlow 智能文件管家

> 参赛题目：题目 5 —— 基于 OpenHarmony 的智能文件管理器（元服务）开发  
> 作品名称：FileFlow 智能文件管家  
> 目标平台：OpenHarmony 5.0.0 Release（API 12，SDK 5.0.0.71）  
> 技术栈：ArkTS、ArkUI、Stage 模型、Hvigor 3.0.2、OpenHarmony Form 服务卡片  
> 构建日期：2026-12-15
>
> **交付状态更新（2026-12-15 23:07，Asia/Shanghai）：真机安装被拒。** 已检测到一台
> HUAWEI MatePad Air（OpenHarmony 7.0.0.130，API 26），使用设备真实调试 UDID 重新签名并
> 通过本地验签后，安装返回 `code:9568257 error: fail to verify pkcs7 file`，应用未安装，
> 因此仍**没有真机运行验证、运行截图或演示视频**。完整证据见
> [真机安装与验证记录](docs/真机安装与验证记录.md)，赛题要求对照见
> [官方赛题要求对照与限制说明](docs/官方赛题要求对照与限制说明.md)。

FileFlow 是一个界面简洁、蓝白主题、本地优先的 OpenHarmony 文件管理应用。它提供真实文件系统上的浏览、新建、重命名、复制、移动、删除、分享、导入、搜索、分类、存储分析、收藏、最近访问和文件整理建议，并附带一个可编译的“最近文件”服务卡片。

---

## 1. 当前真实完成情况

本项目的原则是：**所有已声明的结果都来自实际执行；没有验证的内容明确标注。**

| 验证项 | 状态 | 实际依据 / 说明 |
|---|---|---|
| ArkTS/ArkUI 工程编译 | **已实测成功** | `hvigorw assembleHap` 构建成功，生成 HAP；完整日志见 [构建与签名实测记录](docs/构建与签名实测记录.md) |
| HAP 打包 | **已实测成功** | 已生成 [未签名 HAP](artifacts/FileFlow-1.0.0-unsigned.hap) 与 [SDK 测试签名 HAP](artifacts/FileFlow-1.0.0-signed-test.hap) |
| HAP 签名与验签 | **已实测成功** | 使用 SDK 自带 OpenHarmony 测试密钥签名，`hap-sign-tool verify-app` 返回 `verify-app success` |
| 核心逻辑测试 | **20 / 20 通过** | Node.js 测试直接执行应用的核心 TypeScript 引擎（同一份源码，经 `FileSystemAdapter` 适配）；结果见 [功能测试报告](docs/功能测试报告.md)、[原始输出](docs/test-output.txt) |
| 服务卡片编译 | **已实测成功** | `RecentFilesFormAbility` 为 `form` 类型扩展，HAP 内已包含 `ets/widgets.abc`，详见测试报告 |
| 真机安装 | **安装失败** | 2026-12-15 23:07 使用真实设备 UDID 重签并 `verify-app success`，安装返回 `9568257 fail to verify pkcs7 file`；应用未安装，未执行启动 |
| 真机运行、系统文件选择器、分享、服务卡片渲染 | **未验证** | 因安装被拒无法运行；这些能力依赖真实系统服务，不能把“已编译”表述为“已实机验证” |
| HarmonyOS 商用签名 / 上架 | **未执行** | 无 Huawei 账号、DevEco Studio 和商用 SDK；不适用于 HarmonyOS 商用设备的安装分发 |
| 跨设备分布式文件管理 | **未实现** | 没有设备与验证条件，不把它描述为已完成能力 |
| 演示视频 | **未录制** | 应用尚未在真机上运行，无法录制真机演示；讲解稿与脚本已准备 |

> 关于“元服务”：本作品在 OpenHarmony 开源 SDK 工具链中交付的是 **Stage 模型应用 HAP + 服务卡片（FormExtensionAbility）**。这不等同于在 HarmonyOS 商用 SDK / AppGallery Connect 上架并通过审核的原子化服务。若赛事要求提交 HarmonyOS 原子化服务，还需在 DevEco Studio + HarmonyOS SDK 中迁移并完成 AGC 签名上架流程。本项目没有把未完成的分布式或商用元服务能力说成已完成。

---

## 2. 功能总览

### 2.1 首页
- 蓝色渐变概览卡片：应用空间已用容量、文件数、文件夹数、收藏数。
- 应用专属空间统计、类型分段条、最近访问。
- 文件分类入口（图片/视频/音频/文档/压缩包/其他）。
- 快捷操作：文件浏览、智能搜索、存储分析、智能助手。
- 设备数据分区容量以独立卡片展示，并明确标注“系统接口 · 非本应用配额”。

### 2.2 文件浏览与操作
- 真实文件系统：通过 `@ohos.file.fs` 管理应用沙箱内的 `我的文件`。
- 层级浏览、路径面包屑、根位置切换、返回上级、空目录状态。
- 列表 / 网格展示，文件类型图标，名称、大小、修改时间。
- 排序：名称 A→Z、名称 Z→A、大小降序、修改时间最新优先。
- 类型筛选（文件夹始终保留，保证导航可用）。
- 新建文件、新建文件夹、重命名、删除（二次确认）。
- 复制 / 移动：先放入“剪贴板”，进入目标文件夹后粘贴；重名自动编号为 `名称 (1).扩展名`，不覆盖原文件。
- 分享：以 `ohos.want.action.sendData` + 文件 URI + 只读 URI 授权发起；目标应用由系统选择。
- 导入：通过系统 `DocumentViewPicker` 选择最多 5 个文件，流式复制到当前文件夹（64 KB 分块）。
- 外部文件夹：通过系统选择器授权文件夹，使用 `fileShare.persistPermission / activatePermission` 持久化，重启后尝试恢复；只在设备支持文件夹选择能力时启用。
- 多入口预览：点击文件或搜索结果进入预览页，支持文本预览、图片预览、元数据与收藏/分享/删除。

### 2.3 搜索与分类
- 按文件名关键词实时搜索（180 ms 防抖），不区分大小写。
- 分类筛选：图片、视频、音频、文档、压缩包、其他。
- 搜索范围：应用空间 + 所有已授权目录；不可访问的位置会在结果中提示。
- 目录结果可直接跳转到文件页对应位置。
- 扫描上限保护：结果最多显示 200 个；扫描最多 10,000 项，避免卡死界面。

### 2.4 智能存储分析
- 明确统计范围：**仅应用专属空间**（`filesDir` + `cacheDir`），不代表整机。
- 类型占用分段条、类型明细、文件数/目录数。
- 大文件识别（≥ 5 MB）与 30 天未修改文件统计。
- 清理建议：应用缓存、临时/备份文件；**每次清理前都要求人工确认**。
- 清理完成后更新统计和访问记录。

### 2.5 智能文件助手
- 最近访问（最多 30 条，可清空）。
- 收藏文件（最多 100 条，可取消收藏）。
- 常用文件夹（最多 8 个，按最近访问排序）。
- 基于本地规则的轻量建议：
  - 最近常访问的类型；
  - 大文件；
  - 超过 30 天未修改的文件；
  - 根目录未分类文件；
  - 收藏提示 / 首次使用引导。
- “一键整理”：按六类创建分类文件夹并移动文件；可对应用空间根目录或文件页当前文件夹执行；子文件夹和重名文件均安全处理。

### 2.6 服务卡片
- 提供 `RecentFilesFormAbility`（`type: form`）与 ArkTS 卡片 `RecentFilesCard`。
- 卡片显示最近 3 个文件名及记录数，点击打开 FileFlow。
- 数据来自本机偏好存储；由系统卡片更新周期触发刷新。
- 已编译进入 HAP，但应用未安装成功，未在真实桌面验证。

### 2.7 响应式布局
- `deviceTypes` 为 `default`（OpenHarmony 手机形态）和 `tablet`，兼顾宽屏。
- 窗口宽度小于 720 vp：底部导航，单列/三列网格。
- 窗口宽度达到 720 vp：左侧导航栏，内容区域加宽，网格列数自动增加。
- 文本、路径、空状态、错误状态和按钮均以窄屏可读性为先。

---

## 3. 快速开始

### 3.1 环境要求
本项目已在以下环境中实际构建：

- Windows 10.0.26300（x64）
- OpenHarmony SDK **5.0.0.71 Release，API 12**（目录 `12/`）
- Hvigor **3.0.2**、`@ohos/hvigor-ohos-plugin` **3.0.2**
- Node.js **18.19.0** 用于构建（见下方说明）
- Node.js **18.20.8** 用于核心逻辑测试
- OpenJDK **17.0.20.1**
- DevEco Studio 未安装；设备/模拟器未连接

> **为什么构建使用 Node.js 18.19.0？**  
> Hvigor 3.0.2 的旧版 wrapper 在 Windows 上用 `spawnSync` 直接启动 `pnpm.cmd`。Node.js 18.20.x 起对 `.cmd` 启动进行了安全限制，会出现 `EINVAL`。Node.js 18.19.0 可以稳定运行该 wrapper。这个限制只影响旧版 Hvigor 构建工具，不影响应用运行目标版本。

详细的环境准备、SDK 目录处理和离线/受限网络排障见 [环境配置与部署说明](docs/环境配置与部署说明.md)。

### 3.2 构建

```powershell
Set-Location E:\HarmonyCompetition\FileFlow
.\scripts\build-hap.ps1 -Clean
```

脚本默认按以下顺序定位 Node 18.19 和 OpenHarmony SDK：

- Node：`E:\HarmonyCompetition\Tools\node18-19\node-v18.19.0-win-x64`
- SDK：`E:\HarmonyCompetition\Tools\openharmony-sdk`（其中包含 `12/`）

也可以显式传参：

```powershell
.\scripts\build-hap.ps1 -NodeHome "D:\tools\node-v18.19.0-win-x64" `
  -SdkBaseHome "D:\OpenHarmony\sdk" -Clean
```

构建输出：`entry/build/default/outputs/default/entry-default-unsigned.hap`，脚本会自动复制到
[artifacts/FileFlow-1.0.0-unsigned.hap](artifacts/FileFlow-1.0.0-unsigned.hap)。

### 3.3 核心逻辑测试

```powershell
Set-Location E:\HarmonyCompetition\FileFlow\tests
npm install
npm test
```

测试使用 Node.js 18.20.8 运行（也可以在更高 Node 版本运行）。测试编译并执行与 App **相同**的
`entry/src/main/ets/core/*.ts` 源码，通过 `NodeFsAdapter` 替换为 Node.js 文件系统。

### 3.4 SDK 测试签名

```powershell
Set-Location E:\HarmonyCompetition\FileFlow
$env:OPENHARMONY_TEST_KEYSTORE_PASSWORD = '<OpenHarmony SDK 公开测试密钥库口令>'
.\scripts\sign-hap.ps1
```

脚本使用 OpenHarmony SDK 自带的**公开测试密钥**（`OpenHarmony.p12`）签名，并执行 `verify-app`；密钥库口令只从参数或环境变量读取，不在仓库中保存。默认生成的 debug profile 使用占位 UDID
`0000000000000000000000000000000000000000000000000000000000000000`，仅用于证明签名流程和验签成功，**不能直接安装到普通正式设备**。如果要在自己的 OpenHarmony 设备上调试，请使用设备的真实 UDID 重新运行脚本：

```powershell
.\scripts\sign-hap.ps1 -DeviceUdid "<你的设备 64 位 UDID>"
```

或者把工程导入 DevEco Studio，使用 DevEco 自动签名 / 你的开发者证书重新构建。

> **2026-12-15 23:07 实测：** 已用 HUAWEI MatePad Air 的真实 UDID 重签且本地验签成功，但安装返回
> `code:9568257 error: fail to verify pkcs7 file`，未安装成功。重签包和真实 UDID 均不进入提交包，
> 记录见 [真机安装与验证记录](docs/真机安装与验证记录.md)。

---

## 4. 架构概览

```text
┌─────────────────────────────────────────────────────────────┐
│ ArkUI 页面与组件层                                           │
│ Index / Preview / HomeView / FilesView / SearchView /       │
│ AnalysisView / AssistantView / FileItems / Dialogs          │
├─────────────────────────────────────────────────────────────┤
│ 应用服务层                                                   │
│ FileManagerService · ExternalAccessService · ShareService    │
│ SearchService · StorageService · AssistantService            │
├─────────────────────────────────────────────────────────────┤
│ 平台无关核心引擎（可被 Node.js 直接测试）                    │
│ FileFlowEngine · PathTools · AssistantEngine · CoreTypes     │
│ 接口 FileSystemAdapter                                       │
├─────────────────────────────────────────────────────────────┤
│ 文件元数据 / 持久化 / 系统适配层                             │
│ OhosFsAdapter · PreferencesService · AppServices             │
│ FormExtensionAbility (RecentFilesFormAbility)                │
├─────────────────────────────────────────────────────────────┤
│ OpenHarmony 系统能力                                         │
│ @ohos.file.fs · @ohos.file.picker · @ohos.fileshare          │
│ @ohos.data.preferences · @ohos.window · @ohos.file.statvfs   │
│ @ohos.file.fileuri · @ohos.app.form.*                        │
└─────────────────────────────────────────────────────────────┘
```

设计细节、操作语义、错误映射、统计公式和建议规则见 [项目设计与实现说明](docs/项目设计与实现说明.md)。

### 4.1 目录结构

```text
FileFlow/
├─ AppScope/                              应用级配置与图标
├─ entry/
│  ├─ src/main/
│  │  ├─ ets/
│  │  │  ├─ pages/                        首页入口与预览页
│  │  │  ├─ views/                        五个主功能视图
│  │  │  ├─ components/                   文件行/网格、空状态、分类条、输入弹窗
│  │  │  ├─ core/                         平台无关引擎（可测试）
│  │  │  ├─ services/                     文件、搜索、存储、助手、持久化、分享、外部授权
│  │  │  ├─ formability/                  服务卡片 ExtensionAbility
│  │  │  ├─ widget/                       服务卡片 ArkTS UI
│  │  │  ├─ entryability/                 EntryAbility
│  │  │  └─ common/                       颜色、AppStorage Key、UI 辅助函数
│  │  └─ resources/                       图标、字符串、演示文件、form_config
│  ├─ build-profile.json5
│  └─ hvigorfile.ts
├─ artifacts/                             实际构建 / 签名的 HAP（不含私钥）
├─ docs/                                  设计、手册、测试、答辩材料
├─ scripts/                               资源生成、构建、签名脚本
├─ tests/                                 20 项核心逻辑测试
├─ README.md
├─ build-profile.json5
├─ oh-package.json5
└─ hvigorw / hvigorw.bat / hvigor/
```

---

## 5. 文件访问范围与隐私边界

1. **应用空间**：应用沙箱内的 `filesDir/我的文件`。首次启动自动创建真实示例文件（文本、Markdown、JSON、PNG、WAV、PDF、ZIP）和空文件夹；不覆盖任何用户文件。
2. **缓存空间**：`cacheDir` 仅用于存储分析与清理建议，不展示为“我的文件”的内容。
3. **外部目录**：只能通过系统 `DocumentViewPicker` 由用户主动选择。权限持久化使用官方 `fileShare.persistPermission` / `activatePermission`，并在每次启动尝试激活；没有绕过沙箱或系统授权。
4. **导入文件**：系统选择器返回的 URI 只用于把文件复制到当前允许的目录，复制完成后不在应用内保留外部路径引用。
5. **分享**：只授予接收方**只读** URI 权限（`FLAG_AUTH_READ_URI_PERMISSION`）。
6. **网络/云**：Manifest 不申请网络权限；没有网络请求、账号、遥测或上传。所有“智能”规则均在本地计算。
7. **存储统计范围**：`StorageService.analyzeAppSpace()` 仅扫描 `filesDir` + `cacheDir`；`statvfs` 获取的设备数据分区信息单独展示，不与应用空间相混淆，也不宣称是整机全部存储。

---

## 6. 交付物索引

| 交付物 | 位置 |
|---|---|
| 完整工程源码 | 本仓库（`E:\HarmonyCompetition\FileFlow`） |
| 未签名 HAP | [artifacts/FileFlow-1.0.0-unsigned.hap](artifacts/FileFlow-1.0.0-unsigned.hap) |
| SDK 测试签名 HAP（已验签） | [artifacts/FileFlow-1.0.0-signed-test.hap](artifacts/FileFlow-1.0.0-signed-test.hap) |
| 项目说明 | [README.md](README.md) |
| 设计与实现说明 | [docs/项目设计与实现说明.md](docs/项目设计与实现说明.md) |
| 用户使用手册 | [docs/用户使用手册.md](docs/用户使用手册.md) |
| 环境配置与部署说明 | [docs/环境配置与部署说明.md](docs/环境配置与部署说明.md) |
| 功能测试报告 | [docs/功能测试报告.md](docs/功能测试报告.md) |
| 作品创新点说明 | [docs/作品创新点说明.md](docs/作品创新点说明.md) |
| 作品介绍 | [docs/作品介绍.md](docs/作品介绍.md) |
| 官方赛题要求对照与限制说明 | [docs/官方赛题要求对照与限制说明.md](docs/官方赛题要求对照与限制说明.md) |
| 真机安装与验证记录 | [docs/真机安装与验证记录.md](docs/真机安装与验证记录.md) |
| 演示视频讲解稿及录制步骤 | [docs/演示视频讲解稿及录制步骤.md](docs/演示视频讲解稿及录制步骤.md) |
| AI 辅助开发说明 | [docs/AI辅助开发说明.md](docs/AI辅助开发说明.md) |
| 第三方依赖与参考资料 | [docs/第三方依赖与参考资料说明.md](docs/第三方依赖与参考资料说明.md) |
| 构建与签名实测记录 | [docs/构建与签名实测记录.md](docs/构建与签名实测记录.md) |
| 提交材料清单 | [docs/提交材料清单.md](docs/提交材料清单.md) |
| 最终提交压缩包 | [FileFlow-1.0.0-submission.zip](FileFlow-1.0.0-submission.zip) |

### 已生成 HAP 的 SHA-256（构建日期 2026-12-15）

| 产物 | 大小 | SHA-256 |
|---|---:|---|
| `artifacts/FileFlow-1.0.0-unsigned.hap` | 1,111,255 字节 | `5115b6bbcbfef2f2fe3370cac5b3c8ae054439080725b3bfed5607a9fb5bad79` |
| `artifacts/FileFlow-1.0.0-signed-test.hap` | 1,151,793 字节 | `387a06715b20128817da59e59317de397d31c98ad0c4d4c69ed609949024d415` |

HAP 清单核对（实际解包）：`bundleName=com.fileflow.smartmanager`、`versionName=1.0.0`、`minAPIVersion/targetAPIVersion=12`、`deviceTypes=default,tablet`、`requestPermissions=ohos.permission.FILE_ACCESS_PERSIST`、`abilities=EntryAbility`、`extensionAbilities=RecentFilesFormAbility:form`、`ets=modules.abc,widgets.abc`。

---

## 7. 测试与质量摘要

- **核心逻辑测试**：20 / 20 通过。覆盖文件创建与读取、文本预览读取、重命名、递归复制、二进制内容保持、移动、删除、批量删除、搜索与分类、空目录、重名冲突、无效路径、权限不足错误映射（EACCES 注入）、存储统计、清理扫描、智能整理、排序、助手建议、导入名称清洗。
- **测试边界**：Node.js 测试执行的是与 App 相同的平台无关核心源码，但用 Node.js 文件系统替代了 `@ohos.file.fs`；因此它证明的是**操作规则和算法**，不等同于系统 API 运行验证。系统选择器、权限持久化、服务卡片、分享、偏好存储与真实设备的文件系统行为仍需真机/模拟器测试。
- **静态编译**：ArkTS 编译成功；有 3 条 `ohos.permission.FILE_ACCESS_PERSIST` 的编译期提示（Manifest 实际已声明该权限，见测试报告）和 1 条未配置 signingConfig 的提示（因为签名由后置脚本完成）。
- **HAP 验签**：`hap-sign-tool verify-app` 实际返回 `verify-app success`。
- **设备验证**：2026-12-15 23:07 检测到 HUAWEI MatePad Air（API 26）；使用真实 UDID 重签成功，但安装被拒（`fail to verify pkcs7 file`），应用未安装，因此没有实机运行、安装截图或真机性能数据；本仓库没有伪造任何运行截图或真机测试记录。20 项核心测试在本轮复查中再次执行并通过（2026-12-15）。

详细用例对照、失败边界和真机复测清单见 [功能测试报告](docs/功能测试报告.md)。

---

## 8. 已知限制与后续工作

### 8.1 未验证 / 未完成
- 真机已连接但**安装被拒**：真实 UDID 重签后报 `9568257 fail to verify pkcs7 file`，应用未安装；**UI 首次运行、系统文件选择器、URI 权限持久化、分享、服务卡片、启动性能均未经真机验证**。详见 [真机安装与验证记录](docs/真机安装与验证记录.md)。
- **演示视频缺失**：没有可运行的真机画面，未录制演示视频；讲解稿保留但不得冒充实机录屏。
- **官方环境要求未完全满足**：赛题要求使用 OpenHarmony 推荐 IDE（如 DevEco Studio）和 SDK；本项目仅使用 OpenHarmony SDK/Hvigor 命令行构建，当前 DevEco Studio 安装目录缺失，未能执行 DevEco 自动签名。
- **交付形态**：当前是普通 Stage 应用 HAP + Form 服务卡片，`installationFree=false`，不是真正的原子化元服务；详见 [官方赛题要求对照与限制说明](docs/官方赛题要求对照与限制说明.md)。
- 外部文件夹持久授权依赖系统能力和 `ohos.permission.FILE_ACCESS_PERSIST`；手机上文件夹选择能力可能不可用，此时应使用“导入外部文件”，界面会给出提示。
- 服务卡片只读取偏好存储，并按系统更新周期刷新；未实现“App 内写操作后主动 push 刷新所有卡片”，也未在桌面验证尺寸/重绘。
- HAP 使用公开测试密钥签名，仅做验签证明；不满足 HarmonyOS 商用签名，也不能保证可安装到任何正式设备。
- 未实现：回收站/撤销、批量选择与批量复制移动、压缩/解压、音视频/PDF 应用内播放、文件拖拽、跨设备/分布式、搜索全文内容、HarmonyOS 原子化服务上架。
- 未实现统一异步任务队列：极端大文件导入/复制在主线程同步分块，可能短暂阻塞 UI；扫描已有 10,000 项与 200 条搜索结果上限保护。
- “智能”是基于本地规则的轻量建议，不是云端大模型；`AssistantEngine` 明确不调用网络，也不冒充 AI 大模型能力。

### 8.2 真机复测建议（优先级从高到低）
1. 在 OpenHarmony 5.0（API 12）设备/模拟器上安装并启动，确认首页、示例文件、首次权限。
2. 测试 `default`（手机）与 `tablet` 布局切换、窗口尺寸变化。
3. 测试新建/重命名/复制/移动/删除/重名冲突/空目录/无效路径。
4. 测试系统文件选择器导入和外部文件夹授权；重启后验证 `activatePermission` 是否恢复。
5. 测试分享到已安装应用、服务卡片添加与刷新。
6. 用 `hdc shell` 抓取崩溃日志，复测体验后再录制演示视频。

---

## 9. 许可、参考资料与 AI 使用

- 应用代码和本地生成的图标/演示文件为本项目原创；没有在 App 中引入第三方库或第三方素材。
- 构建脚手架中的 `hvigorw`、`hvigorw.bat`、`hvigor/hvigor-wrapper.js` 来自 OpenHarmony 官方示例工程，遵循 Apache License 2.0（详见 [第三方依赖与参考资料说明](docs/第三方依赖与参考资料说明.md)）。
- 开发过程使用了 AI 编码代理完成工程搭建、代码、测试与文档；使用方式、验证手段和限制见 [AI 辅助开发说明](docs/AI辅助开发说明.md)。
- 版本记录：仓库已初始化 Git；开发过程按“脚手架与工具链 → 核心引擎与测试 → 应用服务与 UI → 测试/签名修复 → 文档与提交”提交。

---

## 10. 一句话总结

FileFlow 是一套**真正编译成 HAP、核心逻辑有 20 项自动测试通过、签名可验、按授权边界访问文件、隐私优先**的 OpenHarmony 文件管家；由于真机安装被 PKCS#7 校验拒绝，当前版本尚不能宣称已完成真机运行、演示视频或原子化元服务交付。
