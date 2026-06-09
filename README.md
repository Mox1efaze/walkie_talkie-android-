# WalkieTalkie - 对讲机即时通讯 App

一款基于 Flutter 和 WebSocket 的实时对讲机式即时通讯应用，支持文字消息、语音对讲(Push-to-Talk)、图片消息、位置共享等核心功能。

> **WalkieTalkie** —— 像对讲机一样说话，像聊天软件一样交流。
> 拉去代码方式，运行 git clone https://github.com/Mox1efaze/walkie_talkie-android-.git 然后 flutter
  pub get 和 npm install 安装依赖即可。

## 功能特性

- **Push-to-Talk 语音对讲** — 按住说话，松手发送，还原对讲机体验
- **实时文字聊天** — WebSocket 全双工通信，消息即时送达
- **图片消息** — 支持拍照和相册选取，自动上传至服务器
- **文件传输** — 支持文件分享
- **位置共享** — 一键发送位置信息
- **离线消息** — 离线期间的消息自动缓存，上线后同步
- **网络状态感知** — 断网自动提示，恢复后自动重发
- **消息状态** — 发送中、已送达、已读、失败重试
- **语音播放模式切换** — 听筒/扬声器模式一键切换
- **我的笔记** — 发送给自己的消息，跨设备同步
- **星标会话** — 重要对话置顶
- **服务器 IP 动态配置** — APP 内即可修改，无需重新编译

## 系统架构

```
┌─────────────────────┐      WebSocket       ┌─────────────────────┐
│  手机 App (Flutter)  │ ◄──────────────────► │  Node.js 服务器     │
│                     │      REST API        │  (Express + ws)     │
│  - Provider 状态管理 │                      │  - SQLite 数据库     │
│  - SQLite 本地缓存   │                      │  - 文件上传 (multer) │
│  - WebSocket 客户端  │                      │  - 离线消息队列      │
└─────────────────────┘                      └─────────────────────┘
```

## 技术栈

| 层级 | 技术 |
|------|------|
| 前端框架 | Flutter 3.x + Dart 3.x |
| 状态管理 | Provider |
| 实时通信 | WebSocket (`web_socket_channel`) |
| 本地存储 | SQLite (`sqflite`) |
| 语音录制 | `record` |
| 语音播放 | `audioplayers` |
| HTTP 客户端 | `http` |
| 后端运行时 | Node.js 16+ |
| 后端框架 | Express |
| WebSocket 服务 | `ws` |
| 数据库 | SQLite (`sql.js`) |
| 文件上传 | `multer` |

## 快速开始

### 环境要求

- Flutter SDK >= 3.12
- Node.js >= 16
- Android SDK (编译 APK)
- 一台 Android 手机（Android 11+ 支持无线调试）

### 1. 启动服务器

```bash
cd server
npm install
npm start
```

服务器默认监听 `0.0.0.0:8080`，启动后自动初始化数据库并填充演示数据。

**首次部署注意：** 如果 `better-sqlite3` 安装失败（如 CentOS 7 GCC 版本过低），项目已内置 `sql.js` 兼容方案，无需额外编译原生模块。

### 2. 编译 APK

```bash
flutter build apk --debug
```

APK 输出路径：`build/app/outputs/flutter-apk/app-debug.apk`

### 3. 安装到手机

```bash
# 通过 ADB 安装（USB 或无线调试）
adb install -r build/app/outputs/flutter-apk/app-debug.apk

# 或通过 Flutter 直接安装
flutter install
```

### 4. 配置服务器地址

APP 在 **登录界面底部** 显示当前服务器地址，点击即可修改。

- 局域网测试：输入电脑 IP（如 `192.168.1.100`）
- 公网服务器：输入云服务器 IP（如 `125.208.17.46`）
- 修改后点保存，重新登录即可生效

## 服务端部署（生产环境）

### 云服务器部署 (CentOS 7)

```bash
# 1. 安装 Node.js 16
wget https://npmmirror.com/mirrors/node/v16.20.2/node-v16.20.2-linux-x64.tar.gz
tar -xzf node-v16.20.2-linux-x64.tar.gz -C /usr/local/
ln -s /usr/local/node-v16.20.2-linux-x64/bin/node /usr/local/bin/node
ln -s /usr/local/node-v16.20.2-linux-x64/bin/npm /usr/local/bin/npm

# 2. 上传代码并安装依赖
cd /opt
git clone <your-repo-url> walkietalkie
# 或直接用 scp / FinalShell 上传
cd /opt/walkietalkie/server
npm install

# 3. 安装 pm2 进程管理
npm install -g pm2
ln -s /usr/local/node-v16.20.2-linux-x64/bin/pm2 /usr/local/bin/pm2

# 4. 启动服务
pm2 start /opt/walkietalkie/server/index.js --name walkietalkie
pm2 save
pm2 startup  # 设置开机自启
```

### 服务器配置

默认监听 `8080` 端口，可通过环境变量修改：

```bash
PORT=3000 pm2 restart walkietalkie
```

如需 HTTPS/WSS，建议前置 Nginx 反向代理：

```nginx
server {
    listen 443 ssl;
    server_name your-domain.com;

    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host $host;
    }
}
```

### 防火墙

```bash
# CentOS 7 开放 8080 端口
firewall-cmd --zone=public --add-port=8080/tcp --permanent
firewall-cmd --reload

# 或直接关闭防火墙（测试环境）
systemctl stop firewalld
```

## API 文档

### REST 接口

| 方法 | 路径 | 说明 |
|------|------|------|
| POST | `/api/auth/login` | 用户登录 |
| POST | `/api/auth/register` | 用户注册 |
| GET | `/api/auth/users` | 搜索用户 |
| GET | `/api/users` | 获取用户列表 |
| POST | `/api/conversations` | 创建会话 |
| POST | `/api/upload/audio` | 上传音频文件 |
| POST | `/api/upload/image` | 上传图片 |
| GET | `/api/health` | 健康检查 |

### WebSocket 消息协议

连接地址：`ws://<server>:8080/ws?userId=<userId>`

**消息类型：**

```
客户端 → 服务器：
  { type: "message", data: { ...MessageModel } }  发送消息
  { type: "typing", data: { conversation_id } }    输入状态
  { type: "ack", data: { message_id } }            已读回执
  { type: "read_conv", data: { conversation_id } } 已读会话

服务器 → 客户端：
  { type: "message", data: { ...MessageModel } }  接收消息
  { type: "sync", data: { users, conversations, messages } } 全量同步
  { type: "ack", data: { message_id, status } }   发送确认
  { type: "connected", data: { userId } }         连接成功
```

## 演示账号

服务启动后自动创建以下演示账号：

| 用户名 | 密码 | 昵称 | 说明 |
|--------|------|------|------|
| me | 123456 | 我 | 当前用户 |
| test2 | 123456 | 测试账号 | 测试账号 |
| alice | 123456 | Alice Chen | 演示用户(在线) |
| bob | 123456 | Bob Wang | 演示用户(离线) |
| carol | 123456 | Carol Li | 系统账号(在线) |
| david | 123456 | David Zhang | 演示用户(离线) |

## 项目结构

```
walkie_talkie/
├── lib/
│   ├── main.dart                          # 入口 + 主题配置
│   ├── models/
│   │   ├── message_model.dart             # 消息数据模型
│   │   ├── conversation_model.dart        # 会话数据模型
│   │   └── user_model.dart                # 用户数据模型
│   ├── providers/
│   │   └── chat_provider.dart             # 核心状态管理（聊天逻辑）
│   ├── screens/
│   │   ├── login_screen.dart              # 登录/注册页
│   │   ├── conversation_list_screen.dart   # 会话列表页
│   │   └── chat_detail_screen.dart         # 聊天详情页
│   ├── services/
│   │   ├── auth_service.dart              # 登录/注册/会话管理
│   │   ├── websocket_service.dart         # WebSocket 通信
│   │   ├── audio_service.dart             # 语音录制/播放
│   │   ├── database_service.dart          # 本地 SQLite 数据库
│   │   └── network_service.dart           # 网络状态监听
│   ├── widgets/
│   │   ├── chat_input_toolbar.dart        # 聊天输入栏（文字/语音/更多）
│   │   ├── message_bubble.dart            # 消息气泡
│   │   ├── conversation_tile.dart         # 会话列表项
│   │   └── network_banner.dart            # 网络状态提示条
│   └── utils/
│       └── constants.dart                 # 全局常量 + 主题色
├── server/
│   ├── index.js                           # 服务器入口
│   ├── websocket.js                       # WebSocket 消息处理
│   ├── routes.js                          # REST API 路由
│   ├── auth.js                            # 登录注册接口
│   ├── database.js                        # SQLite 数据库操作
│   └── schema.sql                         # 数据库表结构
└── pubspec.yaml                           # Flutter 依赖配置
```

## 数据模型

### MessageModel

| 字段 | 类型 | 说明 |
|------|------|------|
| id | String | 消息唯一 ID |
| conversationId | String | 所属会话 ID |
| senderId | String | 发送者 ID |
| type | String | 消息类型(text/audio/image/gif/location/file) |
| content | String | 文本内容或描述 |
| timestamp | int | 时间戳(ms) |
| status | String | 状态(sending/sent/delivered/read/failed) |
| duration | int | 语音时长(秒) |
| fileUrl | String? | 文件服务器 URL |
| localFilePath | String? | 本地文件路径 |

### 消息状态流转

```
sending ──► sent ──► delivered ──► read
  │
  └──► failed (点击可重试)
```

## 开发指南

### 本地测试

1. 启动服务器：`cd server && npm start`
2. 编译 APK：`flutter build apk --debug`
3. 安装到手机：`adb install -r build/app/outputs/flutter-apk/app-debug.apk`
4. 手机输入电脑 IP（同一局域网）即可登录测试

### 无线调试 (Android 11+)

```bash
# 1. 手机开启无线调试
# 2. 配对
adb pair <手机IP>:<配对端口> <配对码>
# 3. 连接
adb connect <手机IP>:<连接端口>
# 4. 安装
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

### 常见问题

**Q: 编译 APK 报错？**  
确保 Flutter SDK 版本 >= 3.12，运行 `flutter doctor` 检查环境。

**Q: 手机连不上服务器？**  
- 检查手机和电脑是否在同一网络
- 检查防火墙是否放行 8080 端口
- 手机开热点时，手机自身可能无法访问（AP 隔离），建议用 USB 共享网络

**Q: better-sqlite3 安装失败？**  
项目已提供 sql.js 回退方案，删除 `node_modules` 重新 `npm install` 即可。

**Q: 如何修改默认端口？**  
`PORT=3000 npm start` 或设置环境变量。

**Q: 如何新增用户？**  
调用 `POST /api/auth/register` 接口，或直接修改 `server/database.js` 中的 `seedDemoData()`。

## License

MIT
