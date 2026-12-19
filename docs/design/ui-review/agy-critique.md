# SmartTube iOS UI 评审与打磨方案

> 评审范围：iPhone 17 模拟器（iOS 26.2，游客态，浅色 + 深色截图）及对应 SwiftUI 源码。播放器（`06-player-black`）及激活码页（`01e`/`01f`）按要求略过。
> 局限说明：`01b-home-recommended` 与 `02b-search-results` 截图中**所有缩略图均未加载完成**（停留在转圈占位或失败空白态），因此无法评估真实视频封面图与卡片边缘的视觉表现，仅能基于占位态、叠加角标与源码布局进行判断。

---

## 0. 对现有观察清单（P01–P11）的纠偏与补充

对照 index.html (`docs/design/user-journey/index.html#L449-L485`) 与全分辨率浅/深色截图及源码，以下条目有误或不完整：

| 编号 | 现有结论问题 | 实测事实（截图 + 代码） |
|---|---|---|
| **P07** | **有误**：称「Home 的 Recommended 能正常显示内容」，仅搜索结果缩略图转圈 | 浅色和深色 `01b-home-recommended.png` 中，顶部 Shorts 与下方 2 列网格的**全部缩略图同样处于转圈占位态**，仅标题/频道/角标加载成功。问题在图片加载链路或模拟器网络，并非搜索页独有。 |
| **P11** | **有误**：称 SponsorBlock 右侧值是「蓝色小字 + 上下箭头」且行高不同 | 全分辨率 `04-settings-scroll-3/4` 中，右侧 `Skip` / `Show Toast` / `Nothing` 为标准灰色次级文字（`.secondary`），字号与行高和 `Theme`/`Thumbnails` 一致。真正的问题是：**9 个分类全部平铺在根设置页**（导致 Settings 长达 6 屏）且 `Outro/Credits` 的深蓝圆点在深色 `#1C1C1E` 上几乎看不见。 |
| **P01** | **不完整**：未定位成因，仅标注待真机核实 | `TabBarLiquidGlassConfigurator.swift` 直接修改了 `UITabBar.standardAppearance`，而 iOS 26 悬浮 Liquid Glass 标签栏上下留有透明外边距；列表滚到底部悬浮胶囊下方时，图标行上缘处于胶囊边缘/安全区交界，易被底层 `Form` 截获或产生强烈折射干扰。 |
| **P03** | **不完整**：只列了 3 种选中态 | 实际有 **4 套视觉语言**：Home 黑/白实心胶囊、Library 分段控件、底部玻璃胶囊 + 蓝图标、`SearchFilterSheet` 蓝色勾选。另 `RSSFeedsView` 又自建了一套内联顶栏。 |
| **P05 / P06** | **遗漏架构与排版 Bug** | ① `LibraryView` 与 `HomeView` 重复写了**两套不同样式**的 Subscriptions 空态（前者缺副文案、主文案灰色；后者有副文案、主文案主色）；② 两者都漏了水平 padding，文案紧贴屏幕左右边；③ LibraryView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Common/LibraryView.swift#L341-L343`) 用 `NavigationLink` 推入自带 `NavigationStack` 的 SignInView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Common/SignInView.swift#L26`)，违反「禁止嵌套 `NavigationStack`」规则。 |
| **深色遗漏** | P01–P11 未审查深色截图 | 深色下存在多处高优缺陷：`#000000` 纯黑底配 `#1C1C1D` 占位无边界、`.tertiary` 观看数对比度仅 **2.27:1**、Shorts 底部渐变完全融入黑底、`PINKeypadView` 数字键因 `.secondary` 继承蓝色 tint 变成低对比度蓝底蓝字。 |

---

## 1. 逐屏评审（浅色 + 深色）

### S01 · Home 未登录空态（`01a-home-signin-empty`）
- **1) 游客冷启动落入空白死胡同** `[High]`
  - **(a) 现象**：默认选中 `Home` chip，占满全屏的只有灰色图标 + `"Sign in to see your feed"` + 蓝色 `Sign In` 按钮，明明隔壁 `Recommended` 有游客可看视频流。
  - **(b) 伤害**：未登录用户首屏无内容可看，误以为必须登录才能用。
  - **(c) 修复**：未登录时在 `Home` 直接展示 `Recommended` 热门流 + 顶部可关闭的紧凑 Sign-in 横幅（复用 BrowseView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/BrowseView.swift#L126-L148`) 已有 `guestBanner` 思路，高度 ≤56pt），或未登录默认选中 `Recommended`。
- **2) 顶部分区条右侧硬裁切且无品牌/导航锚点** `[Med]`
  - **(a) 现象**：`His` 在右边缘被硬切，无渐隐；顶栏无 App 标识/账号入口/搜索快捷入口，导航栏被 `.toolbar(.hidden)` 隐藏（HomeView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Home/HomeView.swift#L114`)）。
  - **(b) 伤害**：视觉像半成品；用户不易感知芯片条还可继续右滑。
  - **(c) 修复**：右侧加 24pt 宽线性渐隐遮罩（`mask`）；将顶栏芯片与上方轻量 44pt Header（Logo + Sign In 头像占位）配对，或在芯片条高度固定 44pt、内边距 `horizontal: 12, vertical: 7`、圆角 `8pt`（对齐 YouTube 风格）。
- **3) 主按钮与空态文案对比度不足** `[Med]`
  - **(a) 现象**：`Sign In` 为 iOS 系统蓝（浅 `#007AFF` / 深 `#0A84FF`）配白字，实测对比度仅 **4.02:1**（浅）和 **3.65:1**（深），均未达 WCAG AA（4.5:1）；空态标题用 `.secondary` 灰色，浅色下 `#8A8A8E` on `#FFFFFF` 仅 **3.45:1**。
  - **(b) 伤害**：弱视或强光下按钮文字与提示语不够清晰，主次层级扁平。
  - **(c) 修复**：主标题改用 `textPrimary`（`#0F0F0F` / `#F1F1F1`），副说明用 `textSecondary`（`#606060` / `#AAAAAA`）；主 CTA 改用高对比度单色胶囊（浅底 `#0F0F0F`+白字 **19.17:1**，深底 `#F1F1F1`+黑字 **16.97:1**）或 `accentBlue`（见第 5 节）。

### S02 · Home Recommended（`01b-home-recommended`）
- **1) 深色模式下卡片边界消失、可点区不明确** `[High]`
  - **(a) 现象**：深色背景 `#000000`，视频占位框是 `Color.secondary.opacity(0.2)` ≈ `#1C1C1D`（与纯黑对比度仅 **1.23:1**），Shorts 占位框 `#151516`（**1.15:1**）加底部 75% 黑色渐变后下半截完全融进黑底；卡片无背景容器、无描边、无 `...` 菜单按钮、无按压态。
  - **(b) 伤害**：整屏像悬浮在黑洞里的零散文字和转圈图标，用户分不清点图、点标题还是点频道能播放（详见第 2 节）。
  - **(c) 修复**：背景改 `#0F0F0F`；占位底改 `#272727` + 1pt `#FFFFFF14` 内描边 + 居中 `play.rectangle` 弱图标；使用 `Button` + 按压态替代裸 `.onTapGesture`；移除 Shorts 顶部固定定位（见下条）。
- **2) 顶部 Shorts 行固定锁死在 `ScrollView` 外，吞噬上半屏** `[High]`
  - **(a) 现象**：HomeView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Home/HomeView.swift#L539-L567`) 将 `ShortsRowSection`（高 `120 × 16/9 + 16 ≈ 230pt`）放在主 `ScrollView` 外部固定吸顶，且无 `"Shorts"` 分组标题与底部分隔线；浅色下 ThumbnailFillView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/ThumbnailFillView.swift#L43`) 的 `ProgressView().tint(.white)` 在浅灰底上几乎隐形。
  - **(b) 伤害**：状态栏 + Chip 条 + 吸顶 Shorts 合计占掉 ~345pt，留给下方主视频列表的可视高度不足半屏；浅色下白色转圈不可见。
  - **(c) 修复**：把 `ShortsRowSection` 移入 `ScrollView` 内部作为可滚走的 Shelf，顶部增加 `"Shorts"` 标题行（icon + `headline`，高 36pt）与底部分隔；移除 `.tint(.white)` 改用系统默认/语义 `textSecondary`。
- **3) iPhone 竖屏默认 2 列网格导致标题截断、双角标挤压、观看数几乎不可读** `[High]`
  - **(a) 现象**：AppSettings.swift (`SmartTubeIOS/Sources/SmartTubeIOSCore/AppSettings.swift#L291`) 默认 `gridColumnsPortrait = 2`。在 402pt 宽屏幕上单列缩略图仅 ~179pt 宽，左下 `2 years ago` + 右下 `3:51` 两个黑底角标（VideoCardView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/VideoCardView.swift#L434-L440`)）挤占大半底部宽度，在深色占位框上像黑块缺口；标题 2 行即截断；观看数 `.foregroundStyle(.tertiary)` 对比度深色 **2.27:1**、浅色 **1.75:1**。
  - **(b) 伤害**：无法完整读懂视频标题；视觉拥挤；观看数严重违反 WCAG AA。
  - **(c) 修复**：iPhone 竖屏默认改为 **1 列全宽卡片**（类似官方 YouTube，保留设置中改 2 列选项；iPad/横屏保持多列）；移除缩略图左下角的 `uploadDateLabel` 角标，将其合并至频道下方元数据行：`频道名 · 128.4M views · 2 years ago`，统一用 `textSecondary`（`#606060` / `#AAAAAA`）。
- **4) 底部视频卡片穿透悬浮玻璃 Tab Bar** `[Med]`
  - **(a) 现象**：列表底部的视频标题和角标直接透出底部悬浮 Tab Bar 胶囊，产生扭曲重影。
  - **(b) 伤害**：底部视觉杂乱，干扰标签文字阅读。
  - **(c) 修复**：在深/浅色下提供更稳健的 Tab Bar 底部渐隐遮罩或将默认 `disableLiquidGlass` 评估调整（详见第 3 节）。

### S03 · Home Subscriptions（`01c-home-subscriptions`）
- **1) 标题文案无左右边距，顶死屏幕左右边缘** `[High]`
  - **(a) 现象**：`"Follow channels to see their latest videos here"` 左右两侧距离屏幕边界几乎为 0pt（HomeView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Home/HomeView.swift#L748-L788`) 缺 `.padding(.horizontal, 24)`）。
  - **(b) 伤害**：排版破版，显得粗糙。
  - **(c) 修复**：空态容器统一加 `.padding(.horizontal, 32)` 并复用单一 `EmptyStateView` 组件。
- **2) 选中 Subscriptions 后顶部芯片条自动居中跳变** `[Med]`
  - **(a) 现象**：HomeView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Home/HomeView.swift#L198-L200`) 在每次 `selectedSection` 变化时执行 `proxy.scrollTo(section.id, anchor: .center)`，导致点击 `Subscriptions` 后 `Home` 直接滚出左屏，右侧 `Play` 被截断。
  - **(b) 伤害**：用户刚点完一个芯片，整条芯片位置发生位移，想切回 `Home` 时目标消失，极易误触（P04 已印证）。
  - **(c) 修复**：仅在「手势横滑/外部 DeepLink 切换且目标芯片当前不可见」时才触发滚动，且仅滚入视口而非强制 `.center`。
- **3) 空态 CTA 引导与用户心智脱节** `[Med]`
  - **(a) 现象**：游客在 Subscriptions 页只看到 `Search` 按钮，没有 `Sign In` 入口（尽管已登录 YouTube 的用户需要的是登录同步订阅，而不是手动逐个搜频道 Follow）。
  - **(b) 伤害**：有 Google 账号的用户在订阅页找不到登录入口。
  - **(c) 修复**：主按钮提供 `Sign In`（同步订阅），次按钮提供 `Search Channels`（本地游客关注）。

### S04 · Sign In 连接中（`01d-signin-sheet`）
- **1) 全屏 Sheet 仅居中一个小转圈，且无超时/取消反馈** `[Low]`
  - **(a) 现象**：大面积纯白/深灰 `#1C1C1E` 空白，只有 `ProgressView` + `"Connecting to Google..."`；右上角可见底层首页芯片的微小溢出角（浅/深图右上角均有半个字母露出）。
  - **(b) 伤害**：等待数秒时无进度预期；网络受阻时用户只能干等。
  - **(c) 修复**：改为 `.presentationDetents([.medium])` 或在加载态展示设备码登录的骨架屏/简要步骤说明；增加 15s 超时重试提示。
- **2) Cancel 按钮在 iOS 26 玻璃样式下缺少明确主色区分** `[Low]`
  - **(a) 现象**：左上角 `Cancel` 在浅色/深色均为黑/白字无边框感胶囊，与标题视觉权重接近。
  - **(b) 伤害**：次级关闭操作不够直观（可接受，优先度低）。
  - **(c) 修复**：保持标准 `.cancellationAction`，无需额外自定义，只需确保 sheet 背景色统一为 `surfaceElevated`。

### S07 · Search 推荐搜索词（`02a-search-empty`）
- **1) `"Clear History"` 行分隔线错位对齐文字起始处** `[Med]`
  - **(a) 现象**：深色 `02a-search-empty` 中，红色 `"Clear History"` 居中显示，但其下方列表分隔线从字母 `C` 下方（约屏幕 39% 处）才开始画，左半段缺失（SearchView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Search/SearchView.swift#L249-L255`)）。
  - **(b) 伤害**：明显的 SwiftUI `List` 默认 `listRowSeparator` 对齐瑕疵。
  - **(c) 修复**：将 `"Clear History"` 移至 `Recent` 的 `Section` header 右侧作为小号次级按钮（对齐官方与常见 iOS 习惯），省去一整行与错位分隔线。
- **2) 搜索框内过滤图标位置与对比度不佳** `[Med]`
  - **(a) 现象**：过滤图标（`line.3.horizontal.decrease.circle`）嵌在搜索框内部最右端，深色下搜索框底色 `Color.secondary.opacity(0.12)` ≈ `#121213` 贴近 `#000000` 纯黑背景（对比度 **1.12:1**），搜索框轮廓几乎看不见。
  - **(b) 伤害**：深色下输入框像悬空文字，缺乏输入容器识别度；未搜索前就出现过滤按钮意义不明。
  - **(c) 修复**：搜索框底色改为 `surfaceContainer`（浅 `#F2F2F2` / 深 `#272727`，深色与 `#0F0F0F` 区分明确）；将过滤按钮移出输入框外右侧作为独立 44×44pt 按钮（或仅在有结果时展示）。
- **3) 硬编码过时推荐词（`"music 2025"`）且底部行被 Tab Bar 遮挡折射** `[Low]`
  - **(a) 现象**：推荐词列表中含 `"music 2025"`（2026 年已过时）；深色下第 10 项 `"gaming highlights"` 压在悬浮 Tab Bar 后面发生扭曲重叠；每行右侧 `arrow.up.left` 按钮未设置最小 44pt 点击区，仅 `.font(.caption)` 大小。
  - **(b) 伤害**：显得应用未维护；右侧填入箭头极难精准点中（误触发整行搜索）。
  - **(c) 修复**：移除硬编码年份（改为 `"music"` 或拉取热词）；右侧填入箭头按钮外加 `.frame(width: 44, height: 44)` 独立点击区；为 `List` 底部确保安全区留白。

### S08 · Search 搜索结果（`02b-search-results`）
- **1) 输入框内 Clear (`×`) 与 Filter 图标紧挨，极易误触** `[High]`
  - **(a) 现象**：SearchView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Search/SearchView.swift#L97-L117`) 中清除按钮和过滤按钮都在搜索框内部，中间仅 `8pt` 间距且无 44pt 扩展热区。
  - **(b) 伤害**：想清空搜索词时手指极易误点右侧 Filter 弹出过滤面板。
  - **(c) 修复**：Filter 按钮移至搜索框外部右侧（`HStack` 中 `[搜索框] 12pt [Filter 44×44pt]`），搜索框内只保留 `×` 清除按钮。
- **2) 2 列窄卡片 + 占位图失败后变无任何标识的灰块** `[High]`
  - **(a) 现象**：浅色 `02b` 第一张（`SANTA ADLEY`）与第六张（`MYSTERY CAFE`）缩略图所有 fallback 失败后，转圈消失，只剩一块空白纯灰矩形（VideoCardView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/VideoCardView.swift#L583`)）；深色下双列标题全部截断、观看数 `.tertiary`（**2.27:1**）几乎隐形、无频道头像与 `...` 菜单入口。
  - **(b) 伤害**：搜索结果最需要靠标题与封面做决策，2 列布局严重降低信息辨识度；空白灰块让用户怀疑卡死或不可点。
  - **(c) 修复**：搜索结果默认采用 **1 列全宽视频卡片**（与官方 YouTube 一致）；失败占位态显示 `photo` / `play.slash` 弱图标而非纯色块；缩略图上仅保留右下时长角标，上传时间移入元数据行。
- **3) 缺少快捷筛选芯片行与键盘收起冲突风险** `[Med]`
  - **(a) 现象**：当前只有在弹窗选了非默认筛选项后才出现 `filterChipsRow`；且 SearchView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Search/SearchView.swift#L207`) 在整个结果 `ScrollView` 上挂了 `.onTapGesture { isSearchFocused = false }`。
  - **(b) 伤害**：搜索后要改按「最新/观看数/Shorts」筛选必须点小图标开弹窗再点 Apply（3 步）；外层 `.onTapGesture` 存在与子卡片点击手势竞争的隐患。
  - **(c) 修复**：结果页顶部常驻横向快捷筛选芯片（`All`, `Videos`, `Shorts`, `Upload date`, `Filters` 图标）；移除外层 `.onTapGesture`，依赖已有的 `.scrollDismissesKeyboard(.immediately)` 即可。

### S09 · Search filters 面板（`02c-search-filter`）
- **1) 底部 `Reset` 按钮悬空压在 `Anytime` / `Last hour` 选项行正中** `[High]`
  - **(a) 现象**：SearchView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Search/SearchView.swift#L427-L430`) 将 `Reset` 放入 `ToolbarItem(placement: .bottomBar)`。在 iOS 26 Liquid Glass 半屏 Sheet 中，它渲染成一枚悬浮玻璃胶囊，直接遮挡 `Upload date` 分组内的选项文字；禁用态在浅色毛玻璃上更显浑浊。
  - **(b) 伤害**：用户看不清底部选项，滚动时视觉严重遮挡。
  - **(c) 修复**：移除 `.bottomBar` 中的 `Reset`，改为在 `Form` 顶部导航栏左侧（有改动时显示 Reset，否则 Cancel）或放在 `Form` 末尾独立 `Section` 的 `Reset Filters` 行。
- **2) 半屏高度下 4 组 inline Picker 无法一屏看完且无滚动提示** `[Med]`
  - **(a) 现象**：`Sort by`（4 行）+ `Upload date`（被截断）+ `Type` + `Duration` 全部使用 `.pickerStyle(.inline)` 展开，半屏 `.medium` detent 只看得到前 1.3 组。
  - **(b) 伤害**：用户甚至不知道下方还有 Type 和 Duration 两个过滤维度。
  - **(c) 修复**：默认直接以 `.large` 弹出，或把 4 个维度改为紧凑的 `Picker(..., .menu)` / 单行横向 Chip 组，一屏展示全部 4 个筛选维度（仅需 ~340pt 高度）。

### S10–S12 · Library（Subs / History / Playlists：`03a`, `03b`, `03c`）
- **1) Subs 空态文案贴边且与 Home · Subscriptions 视觉/信息不一致** `[High]`
  - **(a) 现象**：`03a`（LibraryView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Common/LibraryView.swift#L305-L319`)）文案 `"Follow channels to see their latest videos here"` 顶到左右屏幕边缘、用灰色 `.headline` 且缺副标题；而 `01c`（Home）同一空态却用主色 `.title3` + 副标题 `"Search for a channel and tap Follow."`。
  - **(b) 伤害**：同一概念在两个 Tab 长得不一样，且文案贴边显得粗糙。
  - **(c) 修复**：抽离统一 `AppEmptyStateView(symbol:title:subtitle:primaryAction:secondaryAction:)`，强制 `.padding(.horizontal, 32)`。
- **2) History / Playlists 的 Sign In 触发嵌套 `NavigationStack`** `[High]`
  - **(a) 现象**：LibraryView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Common/LibraryView.swift#L341-L343`) 用 `NavigationLink("Sign In") { SignInView() }`，而 `LibraryView` 已位于 `MainTabView` 的 `NavigationStack` 中，且 `SignInView` 内部第 26 行又包了一层 `NavigationStack`。
  - **(b) 伤害**：违反 SwiftUI 与项目架构规则（禁止嵌套 `NavigationStack`），导致导航栏双层错乱、与其他入口的 `.sheet` 模态行为不一致。
  - **(c) 修复**：改为 `@State private var showSignIn = false` + `Button("Sign In") { showSignIn = true }` + `.sheet(isPresented: $showSignIn) { SignInView() }`。
- **3) 顶部分段控件（Segmented Control）与 Home 芯片条视觉语言割裂且空间紧绷** `[Med]`
  - **(a) 现象**：4 个分段等宽排满屏宽（`Subs` / `History` / `Playlists` / `RSS Feeds`），在非 App Store 构建启用 `Downloads` 时会变成 5 段更易截断；且和 Home 的实心胶囊芯片属于完全不同的筛选视觉语言（P03）。
  - **(b) 伤害**：同为二级内容切换，Home 与 Library 交互与外观割裂；小屏或大字号（Dynamic Type）下 `RSS Feeds` 极易被截断为 `RSS...`。
  - **(c) 修复**：改为与 Home 统一的横向胶囊芯片条（或改用官方 YouTube「You」页的纵向分组预览结构，见第 4 节）。

### S13 · Library · RSS Feeds（`03d-library-rss`）
- **1) 顶部出现双层重复标题（分段控件 `"RSS Feeds"` + 内联栏 `"RSS Feeds"`）** `[Med]`
  - **(a) 现象**：分段控件已高亮 `"RSS Feeds"`，紧接其下 RSSFeedsView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/RSS/RSSFeedsView.swift#L26-L47`) 又画了一整条 `"RSS Feeds"` 标题栏 + 分隔线。
  - **(b) 伤害**：冗余占用 ~44pt 垂直空间，且在 4 个分段中唯独 RSS 多出一条次级栏，切换时页面结构跳动。
  - **(c) 修复**：恢复 Library 页标准 Navigation Bar（显示大标题/内联标题 `"Library"`），将 Manage / Add RSS 按钮放到右上角 `ToolbarItem`（仅在选中 RSS 时显示），删除内联重复标题栏。
- **2) 管理/添加图标间距过窄且热区偏小** `[Med]`
  - **(a) 现象**：右上角 `list.bullet.indent` 与 `+` 两个蓝色图标直接放进默认 `HStack`（间距仅 8pt，图标本体 ~18pt，无 44×44pt 热区）。
  - **(b) 伤害**：手指极易点错；`list.bullet.indent` 图标表意不直观（不像「管理订阅源」）。
  - **(c) 修复**：改用标准 `ToolbarItemGroup`（自动提供 44×44pt 热区与标准间距），图标改为 `slider.horizontal.3` 或带文案的 `"Manage"` 按钮 + `"plus"`。

### S14–S15 · Settings 顶部与长列表（`04-settings-top`, `04-settings-scroll-1..6`）
- **1) 隐藏导航栏导致滚动内容直接与系统状态栏（时间/Wi-Fi/电量）重叠** `[High]`
  - **(a) 现象**：`04-settings-scroll-1..6` 全系列浅/深色中，`Theme`、`Accent Color`、`Sponsor`、`Self-Promotion`、`Highlight`、`Excluded Channels` 与左上角 `13:50` 和右上角 Wi-Fi/电量图标严重叠字。源码 SettingsView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Settings/SettingsView.swift#L61-L63`) 用 `#if !os(macOS) .toolbar(.hidden, for: .navigationBar)` 误伤了 iOS（注释写明本是为 tvOS `#102` 避坑）。
  - **(b) 伤害**：严重的视觉穿帮，无法辨认顶部行与状态栏信息。
  - **(c) 修复**：条件改为 `#if os(tvOS)`，在 iOS 上恢复 `.navigationTitle("Settings")` 与 `.navigationBarTitleDisplayMode(.large)`，由系统自动处理顶部安全区与滚动毛玻璃顶栏。
- **2) 悬浮 Tab Bar 穿透与点击穿透（P01）** `[High]`
  - **(a) 现象**：`04-settings-top` 与 `scroll-1..5` 中，Settings 表单卡片、开关和蓝点从悬浮玻璃 Tab Bar 后面透出变形；点 Tab Bar 图标行曾命中底层 `Accent Color` 弹出菜单。
  - **(b) 伤害**：切 Tab 时误改设置或误弹菜单。
  - **(c) 修复**：见第 3 节（检查 `TabBarLiquidGlassConfigurator` 与 iOS 26 悬浮 Tab Bar 行为，或给 Settings 底部增加显式 `safeAreaPadding(.bottom, 12)` + 使用系统默认不篡改 `UITabBarAppearance` 的配置）。
- **3) 单页平铺 6 屏设置项，信息层级扁平 + 多处细节错误** `[Med]`
  - **(a) 现象**：
    - `Interface` 13 行、`SponsorBlock` 11 行全部直接展开，总长 6 屏。
    - `About` 中 `"Restart the app for this to take effect."` 被做成了带上下分隔线的独立列表行（`04-settings-scroll-6`），而非附属于开关的 `Section` footer 或副标题。
    - `Send Diagnostic Report` 在 `Disable Analytics` 开启时已被 `.disabled(true)`，但在 `04-settings-scroll-6` 浅/深色中图标仍呈亮蓝、文字呈纯白/纯黑，**无任何禁用置灰视觉反馈**（用户点不动以为卡死）。
    - `Reset All Settings` 直接调用 `store.reset()`（SettingsView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Settings/SettingsView.swift#L473`)），**没有任何二次确认弹窗**，且紧挨诊断按钮下方。
    - 文案大小写不统一：`Autoplay next video` / `Hide Most Relevant section` vs `Background Playback` / `Hide Watched Videos`；`Outro/Credits` 深蓝点在深色 `#1C1C1E` 上对比度极低。
  - **(b) 伤害**：寻找设置成本高；误触 `Reset All Settings` 会瞬间清空全部配置与屏蔽列表；禁用按钮无视觉提示造成困惑。
  - **(c) 修复**：① 将 `SponsorBlock` 分类列表与 `Interface` 高级过滤拆入二级 `NavigationLink` 子页（根页仅留总开关 + 摘要计数）；② `Restart...` 移作开关行内副标题或 `Section` footer；③ 禁用态显式施加 `.opacity(0.4)` 并附说明；④ `Reset All Settings` 必须加 `.confirmationDialog` 二次确认；⑤ 统一 Title Case 标题规范。

### S20 · Accent Color 菜单（`04c-settings-accent-menu`）
- **1) `Default` 与 `Blue` 视觉完全重复且菜单过长压住底部 Tab Bar** `[Low]`
  - **(a) 现象**：下拉菜单 11 项几乎铺满屏幕高度，底部 `Pink` 直接压在 Tab Bar 图标上方；`Default` 的蓝点与 `Blue` 的蓝点一模一样（因为 Contents.json (`SmartTubeApp/Smart Tube/Assets.xcassets/AccentColor.colorset/Contents.json`) 为空，fallback 为系统蓝）。
  - **(b) 伤害**：用户看不出 `Default` 和 `Blue` 的区别；菜单过长且在非滚动位置触发时遮挡半屏。
  - **(c) 修复**：若采纳第 5 节的 YouTube 品牌设计系统，将 `Default` 命名为 `"YouTube (Default)"`（展示品牌红/蓝配色点），或改用 2 行色块网格 Picker（或二级选择页），不再用 11 项长弹窗菜单。

### S17 · Set PIN 家长锁（`05-settings-set-pin`）
- **1) 深色/浅色数字键盘错误继承蓝色 tint，深色按键边界几乎不可见** `[High]`
  - **(a) 现象**：PINKeypadView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Settings/PINKeypadView.swift#L95-L102`) 未给按钮设 `.foregroundStyle(.primary)`，导致数字继承 `.tint` 蓝色，同时 `.background(Circle().fill(.secondary.opacity(0.15)))` 中的 `.secondary` 解析为「蓝色前景的次级色」！于是浅色下出现怪异淡蓝圈 + 蓝字，深色下变成暗藏青圈（`#16222E`）压在 `#1C1C1E` 底上（圆形轮廓对比度仅 **1.06:1**，几乎看不见按钮边缘），蓝字 `#0A84FF` 在 `#16222E` 上对比度约 **4.39:1**（边缘不达 AA）；若用户把 Accent Color 改成 Yellow，整个键盘会变成难以辨认的黄底黄字。
  - **(b) 伤害**：数字键边界模糊、触控目标不明确，与系统锁屏 PIN 键盘预期相悖。
  - **(c) 修复**：数字文本与删除图标显式设置 `.foregroundStyle(ThemeColor.textPrimary)`（`#0F0F0F` / `#F1F1F1`），按钮底圆改用中性色 `ThemeColor.surfaceContainer`（浅 `#F2F2F2` / 深 `#2C2C2E`），尺寸扩至 `72×72pt`（对齐 iOS 锁屏键盘的 75pt 规格），并增加按下态背景高亮。
- **2) 缺少导航标题与步进提示，且后台页面状态栏穿帮透出** `[Low]`
  - **(a) 现象**：Sheet 顶栏只有 `Cancel`，无标题（如 `"Set PIN"`）；无「Step 1 of 2」提示；顶部露出的 Settings 页依然有文字与时间重叠。
  - **(b) 伤害**：用户不知道还需确认一次。
  - **(c) 修复**：为 `ParentalControlsSheet` 添加 `.navigationTitle("Set PIN")` + `.navigationBarTitleDisplayMode(.inline)`，副标题标明 `"Enter a 4-digit PIN to lock Settings"`。

### S19 · Excluded Channels（`05b-settings-excluded-channels`）
- **1) `ContentUnavailableView` 被塞进 `List`，缩成贴顶卡片而非居中空态** `[Med]`
  - **(a) 现象**：SettingsView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Settings/SettingsView.swift#L628-L635`) 把 `ContentUnavailableView` 放在 `List { if isEmpty { ... } }` 内部，导致它在屏幕上半部渲染成一个圆角卡片，下半屏（55% 区域）全黑/全灰留白。
  - **(b) 伤害**：视觉重心失衡，与 iOS 原生空列表规范不符。
  - **(c) 修复**：将 `if sortedChannels.isEmpty` 移到 `List` 外层（`if sortedChannels.isEmpty { ContentUnavailableView(...) } else { List { ... } }`）。
- **2) 空列表时右上角仍显示可点的 `Edit` 按钮** `[Low]`
  - **(a) 现象**：列表为 0 条时，右上角仍有启用状态的 `Edit` 按钮。
  - **(b) 伤害**：点击毫无作用，给用户错误预期。
  - **(c) 修复**：仅在 `!sortedChannels.isEmpty` 时渲染 `EditButton()`。

### S16 · Visible Sections（`05c-settings-visible-sections`）
- **1) 功能与状态自相矛盾：`Recommended` 在设置里显示为 `Hidden`，首页却强制可见** `[High]`
  - **(a) 现象**：`05c` 中 `Recommended` 位于 `Hidden` 分组（带绿色 `+`），但 HomeView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Home/HomeView.swift#L60-L64`) 强制在 `Home` 后插入 `Recommended`，所以 `01a`/`01b` 中 `Recommended` 明明可见。
  - **(b) 伤害**：设置项撒谎，用户点 `+` 或试图隐藏它都会产生困惑。
  - **(c) 修复**：要么在 `BrowseSection.defaultSections` 中正式包含 `Recommended` 并允许用户自由排序/隐藏，要么在 `Visible` 组里将其显示为不可移除的锁定项（带锁图标或禁用减号），绝不能把它列进 `Hidden`。
- **2) 标题写着 `"Visible — drag to reorder"`，行内却没有任何拖拽把手** `[Med]`
  - **(a) 现象**：SettingsView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Settings/SettingsView.swift#L562-L585`) 挂了 `.onMove` 但未开启 `EditMode`，行右侧只有红色减号，没有 `≡` 拖拽手柄。
  - **(b) 伤害**：用户看到提示却找不到抓手，只能靠猜长按拖拽。
  - **(c) 修复**：右上角增加 `Edit` / `Done` 切换（或常驻 `.environment(\.editMode, .constant(.active))`），或者每行左侧显示 `line.3.horizontal` 拖拽提示。

---

## 2. 深色模式下「不知道点哪里打开视频」深度诊断

对照 `01b-home-recommended.png`（深色）、`02b-search-results.png`（深色）与 VideoCardView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/VideoCardView.swift`)、BrowseView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/BrowseView.swift`)、ShortsCardView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/ShortsCardView.swift`)，该问题由 **7 个因素叠加造成**：

1. **零按压反馈（最大交互根因）**：BrowseView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/BrowseView.swift#L231`) 和 BrowseView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/BrowseView.swift#L283`) 以及 ShortsCardView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/ShortsCardView.swift#L65`) 全部用裸 `.onTapGesture` 而非 `Button`。手指按下时**没有任何高亮、变暗或缩放反馈**，用户无法确认该区域是否可点。
2. **暗底上缩略图边界几乎消失**：深色背景是纯黑 `#000000`，视频占位框是 `Color.secondary.opacity(0.2)` ≈ `#1C1C1D`（对比度 **1.23:1**），Shorts 是 `0.15` ≈ `#151516`（**1.15:1**）叠加底部 `.black.opacity(0.75)` 渐变后下半部完全消失在黑底里。即便是真实加载出的偏暗视频封面，没有 `1pt` 微弱描边或 `#0F0F0F` 画布分离也会融进背景。
3. **双黑底角标在深色缩略图上产生“缺口错觉”**：`VideoCardView` 同时在左下角放了 `2 years ago`、右下角放了 `3:51`，两者背景均为 `.black.opacity(0.75)`，在深灰占位或暗色调封面上与 `#000000` 页面背景连成一体，破坏缩略图矩形轮廓，让视觉重心被切碎。
4. **卡片缺乏整体归属感（图与文割裂）**：2 列网格下卡片无底色、无分隔、无外框，缩略图底部紧贴 `2 years ago` 黑条，文字直接浮在纯黑底上；用户分辨不清“是一整张卡可点，还是只能点缩略图或只能点标题”。
5. **隐藏的嵌套点击冲突（频道名 vs 整卡）**：VideoCardView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/VideoCardView.swift#L457-L464`) 在 `channelTitle` 上单独挂了 `.onTapGesture` 跳频道页，但频道名没有任何可点样式（无头像、无下划线、无箭头），而它下方 `128.4M views` 用 `.tertiary`（`#47474A` on `#000000`，**2.27:1**）几乎不可见。用户如果点中频道区域会意外跳频道而非播视频，强化了「不知道点哪才能播放」的困惑。
6. **无可见的 `...` 更多操作按钮**：`VideoCardView` 的所有操作（Share、Watch Later、Queue、Open Channel）都藏在不可见的长按 `.contextMenu` 中，卡片上缺少官方 YouTube 右下角标志性的 `⋮` / `...` 图标，既降低了操作可发现性，也少了一个标准的“视频卡片锚点”。
7. **吸顶 Shorts 行混排无标题分隔**：顶部 3 张竖屏 Shorts 既没有 `"Shorts"` 标题也没有分隔线，直接压在 2 列横屏视频上方，整屏同时出现「吸顶横滑竖卡 + 下方竖滑双列横卡」，视觉结构混乱。

### 排序修复清单（按解决“不知道点哪”的直接收益排序）

| 优先级 | 修复项 | 具体落地 |
|---|---|---|
| **1** | **用 `Button` + 自定义 `CardButtonStyle` 替换 `.onTapGesture`** | 按下时提供即时视觉反馈（卡片整体 `opacity(0.88)` 或叠层 `Color.white.opacity(0.08)` + `scaleEffect(0.985)`，响应 <80ms）。 |
| **2** | **iPhone 竖屏默认改为 1 列全宽视频卡片** | 对齐官方 YouTube：全宽 16:9 缩略图 + 下方标题/元数据区形成清晰视觉单元，行间加 `12pt` 间距（或 `1pt` `#FFFFFF14` 分隔），彻底消除双列拥挤与视觉混杂。 |
| **3** | **提升暗色画布层级与缩略图边缘定义** | 主画布 `#0F0F0F`；缩略图占位底 `#272727` + 居中弱化 `play.rectangle` 图标；所有缩略图外层加 `0.5pt` `#FFFFFF1A` 描边（解决暗图/占位融入黑底问题）；失败态显示 `video.slash` 图标不再留空白灰块。 |
| **4** | **移除左下角上传时间角标，仅留右下时长角标** | 缩略图内只保留右下 `3:51`（底色 `rgba(0,0,0,0.82)`，圆角 `4pt`）；`2 years ago` 移至元数据行与频道/观看数同行展示，并全部提升至 `textSecondary`（`#AAAAAA`，对比度 **8.25:1**）。 |
| **5** | **拆分“打开频道”与“播放视频”的明确触控目标** | 卡片主体统一点击播放；频道跳转挂在左侧 36pt 圆形频道头像（或占位首字母圆徽）及右侧显式 `ellipsis` (`⋮`) 菜单中，取消裸 `channelTitle` 文本的隐蔽 `.onTapGesture`。 |
| **6** | **为卡片添加显式 `...` (`ellipsis`) 更多菜单按钮** | 位于标题行右侧（44×44pt 隐形热区，`Menu` 复用 `.contextMenu` 动作），视觉上立即传达「这是一条标准视频项」。 |
| **7** | **取消 Shorts 吸顶，改为可滚走的带标题 Shelf** | 放回 `ScrollView` 内，顶部配 `"Shorts"` 标题与底部 `8pt` 间距分隔；Shorts 卡片统一加 `0.5pt` `#FFFFFF1A` 描边，底部渐变只覆盖底部 40% 高度。 |

---

## 3. 按钮与整体布局评审

| 模块 | 当前问题（截图 + 代码） | 官方 YouTube iOS 做法 | 改进建议 |
|---|---|---|---|
| **底部 Tab Bar** | ① 4 个 Tab（`Home` / `Search` / `Library` / `Settings`）套用 iOS 26 悬浮 Liquid Glass 胶囊；② 底层 Settings 表单与视频卡片穿透胶囊造成严重折射干扰；③ P01：点击图标行时穿透触发底层 `Accent Color` 菜单；④ `TabBarLiquidGlassConfigurator` 每次 `updateUIView` 异步重写 `standardAppearance`/`scrollEdgeAppearance`（TabBarLiquidGlassConfigurator.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/TabBarLiquidGlassConfigurator.swift#L30-L41`)），与 iOS 26 悬浮几何/命中区可能冲突。 | 固定不透明/高不透明度深色（`#0F0F0F`）或纯白（`#FFFFFF`）贴底 Tab Bar（带 1px 顶分隔线），不悬浮、不透字；不含 `Search` 和 `Settings`（搜索在顶栏右上角，设置在 `You` 页右上角齿轮）**[verified: 9to5google.com / bgr.com]**。 | ① **短期止血**：给 Tab Bar 启用稳定背景（或把 `disableLiquidGlass` 默认开启 / 仅在明确开启时应用，避免每次渲染覆盖 `appearance`），排查 P01 点击命中区；② **信息架构优化**：保留 4 Tab 对第三方客户端是合理的（因为无 Create 上传入口，且高频用 Search/Settings），但建议视觉上改为贴底半不透明 bar（`#0F0F0FF2` / `#FFFFFFF2` + 0.5pt 分隔线），消除折射与穿透误触。 |
| **Home 顶部 Chip Strip** | ① 右侧直接硬裁切（`His`），无渐隐提示；② 每次点击触发 `proxy.scrollTo(..., anchor: .center)` 造成整条横跳，容易点错；③ 当前把「顶级分区」（Subscriptions / History / Playlists）全塞进 Chip 条，与 Library 分段控件功能重复。 | 顶栏下方单行横向滚动 Chips，圆角 `8pt`（非全圆胶囊）**[from memory, unverified]**，深色未选 `#272727` / 选中 `#F1F1F1`+黑字，浅色未选 `#F2F2F2` / 选中 `#0F0F0F`+白字 **[verified: themeandcolor.com]**；2025/2026 新版也在顶部提供 `Home` / `Subs` / `Live` / `Music` 导航胶囊 **[verified: 9to5google.com / macobserver.com]**；点击芯片**不会**把整条硬拽居中导致邻近项消失。 | ① 取消点击时的 `anchor: .center` 强制居中（仅手势滑动切出视口时轻滚入屏）；② 右侧加 24pt 渐隐遮罩；③ 圆角改为 `8pt`（或保留统一胶囊，与 Library 统一），高度 `32pt`，内边距 `12×6pt`；④ 避免把 `History`/`Playlists` 同时放在 Home 芯片和 Library 两处。 |
| **Library 分段控件** | ① 使用系统 `SegmentedPickerStyle`，与 Home 的胶囊芯片形成两套互斥视觉语言（P03）；② `RSS Feeds` 子页下方又多出一整条重复标题栏（`03d`）；③ 开启 `Downloads` 时 5 段会过度挤压。 | 官方用「You」Tab 替代旧 Library **[verified: 9to5google.com / bgr.com]**，采用纵向单页总览：账号卡片 → History 横滑行 → Playlists 横滑行 → Downloads/入口列表，点 `"View all"` 进入二级页 **[from memory, unverified]**。 | ① 若保留分段切换，改用与 Home 完全一致的横向 Chip 条（支持 4–5 项且不挤文字）+ 顶部标准 Navigation Bar（放 RSS 的 Manage/`+` 按钮，删掉 `03d` 的重复内联栏）；② 进阶方案：改为「You」式纵览页，大幅减少游客/登录态切来切去的空页面感。 |
| **Sign In / Search / Add RSS CTAs** | ① 全部 `.buttonStyle(.borderedProminent)` 配系统蓝，白字对比度仅 **4.02:1**（浅）/ **3.65:1**（深）不达 AA；② 按钮宽度随文字变化（`Search` 很窄，`+ Add RSS Feed` 很宽），且部分带图标部分不带；③ `LibraryView` 用 `NavigationLink` 推入 `SignInView`（嵌套 `NavigationStack` Bug），与 Home/Settings 的 `.sheet` 不一致。 | 主按钮采用高对比度反色胶囊（浅色 `#0F0F0F` 底白字，深色 `#F1F1F1` 底黑字）或品牌蓝胶囊（浅色 `#065FD4` 白字 / 深色 `#3EA6FF` 黑字）**[verified: themeandcolor.com]**，固定最小高度 `40–44pt`，水平内边距 `20–24pt`。 | 抽离统一 `PrimaryPillButton`：最小高度 `44pt`，水平内边距 `24pt`，配色改用高对比度单色反色胶囊或合规品牌蓝；统一所有 Sign In 入口为 `.sheet`。 |
| **Search 内嵌过滤按钮** | `line.3.horizontal.decrease.circle` 塞在灰色输入框内部右侧，离 `×` 清除键仅 `8pt`，两个图标都没做 44×44pt 独立热区；在空搜索页就展示过滤图标但点击无结果可滤。 | 官方搜索框内只放清除 `×`（以及语音麦克风）**[from memory, unverified]**；过滤入口在搜索框**外部**右上角（`⋮` 菜单 → Search filters）及搜索框下方横向筛选芯片行（`All` / `Shorts` / `Videos` / `Recently uploaded` 等）**[verified: piunikaweb.com / androidauthority.com]**。 | 将 Filter 按钮移出搜索框外右侧，作为独立 `44×44pt` 图标按钮（有激活条件时右上角加红/蓝圆点徽标）；输入态右侧只留 `×` 清除按钮；结果页顶部提供常用横向快捷筛选芯片。 |

---

## 4. 官方 YouTube iOS 布局参考与映射表

> 注：YouTube 移动端持续进行大规模服务端 A/B 测试，2024–2026 年间导航栏和搜索筛选入口发生多次变动，以下标注已核实来源与记忆未核实项。

### 官方 YouTube iOS 核心布局拆解
1. **Bottom Tab Bar**：
   - 2024–2025 经典 5 项结构：`Home` → `Shorts` → `+` (Create) → `Subscriptions` → `You`（旧名 Library）**[verified: 9to5google.com / bgr.com]**。
   - 2026 迭代测试：将 `Subscriptions` 移入顶部横向导航胶囊，底栏精简为 4 项 `Home` / `Shorts` / `+` (Create) / `You` **[verified: thurrott.com / 9to5google.com / indiatimes.com]**。*（注意：该改动处于分批推送与 A/B 阶段，不同账号可能仍见 5 Tab。）*
   - 无独立 Search Tab、无独立 Settings Tab **[verified: bgr.com / 9to5google.com]**。
2. **Top App Bar**：
   - 左侧 YouTube Logo（+ Premium 标识）；右侧依次为 Cast（投屏）、Notifications（铃铛）、Search（放大镜）**[verified: 9to5google.com / bgr.com]**。
3. **Category Chips**：
   - 位于顶栏正下方，横向滚动；选中态反色（深色 `#F1F1F1` 底 + `#0F0F0F` 字；浅色 `#0F0F0F` 底 + `#FFFFFF` 字），未选中态为低对比灰底（深色 `#272727` / 浅色 `#F2F2F2`）**[verified: themeandcolor.com]**。
4. **Video Card Anatomy（iPhone 竖屏 Home & Search）**：
   - **1 列全宽**布局，16:9 缩略图（全宽贴边或 `8–12pt` 圆角，因版本而异）**[verified: androidauthority.com]**。
   - 缩略图内仅保留**右下角时长角标**（半透明黑底白字）及底部 `3pt` 红色观看进度条 **[verified: 9to5google.com / themeandcolor.com]**，不放上传时间 **[from memory, unverified]**。
   - 下方信息区（3 列横排）：**左** 36pt 圆形频道头像 → **中** 视频标题（最多 2 行，Primary 字色）+ 单行元数据 `频道名 · 观看数 · 发布时间`（Secondary 字色）→ **右** `⋮` 溢出菜单按钮（打开 Watch Later / Playlist / Share / Not interested 底部弹窗）**[verified: androidauthority.com / piunikaweb.com]**。
5. **Shorts Shelf**：
   - 作为信息流内的一个**可滚动区块**（非固定吸顶），顶部带红色 Shorts 图标 + `"Shorts"` 标题，内部为 2×2 竖屏网格或横向竖卡，每隔数条长视频出现一次 **[verified: androidauthority.com]**。
6. **Subscriptions / Library（You）结构**：
   - Subscriptions 顶部为已订阅频道的圆形头像横滑栏（点选按频道过滤）+ 排序/类型芯片，下方为单列视频流 **[from memory, unverified]**。
   - You（原 Library）顶部展示用户头像/账号切换 + 右上角 Settings 齿轮，下方纵向排列 History 横滑预览、Playlists 横滑预览、Downloads / Your videos 等列表入口 **[verified: 9to5google.com / bgr.com]**。

### 元素映射与改造建议表

| SmartTube 现有元素 | 官方 YouTube iOS 对应元素 | 建议改动（结合第三方客户端定位） |
|---|---|---|
| 底部 4 Tab：`Home` / `Search` / `Library` / `Settings`（悬浮玻璃胶囊） | `Home` / `Shorts` / `+` / (`Subs`) / `You`（贴底实色/微透栏） | **保留 4 Tab 结构**（SmartTube 无上传需求，保留独立 Search/Settings 反而更高效），但改为**贴底高不透明度 Bar** 解决折射与穿透误触；长期可将 Settings 图标收进顶栏右上角、腾出底栏给 `Subscriptions` 或 `Shorts`。 |
| Home 无顶栏，仅一排分区 Chip 条 | Top App Bar（Logo + Search/Notify）+ 下方 Category Chips | 增加轻量 44pt 顶栏（左侧 SmartTube 标志或当前分区标题，右侧快捷登录/账号头像），下方放 Chip 条；去除点击强制居中跳变，加右侧渐隐。 |
| `VideoCardView` 默认 2 列网格、无头像、左下角放发布时间、无 `⋮` 按钮、无按压态 | 1 列全宽 16:9 卡片、仅右下时长角标、左头像 + 2 行标题 + 合并元数据行 + 右 `⋮` 按钮 | iPhone 竖屏默认改 **1 列**；移除左下角时间角标并入元数据行；加 `Button` 按压态；加显式 `ellipsis` 菜单按钮；**工程提示**：Video.swift (`SmartTubeIOS/Sources/SmartTubeIOSCore/Video.swift#L6-L52`) 目前无 `channelAvatarURL` 字段，首期可用 32–36pt 频道首字母圆徽占位，二期再在 InnerTube 解析层补充头像 URL。 |
| 顶部固定吸顶 `ShortsRowSection`（无标题） | 信息流内可滚动 Shorts Shelf（带标题与图标） | 移入 `ScrollView` 内，加 `"Shorts"` 标题行与底部分隔，释放上半屏 230pt 空间。 |
| `SearchView` 搜索框内嵌 Filter 图标 + 2 列结果 + 半屏 inline Filter Sheet | 搜索框外 Filter 入口 + 快捷过滤芯片 + 1 列结果 | Filter 按钮移出搜索框外右侧（44×44pt）；结果改 1 列；Filter Sheet 改默认 `.large` 或紧凑行，移除遮挡选项的 `.bottomBar` `Reset`。 |
| `LibraryView` 顶部分段控件 + `RSSFeedsView` 重复内联栏 | `You` 页纵向总览 + 顶栏操作按钮 | 恢复标准 Navigation Bar 承载 RSS 操作按钮，删重复内联栏；分段控件统一替换为与 Home 同款的横向 Chip 条。 |
| `SettingsView` 隐藏导航栏 + 6 屏平铺表单 | `You` 页右上齿轮进入的分组设置列表（带清晰导航栏） | 恢复 iOS 导航栏与大标题 `"Settings"`；将 SponsorBlock 9 分类与 Interface 高级项折叠入二级页。 |

---

## 5. 色彩与 Design System 方案

### 5.1 当前代码库的“设计系统”现状
检查源码后发现，当前项目**几乎没有设计系统抽象**：
- **无集中色彩 Token**：全工程散落 `Color.primary`、`Color.secondary.opacity(0.12 / 0.15 / 0.2 / 0.3)`、`.tertiary`、`.black.opacity(0.75)`、`.red`、`.green`。
- **无 Asset 色彩定义**：SmartTubeIOS/Package.swift (`SmartTubeIOS/Package.swift#L44-L48`) 未包含 `Assets.xcassets`；App 层的 AccentColor.colorset/Contents.json (`SmartTubeApp/Smart Tube/Assets.xcassets/AccentColor.colorset/Contents.json`) 是空壳模板，因此 AppSettings.swift (`SmartTubeIOS/Sources/SmartTubeIOSCore/AppSettings.swift#L207-L209`) 的 `.system` 默认落回 iOS 系统蓝（`#007AFF` / `#0A84FF`）。
- **已有的唯二集中点**：SF Symbols（`AppSymbol`）与设置中的 `ThemeName` / `AccentColorChoice`（经 RootView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/RootView.swift#L47-L48`) 注入全局 `.tint` 与 `.preferredColorScheme`）。

### 5.2 Accent 决策：系统蓝 vs YouTube 红 vs 混合方案（WCAG 2.1 对比度计算）

> 计算基准：WCAG 2.1 相对亮度公式（AA 普通文本 ≥ **4.5:1**，大号文本/UI 图标 ≥ **3.0:1**，AAA ≥ **7.0:1**）。

| 候选配色组合 | 浅色实测对比度 | 深色实测对比度 | 结论 |
|---|---|---|---|
| **现状：iOS 系统蓝填底 + 白字**（`#007AFF` / `#0A84FF`） | `#FFFFFF` on `#007AFF` = **4.02:1** ❌ | `#FFFFFF` on `#0A84FF` = **3.65:1** ❌ | 浅/深主按钮均未达 AA 4.5:1，且无 YouTube 品牌辨识度。 |
| **纯 YouTube 红作全局 Accent**（`#FF0000` 或 `#FF0033` **[verified: 9to5google.com]**） | `#FFFFFF` on `#FF0000` = **4.00:1** ❌<br>`#FF0033` on `#FFFFFF` = **3.96:1** ❌ | `#FF0000` on `#0F0F0F` = **4.79:1** ✅<br>`#FF0000` on `#212121` = **4.03:1** ❌ | 纯红做全局 `.tint` 会导致 Settings 链接、按钮、禁用态和删除按钮（破坏性红色）语义冲突，且浅色/深色浮层均不达 AA。 |
| **推荐：YouTube 混合三轨方案（Hybrid）**<br>1) **单色高对比主控**（芯片/主 CTA）<br>2) **YouTube 交互蓝**（链接/开关/选中态）<br>3) **YouTube 品牌红**（仅限品牌/LIVE/进度条/红点） | `#FFFFFF` on `#0F0F0F` = **19.17:1** ✅<br>`#065FD4` on `#FFFFFF` = **5.84:1** ✅<br>`#FFFFFF` on `#CC0000` = **5.89:1** ✅ | `#0F0F0F` on `#F1F1F1` = **16.97:1** ✅<br>`#3EA6FF` on `#0F0F0F` = **7.40:1** ✅<br>`#3EA6FF` on `#212121` = **6.21:1** ✅<br>`#FF4E45` on `#212121` = **4.93:1** ✅ | **全量通过 WCAG AA（核心文字达 AAA）**，与官方 YouTube iOS 视觉体系一致，且不与 `Destructive` 红色冲突。 |

**结论**：采用 **Hybrid 方案**。
- **主 CTA & 选中态芯片**：沿用官方高对比度单色反色（浅底 `#0F0F0F`+白字，深底 `#F1F1F1`+黑字），保留“黑/白实心芯片”的现有正确方向，并扩展到空态主 CTA。
- **全局交互 `.tint`（链接、勾选、聚焦）**：将 `AccentColorChoice.system` 的默认色从系统蓝调整为 **YouTube Blue**（浅 `#065FD4` / 深 `#3EA6FF`），同时保留用户自定义其他 Accent Color 的设置项。
- **YouTube Brand Red**：**克制使用**，仅用于 App 品牌徽标、播放进度条（`watchProgressBar`）、`LIVE` 角标、Shorts 图标和未读提示点——绝不用于普通按钮和导航文字。

### 5.3 完整 Color Token 表（浅色 + 深色 + WCAG 校验）

*(YouTube 官方参考基准：`#FFFFFF` / `#F2F2F2` / `#0F0F0F` / `#606060` / `#065FD4` 与 `#0F0F0F` / `#212121` / `#272727` / `#F1F1F1` / `#AAAAAA` / `#3EA6FF` **[verified: themeandcolor.com / colorbase.in / colorpalettegenerator.ai]**)*

| Token 名称 | 语义用途 | Light Hex | Dark Hex | 关键对比度（实算） |
|---|---|---|---|---|
| `bgPrimary` | 页面主画布（Home/Search/Library） | `#FFFFFF` | `#0F0F0F` | 基准面（告别深色 `#000000` 死黑与 OLED 拖影） |
| `bgGrouped` | Settings 分组表单底色 | `#F2F2F2` | `#0F0F0F` | 与 `surfaceElevated` 形成清晰层级 |
| `surfaceElevated` | 弹窗、Sheet、菜单、Settings 卡片 | `#FFFFFF` | `#212121` | 深色相对 `bgPrimary` 亮度抬升，符合暗色 elevation 规范 |
| `surfaceContainer` | 搜索框、未选中芯片、PIN 按键底、次级胶囊 | `#F2F2F2` | `#272727` | 浅色 `#0F0F0F` on `#F2F2F2` = **17.12:1**；深色 `#F1F1F1` on `#272727` = **13.23:1** |
| `thumbnailPlaceholder` | 视频/Shorts 缩略图占位底色 | `#E5E5E5` | `#272727` | 相对深色 `#0F0F0F` 边缘明显高于原 `#1C1C1D` on `#000000` |
| `borderSubtle` | 缩略图 0.5pt 描边、卡片边界 | `#00000014` (`8%`) | `#FFFFFF1A` (`10%`) | 防止纯黑/纯白封面融入画布 |
| `separator` | 列表分隔线、顶栏/底栏 0.5pt 边界 | `#E5E5E5` | `#3F3F3F` | 深色 `#3F3F3F` on `#0F0F0F` = **1.82:1**（非文本分隔线清晰可见） |
| `textPrimary` | 视频标题、页面标题、芯片文字、PIN 数字 | `#0F0F0F` | `#F1F1F1` | Light **19.17:1** (AAA) · Dark **16.97:1** (AAA) |
| `textSecondary` | 频道名、观看数、发布时间、空态副文、表单值 | `#606060` | `#AAAAAA` | Light on `#FFF` **6.29:1** (AA) / on `#F2F2F2` **5.62:1** · Dark on `#0F0F0F` **8.25:1** (AAA) / on `#212121` **6.93:1** |
| `textMuted` | 仅用于大图标、次级装饰（**禁止用于正文/观看数**） | `#717171` | `#8E8E8E` | Light **4.89:1** · Dark on `#0F0F0F` **5.85:1** |
| `brandRed` | Logo、观看进度条、LIVE 徽标、Shorts 图标 | `#CC0000`（带字）<br>`#FF0033`（纯图形） | `#FF0033`（图形）<br>`#CC0000`（白字 LIVE） | `#FFFFFF` on `#CC0000` = **5.89:1** (AA)；`#FF0033` on `#0F0F0F` = **4.84:1** |
| `accentInteractive` | 默认 `.tint`、文字链接、选中勾选、图标高亮 | `#065FD4` | `#3EA6FF` | Light **5.84:1** (AA) · Dark on `#0F0F0F` **7.40:1** (AAA) / on `#212121` **6.21:1** (AA) |
| `ctaPrimaryBg` / `Fg` | 主行动按钮（Sign In / Search / Add RSS） | `#0F0F0F` / `#FFFFFF` | `#F1F1F1` / `#0F0F0F` | Light **19.17:1** · Dark **16.97:1**（取代不达标的蓝色白字胶囊） |
| `chipSelectedBg` / `Fg` | Home / Library 选中芯片 | `#0F0F0F` / `#FFFFFF` | `#F1F1F1` / `#0F0F0F` | Light **19.17:1** · Dark **16.97:1** |
| `chipUnselectedBg` / `Fg` | Home / Library 未选中芯片 | `#F2F2F2` / `#0F0F0F` | `#272727` / `#F1F1F1` | Light **17.12:1** · Dark **13.23:1** |
| `scrimBadgeBg` / `Fg` | 缩略图右下角时长角标 | `#000000CC` (`80%`) / `#FFFFFF` | `#000000D9` (`85%`) / `#FFFFFF` | 纯白文字在 80%+ 黑底上 ≥ **14:1** |
| `errorDestructive` | Clear History、Sign Out、Reset、PIN 错误 | `#CC0000` | `#FF4E45` | Light on `#FFF` **5.89:1** (AA) · Dark on `#212121` **4.93:1** (AA) |

### 5.4 SwiftUI 落地方式与代码归属
- **Asset Catalog vs 代码常量**：推荐采用 **SwiftUI 代码常量（`UIColor { traits in ... }` 动态色封装，macOS 用 `NSColor(name:dynamicProvider:)`，tvOS 同 `UIColor`）**，而不是拆成 20 个 `.colorset` JSON 文件夹。原因：
  1. `SmartTubeIOS` 是多平台 Swift Package（iOS / macOS / tvOS），且当前 Package.swift (`SmartTubeIOS/Package.swift#L44-L48`) 无 `Assets.xcassets`；代码动态色天然跨 3 端、零 Xcode `.pbxproj` 改动（避开禁止手改 `project.pbxproj` 的钩子）、Code Review 直接看到精确 Hex。
  2. 保持 `SmartTubeIOSCore` 纯 Foundation，**绝不把任何 `Color` 代码放进 `SmartTubeIOSCore`**。
- **建议目录与文件**：
  - `SmartTubeIOS/Sources/SmartTubeIOS/DesignSystem/AppTheme.swift`：定义 `enum AppColor`（上表全部 Token）、`enum AppSpacing`（`xs=4, sm=8, md=12, lg=16, xl=24`）、`enum AppRadius`（`badge=4, chip=8, card=10, sheet=16`）。
  - `SmartTubeIOS/Sources/SmartTubeIOS/DesignSystem/AppComponents.swift`：提供 `PrimaryPillButtonStyle`、`VideoCardButtonStyle`（按压态）、`AppEmptyStateView`、`SectionChipBar`（Home 与 Library 共用）。
  - 更新 `AccentColorChoice.system` 映射至 `AppColor.accentInteractive`（而非空壳 `AccentColor.colorset`），并在 SmartTubeApp/Smart Tube/Assets.xcassets/AccentColor.colorset/Contents.json (`SmartTubeApp/Smart Tube/Assets.xcassets/AccentColor.colorset/Contents.json`) 同步写入 `#065FD4` (Any) / `#3EA6FF` (Dark) 供启动页与系统控件继承。

---

## 6. 优先级改进计划（Top 10，按 收益 / 工作量 排序）

| 排序 | 改动项 | 影响界面 | 涉及文件 | 投入 / 收益 |
|---|---|---|---|---|
| **1** | **恢复 Settings 的 iOS 导航栏，修复顶部内容与状态栏重叠（P02）** | S14–S15（`04-settings-*`） | SettingsView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Settings/SettingsView.swift#L61-L63`) | 极低 / 极高 |
| **2** | **引入 `AppTheme` 色板并将深色背景从 `#000000` 升级至 `#0F0F0F` / `#212121` / `#272727`，修复 `.tertiary` 低对比度（2.27:1 / 1.75:1）** | 全局（尤其 S02, S08, S07, S14–S17） | 新增 `DesignSystem/AppTheme.swift`，替换 VideoCardView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/VideoCardView.swift`)、HomeView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Home/HomeView.swift`)、SearchView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Search/SearchView.swift`) | 中 / 极高 |
| **3** | **彻底解决深色视频卡片「不知道点哪」：改 `Button` 按压态 + iPhone 默认 1 列全宽卡片 + 移除左下日期角标并入元数据 + 0.5pt 描边 + 显式 `ellipsis` 菜单** | S02（`01b`）、S08（`02b`）及所有视频列表 | VideoCardView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/VideoCardView.swift`)、BrowseView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/BrowseView.swift`)、AppSettings.swift (`SmartTubeIOS/Sources/SmartTubeIOSCore/AppSettings.swift#L291`) | 中 / 极高 |
| **4** | **取消 Shorts 吸顶，移入主 `ScrollView` 并加 `"Shorts"` 标题与描边；修复浅色白色 Spinner 隐形** | S02（`01b`）及所有非 Shorts 分区 | HomeView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Home/HomeView.swift#L541-L567`)、ShortsRowSection.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/ShortsRowSection.swift`)、ThumbnailFillView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Browse/ThumbnailFillView.swift#L43`) | 低 / 高 |
| **5** | **修复 Tab Bar 悬浮穿透与 P01 误触（改贴底高不透明度外观或收紧 `TabBarLiquidGlassConfigurator` 更新时机）** | 全局所有一级 Tab（尤其 S02, S07, S08, S14–S16） | TabBarLiquidGlassConfigurator.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/TabBarLiquidGlassConfigurator.swift`)、RootView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/RootView.swift#L215`) | 低 / 高 |
| **6** | **统一空态组件 + 修复 `LibraryView` 嵌套 `NavigationStack` + 修复 Subs 文案贴边 + 主 CTA 升级高对比胶囊** | S01, S03, S10–S13, S19 | HomeView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Home/HomeView.swift`)、LibraryView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Common/LibraryView.swift#L304-L347`)、RSSFeedsView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/RSS/RSSFeedsView.swift`)、SettingsView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Settings/SettingsView.swift#L628-L636`) | 低 / 高 |
| **7** | **重做搜索栏与过滤弹窗：Filter 移出搜索框外右侧（44×44pt）、移除遮挡选项的 `.bottomBar` `Reset`、修复 `Clear History` 分隔线错位与过时 `"music 2025"`** | S07, S08, S09（`02a/b/c`） | SearchView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Search/SearchView.swift`) | 低 / 高 |
| **8** | **修复 `PINKeypadView` 蓝色 tint 污染（改中性圆键 72pt + 主色数字）** | S17（`05-settings-set-pin`） | PINKeypadView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Settings/PINKeypadView.swift#L80-L105`)、ParentalControlsSheet.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Settings/ParentalControlsSheet.swift`) | 极低 / 中高 |
| **9** | **修复 Home 芯片跳变（取消点击强制居中 + 右侧渐隐）并统一 Library 切换器（去掉 RSS 重复内联栏）；修复 `Visible Sections` 中 `Recommended` 假隐藏与无拖拽把手** | S01–S03, S10–S13, S16 | HomeView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Home/HomeView.swift#L52-L68`)、LibraryView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Common/LibraryView.swift`)、RSSFeedsView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/RSS/RSSFeedsView.swift`)、SettingsView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Settings/SettingsView.swift#L545-L615`) | 中 / 中高 |
| **10** | **重构 Settings 信息密度与安全操作：SponsorBlock 分类收进二级页、`Reset All Settings` 加二次确认、修复 `Send Diagnostic Report` 禁用态视觉、把 `Restart...` 移出独立行** | S14–S15（`04-settings-*`）、S20（`04c`） | SettingsView.swift (`SmartTubeIOS/Sources/SmartTubeIOS/Views/Settings/SettingsView.swift`) | 中 / 中 |