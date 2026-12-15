# 文件匣（FileBox）

题目 5「基于 OpenHarmony 的智能文件管理器（元服务）」参赛工程。应用包名 `com.reasonix.filebox`，使用 ArkTS 与 ArkUI 开发，运行在 OpenHarmony 标准系统。工程用 OpenHarmony SDK 26.0.0 编译，兼容版本设为 OpenHarmony 4.0 Release（API 10），实跑验证在 OpenHarmony 7.0（API 26）上完成。

## 赛题目标对照

### 基础目标（全部实现）

| 赛题要求 | 实现方式 | 主要代码 |
| --- | --- | --- |
| 浏览与操作：目录浏览、列表与图标展示 | 列表展示名称、类型、大小；图片显示真实缩略图，文件夹与其余类型显示分类图标 | `pages/Index.ets`、`model/FileLibrary.ets`、`view/ThumbnailView.ets` |
| 基本文件操作：创建、重命名、移动、复制、删除、分享 | 新建文件夹与文本、重命名、复制、移动（同名冲突自动加序号）、删除、分享至应用、导出副本、导入文件 | `model/FileLibrary.ets`、`pages/Index.ets` |
| 文件搜索 | 按文件名搜索，输入停顿 140 毫秒后触发，覆盖当前目录及其子目录 | `pages/Index.ets` |
| 分类查看 | 图片、文档、音频、视频、压缩包、其他六类 | `model/FileLibrary.ets` |
| 适配不同设备 | 宽度不小于 720vp 时使用左侧分类栏，窄屏使用横向分类栏；`deviceTypes` 声明手机与平板 | `pages/Index.ets`、`module.json5` |
| 权限管理 | 通过系统选择器授权目录或单个文件，设备目录只读访问；分享时只授予接收应用只读 URI 权限 | `pages/Index.ets`、`model/FileLibrary.ets` |

### 挑战目标

| 赛题要求 | 状态 | 说明 |
| --- | --- | --- |
| 跨设备文件管理（设备发现、跨设备浏览、文件流转） | 未实现 | 本机只有一台设备，分布式能力无法实跑验证，因此没有写未经验证的功能。详见「已知限制」 |
| 「智慧搜索」元服务卡片 | 已实现并实跑验证 | 卡片显示当前时段、最近打开的文件、存储占用与是否需要清理；点击搜索框直接进入应用并把光标放进搜索框，点击最近文件直接打开该文件 |
| 场景化建议 | 已实现并实跑验证 | 记录文件打开历史，建议页按当前时段给出「继续上次的文件」，并列出最近打开的文件与打开次数 |
| 文件安全空间 | 已实现并实跑验证 | 密码经 PBKDF2（SHA-256，10 万次迭代）派生密钥，文件以 AES-256-GCM 整体加密存放，密钥只驻留内存。设置密码、解锁、锁定、加密移入、还原、删除、修改密码全流程实跑通过 |
| 存储分析 | 已实现并实跑验证 | 逐文件 `lstat` 统计真实占用，分类占比条、占用最大的十个文件、可回收项（空文件夹、临时文件、残留分片）与一键清理；残留分片目录按目录树递归删除 |
| 无缝体验 | 已实现 | `LazyForEach` 懒加载列表、缩略图缓存（容量 96）、条形生长动效、状态栏与导航栏配色 |

## 工程结构

- `entry/src/main/ets/pages/Index.ets`：四个页签、浏览状态、文件操作入口、卡片路由请求消费。
- `entry/src/main/ets/model/FileLibrary.ets`：目录枚举、分类、搜索、文件库操作、分享副本。
- `entry/src/main/ets/model/StorageAnalyzer.ets`：存储统计、大文件表、可回收项发现。
- `entry/src/main/ets/model/Vault.ets`：加密空间（密钥派生、加密、解密、索引读写）。
- `entry/src/main/ets/model/Pbkdf2.ets`：纯 ArkTS 的 PBKDF2-HMAC-SHA256，供 API 10 上的加密空间派生密钥。
- `entry/src/main/ets/common/Compat.ets`：读取设备 API 版本，供各处选择高版本接口或低版本分支。
- `entry/src/main/ets/model/RecentStore.ets`：最近使用记录与场景建议。
- `entry/src/main/ets/model/FileDataSource.ets`、`ThumbnailCache.ets`：懒加载数据源与缩略图缓存。
- `entry/src/main/ets/view/`：主题、文件类型图标、缩略图、存储面板、保险箱面板、建议面板。
- `entry/src/main/ets/formability/SearchFormAbility.ets`、`widgets/SearchCard.ets`：元服务卡片的数据提供方与卡片界面。
- `tools/`：一键编译签名脚本、公开证书链、低版本图标生成脚本。
- `demo-video/`：演示视频的 HyperFrames 合成工程（分镜表、实跑截图素材、生成脚本）。

## 构建与签名

一条命令完成编译与签名，产物为 `entry\build\default\outputs\default\entry-default-signed.hap`：

~~~powershell
& 'D:\HarmonyProjects\tools\build-signed.ps1'
~~~

仓库里的 `release\entry-default-signed.hap` 是同一条命令签出的可直接安装包，评审时直接安装即可。

`tools\build-signed.bat` 是同一流程的批处理入口。脚本假定 DevEco Studio 位于 `D:\DevEco Studio`、SDK 位于 `D:\OpenHarmonySDK`，换机器时改脚本顶部的路径即可。

签名采用脚本化的可移植调试签名，没有使用 DevEco Studio 图形界面的自动签名，原因是图形界面会把当前连接设备的 UDID 写进 profile，签出的 HAP 换一台设备就装不上。`tools\sign-hap.ps1` 生成的 profile 不绑定设备、有效期五年，签出的 HAP 可在任意设备安装。

`tools\signing\OpenHarmonyApplication.pem` 是公开的应用证书链（根证书、应用 CA、应用证书），不含私钥。应用私钥与 profile 证书仍从 SDK 的 `toolchains\lib` 读取，口令为随 SDK 分发的公开调试密钥 `123456`。仓库中不包含任何私钥。

## 兼容 OpenHarmony 4.0

赛题要求「基于 OpenHarmony 4.0 Release 或以上版本」。工程原先的兼容版本是 26.0.0，HAP 装不进 4.0 设备；现在 `build-profile.json5` 把 `compatibleSdkVersion` 降到 `4.0.0(10)`，打包出的 `module.json` 里 `minAPIVersion` 为 10。兼容版本低于 5.0.0(12) 时 hvigor 要求 `useNormalizedOHMUrl` 为 `false`，工程已照此设置。

降到 API 10 之后，源码里高于 API 10 的接口各有一条低版本分支：

| 高版本用法 | 低版本分支 |
| --- | --- |
| `SymbolGlyph` 与 `sys.symbol.*` 图标（API 11） | `view/FileIcon.ets` 按设备 API 版本选择：API 11 及以上用系统符号，否则用随应用打包的 PNG 图标（`tools\make-icons.ps1` 生成） |
| `getUIContext().animateTo`、`getUIContext().getPromptAction()`（API 11） | 全局 `animateTo`（API 7 起）与 `promptAction.showDialog`（API 9 起） |
| `getUIContext().getHostContext()`（API 12） | `getContext(this)`（API 9 起） |
| `cryptoFramework.createKdf` 与 `generateSecret`（API 11） | `model/Pbkdf2.ets`，纯 ArkTS 的 PBKDF2-HMAC-SHA256，参数与原生 KDF 相同 |
| `util.TextDecoder.decodeToString`（API 12） | `decodeWithStream`（API 9 起） |
| `uniformTypeDescriptor` 按扩展名取类型（API 11） | 应用内的扩展名到 MIME 映射表 |
| `picker.DocumentSelectMode.FOLDER`（API 11） | 没有可替代的接口。`canIUse` 判断后提示「仍可使用导入文件授权单个文件」 |

版本判断集中在 `common/Compat.ets` 的 `apiLevel()`。`deviceInfo.sdkApiVersion` 按文档是纯 API 号，个别系统上报完整版本号（不小于 100），此时按未知处理，走低版本分支。

## 运行环境与实跑验证

验证环境为本机 QEMU 虚拟机上的 OpenHarmony 7.0.0.39（API 26），分辨率 1280x720，通过 `hdc` 安装与操作。

已实跑确认的功能：

- 文件页：列表、真实图片缩略图、分类筛选、按名称搜索、操作菜单（重命名、复制、移动、加密到保险箱、分享至应用、导出副本、删除）。
- 存储页：占用总量、文件与文件夹数量、分类占比、占用最大的文件、可回收项、一键清理后数字与列表刷新。
- 保险箱：设置密码、加密移入（原文件从文件库消失）、锁定、错误密码被拒、正确密码解锁、还原到文件库（密文与索引条目一并移除，明文内容与原件逐字节一致）、删除、修改密码（旧密码失效、新密码可解锁）。
- 建议页：最近打开记录与时段建议。
- 元服务卡片：卡片创建与数据显示、点击搜索框进入应用并聚焦搜索框、点击最近文件直接打开文件。

API 10 兼容分支的验证方式：把 `apiLevel()` 临时改成固定返回 10，编译出低版本分支的 HAP 装到同一台虚拟机上实跑。文件列表与卡片的图标、存储页的条形生长动效、清理确认对话框、加密空间的设置密码与解锁都走的是低版本接口；分享入口执行到 `startAbility` 为止（虚拟机上没有能打开 JPEG 的应用，界面给出设计好的提示）。加密空间在低版本分支下建库，再用正常版本（原生 KDF）解锁成功，说明两条路径派生的密钥一致。验证完成后 `apiLevel()` 已改回。

## 演示视频

`release\filebox-demo.mp4` 是 1920x1080、30fps、2 分 51 秒的演示视频，由 `demo-video\` 下的 HyperFrames 合成工程渲染，画面全部来自本机虚拟机的实跑截图，没有手绘界面。

视频顺序：片头、基础功能（浏览与分类、文件操作、加密移入、按名称搜索）、存储分析、文件安全空间、场景化建议、元服务卡片、工程与合规说明、片尾。分布式文件流转未实现，视频在「工程与合规」一页如实说明。视频没有配音与背景音乐。

重新生成与渲染：

~~~powershell
Set-Location 'D:\HarmonyProjects\demo-video\filebox-demo'
python tools\gen_index.py
node ..\node_modules\hyperframes\bin\hyperframes.mjs render -o out\filebox-demo.mp4
~~~

`tools\gen_index.py` 按分镜表生成 `index.html` 与时间线，改分镜后重新运行即可。渲染需要 Node 22 以上、FFmpeg 与 headless Chrome，`demo-video\node_modules` 不入库。

## 已知限制

1. 跨设备文件管理（分布式能力）未实现。赛题要求「重点演示分布式文件流转」，本工程没有这一项，演示视频中如实说明。
2. 兼容版本是 4.0.0(10)，但没有在真实的 OpenHarmony 4.0 设备上安装过。低版本分支是在 OpenHarmony 7.0 虚拟机上强制走通的，4.0 真机上的安装校验与系统行为未验证。
3. OpenHarmony 4.0 上不能授权设备目录：目录选择器（`DocumentSelectMode.FOLDER`）从 API 11 才有，应用会提示改用「导入文件」。文件库内的浏览与操作不受影响。
4. 社区镜像的系统文件选择器不返回目录授权结果，目录浏览与跨应用分享需要在真机或官方模拟机上演示。
5. 加密空间单文件上限 100 MB，加密时整体读入内存。
6. 卡片点击使用 `postCardAction` 而不是 `FormLink`。实测在 OpenHarmony 7.0 的桌面上，`FormLink` 的点击会被桌面接管并打印 `formLinkInfos_ empty.`，点击没有反应；`postCardAction` 走卡片事件通道，工作正常。
7. 场景化建议目前只依据时段与打开历史，没有接入日历、打印等上下文。
8. 卡片参数经过桌面转发后布尔值会变成空字符串，因此「聚焦搜索框」用字符串 `'true'` 传递，接收端同时兼容布尔值与字符串。

## AI 辅助说明

工程代码、脚本与本文档由 AI 助手辅助编写（前期为 Codex，本轮为豆包），用户负责需求、方案取舍与实跑验收。文件导入、导出与跨应用访问使用 OpenHarmony 官方 Core File Kit 与 Ability Kit 接口。参考：[OpenHarmony 官方文档](https://gitee.com/openharmony/docs)
