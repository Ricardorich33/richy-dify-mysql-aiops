# Dify 配置指南

## 1. 添加 MCP 服务

在 Dify 中进入“工具 > MCP > MCP 服务”，点击添加：

| 配置项 | 示例值 |
| --- | --- |
| 名称 | `richy-mysql` |
| 类型 | 远程 MCP / SSE |
| 服务地址 | `http://10.0.0.10:8081/sse` |
| 超时 | `30` 秒 |

如果 Dify 与 MCP 位于同一宿主机，但运行在不同 Docker 网络，可尝试：

```text
http://host.docker.internal:8081/sse
```

Linux 上的 Dify Compose 可能需要在 `docker-compose.yaml` 增加：

```yaml
extra_hosts:
  - "host.docker.internal:host-gateway"
```

保存后点击测试连接，工具列表中应出现：

- `get_schema_info`
- `get_table_sample`
- `execute_sql`

如果只看到部分工具，先检查 MCP Server 日志和权限配置。

## 2. 创建 Agent

进入 Dify 的“Agent”，选择一个支持工具调用的模型，然后完成以下配置：

| 配置项 | 建议值 |
| --- | --- |
| 应用名称 | `Richy MySQL Ops Agent` |
| 应用描述 | 使用自然语言安全查询和运维 MySQL |
| 模式 | Agent |
| 工具 | 添加 `richy-mysql` |

把 [prompts/richy-mysql-agent.md](../prompts/richy-mysql-agent.md) 的完整内容粘贴到系统提示词。

建议启用：

- 最大迭代次数：`6`
- 工具调用超时：`30` 秒
- 对话开场白：`你好，我是 Richy MySQL 运维助手。可以先告诉我你要查询的表或业务问题。`

## 3. 发布

1. 在调试面板询问：“先查看 `richy_ops` 中有哪些表。”
2. 确认 Agent 调用了 `get_schema_info` 或 `execute_sql`。
3. 询问：“查询 `users` 中所有启用用户。”
4. 确认结果以表格或摘要输出，而不是原始 JSON。
5. 点击发布，生成 Web 应用或 API 访问入口。

## 4. 验收清单

- MCP 连接测试成功。
- Agent 能看到三个 MCP 工具。
- 查询前会先确认字段结构。
- `SELECT` 查询只读，不会触发写操作。
- 更新数据前，Agent 会展示 SQL 并等待“确认执行”。
- `DROP`、`TRUNCATE`、无 `WHERE` 的更新会被拒绝。
- 敏感字段在结果中已脱敏。
- 最终回答会进行自然语言总结。

## 5. 调优建议

### Agent 经常猜测字段名

在系统提示词中强化“未知表结构必须先调用 `get_schema_info`”，并减少无关的示例问题。

### 查到了错误数据库

在 Agent 提示词中固定默认数据库为 `richy_ops`，其他数据库必须经过用户明确指定。

### 工具调用过多

让模型对同一轮问题先规划所需表，再一次性获取相关表结构，避免逐字段调用。

### 问答结果太长

要求模型只返回业务相关列，默认展示不超过 20 行，完整结果通过摘要或分页方式给出。
