# 墨阅 InkReader（iOS 本地小说阅读器）

基于 SwiftUI 的原生 iOS / iPadOS 小说阅读器，零第三方依赖。代码在 Windows 上编写，通过 GitHub Actions 云端 macOS 编译出 `.ipa`，再用 Sideloadly / SideStore（免费 Apple ID）或巨魔安装。

- 最低系统：iOS 16.0
- Bundle ID：`com.inkreader.ios`（Sideloadly 签名时会自动改写，无需手动修改）

## 功能

**书架**
- 网格 / 列表两种视图，按最近阅读排序，可搜索书名和作者
- 长按书籍可修改书名和作者，或删除书籍
- 首次启动会内置一本《使用指南与名篇示例》

**导入方式**
- 系统“文件”App / iCloud 云盘多选导入 `.txt` / `.epub`
- 在微信、浏览器、网盘里选“用其他应用打开”→ 墨阅
- 粘贴 http/https 直链下载导入
- 电脑端“文件共享”（爱思助手 / Finder / iTunes）拖入后，在书架点“扫描文件共享目录”

**解析**
- TXT 编码自动识别：BOM → UTF-8 → GB18030（兼容 GBK/GB2312）→ Big5
- 按“第X章/回/卷/节、楔子、序章、番外、Chapter N”等标题自动分章；没有章节标题时按约 1.4 万字切成若干节
- EPUB：自带 ZIP 解析器（Stored / Deflate），读取 OPF spine 顺序，章节名取自 NCX 或 nav 目录

**阅读**
- 左右翻页（CoreText 精确分页）和上下滚动两种模式
- 点左侧 1/3 翻上一页，点右侧 1/3 翻下一页，点中间呼出菜单；也支持左右滑动翻页
- 5 种主题：纸白 / 羊皮纸 / 豆沙绿 / 静谧灰 / 纯黑，一键切换日夜间
- 3 种字体（黑体 / 宋体 / 楷体），可调字号、行距、页边距
- 屏幕常亮、夜间额外暗度遮罩
- 目录支持搜索和正倒序，书签可添加和删除，自动记住阅读位置
- TTS 语音听书：4 档语速，读完自动接下一章，支持后台播放

## 目录结构

```
iOSNovelReader/
├─ project.yml                  # XcodeGen 工程描述（云端据此生成 .xcodeproj）
├─ .github/workflows/build-ipa.yml  # 云端编译打包 IPA
├─ scripts/generate_icon.ps1    # 在 Windows 上生成 1024 图标
└─ InkReader/
   ├─ InkReaderApp.swift        # 入口，处理“用其他应用打开”
   ├─ Info.plist                # 文档类型、文件共享、后台音频
   ├─ Assets.xcassets/          # 图标、主题色
   ├─ Models/                   # Book / Bookmark / Chapter、阅读设置
   ├─ Services/                 # 编码识别、TXT/EPUB 解析、ZIP、分页、书库存储、TTS
   └─ Views/                    # 书架、封面、阅读器、目录书签、设置面板
```

书库数据存放在 App 沙盒的 `Documents/InkLibrary/`：`books_index.json` 是书架索引，每本书一个子目录，正文存为 `content.json`。

## 编译出 IPA（不需要 Mac）

1. 在 GitHub 上新建一个仓库（可以设为 Private），把本目录的所有文件上传上去，`.github` 文件夹也要传。网页上传时可以直接把整个文件夹拖进 “Add file → Upload files”。
2. 打开仓库的 **Actions** 页：推送到 `main` / `master` 分支会自动开始构建；也可以选 “Build iOS IPA” 后点 **Run workflow** 手动运行。
3. 构建完成后（一般 3～6 分钟），在本次运行页面底部的 **Artifacts** 下载 `InkReader-iOS-IPA`，解压后得到 `InkReader.ipa`。
4. 推送 `v1.0.0` 这类 tag 时，还会自动在 Releases 里发布这个 IPA。

## 安装到 iPhone（免费 Apple ID）

**方式 A：Sideloadly（Windows）**
1. 安装 iTunes（官网版本，不要用微软商店版）和 Sideloadly。
2. 用数据线连接 iPhone 并点“信任此电脑”。
3. 把 `InkReader.ipa` 拖进 Sideloadly，填写 Apple ID，点 Start。
4. 在 iPhone 上打开“设置 → 通用 → VPN 与设备管理”，信任你的开发者证书。iOS 16 及以上还要在“设置 → 隐私与安全性”里打开**开发者模式**并重启。

**方式 B：SideStore**：按官方教程配置好后，可以直接在手机上安装 IPA，并通过 Wi-Fi 自动续签。

> 免费 Apple ID 签名的有效期是 7 天，到期后重新签名一次即可（用 Sideloadly 重装同一个 IPA 不会丢书架数据）。用巨魔安装则永久有效。

## 已知限制

- 目前没有在 Mac / Xcode 上实际编译过，第一次在 GitHub Actions 上构建可能会遇到个别编译错误，需要按日志修复。
- EPUB 只提取文字，不显示插图，不支持 DRM 加密书，也不支持 ZIP64 超大文件。
- 打开一本书时会把全书正文一次读进内存，几十 MB 的超大 TXT 可能打开较慢。
- 翻页没有仿真卷页动画，只做了点击 / 滑动直接切页。
- 没有在线书源和 WebDAV 同步。

## 更新记录

- 2026-12-19：初版框架，包含书架、TXT/EPUB 导入解析、分页/滚动阅读、主题排版、目录书签、TTS 听书，以及 GitHub Actions 打包。
