# HMRSS

一款面向 HarmonyOS 的智能 RSS 阅读器。HMRSS 使用 ArkTS 与 ArkUI 构建，支持 RSS/Atom 订阅聚合、全文阅读、收藏与标签、AI 总结和翻译、系统文字朗读、浅色/深色主题，以及带账号体系的云端交流论坛。

> 当前应用版本：`1.4.1`　|　目标与兼容 SDK：`HarmonyOS 6.0.2 (API 22)`

## 功能概览

- **RSS 聚合**：导入、刷新和移除 RSS/Atom 源，统一浏览多来源文章。
- **搜索与筛选**：按标题、摘要或来源搜索，并按订阅源快速过滤。
- **沉浸阅读**：加载文章正文，支持阅读模式、分享和系统文字朗读。
- **AI 辅助**：通过 SiliconFlow 模型生成文章总结，或在中英文之间翻译；支持个人 API Key 与后端套餐两种模式。
- **收藏管理**：收藏文章、维护标签并按标签筛选。
- **主题切换**：提供浅色、深色及跟随系统三种主题模式。
- **RSS 论坛**：注册/登录、发布讨论、评论、点赞/点踩及消息查看。
- **本地持久化**：保存订阅源、文章、收藏、主题与 AI 配置等数据。

## 应用截图

| 首页 | 阅读模式 |
| --- | --- |
| ![HMRSS 首页](readme_asset/首页.png) | ![HMRSS 阅读模式](readme_asset/阅读模式.png) |

| 收藏夹页面 | AI 总结和翻译 |
| --- | --- |
| ![HMRSS 收藏夹页面](readme_asset/收藏夹页面.png) | ![HMRSS AI 总结和翻译](readme_asset/ai总结和翻译.png) |

| 主题切换 | 云服务论坛 |
| --- | --- |
| ![HMRSS 主题切换](readme_asset/主题切换.png) | ![HMRSS 云服务论坛](readme_asset/云服务论坛.png) |

## 技术架构

![HMRSS 系统架构](docs/hmrss-system-architecture.svg)

项目由 HarmonyOS 客户端和可选的 Node.js 服务端组成：

- **客户端**：ArkTS、ArkUI、NetworkKit、Preferences、CoreSpeechKit。
- **RSS 处理**：客户端请求并解析 RSS 2.0 / Atom 内容，维护订阅源和文章状态。
- **AI 服务**：个人模式由客户端直连 SiliconFlow；套餐模式由服务端代理调用。
- **云端功能**：Express 提供认证、套餐、用量和论坛 API，SQLite 保存服务端数据。

## 目录结构

```text
HMRSS/
├── AppScope/                 # 应用级配置与图标资源
├── entry/                    # HarmonyOS 主模块
│   └── src/
│       ├── main/ets/         # 页面、业务服务与持久化逻辑
│       ├── main/resources/   # 字符串、颜色、图标等资源
│       ├── test/             # 本地单元测试
│       └── ohosTest/         # 设备测试
├── docs/                     # 架构图等项目文档
├── readme_asset/             # README 截图
├── server.js                 # Node.js 云服务入口
├── package.json              # 云服务依赖与脚本
├── build-profile.json5       # HarmonyOS 工程构建配置
└── oh-package.json5          # OHPM 依赖配置
```

## 开发环境

- DevEco Studio（支持 HarmonyOS SDK 6.0.2 / API 22）
- Node.js 18 或更高版本（仅云服务需要）
- OHPM（通常随 DevEco Studio 提供）
- HarmonyOS 真机或模拟器

## 运行客户端

1. 使用 DevEco Studio 打开项目根目录。
2. 等待工程同步并安装 `oh-package.json5` 中的依赖。
3. 在 **Project Structure > Signing Configs** 中配置调试签名。
4. 选择 `entry` 模块及目标设备，点击 **Run**。

应用只声明网络权限。首次使用时，可从首页进入订阅源页面，输入以 `http://` 或 `https://` 开头的 RSS/Atom 地址完成导入。

## 运行云服务

云服务负责套餐模式的 AI 请求以及论坛账号、帖子、评论和投票。它不是基础 RSS 阅读功能的必需项。

```bash
npm install

# 开发时可使用模拟 AI 响应
MOCK_AI=true JWT_SECRET=replace-with-a-random-secret npm start

# 使用真实 SiliconFlow 服务
SILICONFLOW_API_KEY=your-api-key \
SILICONFLOW_MODEL=deepseek-ai/DeepSeek-V3 \
JWT_SECRET=replace-with-a-random-secret \
npm start
```

服务默认监听 `0.0.0.0:3000`，健康检查地址为 `GET /api/health`，首次启动会在项目根目录创建 `hmrss.db`。

可用环境变量：

| 变量 | 默认值 | 说明 |
| --- | --- | --- |
| `PORT` | `3000` | HTTP 服务端口 |
| `JWT_SECRET` | `hmrss-secret` | JWT 签名密钥；部署时务必修改 |
| `SILICONFLOW_API_KEY` | 空 | 服务端调用 SiliconFlow 的 API Key |
| `SILICONFLOW_MODEL` | `deepseek-ai/DeepSeek-V3` | 服务端使用的模型 ID |
| `SILICONFLOW_URL` | SiliconFlow Chat Completions 地址 | 模型服务地址 |
| `MAX_MONTHLY_USAGE` | `200` | 套餐每月最大调用次数 |
| `MOCK_AI` | `false` | 设为 `true` 时返回模拟 AI 结果 |

> 客户端的套餐与论坛服务地址目前定义在 `entry/src/main/ets/AiPlanService.ets` 和 `entry/src/main/ets/ForumService.ets`。本地联调或自行部署时，请将其中的 `*_API_BASE_URL` 改为设备可访问的后端地址；真机不能通过 `localhost` 访问开发电脑。

## 测试

项目使用 Hypium 编写 ArkTS 测试，其中 `RssService.test.ets` 覆盖 RSS、Atom 与兼容解析逻辑。可在 DevEco Studio 中右键 `entry/src/test` 运行本地单元测试，右键 `entry/src/ohosTest` 在设备上运行测试。

后端可用以下命令做基础健康检查：

```bash
npm start
curl http://127.0.0.1:3000/api/health
```

## 安全说明

- 不要提交 `local.properties`、API Key、JWT 密钥或运行时数据库；这些内容已加入 `.gitignore`。
- 个人 AI 模式会将 API Key 保存在应用本地 Preferences 中，并由客户端直接请求模型服务。
- 示例服务适合课程设计与本地演示。公开部署前，应配置 HTTPS、强随机 JWT 密钥、受限 CORS、速率限制、输入校验、日志与数据库备份。

## License

本项目暂未声明开源许可证。未经项目作者明确许可，请勿将代码用于超出课程学习与评审范围的用途。
