# 酷览 CoolLens

<p align="center"><img src="C001APK/Resources/Assets.xcassets/AppIcon.appiconset/icon.png" alt="酷览 CoolLens 图标" width="128" /></p>

酷览是基于 [AsrielXuwu/swift-c001apk](https://github.com/AsrielXuwu/swift-c001apk) 的独立个人维护分支，采用原创图标、独立应用标识 `com.godmiracle.coollens` 与本地阅读性能优化。保留原作者、上游贡献及 [AGPL-3.0 许可](LICENSE)。

**发行状态：** 酷览目前尚未发布正式安装包。下方是原版 S001 的原始项目说明；其中截图、社区、原版应用源与下载地址均属于上游，不是酷览的发行信息。新包名不会自动继承原版应用数据。

## 独立开发版本

当前源码版本 **0.1.4 (10)**，包含阅读详情导航手势统一、话题首次空列表修复、数码标签识别、护眼绿／羊皮纸／雾灰阅读背景及首次讨论排序修复、话题与数码纯讨论开关、默认阅读排序设置及此前性能优化，不是上游 S001 的版本号或已正式发布的安装包。实际安装包请在「我的 → 关于酷览」或「设置 → 存储与更新」核对版本与构建号。

- 版本唯一来源为 `project.yml` 中的 `MARKETING_VERSION` 与 `CURRENT_PROJECT_VERSION`。
- 每次交付新二进制递增构建号；修复/小功能递增 PATCH，明确功能里程碑递增 MINOR，正式 1.0 另行确认。旧生成工程应与当前版本设置保持一致。
- 检查更新仅查询酷览自己的 GitHub Release；未发布时不会以原版 S001 的较大版本号提示覆盖安装。离线验收包具有独立标识与版本，不与日用包混淆。

## 0.1.4 (10) 更新记录（2026-12-29）

- **阅读详情手势统一**：帖子、话题、数码与应用详情均使用系统 NavigationStack 转场；下拉保留刷新，不再根据入口或纯讨论偏好切换 Zoom。
- 话题/数码只有一个实际栏目时不创建横向分页与分类滚轮；多个栏目仍可分页。话题/数码的实际纵向列表绑定系统 UIRefreshControl；数码下拉同时刷新当前列表，不再只更新设备头部或跳回默认栏目。单栏目中部返回使用有限的横向手势兜底，优先系统返回。图片预览仍保留原来的下拉关闭逻辑。
- 15 Pro 独立离线六种页面下拉均实际刷新；多栏目话题/数码和纯数码完整用例通过，单话题/纯话题和应用详情中间右滑仍待人工复验。[实现与验证](docs/阅读详情导航手势.md)。

## 0.1.3 (9) 更新记录（2026-12-28）

- **首次进入话题暂无动态**：不依赖纯讨论开关，首次读取实际排序菜单；成功但空列表时，优先执行一次真实菜单选择，或在已有讨论排序内进行一次有界回退。修正显示选中排序却尚未执行实际菜单的情况，并保留已有非空内容，不用空结果覆盖。
- **数码标签识别**：先保留可以正常读取的话题内容，确实空且新收到的元数据有明确数码绑定时，才替换当前话题为对应数码页；一次返回直接回原帖子。没有绑定不猜测型号。
- **纯讨论兼容**：未提供独立讨论栏时使用实际默认栏目；如果空或失败，可仅在当前页查看其他真实栏目，不改变全局开关、默认排序或其他页面。
- 15 Pro 独立离线 5 项真实标签点击 UI 验收通过，两种关闭纯讨论时的首次空列表恢复均无需手动排序；不增加依赖，不修改数据接口及账号逻辑。[实现与回归测试](docs/话题首次读取与数码标签.md)。

## 0.1.2 (8) 更新记录（2026-12-28）

- **阅读背景**：「我的 → 设置 → 外观与导航 → 阅读背景」提供跟随系统、始终浅色、始终深色、护眼绿、羊皮纸、雾灰六种模式，可即时预览并本机记忆。
- 自定义背景为固定浅色阅读配色，页面、帖子卡片、评论与引用使用分层语义色；首页、关注、搜索、话题、数码、详情及我的／设置的主要阅读界面保持协调。原有品牌／按钮主题色独立保留，OLED 纯黑设置在跟随系统／深色模式下保留；图片、视频及外部网页不强制染色。
- 原有外观保存值 0/1/2 不变；不增加依赖，不修改网络、账号或排序逻辑。16 项离线真机配色／持久化自检、两项 UI 自动化与截图复核通过。[阅读主题实现与验证](docs/阅读主题与配色.md)。

## 0.1.1 (7) 更新记录（2026-12-28）

- **默认排序可配置**：我的 → 设置 → 阅读偏好，帖子回复（最新发布、默认、热门评论）与话题／数码／应用讨论（最新发布、最新回复、热门讨论）分开保存。重新进入页面生效，临时切换不改变默认偏好。
- **修复首次进入仍选中默认**：数码、话题接收到实际排序菜单时，仅在支持偏好项且初始选中不一致时校正一次；无支持项或切换失败保留实际成功结果，不冒称最新。刷新、翻页沿用当前排序并隔离旧请求。
- **纯讨论模式**：话题、数码各自可开启，隐藏其他栏目和分类滚轮、取消横向分页，保留搜索、关注及讨论列表；使用原生导航，关闭可还原原有页面。
- **独立版本**：关于酷览和设置显示真实安装版本，检查更新仅查询本分支正式 Release，不再提示上游版本覆盖。
- **验证**：33 项阅读策略、9 项首次排序编排、13 项版本测试及原有回归通过；15 Pro 独立离线样例在明确讨论栏目内验证数码、话题均只发生一次「默认 → 最新」校正。实际线上排序与中部返回仍由用户手动验收；未发布正式安装包。

相关 PR：[阅读偏好 #8](https://github.com/godmiracle/swift-c001apk/pull/8) · [独立版本 #9](https://github.com/godmiracle/swift-c001apk/pull/9) · [排序修复 #10](https://github.com/godmiracle/swift-c001apk/pull/10)

## 酷览分支改动记录（2026-12-27）

以下仅列出酷览在上游 S001 基础上的自主定制和优化，不将上游原有功能列为新增。

### 阅读体验与外观

- 使用独立名称「酷览 CoolLens」和原创图标。
- 帖子详情默认按最新回复排序；话题、数码及应用讨论默认按最新发布排序，仍可手动切换其他可用排序。
- 「我的 → 设置 → 阅读偏好」可独立配置帖子回复及讨论默认排序；开启「数码页仅显示讨论」或「话题页仅显示讨论」可分别隐藏非讨论栏和横向分页。
- 帖子详情支持从屏幕中间向右滑动返回，优先使用系统导航行为，保留纵向滚动、文字选择、链接和图片操作。
- 兼容此前已经生成的 Xcode 工程中的讨论排序类型，避免因新增源文件未被收录而出现编译错误。

### 阅读性能优化

| 模块 | 优化内容 |
| --- | --- |
| 图片管线 | 有界图片预取、缩略解码与缓存预算，减少重复解码及无效预取。 |
| GIF | 自适应缩小解码尺寸和播放槽位（最多 90），单动画保留像素预算 32 MiB；保留源时间轴，支持取消与超限首帧降级。 |
| 回复列表 | 缓存派生投影、减少重复排序筛选；切换排序、刷新或退出时隔离过期结果，防止旧分页混入新列表。 |
| 富文本 | 有界解析缓存、后台有限预热、精确缓存复用和普通文本快速路径，保留文字、表情、链接及选择行为。 |
| 首页长列表 | 稳定列表标识、惰性展示，保留当前及相邻分类；非挂载分类缓存限制为最多 4 个分类、合计 300 行，被淘汰的分类重新进入时按原语义加载。 |

### 验收结果

同一台 iPhone 15 Pro 上，使用独立离线测试应用及合成数据对照测试：

| 指标 | 优化前 | 优化后 |
| --- | ---: | ---: |
| GIF 保留帧像素字节合计（样例） | 69.9 MiB | 26.2 MiB（-62.6%） |
| 500 条回复冷派生 | 17.18 ms | 4.96 ms（-71%） |
| 120 条唯一富文本冷构造 | 104.90 ms | 90.48 ms |
| 32 条预热后富文本构造 | 65.35 ms | 43.58 ms |

第四阶段独立离线真机 UI 测试 **10/10 通过**，并通过 GIF、回复竞态、富文本一致性、首页缓存及既有阅读逻辑的独立回归测试。GIF 解码耗时在同一样例中有所增加，滚动回调 P95 基本不变；上述数据不是整个应用内存、线上加载时间或全局帧率的保证。未进行线上会话验收，未发布正式版。

详细开发记录：[阅读性能优化](docs/阅读性能优化.md) · [第二阶段](docs/阅读性能第二阶段.md) · [默认排序](docs/讨论页默认排序.md) · [返回手势](docs/帖子详情返回手势.md) · [第四阶段完整验收](docs/阅读性能第四阶段验收.md)。


---

<div align="center">

<p align="center">
  <img src="https://raw.githubusercontent.com/AsrielXuwu/swift-c001apk/main/C001APK/Resources/Assets.xcassets/AppIcon.appiconset/icon.png" alt="Swift C001APK (S001) App Icon" width="128" height="128" />
</p>

# Swift C001APK（S001）

### ✨ 「 iOS 端最好的酷安第三方客户端 」 ✨

<p align="center"> <b>100% 纯正原生 Swift 6 + SwiftUI 打造 · 遵循 Apple iOS 26 Liquid Glass（液态玻璃）设计规范</b><br/> 无广告 · 零追踪 · 全功能覆盖 · 丝滑无缝缩放过渡动画 · 本机与云端双轨同步 </p>

<p align="center"> <a href="https://github.com/AsrielXuwu/swift-c001apk/releases/latest"> <img src="https://img.shields.io/github/v/release/AsrielXuwu/swift-c001apk?style=flat-square&logo=github&label=Latest%20Release&color=0A84FF" alt="Latest Release" /> </a> <a href="https://github.com/AsrielXuwu/swift-c001apk/actions/workflows/build.yml"> <img src="https://img.shields.io/github/actions/workflow/status/AsrielXuwu/swift-c001apk/build.yml?style=flat-square&logo=githubactions&label=CI%20Build" alt="Build Status" /> </a> <img src="https://img.shields.io/badge/Platform-iOS%2026.1%2BLiquid%20Glass-000000?style=flat-square&logo=apple" alt="Platform" /> <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.0" /> <a href="https://github.com/AsrielXuwu/swift-c001apk/blob/main/LICENSE"> <img src="https://img.shields.io/badge/License-AGPL--3.0-blue?style=flat-square" alt="License" /> </a> <a href="https://t.me/swift_c001apk"> <img src="https://img.shields.io/badge/Telegram-交流群-26A5E4?style=flat-square&logo=telegram" alt="Telegram Group" /> </a> </p>

<p align="center"> <a href="#-项目简介">项目简介</a> • <a href="#-核心特色与优势">核心特色</a> • <a href="#-应用截图预览">应用截图</a> • <a href="#-快速下载与安装含国内加速">快速下载</a> • <a href="#️-自定义编译与改名--改包名--换图标指南">自定义修改指南</a> • <a href="#-bug-反馈与交流社区">反馈与交流</a> • <a href="#-开源协议与免责声明">协议与免责声明</a> </p>

</div>

## 📖 项目简介

**Swift C001APK（简称 S001）** 是一款专为 iOS / iPadOS 平台深度定制的开源第三方酷安（Coolapk）客户端。

本项目参考并融合了 [TG-Twilight/c001apk](https://github.com/TG-Twilight/c001apk)、[frisk1127/c001apk-Revived](https://github.com/frisk1127/c001apk-Revived)、[daimiaopeng/coolapk-desktop](https://github.com/daimiaopeng/coolapk-desktop) 以及 [Mora-han/coolapk-for-mac](https://github.com/Mora-han/coolapk-for-mac) 等优秀开源项目的协议与功能设计，使用 **100% 原生 Swift 6 + SwiftUI** 重新构建。在彻底剔除官方客户端臃肿广告、开屏推广与后台追踪的同时，提供符合 **Apple 官方最新 iOS 27 Liquid Glass（液态玻璃）** 规范的交互体验与完整的酷安社区生态功能。

## 🌟 核心特色与优势

### 1. 💎 纯正 Apple 原生 SwiftUI 与 iOS 27 液态玻璃（Liquid Glass）美学

* **零 WebView 套壳**：全界面采用原生 SwiftUI 组件构建，支持 120Hz ProMotion 高刷滚动、异步并发图片管线与物理弹簧手势。

* **全场景无缝缩放过渡（Matched Zoom Transition）**：从首页卡片、分区与发现卡片、个人中心功能项、收藏夹卡片到用户头像，点击即从源位置丝滑无缝展开详情页，右滑返回原位闭合。

* **悬浮液态玻璃胶囊（FloatingTabStrip）**：顶部分类栏、分区切换栏与详情页收起式迷你信息顶栏均采用原生 `.glassEffect` / `.ultraThinMaterial` 悬浮毛玻璃胶囊，通透纯粹。

* **底部 Tab 栏自由定制**：支持在「设置 → 界面与底部栏定制」中自由调整底部 Tab 栏（首页 / 分区 / 关注 / 消息 / 我的）的**显示顺序**与**显隐开关**。

### 2. 🧭 完整的「分区与发现」及数码生态全覆盖

* **首页全频道覆盖**：支持热榜、动态（含 3D 堆叠卡片轮播图）、热议话题、问答列表、二手交易、好物榜、酷图、数码产品（含结构化**到手价**智能提取）、数码评测专栏及 10+ 兴趣垂直频道。

* **独立「分区与发现」中心**：

  * **导航分区**：快捷直达酷安热榜、话题广场、二手专区、看看号广场、数码评测专栏、问答专区與新机列表。

  * **发现聚合**：完整呈现精选与必看话题、大家都在聊、酷品好物推荐与榜单、精选看看号与近期热议排行榜。

* **原生 SwiftUI 数码品牌分类库**：采用顶部悬浮品牌类型胶囊 + 原生 `.insetGrouped` 列表设计，支持平板与大屏多列自适应、机型/产品参数配置表查阅，以及**多版本（如不同内存/存储配置）同屏高亮差异对比**。

* **应用商城详情页**：完整展示 App 图标、版本号、包体积、下载量、开发者信息、10 分制星级分布图、更新日志、横向截图画廊与按热度/时间排序的用户评论。

### 3. 🔄 本机 + 云端「双轨同步」收藏、关注与悄悄关注

* **双轨收藏夹系统**：支持将帖子同时或分别收藏至**本机收藏夹**与**云端收藏夹**，列表内实时渲染「本地 / 云端」双徽章，点击统计卡片即可按全部、仅本地、仅云端快速过滤。

* **双轨关注与悄悄关注（Local Follow）**：除了账号云端关注外，支持**无需登录、对方无感知的本机悄悄关注**，并在关注列表中通过双角标清晰区分。

* **可折叠浏览历史**：按今日、昨日与更早日期自动分组且支持一键折叠/展开、关键词搜索及 JSON 备份导入导出。

### 4. 💬 原生级私信聊天、智能剪贴板与 URL Scheme 深度跳转

* **原生私信体验**：顶部展示对方昵称与右侧头像（支持无缝缩放进出用户空间），底部输入栏与大圆角表情筛选面板精准跟随系统键盘丝滑抬升，支持发送多图与酷安原生表情。

* **剪贴板链接智能识别**：从后台切回 App 时自动检测剪贴板中的 `coolapk.com` 帖子、用户、话题或数码产品链接，弹出轻量提示一键直达对应页面。

* **完整 URL Scheme 支持**：支持 `coolapk://`、`c001apk://` 与通用链接跳转，方便从 Safari、快捷指令或其他第三方 App 无缝唤起本客户端。

### 5. 🛡️ 极致纯净的阅读、创作与防刷屏过滤引擎

* **全格式内容渲染**：原生支持图文混排、长文 Article、酷图多图网格、**实况照片（Live Photo）**、视频播放、投票帖、问答帖、转发嵌套卡片、评分卡与二手机型价格标签。

* **多维内容静音与黑名单**：支持按关键词、正则表达式、指定用户 UID 或话题 Tag 精准屏蔽，支持折叠或直接隐藏。

* **双模式登录与设备伪装**：支持 WebView 扫码/账号安全登录与手动 Token 导入，内置 `X-App-Token v2` 与自定义 `DeviceIdentity` 签名算法。

## 📸 应用截图预览

<div align="center">

| 首页 · 动态与堆叠轮播 | 分区与发现中心 | 数码品牌分类库与参数对比 | 帖子详情与到手价识别 | 
| ----- | ----- | ----- | ----- | 
| <img src="docs/screenshots/home-placeholder.png" alt="首页动态" width="200" /> | <img src="docs/screenshots/partition-placeholder.png" alt="分区与发现" width="200" /> | <img src="docs/screenshots/brand-library-placeholder.png" alt="数码品牌分类库" width="200" /> | <img src="docs/screenshots/feed-detail-placeholder.png" alt="帖子详情" width="200" /> | <img src="docs/screenshots/feed-second-hand-trading.png" alt="二手交易帖" width="200" /> |

| 个人中心（原生 SwiftUI） | 本机+云端双轨收藏夹 | 私信聊天与表情面板 | 底部 Tab 栏自由定制 | 
| ----- | ----- | ----- | ----- | 
| <img src="docs/screenshots/profile-placeholder.png" alt="个人中心" width="200" /> | <img src="docs/screenshots/favorites-placeholder.png" alt="双轨收藏夹" width="200" /> | <img src="docs/screenshots/chat-placeholder.png" alt="私信聊天" width="200" /> | <img src="docs/screenshots/tab-custom-placeholder.png" alt="Tab定制" width="200" /> | 

</div>

## 🚀 快速下载与安装（含国内加速）

### 1. 下载最新未签名 `.ipa` 安装包

你可以直接从 [GitHub Releases](https://github.com/AsrielXuwu/swift-c001apk/releases/latest) 下载最新版本的无签名安装包 `Swift-C001APK-unsigned.ipa`，或使用下方 **ghproxy 国内加速镜像** 一键高速下载：

| 下载通道 | 下载链接 | 说明 | 
| ----- | ----- | ----- | 
| **GitHub 官方源（Latest）** | [点击下载最新版 Swift-C001APK-unsigned.ipa](https://github.com/AsrielXuwu/swift-c001apk/releases/latest/download/Swift-C001APK-unsigned.ipa) | GitHub 官方直链 | 
| **🚀 国内加速镜像 1（gh-proxy）** | [gh-proxy.org 高速下载](https://gh-proxy.org/https://github.com/AsrielXuwu/swift-c001apk/releases/latest/download/Swift-C001APK-unsigned.ipa) | 推荐国内网络使用 | 
| **历史版本与 SHA256 校验** | [前往 Releases 页面查看全部版本](https://github.com/AsrielXuwu/swift-c001apk/releases) | 含各版本更新日志与校验文件 | 
| **GitHub Actions 每日构建** | [前往 Actions 下载最新 Commit 产物](https://github.com/AsrielXuwu/swift-c001apk/actions/workflows/build.yml) | 需登录 GitHub 账号下载 Artifact | 

### 2. 安装方式指南

由于 iOS 生态限制，Release 提供的 `.ipa` 为**未签名原包（Unsigned IPA）**，请根据你的设备环境选择以下任一方式安装：

* **方式 A：AltStore / SideStore（自签安装，iOS26.1+）**

  1. 在设备上配置好 [AltStore](https://altstore.io/) 或 [SideStore](https://sidestore.io/)。

  2. 在「My Apps」页面点击左上角 `+` 号，选择下载好的 `Swift-C001APK-unsigned.ipa` 完成签名安装。
   
  3. 导入[自定义源](https://gh-proxy.org/https://raw.githubusercontent.com/AsrielXuwu/swift-c001apk/main/apps.json)

* **方式 C：Sideloadly / 爱思助手 / 轻松签（ESign） / 全能签**

  * **电脑端**：打开 Sideloadly，连接 iPhone/iPad，拖入 `.ipa` 并输入 Apple ID 签名安装。

  * **手机端证书签名**：将 `.ipa` 导入轻松签（ESign）或 Feather，配置你的个人开发证书 / 企业证书后签名安装（亦可在签名工具内直接修改应用名称、Bundle ID 或多开安装）。
 
  * **导入[自定义源](https://gh-proxy.org/https://raw.githubusercontent.com/AsrielXuwu/swift-c001apk/main/apps.json)**

## 🛠️ 自定义编译与改名 / 改包名 / 换图标指南

本项目使用 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 管理 Xcode 工程配置，结构清晰，方便开发者自行定制：

### 1. 本地编译与打包

```
# 1. 克隆仓库（国内可使用 ghproxy 加速克隆）
git clone https://github.com/AsrielXuwu/swift-c001apk.git
cd swift-c001apk

# 2. 安装 XcodeGen 并生成 Xcode 工程文件
brew install xcodegen
xcodegen generate

# 3. 运行底层 CoolapkKit 单元测试
cd Packages/CoolapkKit && swift test && cd ../..

# 4. 使用 Xcode 打开工程并连接真机或模拟器运行
open C001APK.xcodeproj

```

### 2. 如何修改 App 显示名称、包名（Bundle ID）与 App 图标？

* **① 修改桌面显示的 App 名称（Display Name）**：

  * 打开 [C001APK/Resources/Info.plist]，找到第 7–8 行的 `CFBundleDisplayName`：

    ```
    <key>CFBundleDisplayName</key>
    <string>Swift C001APK</string> <!-- 修改为你想要在桌面显示的名称，如 S001 或 酷安 -->
    
    ```

* **② 修改 App 包名（Bundle Identifier）**：

  * 打开根目录下的 [project.yml]，找到第 36 行的 `PRODUCT_BUNDLE_IDENTIFIER`：

    ```
    PRODUCT_BUNDLE_IDENTIFIER: app.awavenue.c001apk.ios # 修改为你的自定义包名
    
    ```

  * （可选）同步更新 `C001APK/Resources/Info.plist` 中的 `CFBundleURLName`。

  * 修改完成后，在终端执行 `xcodegen generate` 重新生成 `C001APK.xcodeproj` 即可生效。

* **③ 修改 App 图标（App Icon）**：

  * 图标资源目录位于 [C001APK/Resources/Assets.xcassets/AppIcon.appiconset/]。

  * 准备一张 **`1024 × 1024` 像素、不带透明通道（No Alpha）的 PNG 图片**（假设命名为 `AppIcon.png`），放入该目录，并修改同目录下的 `Contents.json`：

    ```
    {
      "images" : [
        {
          "filename" : "AppIcon.png",
          "idiom" : "universal",
          "platform" : "ios",
          "size" : "1024x1024"
        }
      ],
      "info" : {
        "author" : "xcode",
        "version" : 1
      }
    }
    
    ```

  * 或者在执行 `xcodegen generate` 后用 Xcode 打开工程，点开左侧 `Assets.xcassets` → `AppIcon`，直接将 1024×1024 图片拖入图标槽位即可。

### 3. GitHub Actions 打 Tag 自动发布 Release

本项目已配置 `.github/workflows/build.yml` 自动发布流水线。当你推送形如 `vx.x.x`（例如 `v1.2.0`）的 Git Tag 时，GitHub Actions 会自动同步版本号、运行单元测试、编译未签名 `.ipa` 及 `.sha256` 校验文件，并自动创建 GitHub Release：

```
git tag v1.2.0
git push origin v1.2.0

```

## 🐛 Bug 反馈与交流社区

如果你在使用过程中遇到任何闪退、解析异常、UI 错位，或有新功能建议，欢迎通过以下渠道反馈：

1. **GitHub Issues（推荐 Bug 反馈与功能请求）**：

   * 提交 Issue：[https://github.com/AsrielXuwu/swift-c001apk/issues](https://github.com/AsrielXuwu/swift-c001apk/issues)

   * 💡 *提交 Bug 时建议附上：iOS 系统版本、设备型号、安装方式（TrollStore / 自签）、复现步骤或对应帖子的酷安链接（如 `https://www.coolapk.com/feed/xxxxxx`）。*

2. **Telegram 交流与反馈群**：

   * 📢 点击加入 Telegram 群组：[https://t.me/swift_c001apk](https://t.me/swift_c001apk)

3. **作者信息与联系方式**：

   * **作者**：[@AsrielXuwu](https://github.com/AsrielXuwu)

   * **邮箱**：[asrielxuwu@outlook.com](mailto%3Aasrielxuwu%40outlook.com)

   * **项目主页**：[https://github.com/AsrielXuwu/swift-c001apk](https://github.com/AsrielXuwu/swift-c001apk)

## 🙏 致谢与参考项目

Swift C001APK（S001）在开发过程中参考并受益于以下优秀的开源项目，特此致谢：

* [TG-Twilight/c001apk](https://github.com/TG-Twilight/c001apk)

* [frisk1127/c001apk-Revived](https://github.com/frisk1127/c001apk-Revived)

* [daimiaopeng/coolapk-desktop](https://github.com/daimiaopeng/coolapk-desktop)

* [Mora-han/coolapk-for-mac](https://github.com/Mora-han/coolapk-for-mac)

* [bggRGjQaUbCoE/c001apk-flutter](https://github.com/bggRGjQaUbCoE/c001apk-flutter)

## 📄 开源协议与免责声明

### 开源协议（License）

本项目基于 [**GNU Affero General Public License v3.0 (AGPL-3.0)**](https://github.com/AsrielXuwu/swift-c001apk/blob/main/LICENSE) 协议开源。

* 你可以自由地复刻（Fork）、修改、研究及分发本项目代码，但任何修改后的衍生作品或网络服务必须**保留原作者署名并以相同的 AGPL-3.0 协议开放完整源代码**。

* **严禁将本项目或其编译产物用于任何商业售卖、付费引流或闭源二次打包分发。**

### 免责声明（Disclaimer）

1. **非官方客户端**：`Swift C001APK（S001）` 是完全由个人开发者出于学习与研究 Swift / SwiftUI 目的开发的**第三方非官方开源客户端**，与北京酷安网络科技有限公司（酷安网 `coolapk.com`）没有任何隶属、合作、授权或背书关系。

2. **数据与商标归属**：「酷安」、Coolapk 相关名称、Logo 及客户端内通过网络接口加载的所有图文、评论、测评、应用及用户生成内容（UGC）的知识产权均归北京酷安网络科技有限公司及对应原作者所有。

3. **隐私与账号安全**：本客户端所有网络请求均由用户设备直连酷安官方服务器，**不包含任何第三方统计、广告 SDK 或中转后台服务器**，用户的 Cookie、Token 与本机收藏数据仅保存在用户设备本地（Keychain / App Sandbox）。因用户不当使用、频繁违规请求或第三方接口变更导致的任何账号限制或数据损失，开发者不承担任何法律责任。

4. **合规要求**：请遵守当地法律法规及酷安社区管理规范，下载后请于 24 小时内学习研究，切勿利用本项目从事任何破坏网络服务正常运行的行为。如权利人认为本项目存在任何不当之处，请通过邮件 [`asrielxuwu@outlook.com`](mailto%3Aasrielxuwu%40outlook.com) 联系作者处理。

<div align="center">
如果觉得 <b>Swift C001APK（S001）</b> 对你有帮助，欢迎点亮右上角的 ⭐ <b>Star</b> 支持一下！
</div>