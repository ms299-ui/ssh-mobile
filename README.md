# SSH终端（SSHMobile）

一款自用的 iOS SSH 客户端：保存多台服务器，用私钥或密码登录，在手机上执行命令并实时查看输出。通过 GitHub Actions 的 macOS runner 编译成**未签名 IPA**，用 TrollStore（巨魔）安装。

## 功能

- 保存多台服务器（名称、主机、端口、用户名、认证方式）
- 私钥登录：支持 OpenSSH 格式的 ed25519 / RSA 私钥，支持带口令（passphrase）的加密私钥；可从「文件」App 导入私钥文件
- 密码登录（备用）
- 命令控制台：实时流式输出、stderr 高亮、退出码提示、可停止正在执行的命令
- 快捷命令：每台服务器可自定义（默认 uptime / df -h / free -h / ps / uname / ls）
- 命令历史：每台服务器保留最近 50 条，可点选回填
- 连接状态显示、重连、清屏

## 安装

1. 打开仓库的 **Releases** 页面，下载最新构建的 `SSHMobile.ipa`（也可以在 Actions 页面的 Artifacts 里下载）。
2. 把 IPA 传到 iPhone（AirDrop、iCloud Drive、文件 App 等）。
3. 用 TrollStore 打开 IPA 安装（TrollStore → 右上角 + → 选择 IPA）。

> 应用未签名，只能通过 TrollStore / 巨魔安装，不能直接装到未越狱的普通 iOS 上。

## 使用

1. 打开 App，点右上角 **+** 新建连接：
   - 主机地址：服务器 IP 或域名
   - 端口：例如 `2222`
   - 用户名：例如 `root`
   - 认证方式选「私钥」，粘贴私钥内容（`-----BEGIN OPENSSH PRIVATE KEY-----` 开头），或点「从文件导入私钥」
   - 如果私钥设置了口令，填写「密钥口令」
2. 保存后点连接条目进入终端，自动连接。
3. 在底部输入命令回车执行；也可以点快捷命令直接执行。

### 私钥格式说明

- 只支持 **OpenSSH 格式**私钥（文件开头是 `-----BEGIN OPENSSH PRIVATE KEY-----`）。
- 老式 PEM 格式（`-----BEGIN RSA PRIVATE KEY-----`）需要先转换：
  ```bash
  ssh-keygen -p -f ~/.ssh/id_rsa -o
  ```
- 不支持 ECDSA（`ecdsa-sha2-*`）私钥，请改用 ed25519 或 RSA：
  ```bash
  ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519
  ```

## 已知限制

- 每条命令在独立的 shell 中执行，`cd` 不会跨命令保留；请写成 `cd /path && command`。
- 不是完整的交互式终端（没有 PTY / VT100 模拟），`vim`、`top` 这类全屏交互程序无法正常使用；`tail -f` 这类持续输出可以实时查看，点停止只停止显示，远端进程会在断开连接后结束。
- 首次连接不校验服务器主机密钥（`acceptAnything`），仅适合自用。
- 服务器配置保存在 App 沙盒的 `Application Support/SSHMobile/connections.json`（含私钥，受 iOS 文件保护），不会上传到任何地方。

## 自行构建

仓库使用 [XcodeGen](https://github.com/yonaskolb/XcodeGen) 生成 Xcode 工程，依赖 [Citadel](https://github.com/orlandos-nl/Citadel) 0.11.1（iOS 14+）。

- 推送到 `main` 或手动触发 `Build unsigned IPA` 工作流即可在 macOS runner 上编译。
- 本地构建（需要 macOS + Xcode 16）：
  ```bash
  brew install xcodegen
  xcodegen generate
  xcodebuild build -project SSHMobile.xcodeproj -scheme SSHMobile -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO
  ```

## 项目结构

```
project.yml                     XcodeGen 工程描述
Sources/
  SSHMobileApp.swift            入口
  Models/Connection.swift       连接数据模型
  Models/ConnectionStore.swift  本地持久化
  Services/SSHService.swift     私钥解析、错误描述
  Services/TerminalViewModel.swift  连接与命令执行
  Views/ConnectionListView.swift    连接列表
  Views/ConnectionEditView.swift    新建/编辑连接
  Views/TerminalView.swift          终端控制台
  Assets.xcassets/              应用图标
.github/workflows/build.yml     macOS 构建未签名 IPA
```
