# SmartTube iOS UI 评审与 Polish 计划

**先修视频卡的可点击性，再调颜色。** 深色截图里，视频标题是白色，对比度 **21.00:1**。真正的问题是缩略图接近背景色、每张卡都在转圈、点按缺少反馈，以及频道名看起来像普通说明文字，实际可能打开频道。首轮优先修 **播放热区、缩略图状态、底栏命中**。

本次只读核对了 iPhone 17／iOS 26.2 游客态的 44 张截图、Journey 页面和对应 SwiftUI 源码。截图可以确认视觉问题，触控命中和长时间网络状态仍需运行验证。播放器与验证码页按指定范围排除。 Journey 页面 (`docs/design/user-journey/index.html`)

## 1. 逐屏评审

| 屏幕 | 看到的问题、用户影响与改法 |
|---|---|
| **S01 · Home 未登录** | **High** 首次落地只有 `Sign In`，能直接看的 `Recommended` 藏在顶部，游客容易把登录理解为使用前提。首次游客进入默认打开 `Recommended`，在个性化 Home 保留 `Sign In`。<br>**Med** 约 60 pt 图标比操作更醒目，浅色说明 `#8A8A8E / #FFFFFF` 只有 **3.44:1**。用 40 pt 图标、`.headline` 主文案和 44 pt 主按钮。 |
| **S02 · Recommended** | **High** 首屏三张竖卡全在转圈，没有 `Shorts` 标题，横卡也在转圈。竖卡约 213 pt 高，源码把它钉在滚动区外，长视频可视空间持续被占。加 `Shorts` 标题，把 shelf 放进主滚动流。<br>**High** 双列缩略图、标题、频道名缺少动作区分。缩略图＋标题用同一个播放 `Button`，独立显示频道入口和 `…`。<br>**Med** `History` 被裁到只剩 `His…`，选中 `Subscriptions` 会把整排重新居中。仅在目标被遮挡时滚到可见。 |
| **S03 / S10 · Home Subscriptions / Library Subs** | **Med** 两处出现几乎相同的空态和 `Search`，用户难以判断两个入口的区别。以 Home `Subscriptions` 为订阅动态入口。Library 保留 `Subs` 时，用标题说明用途，并复用同一状态文案。<br>**Med** 主文案几乎贴边，点 `Search` 当前只切换 Tab。空态加 24 pt 边距，标题改为 `No followed channels`，按钮用 `Find channels`，打开 Search 并聚焦输入框。 |
| **S04 · Sign In 连接中** | **Med** 全高 sheet 中间只有 spinner 和一行灰字，短等待可理解，慢连接时缺少进度说明。保留 `Cancel`，让 `Connecting to Google…` 成为主状态，长等待时补一句说明。<br>**Med** 截图只覆盖连接中。源码已有 `Sign-In Failed` / `Try Again` alert。把失败与重试做成同一位置的可见状态，验证失败、取消和重试。 |
| **S07 · Search 空态** | **Med** 输入提示在浅色 `#BBBBBD / #F1F1F1` 为 **1.70:1**，深色 `#525256 / #111112` 为 **2.43:1**。提示文字用 `SecondaryText`。<br>**Med** 建议行和右侧斜箭头分别执行「搜索」和「填入」，箭头弱且没有独立的 44 pt 控件。改成并列按钮，标注 `Use suggestion`，与 `Recent` 删除动作分开。<br>**Low** `music 2025` 等是源码里的固定英文建议。改用无年份、可本地化的词，或在有历史时优先显示 `Recent`。 |
| **S08 · Search results** | **High** 缩略图多数是灰框与 spinner，浅色首张甚至只是灰框，用户容易以为整张卡还不可操作。用固定 16:9 占位和可播放提示，图像失败时保留播放入口。<br>**Med** 双列频繁截断标题，播放量又比频道名淡一档。把日期从缩略图移到 metadata，统一用 `SecondaryText`。为 iPhone 试一列宽卡，大字号下直接切一列。<br>**Med** `×` 与 Filter 都塞在输入框右端，源码只给图标加了 `.plain`。`×` 留在框内，Filter 外置成 44×44 pt 独立按钮，结果页保留现有 active filter chips。 |
| **S09 · Search filters** | **Med** 默认半高 sheet 只完整露出 `Sort by`，`Upload date` 已进入底部玻璃区，后续筛选不易发现。默认 `.large`，保留原生 `Form`，首屏展示更多条件。<br>**Med** 底部浮动 `Reset` 盖在选项上，默认禁用仍占视觉中心，`Apply` 当前可重复提交相同条件。把 `Reset` 放在表单内，区分「有更改可应用」和「当前为默认」。 |
| **S11 / S12 · Library History / Playlists** | **Med** 两页只有几乎相同的 `Sign In`，没有说明账号内容与设备内容的关系。`History` 说明本机记录与 YouTube 账号历史的范围，`Playlists` 明示登录后查看账号播放列表。<br>**Med** Library 用 `NavigationLink` 打开自带 `NavigationStack` 的 `SignInView`，与 Home／Settings 的 sheet 不同。统一用同一个登录 sheet，取消或完成后回到原分段。 |
| **S13 · RSS Feeds** | **Med** 分段和内页重复写 `RSS Feeds`，首屏同时有顶部 `+` 与中央 `Add RSS Feed`，旁边还有空列表也能点的 Manage。零源时只保留中央 `Add RSS Feed`，有源后把 Add／Manage 放入工具栏。<br>**Low** 两个顶部图标靠得近，源码没有显式扩展热区。各给 44×44 pt，并保留现有无障碍名称。 |
| **S14 · Settings 顶部** | **High** 深色截图露出 `Clear Watch History on This Device`，源码点一次立即清空。加原生确认，明确只清除本机记录。浅色截图没这行，显示条件是本机有无记录。<br>**Med** 浅色 `Sign in with Google` 的蓝字 `#0088FF / #FFFFFF` 只有 **3.52:1**。在原生 Form 行使用 `ActionText`。 |
| **S15 · Settings scroll-1～3** | **High** 两种外观都能看到内容滚进状态栏，scroll-2 的 `Accent Color`／`Theme` 与时间或图标相撞。iPhone 在已有 `NavigationStack` 恢复 inline `Settings` 标题与滚动边缘背景。<br>**Med** `Interface` 把主题、列数、内容开关和玻璃混在一长组。拆成 `Appearance`、`Feed Layout`、`Content`，保留原生 `Picker` 和 `Toggle`。 |
| **S15 · Settings scroll-3～4** | **Med** SponsorBlock 当前值是灰色。浅色 `Show Toast` 的 `#8A8A8E / #FFFFFF` 为 **3.44:1**，深色 `#98989F / #1C1C1E` 为 **5.94:1**。改用 `SecondaryText`，行高从约 52 pt 起并允许换行。<br>**Med** `Show Toast`／`Nothing` 要回看组尾脚注才懂。改成 `Show skip button`／`Play through`，把分类行为收进 SponsorBlock 子页。 |
| **S15 · Settings scroll-5～6** | **High** `Reset All Settings` 位于普通列表末尾，源码一次点击就重置。加确认和取消，并验证取消后设置保留。<br>**Med** 关闭分析后 `Send Diagnostic Report` 仍列在页面上，源码将它禁用。把禁用原因写在该行旁边，并让重启说明紧邻对应开关。 |
| **S20 · Accent Color** | **Med** 11 项菜单叠在表单及底栏上，大字号时更难扫读。改为原生选择列表，保留色点和勾选。<br>**Low** `Default` 与 `Blue` 的样例色相近。用 `System Default` 与 `Blue` 区分随系统和固定选择。 |
| **S17 · Set PIN** | **Med** 键帽填充与背景在两种外观均约 **1.09:1**，Delete 也缺少同样的键帽。保留 64 pt 热区，统一键帽边界、按下态和 Delete 无障碍名称。<br>**Med** 输入四位后自动进入确认，首次截图没有步骤提示。加 `Step 1 of 2`／`Step 2 of 2`，让 VoiceOver 读出进度。 |
| **S19 · Excluded Channels** | **Med** 零条目仍出现 `Edit`，没有可编辑对象。列表非空才显示。<br>**Low** 空态塞在顶部白／灰卡里，像一行不可操作的设置。用列表外的 `ContentUnavailableView`，说明从频道菜单添加的路径。 |
| **S16 · Visible Sections** | **Med** `Recommended` 在 `Hidden`，Home 却仍显示。源码在有 `Home` 时会补回 `Recommended`。编辑器和 Home 共用生效列表，或明确标记它随 `Home` 固定显示。<br>**Med** 文案写 `drag to reorder`，截图没有拖动把手。加 `Edit`／`Done` 显示原生把手，为 `+`／`−` 提供 44 pt 热区和 `Show/Hide [section]` 标签。 |

## 2. 深色列表为什么不知道点哪里

| 截图采样 | 前景／背景 | WCAG 对比度 |
|---|---|---:|
| S02 视频标题 | `#FFFFFF / #000000` | 21.00:1 |
| S02 频道名 | `#8D8D93 / #000000` | 6.36:1 |
| S02 播放量 | `#464649 / #000000` | 2.23:1 |
| S02 横版占位外缘 | `#1C1C1D / #000000` | 1.23:1 |
| S02 Shorts 占位上半部 | `#151516 / #000000` | 1.15:1 |
| 浅色 S02 频道名／播放量 | `#8A8A8E / #FFFFFF`、`#C5C5C7 / #FFFFFF` | 3.44:1、1.72:1 |

`VideoGridSection` 给外层卡片绑了 `onTapGesture`，`VideoCardView` 已有矩形 `contentShape`，所以缩略图、标题和卡内留白都设计为打开视频。频道名另绑了打开频道的手势，卡片附加动作藏在长按 `contextMenu`。当前卡片没有显式的 iOS pressed 样式。**能点的范围比画面暗示的更大，同一张卡里又有另一个行为相反的热区。** BrowseView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/BrowseView.swift:276`) · VideoCardView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/VideoCardView.swift:423`)

按优先级修：

1. **明确播放主热区。** 缩略图＋标题使用一个语义化 `Button`。按下时立即给卡面变化，松手执行。频道入口和 `…` 做并列控件，给 VoiceOver 独立焦点。点击标题或图像应打开同一视频，点频道或菜单不应带出播放。
2. **占位图继续表达「可播放」。** 保留 16:9／9:16 和稳定布局。无图时用中性底、1 pt 边界和 `play.fill`。已拿到标题时让卡片可操作。页面首次加载用统一 loading 状态，单图失败用静态占位。长视频在 `VideoCardView` 内有自己的 `AsyncImage`，Shorts 使用 `ThumbnailFillView`，两条路径都要覆盖。nil URL、慢请求、fallback 用尽分别验收。 ThumbnailFillView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/ThumbnailFillView.swift:26`)
3. **减少缩略图上的竞争信号。** 右下只留时长或相应状态，日期移到下方。用 `频道 · 播放量 · 日期` 的 metadata 层，避免把仍需阅读的播放量降到 `.tertiary`。
4. **让 Shorts 成为可滚走的独立 shelf。** 加 `Shorts` 标题和可见区隔，纵向滚动时整组一起离开。iPhone 的长视频一列宽卡优先用真实缩略图试版，保留双列密度选项。 HomeView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Home/HomeView.swift:539`)

## 3. 官方 YouTube iOS 参考与控件映射

参考截至 **2026-12-18** 的公开资料。2026 年秋季已有导航改版，分批上线及账号状态会影响看到的界面。底栏顺序、实验截图和 iOS 帮助分别标注来源。

| SmartTube 元素 | YouTube iOS 参考 | SmartTube 建议 |
|---|---|---|
| **底栏** `Home / Search / Library / Settings` | 旧款从左到右是 `Home → Shorts → + → Subscriptions → You`。秋季新版是 `Home → Shorts → + → You`，`Subs` 移到 Home 顶部。中央 `+` 是 Create，用于录制、上传、直播。**[verified: [新旧版对照](https://9to5google.com/2026/10/22/youtube-subscriptions-android-ios/)、[YouTube iOS Help](https://support.google.com/youtube/answer/2398242?co=GENIE.Platform%3DiOS&hl=en-134)]** | 保留四个现有目的地和系统 `TabView`。先验证图标、文字、选中胶囊内缘的命中范围。当前 configurator 只配 `UITabBarAppearance`，源码没有证明是玻璃层吞掉点击。先测 Glass 开／关及列表滚动后，若确实穿透，修内容 safe area／命中层。 |
| **Home 顶部与 chip strip** | Home 顶部有品牌标题区，下方是 feeds。iOS 帮助列出 `Subs`、Music、Live、Custom feeds 等，以及 `More` 内的其他分类。11 月报道的移动版变体是选中项有玻璃胶囊，其余是文字。常见标题栏从左侧 wordmark 到右侧 Cast、Notifications、Search，当前各账号的完整排列 **[from memory, unverified]**。**[verified: [Feeds 帮助](https://support.google.com/youtube/answer/18323430)、[11 月界面报道](https://9to5google.com/2026/11/30/youtube-on-mobile-adds-glassy-pill-navigation-buttons/)]** | 给顶部明确的 Home 层级，保留游客 `Recommended` 与 `Subscriptions` 的易达性。chip 视觉高 32–36 pt，热区高 44 pt，间隔 8 pt。滑动或外部导航切换到不可见项时再滚动。 |
| **长视频卡** | 常见卡片是宽缩略图、右下时长、下方标题与频道／播放量／日期。官方建议普通视频缩略图 16:9，也注明某些竖视频会换成 4:5。官方 iOS 指南确认标题旁的 `More`。频道头像在标题左侧、标题通常最多两行是传统布局参考 **[from memory, unverified]**。11 月另有 iOS 变体在卡下加 Like／Comment／Save。**[verified: [iPhone 历史截图](https://support.google.com/youtube/thread/263499146?hl=ru)、[缩略图指南](https://support.google.com/youtubecreatorstudio/answer/72431?co=GENIE.Platform%3DiOS&hl=en)、[More 用法](https://support.google.com/youtube/answer/56101?co=GENIE.Platform%3DiOS&hl=en-GB)、[新版卡片报道](https://www.androidauthority.com/youtube-home-feed-redesign-shorts-engagement-buttons-3740986/)]** | 借鉴「大缩略图＋清楚的主次操作」。一列版可加约 32 pt 频道头像、两行标题和 44 pt `…`，双列版先保证标题宽度与播放热区。 |
| **Shorts** | 有独立 Shorts Tab，Home 中也有 Shorts shelf／grid，可通过该组 `More` 找 `Show fewer Shorts`。**[verified: [iOS Shorts 帮助](https://support.google.com/youtube/answer/12319243?co=GENIE.Platform%3DiOS&hl=en-au)、[YouTube 推荐设置](https://support.google.com/youtube/answer/6342839)]** | 把现有竖卡归到有标题的 shelf，随 Home 滚动。保留用户已有的 `Hide Shorts` 控制。 |
| **Subscriptions／Library segmented control** | 新版 Home `Subs` 顶部可见订阅频道头像，其下为动态。旧 Library 与账号页已合入底部右侧 `You`，收纳 History、Playlists、Downloads、Purchases 和账号设置。**[verified: [iOS 导航帮助](https://support.google.com/youtube/answer/2398242?co=GENIE.Platform%3DiOS&hl=en-134)、[You 页官方公告](https://blog.youtube/news-and-events/youtube-new-features-2023/)]** | 四个分段在当前字号下读得清，保留原生 `.segmented`。给 Library 明确页标题，大字号下改用可换行的导航列表。长期再决定是否合并重复的 `Subs` 入口。 |
| **Sign In／Search／Add RSS Feed CTA** | iOS 官方登录路径是 `Account → Sign in → 选择账号`。Search 是独立搜索入口。公开 iOS 导航与 `You` 功能清单未列 RSS 对应入口。**[verified: [iOS 登录帮助](https://support.google.com/youtube/answer/3802431?co=GENIE.Platform%3DiOS&hl=en-40-0)、[iOS 导航清单](https://support.google.com/youtube/answer/2398242?co=GENIE.Platform%3DiOS&hl=en-134)]** | 每个空态只突出一个 44 pt 主 CTA，用 `Sign In`、`Find channels`、`Add RSS Feed` 分别描述下一步。 |
| **搜索框 Filter** | iOS 帮助的顺序是提交查询、看到结果、点 `Filter`、选条件、点 `Back`。**[verified: [iOS 筛选帮助](https://support.google.com/youtube/answer/111997?co=GENIE.Platform%3DiOS&hl=en-WS)]** | 结果页将 Filter 放在文本输入框外侧。保留 SmartTube 的 `Cancel`／`Apply` 草稿提交语义，默认全高打开。 |

Apple HIG 的参照是 **44×44 pt 推荐触控尺寸**，Tab Bar 承载顶层导航，segmented control 用于切换紧密相关的子视图。对 S14 的命中验收，**点图标与点标签必须切到同一 Tab，且底层 `Accent Color` 不弹出**。先在同版模拟器复现，再用手指在真机确认。 [Apple Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility) · [Tab Bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars) · [Segmented Controls](https://developer.apple.com/design/human-interface-guidelines/segmented-controls)

## 4. Design system 与配色

当前是 **系统语义＋页面局部样式**。`RootView` 注入全局 `.tint` 和 `.preferredColorScheme`，`ViewHelpers` 把 `AccentColorChoice.system` 解析为 `nil`，截图中显示系统蓝。Home chip 用 `.primary` 反色和 `secondary.opacity(0.15)`，Library 与 Settings 用原生 `Picker`／`Form`。字体多用 `.headline`、`.subheadline`、`.caption`，`AppSymbol` 已集中管理 SF Symbols，网格间距有共享 helper，其他间距、圆角和图像占位仍散在各 View。 RootView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/RootView.swift:47`) · ViewHelpers.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/ViewHelpers.swift:35`)

**采用混合方案。** 背景和层级借用 YouTube 的中性色方向，交互沿用蓝色语义，主 CTA 使用经过校验的蓝底与文字搭配，品牌红留给播放进度等少数媒体状态。旧版官方品牌资源列出 `#FF0000`，Google Design 已说明新版转向偏冷的红和红至洋红渐变。下表是 **SmartTube 提案值**。**[verified: [旧版 YouTube Brand Resources](https://www.youtube.com/intl/en_us/howyoutubeworks/resources/brand-resources/)、[Google Design 品牌更新](https://design.google/library/youtube-new-red-color)]**

| Token | Light | Dark | 用途 |
|---|---|---|---|
| `Canvas` | `#FFFFFF` | `#0F0F0F` | Home、Search、Library 底色 |
| `SurfaceElevated` | `#FFFFFF` | `#212121` | 工具栏、sheet、设置分组的稳定底色 |
| `SurfaceCard` | `#F2F2F2` | `#272727` | 搜索框、缩略图占位 |
| `Separator` | `#D9D9D9` | `#3D3D3D` | 装饰性分隔 |
| `ControlOutline` | `#8A8A8A` | `#707070` | 需要边界来识别的控件和无图占位 |
| `PrimaryText` | `#0F0F0F` | `#F1F1F1` | 标题、表单主标签 |
| `SecondaryText` | `#606060` | `#AAAAAA` | 频道、播放量、提示文字、Picker 当前值 |
| `ActionText` / `ActionFill` | `#005FCC` | `#66BFFF` | 链接、可操作图标、主 CTA 底色 |
| `OnAction` | `#FFFFFF` | `#0F0F0F` | 主 CTA 文字 |
| `ChipSelected` / `OnChipSelected` | `#0F0F0F` / `#FFFFFF` | `#F1F1F1` / `#0F0F0F` | Home feed 选中态 |
| `ChipUnselected` / `OnChipUnselected` | `#F2F2F2` / `#0F0F0F` | `#272727` / `#F1F1F1` | Home feed 未选中态 |
| `BrandRed` | `#FF0033` | `#FF0033` | 少量媒体强调 |
| `ErrorText` | `#B3261E` | `#FF827A` | 错误和破坏性操作，与文字或图标合用 |

按 sRGB 相对亮度计算，普通文字 AA 目标 **4.5:1**，大字及识别控件所需的非文字视觉信息 **3:1**。 [WCAG 文字对比度](https://www.w3.org/WAI/WCAG22/Understanding/contrast-minimum) · [WCAG 非文字对比度](https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html)

| 决策 | 实测或提案色对 |
|---|---|
| **系统蓝保留交互语义，CTA 改用明确色对** | 截图中白字／浅色蓝 `#FFFFFF / #0088FF` **3.52:1**，白字／深色蓝 `#FFFFFF / #0091FF` **3.23:1**。提案 `#FFFFFF / #005FCC` **5.98:1**，`#0F0F0F / #66BFFF` **9.55:1**。 |
| **metadata 提升一档** | `#606060 / #F2F2F2` **5.62:1**，`#AAAAAA / #272727` **6.43:1**。 |
| **占位靠边界和符号识别** | 深色 `#272727 / #0F0F0F` 仅 **1.28:1**。加 `#707070 / #272727` **3.02:1** 的边界。浅色 `#8A8A8A / #F2F2F2` **3.08:1**。 |
| **保留中性反色 chip** | 浅色 `#FFFFFF / #0F0F0F` **19.17:1**，深色 `#0F0F0F / #F1F1F1` **16.97:1**。主要修尺寸与滚动。 |
| **品牌红限于媒体强调** | `#FF0000 / #FFFFFF` **4.00:1**，`#CC0000 / #FFFFFF` **5.89:1**，但 `#CC0000 / #272727` **2.54:1**。提案 `#FF0033 / #FFFFFF` **3.96:1**、`#FF0033 / #272727` **3.77:1**。错误文字另用 `#B3261E / #F2F2F2` **5.84:1**、`#FF827A / #272727` **6.21:1**。 |

**SwiftUI 落点。** 在 `SmartTubeIOS/Sources/SmartTubeIOS/Resources` 新增模块级 `.xcassets`，由 `Package.swift` 处理资源。用 `Color("…", bundle: .module)` 在 UI target 内提供语义入口，颜色资产支持 Any／Dark 及需要的高对比版本。间距、圆角、最小热区和 pressed 样式用 Swift 常量与 `ButtonStyle`。`SmartTubeIOSCore` 继续只存设置值。先接 Video Card、搜索、空态 CTA 和滚动边缘。原生 Form、Toggle、Picker 继续交由系统绘制。用户自选 accent 保留给系统 tint，关键 CTA 用已验证的 `ActionFill`／`OnAction` 搭配。

## 5. Journey P01–P11 修订

| 观察 | 修订 |
|---|---|
| **P01** | 玻璃下透出内容已确认。图标行穿透来自既有合成点击记录，需真机验证命中范围及根因。 |
| **P02** | 确认。Settings 在 iOS 和 tvOS 共用隐藏导航栏的分支。修复从 iPhone 分支入手。 |
| **P03** | 三类控件承担不同层级。保留各自的选中机制，统一文字、热区、按下反馈。Home 在浅色为黑胶囊、深色为白胶囊。 |
| **P04** | 确认。源码注释提 swipe 和 App Intent，但 `.onChange` 会对选中项变化居中，点 chip 也走这条路径。 |
| **P05** | 图标风格确有差异，优先统一空态层级和下一步，再统一图标尺寸及视觉重量。 |
| **P06** | 补上 RSS 空态的重复 Add、空列表也显示 Manage，以及 `Search` CTA 只切 Tab 的问题。 |
| **P07** | 应改。两种外观的 Recommended 也有大量缩略图转圈。文字结果已加载和图片已加载是两个状态。截图不能归因于 CDN，也不能证明只影响 Search。 |
| **P08** | 验证码页在本次范围外，沿用原记录。 |
| **P09** | 连接中的空白确认。源码已有失败 alert 和 `Try Again`，本次未触发失败。 |
| **P10** | 英文与年份来自固定建议词。深色截图还多了实际 `Recent` 记录，属于捕获状态差异。 |
| **P11** | `Show Toast` 等值实为次级灰。问题集中在浅色对比、术语和长分组，原生 Picker 与 Toggle 各有明确用途。 |

## 6. 实施顺序

| # | 改动 | 影响／成本 | 屏幕 |
|---|---|---|---|
| 1 | 视频卡做成有明确 pressed 状态的播放按钮，独立频道与 `…` 热区 | 高／中 | S02、S08、Library 内容态 |
| 2 | 修缩略图加载、无 URL、失败及 fallback，保持卡片可点 | 高／中 | S02、S08 |
| 3 | 复现并修 Tab Bar 穿透，测图标、标签、边缘及 Glass 开关 | 高／中 | 全局，重点 S14、S20 |
| 4 | 恢复 Settings 标题和滚动边缘背景，补清空／重置确认 | 高／低–中 | S14–S15 |
| 5 | 落地色彩 token，先替换弱 metadata、搜索提示和 CTA 色对 | 高／中 | S01–S04、S07–S14、S17 |
| 6 | 游客默认 `Recommended`，chip 只在被遮挡时自动滚动 | 高／低–中 | S01–S03 |
| 7 | Shorts 改成可滚走的 shelf，试一列长视频布局并验大字号 | 中高／中 | S02、S08 |
| 8 | Filter 外置和扩大热区，sheet 默认全高，移开浮动 Reset | 中高／低–中 | S07–S09 |
| 9 | 统一登录 sheet 与空态 CTA，收敛 RSS 重复入口 | 中／低–中 | S01、S03–S04、S10–S14 |
| 10 | 精简 Settings 分组，修 `Visible Sections` 生效状态、PIN 阶段和空列表 `Edit` | 中／中 | S15–S17、S19–S20 |

首轮验收用真实缩略图和故意失败的缩略图各走一遍 S02／S08。分别点击图、标题、频道和 `…`，确认目标正确。再在 Settings 滚动中点四个底栏图标和标签，覆盖浅／深色、Reduce Transparency 和大字号。本次没有改文件，也没有运行模拟器或真机验证。

