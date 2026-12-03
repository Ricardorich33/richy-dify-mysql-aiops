# Richy MySQL Ops Agent

基于 Dify、MySQL MCP 与 MySQL 构建的数据库运维智能体.项目把自然语言运维请求转换为受控的数据库探查、SQL 生成、执行确认和结果总结流程.

![Richy MySQL Ops Agent 架构图](assets/architecture.svg)

## 项目能力

- 通过 MySQL MCP 暴露 `get_schema_info`、`get_table_sample`、`execute_sql` 三类工具。
- 在 Dify 中创建具备工具调用能力的 MySQL 运维 Agent。
- 自动探查表结构，减少模型猜测字段名导致的错误 SQL。
- 将查询与写操作分级处理：只读查询可直接执行，写入操作必须二次确认。
- 默认限制查询条数，隐藏敏感字段，并阻止高危 SQL。
- 提供 Docker Compose 和 Rocky Linux systemd 两种部署方式。
- 内置可复现的用户表和运维审计数据。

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
- 只读查询默认加 `LIMIT`，写操作必须先展示 SQL 并等待用户明确确认。
- 拒绝 `DROP`、`TRUNCATE`、无 `WHERE` 的 `DELETE` 和 `UPDATE`。
- 手机号、身份证号、邮箱等敏感字段在默认输出中脱敏。
- `.env`、真实密码和数据库数据卷不会进入版本库。

## 项目结构

```text
.
├── assets/                 # 架构图
├── db/                     # 表结构与演示数据
├── deploy/                 # systemd 与裸机安装脚本
├── docs/                   # 部署、Dify 配置和项目说明
├── mcp/                    # MySQL MCP 容器
├── prompts/                # Dify Agent 系统提示词
├── scripts/                # 数据库初始化 SQL
├── tests/                  # 仓库结构与配置检查
├── docker-compose.yml
└── README.md
```

## 延伸阅读

- [HAProxy 学习笔记](docs/haproxy-learning-guide.md)：从 frontend/backend、健康检查和负载算法，到 TLS、平滑重载、高可用及 MySQL TCP 代理。

## 开发与验证

```bash
python -m unittest discover -s tests -v
docker compose config
```

## License

MIT © 2026 Richy
