# 文档导航

README 负责快速理解和启动项目；本页负责把部署、配置、设计说明和扩展资料分开，避免根目录过于拥挤。

## 主线文档

| 文档 | 内容 | 建议阅读时机 |
| --- | --- | --- |
| [项目 README](../README.md) | 项目定位、能力、快速开始和目录说明 | 第一次了解项目 |
| [部署手册](deployment.md) | Docker Compose、MySQL、systemd、防火墙与排障 | 准备部署或迁移环境 |
| [Dify 配置指南](dify-setup.md) | 添加 MCP、创建 Agent、发布与验收 | 接入 Dify 时 |
| [项目设计与面试表达](project-notes.md) | 设计取舍、风险控制和演示脚本 | 复盘架构或准备分享 |

## Agent 与配置

| 文件 | 用途 |
| --- | --- |
| [Agent 系统提示词](../prompts/richy-mysql-agent.md) | 定义工具调用顺序、写操作确认和安全规则 |
| [Compose 环境变量模板](../.env.example) | Docker Compose 部署所需的最小配置 |
| [裸机 MCP 环境变量模板](../deploy/mysql-mcp.env.example) | systemd 部署所用的服务端配置 |
| [手工账号初始化 SQL](../db/manual/create-app-user.sql) | 已有 MySQL 实例的人工初始化路径，不参与 Compose 自动执行 |

## 扩展资料

| 文档 | 说明 |
| --- | --- |
| [HAProxy 部署模板](haproxy-deployment-template.md) | HTTP/HTTPS 入口、健康检查、TLS、Keepalived 和 MySQL TCP 代理部署骨架 |
| [HAProxy 学习笔记](notes/haproxy-learning-guide.md) | 四层/七层代理、健康检查、高可用与 MySQL TCP 代理；属于扩展阅读，不是运行依赖 |

## 维护约定

- 运行步骤和最短命令放在项目 README。
- 完整操作、验收与排障放在 `docs/` 主线文档。
- 与项目运行没有直接关系的专题笔记放在 `docs/notes/`。
- 自动初始化脚本只放在 `db/` 根目录；人工执行脚本放在 `db/manual/`。
- 不在文档中写入真实密码、私钥、内网凭据或生产数据。
