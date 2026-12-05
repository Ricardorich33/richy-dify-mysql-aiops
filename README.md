# Richy MySQL Ops Agent

[![CI](https://github.com/Ricardorich33/richy-dify-mysql-aiops/actions/workflows/ci.yml/badge.svg)](https://github.com/Ricardorich33/richy-dify-mysql-aiops/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

基于 Dify、MySQL MCP 与 MySQL 构建的数据库运维智能体参考实现。项目把自然语言运维请求转换为数据库探查、SQL 生成、执行确认和结果总结流程。

项目重点不是“让模型直接访问数据库”，而是通过 MCP 收敛数据库工具、使用最小权限账号，并在 Agent 流程中要求读写分级和写操作确认。

![Richy MySQL Ops Agent 架构图](assets/architecture.svg)

## 项目能力

- 通过 MySQL MCP 暴露 `get_schema_info`、`get_table_sample`、`execute_sql` 三类工具。
- 在 Dify 中创建具备工具调用能力的 MySQL 运维 Agent。
- 要求先探查表结构，减少模型猜测字段名导致的错误 SQL。
- 在 Agent 提示词中区分只读查询和写操作，写操作必须展示 SQL 并等待确认。
- 在 Agent 提示词中限制查询行数、敏感字段输出和高危 SQL。
- 提供 Docker Compose 和 Rocky Linux systemd 两种部署方式。
- 内置用户表、运维审计数据、验收脚本和可复现的演示流程。
- 使用独立文档入口组织部署、接入、设计和扩展资料。

> [!IMPORTANT]
> SQL 安全规则主要由 Agent 提示词和数据库最小权限共同约束。本项目适合内网演示和方案验证，不应把默认配置直接暴露到公网。生产环境加固要求见 [SECURITY.md](SECURITY.md)。

## 架构

```text
Web Browser
    |
    v
Dify Web -> Dify Agent -> MCP SSE -> MySQL MCP Server -> MySQL
```

核心组件：

| 组件 | 示例地址 | 作用 |
| --- | --- | --- |
| Dify | `http://10.0.0.10` | 提供 Agent、模型、工具和发布能力 |
| MySQL MCP Server | `http://10.0.0.10:8081/sse` | 将数据库能力封装为 MCP 工具 |
| MySQL | `10.0.0.103:3306` | 保存业务数据与运维审计记录 |

## 快速开始

### 1. 准备配置

```bash
cp .env.example .env
```

修改 `.env` 中的数据库密码、MCP 监听端口和 `MCP_SSE_ALLOWED_HOSTS`。密码不要提交到 Git。Docker 初始化密码请使用不包含单引号和反斜杠的强随机字符串。

### 2. 启动 MySQL 与 MCP

```bash
docker compose up -d --build
docker compose ps
```

首次启动会自动创建 `richy_ops` 数据库、`richy_mcp` 应用账号、`users` 表和演示数据。

### 3. 验证服务

```bash
curl -N --max-time 3 http://127.0.0.1:8081/sse
mysql -h 127.0.0.1 -u richy_mcp -p richy_ops -e "SELECT username, status FROM users;"
```

`curl` 返回 SSE 连接信息或保持连接即表示 MCP Server 已启动。

### 4. 接入 Dify

1. 进入 Dify 的“工具 > MCP > MCP 服务”。
2. 新建 MCP 服务，名称填写 `richy-mysql`。
3. 服务地址填写 Dify 容器能够访问的地址，例如 `http://host.docker.internal:8081/sse`。
4. 保存并测试连接，确认能看到 `get_schema_info`、`get_table_sample` 和 `execute_sql`。
5. 新建 Agent，导入 [Agent 提示词](prompts/richy-mysql-agent.md)，添加刚创建的 MCP 工具并发布。

详细步骤见 [Dify 配置指南](docs/dify-setup.md)。

## 文档导航

| 目标 | 文档 |
| --- | --- |
| 查看全部文档和目录约定 | [文档导航](docs/README.md) |
| 部署 MySQL、MCP 和 systemd 服务 | [部署手册](docs/deployment.md) |
| 在 Dify 中添加 MCP 并创建 Agent | [Dify 配置指南](docs/dify-setup.md) |
| 了解设计取舍和演示表达 | [项目说明](docs/project-notes.md) |
| 查看安全边界和生产建议 | [安全说明](SECURITY.md) |
| 部署 HTTP/HTTPS HAProxy 入口 | [HAProxy 部署模板](docs/haproxy-deployment-template.md) |
| 阅读 HAProxy 扩展笔记 | [HAProxy 学习笔记](docs/notes/haproxy-learning-guide.md) |

## 示例问题

```text
查看 richy_ops.users 表里所有启用的用户。
查询 age 大于 25 且 status 为 1 的用户，按年龄倒序，只展示前 3 条。
把 richy_guest 的状态更新为 2，先展示 SQL，等我确认后再执行。
分析最近有哪些运维操作，并用简洁表格总结。
```

## 推荐部署拓扑

为便于演示，可以在同一台内网主机部署 Dify、MCP 和 MySQL；生产环境建议将数据库独立部署，并限制 3306 与 8081 端口只允许可信网段访问。

| 角色 | 主机名 | 示例 IP | 配置 |
| --- | --- | --- | --- |
| AI 控制节点 | `richy-dify-mcp` | `10.0.0.10` | 4 核 / 8 GB / 60 GB |
| 数据库节点 | `richy-mysql` | `10.0.0.103` | 2 核 / 4 GB / 60 GB |

## 裸机部署

Rocky Linux 或兼容系统可执行：

```bash
sudo bash deploy/install-mcp.sh
sudo vi /opt/richy-mysql-mcp/.env
sudo systemctl enable --now richy-mysql-mcp
sudo systemctl status richy-mysql-mcp
```

完整说明见 [部署手册](docs/deployment.md)。

## 安全设计

- `richy_mcp` 仅授予业务数据库所需的 `SELECT`、`INSERT`、`UPDATE` 权限。
- Agent 提示词要求只读查询默认加 `LIMIT`，写操作先展示 SQL 并等待用户明确确认。
- Agent 提示词拒绝 `DROP`、`TRUNCATE`、无 `WHERE` 的 `DELETE` 和 `UPDATE`。
- Agent 提示词要求手机号、身份证号、邮箱等敏感字段在输出中脱敏。
- `.env`、真实密码和数据库数据卷不会进入版本库。
- MCP 默认监听 `0.0.0.0:8081` 且未内置用户认证，必须通过防火墙、内网或认证网关限制访问。

需要特别区分“提示词约束”和“代理层强制校验”。当前实现没有在 MCP 前面增加独立 SQL 策略引擎，因此生产环境应补充网关鉴权、SQL 审计、审批流和行列级授权，详见 [安全说明](SECURITY.md)。

## 项目结构

```text
.
├── .github/workflows/      # CI 校验
├── assets/                 # 架构图
├── db/                     # 自动初始化脚本、表结构与演示数据
│   └── manual/             # 已有 MySQL 实例使用的人工初始化脚本
├── deploy/                 # systemd 与裸机安装脚本
├── docs/                   # 文档入口、部署、接入与设计说明
│   └── notes/              # 与运行无直接关系的扩展笔记
├── mcp/                    # MySQL MCP 容器
├── prompts/                # Dify Agent 系统提示词
├── scripts/                # 仓库验证脚本
├── tests/                  # 仓库结构与配置检查
├── docker-compose.yml
├── SECURITY.md
└── README.md
```

## 开发与验证

```bash
python -m unittest discover -s tests -v
bash -n deploy/install-mcp.sh
bash -n db/00-app-user.sh
docker compose config
```

也可以运行统一检查脚本：

```bash
bash scripts/verify.sh
```

CI 会执行仓库结构测试、Shell 语法检查和 Docker Compose 配置校验。

## License

MIT © 2026 Richy
