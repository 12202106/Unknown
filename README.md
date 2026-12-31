# Luma

面向 iOS / iPadOS 26.5 的 SwiftUI 分层图像编辑器。应用用 SwiftUI、ImageRenderer 和 Core Graphics 组合图层，原生 C / C++ 处理 RGBA 像素。没有 WebView、远程处理服务或运行时下载。来自 iCloud 的文件可能需要系统先下载。

## 试用

- 首次启动显示可编辑的旅行海报。默认选中日落山谷，最上方另有可用的空白绘画层。轻点左上角文件名可新建、打开照片、置入照片、恢复示例或打开 JSON 工程。
- 右侧图层面板支持切换、显隐、锁定、复制、删除、上下移动、混合模式和不透明度。选中文字层旁的铅笔即可改字。历史保留最近 24 步，工程不保存历史。每次编辑停止约 0.5 秒后自动存储当前工程。替换文档之前建议导出需要保留的分层工程。
- 框选或用套索圈选，再用画笔或橡皮擦，笔迹限制在选区。选好后点「蒙版」生成图层蒙版，可反转、停用或删除。裁剪使用选区外接矩形。双指缩放，抓手平移，点百分比复位。100% 表示适合窗口。
- 「变换」提供平移工具以外的缩放、镜像、角度与蒙版操作。旋转和镜像作用于图层基本内容，单独保存的笔迹和蒙版不随角度旋转。无损调色的亮度、对比度、饱和度、色相与投影可以重设。ImageMagick 的快速调整会将当前图层在画布内的内容栅格化，可撤销。
- 宽屏采用右侧工具栏及检查器。手机竖屏按底部省略号进入完整工具组，横屏在右侧滚动双列工具。布局按可用窗口宽高切换，没有按特定折叠机型号判断。
- iPadOS 26 可从屏幕顶部调出系统菜单栏。支持 ⌘N 新建、⌘O 打开照片、⌘S 导出工程、⇧⌘E 导出 PNG、⌘Z / ⇧⌘Z 撤销与重做、⌘J 复制图层、⌘T 变换、⌘D 取消选区、⌘K 离线命令、⌘0 复位和 ⌘1 切换面板。
- 导出支持透明 PNG、白底 JPEG 和含图层、笔迹、蒙版及照片数据的 Luma JSON。工程包含照片的完整工作副本，分享时请留意隐私。最多 32 层，导入最长边 8192 px 且不超过约 1200 万像素，超限照片按比例缩小。工程读取上限为 180 MB。大文件和多层会受到设备内存限制。

## 右侧调色工作区

宽屏默认打开右侧的调色检查器，上方是文件、工具、滤镜、命令和隐藏面板，第二行切换图层、调色、历史与变换。点击顶部滑杆图标可进入调色分栏。横屏左侧画布、右侧调色，竖屏上方画布、下方调色。滚动右侧或下方的调色区可以找到白平衡和重置。调色针对照片与示例插画层，保留源像素，曲线与光色参数随工程保存。直方图使用当前照片层 128 × 128 采样，经曲线与光色映射后统计 64 档 RGB，不计上方叠加图层及后续图层效果。

- 在 RGB 亮度映射曲线或 R、G、B 通道曲线上拖动控制点。轻触空白位置可加点，每条曲线最多 15 点。端点固定横坐标，可上下移动。选中内部点可点「删点」。使用分段三次 Hermite 插值，按主曲线、分通道曲线的顺序求值。
- 光线包含曝光、阴影、高光、黑白色阶。白平衡提供相对色温和色调。点击「查看原色」对比曲线、光线与白平衡的修改，点击「查看调整」恢复效果。向下滚动还有对比度、饱和度、色相、投影和整体重置。采用 sRGB 8 位通道映射，不是 RAW 解码或物理开尔文标定。
- Linux 预览支持在矢量示例上试用曲线及光色调整。预览中的「渐变色分布」只采样示例的天空与湖面渐变，原生照片的像素统计需在 iOS 运行。

## 本机离线命令

在顶部终端入口输入参数，程序会自动传入当前图层在画布范围内的像素。选择空白绘画层时，顶部入口会优先切到已有的可见照片层。可省略 magick，无需输入输出文件名。

~~~sh
magick -modulate 108,118,100 -unsharp 0x1
-colorspace gray -contrast-stretch 1%x1%
-channel RGB -negate +channel
-morphology Dilate 'Diamond:1'
-fill '#ffc266' -colorize 25%
~~~

运行后结果居中置入新图层，原图层隐藏并保留，画布尺寸保持不变。可复用最近 30 组保存的参数。批处理从照片选择器读取最多 32 张图片，依次写入所选目录，输出以随机批次号和序号命名，尺寸跟随命令结果，不覆盖已有文件。

- 原版 ImageMagick 7.1.2-18 静态编译为 Q8、非 HDRI，通过 MagickWand 的 CLIOption 调用上游命令实现。可用参数见面板和 Luma/Imaging/LumaMagick.c 的 supported。支持单引号和双引号，最多 4095 字节、96 个参数。134 个操作或设置已与上游参数表比对，未逐一对所有参数组合做输出验证。
- 引擎处理单张 sRGB RGBA 图像。没有开放桌面 shell、脚本、外部委托程序、任意文件访问、命令替换、多图栈、原生 PSD 导入导出或完整桌面版格式集合。部分参数符号和全局设置不可用。系统解码照片，不保留原始 EXIF。耗时命令未提供中途取消。
- CImg 3.5.5 提供中值降噪、逆扩散锐化、腐蚀和膨胀。stb_image_resize2 2.13 提供预乘透明度缩放。来源及授权见 Vendor/README.md。

## 构建与验证

在 Linux 上用 bash、C/C++ 编译器、make、tar、xz、shasum 运行以下命令。

~~~sh
./scripts/test.sh
~~~

它校验离线源码并静态编译 ImageMagick，再测试 9 个调整、曲线查找表的预乘透明度处理、134 个选项的上游元数据、12 组命令、8 组拒绝输入、4 个 CImg 操作及 stb 缩放。

原生工程面向 Apple Silicon、Xcode 26.5 和 iOS 26.5 SDK。路径建议不含空格。打开 Luma.xcodeproj，选择 Luma。构建阶段自动执行 scripts/magick.sh。也可用下列命令无签名编译模拟器应用。

~~~sh
./scripts/magick.sh iphonesimulator
xcodebuild -project Luma.xcodeproj -target Luma -configuration Release -sdk iphonesimulator CODE_SIGNING_ALLOWED=NO build
~~~

真机安装需选择签名团队和可用的 Bundle ID。仓库内的 .github/workflows/ios.yml 可在自己的 GitHub 仓库使用 macOS runner 构建，要求镜像提供 Xcode 26.5。工作流不含证书，不会发布应用。本次仅在 Linux 上验证 SwiftUI 子集和 C/C++ 库，没有在 Xcode 编译、签名或真机测试。

Linux 交互预览从 Luma/Swift 编译为 WebAssembly，只演示 SwiftUI 子集。预览用矢量山景和手绘图标替代不可访问的资产及部分 SF Symbols。系统菜单、照片与文件访问、自动保存、原生图像引擎、部分调色和系统玻璃材质需要 iOS。预览刷新会丢失编辑。

## 平台参考

- [Apple Xcode 支持表](https://developer.apple.com/support/xcode/)
- [WWDC25 · Elevate the design of your iPad app](https://developer.apple.com/videos/play/wwdc2025/208/)
- [SwiftUI CommandMenu](https://developer.apple.com/documentation/swiftui/commandmenu)
- [Blackmagic Design · DaVinci Resolve 右侧检查器](https://www.blackmagicdesign.com/products/davinciresolve/edit)

