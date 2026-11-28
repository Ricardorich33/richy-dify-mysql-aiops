# 部署手册

本文提供两种部署方式：

- `docker-compose.yml`：适合本地演示和快速验证。
- `deploy/install-mcp.sh`：适合 Rocky Linux、CentOS Stream 或兼容系统，以 systemd 管理服务。

## 1. 推荐拓扑

| 角色 | 主机名 | 示例 IP | 配置 | 说明 |
| --- | --- | --- | --- | --- |
| AI 控制节点 | `richy-dify-mcp` | `10.0.0.10` | 4 核 / 8 GB / 60 GB | Dify 与 MySQL MCP |
| 数据库节点 | `richy-mysql` | `10.0.0.103` | 2 核 / 4 GB / 60 GB | MySQL 8.4 |

本次示例访问链路：

```text
Browser -> Dify -> http://richy-dify-mcp:8081/sse -> MySQL MCP -> richy-mysql:3306
```

## 2. Docker Compose 部署

### 2.1 前置条件

- Docker Engine 24 或更新版本。
- Docker Compose v2。
- Dify 已部署，并能访问 MCP 的 `8081` 端口。

### 2.2 准备环境变量

```bash
cd richy-dify-mysql-aiops
cp .env.example .env
```

至少修改以下配置：

```dotenv
MYSQL_ROOT_PASSWORD=使用足够长的随机密码
MYSQL_PASSWORD=使用独立的随机密码
MCP_SSE_ALLOWED_HOSTS=localhost:*,127.0.0.1:*,richy-mysql-mcp:*,host.docker.internal:*,10.0.0.10:*
```

如果 Dify 通过公网 IP 或域名访问 MCP，请把对应 `host:port` 加入 `MCP_SSE_ALLOWED_HOSTS`。

### 2.3 启动和检查

```bash
docker compose up -d --build
docker compose ps
docker compose logs -f mysql-mcp
```

首次启动时，MySQL 会自动执行：

- `db/01-schema.sql`：创建 `richy_ops`、`users` 和 `operations_log`。
- `db/02-seed.sql`：写入演示账号和审计记录。

### 2.4 验证 MCP

```bash
curl -N --max-time 3 http://127.0.0.1:8081/sse
```

成功时可以看到 SSE 连接建立信息。接口默认地址为：

```text
http://<MCP_HOST>:8081/sse
```

### 2.5 验证 MySQL

```bash
mysql -h 127.0.0.1 -u richy_mcp -p richy_ops
```

进入 MySQL 后执行：

```sql
SELECT id, username, status, created_at
FROM users
ORDER BY id
LIMIT 10;
```

## 3. Rocky Linux 裸机部署

### 3.1 部署 MySQL

在数据库节点执行：

```bash
hostnamectl set-hostname richy-mysql
dnf -y install mysql-server
systemctl enable --now mysqld
mysql_secure_installation
```

创建数据库与最小权限账号：

```sql
CREATE DATABASE richy_ops
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_0900_ai_ci;

CREATE USER 'richy_mcp'@'10.0.0.%'
  IDENTIFIED BY '替换为强密码';

GRANT SELECT, INSERT, UPDATE ON richy_ops.* TO 'richy_mcp'@'10.0.0.%';
FLUSH PRIVILEGES;
```

再执行 `db/01-schema.sql` 和 `db/02-seed.sql`：

```bash
mysql -u root -p < db/01-schema.sql
mysql -u root -p < db/02-seed.sql
```

### 3.2 安装 MCP Server

把项目上传到 AI 控制节点，在项目目录执行：

```bash
sudo bash deploy/install-mcp.sh
sudo vi /opt/richy-mysql-mcp/.env
sudo systemctl start richy-mysql-mcp
sudo systemctl status richy-mysql-mcp
```

安装脚本会完成：

- 创建无登录权限的系统用户 `richy-mcp`。
- 在 `/opt/richy-mysql-mcp/.venv` 创建独立 Python 虚拟环境。
- 安装 `mysql-mcp-server`。
- 安装并启用 `richy-mysql-mcp.service`。

检查监听端口：

```bash
ss -lntp | grep 8081
journalctl -u richy-mysql-mcp -n 100 --no-pager
```

## 4. 防火墙与网络

最小开放策略：

```bash
firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="10.0.0.10/32" port protocol="tcp" port="3306" accept'
firewall-cmd --permanent --add-rich-rule='rule family="ipv4" source address="10.0.0.0/24" port protocol="tcp" port="8081" accept'
firewall-cmd --reload
```

不要直接向公网开放 `3306` 和 `8081`。跨公网连接应使用 VPN、零信任网关或反向代理，并启用 TLS 和访问认证。

## 5. 常见问题

### Dify 连接 MCP 后提示 421 或 Invalid Host

将 Dify 实际访问 MCP 时使用的 `host:port` 加入 `MCP_SSE_ALLOWED_HOSTS`，然后重启 MCP。

### Dify 容器无法访问 `127.0.0.1:8081`

容器里的 `127.0.0.1` 指向容器自身。请改用宿主机内网 IP、服务名或 `host.docker.internal`。

### MCP 日志显示无法连接 MySQL

确认：

```bash
mysql -h <MYSQL_HOST> -P 3306 -u richy_mcp -p
```

同时检查 MySQL 用户授权范围、密码、网络策略和数据库监听地址。

### 重新执行初始化脚本

Docker 数据卷已经初始化时，`/docker-entrypoint-initdb.d` 不会再次执行。需要重新初始化演示环境时，先备份数据，再删除指定数据卷并重新启动。不要在含有真实数据的库上执行该操作。
