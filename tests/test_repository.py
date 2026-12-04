from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]


class RepositoryTests(unittest.TestCase):
    def test_required_files_exist(self):
        required = [
            "README.md",
            "SECURITY.md",
            "docker-compose.yml",
            "db/00-app-user.sh",
            "db/01-schema.sql",
            "db/02-seed.sql",
            "db/manual/create-app-user.sql",
            "docs/README.md",
            "docs/deployment.md",
            "docs/dify-setup.md",
            "docs/project-notes.md",
            "docs/notes/haproxy-learning-guide.md",
            "prompts/richy-mysql-agent.md",
            "deploy/install-mcp.sh",
            "deploy/systemd/richy-mysql-mcp.service",
        ]
        for relative_path in required:
            self.assertTrue((ROOT / relative_path).is_file(), relative_path)

    def test_branding_is_consistent(self):
        readme = (ROOT / "README.md").read_text(encoding="utf-8")
        compose = (ROOT / "docker-compose.yml").read_text(encoding="utf-8")
        schema = (ROOT / "db/01-schema.sql").read_text(encoding="utf-8")
        self.assertIn("Richy", readme)
        self.assertIn("richy-mysql", compose)
        self.assertIn("richy_ops", schema)

    def test_agent_safety_rules(self):
        prompt = (ROOT / "prompts/richy-mysql-agent.md").read_text(encoding="utf-8")
        self.assertIn("确认执行", prompt)
        self.assertIn("DROP TABLE", prompt)
        self.assertIn("LIMIT 50", prompt)
        self.assertIn("敏感字段", prompt)
        self.assertIn("禁止执行 `DELETE`", prompt)

    def test_compose_has_expected_services(self):
        compose = (ROOT / "docker-compose.yml").read_text(encoding="utf-8")
        self.assertIn("  mysql:", compose)
        self.assertIn("  mysql-mcp:", compose)
        self.assertIn("richy_mysql_data", compose)
        self.assertIn("/sse", (ROOT / "README.md").read_text(encoding="utf-8"))

    def test_docker_user_uses_least_privilege(self):
        init_script = (ROOT / "db/00-app-user.sh").read_text(encoding="utf-8")
        self.assertIn("GRANT SELECT, INSERT, UPDATE", init_script)
        self.assertNotIn("GRANT ALL", init_script)

    def test_docs_have_a_single_entry_point(self):
        readme = (ROOT / "README.md").read_text(encoding="utf-8")
        docs_index = (ROOT / "docs/README.md").read_text(encoding="utf-8")
        self.assertIn("](docs/README.md)", readme)
        for relative_path in (
            "deployment.md",
            "dify-setup.md",
            "project-notes.md",
            "notes/haproxy-learning-guide.md",
        ):
            self.assertIn(relative_path, docs_index)
            self.assertTrue((ROOT / "docs" / relative_path).is_file(), relative_path)

    def test_security_boundary_is_explicit(self):
        readme = (ROOT / "README.md").read_text(encoding="utf-8")
        security = (ROOT / "SECURITY.md").read_text(encoding="utf-8")
        self.assertIn("提示词约束", readme)
        self.assertIn("代理层强制校验", readme)
        self.assertIn("不是代理层的强制策略", security)
        self.assertIn("未内置用户认证", security)


if __name__ == "__main__":
    unittest.main()
