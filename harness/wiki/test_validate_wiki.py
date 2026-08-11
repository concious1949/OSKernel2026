#!/usr/bin/env python3
"""validate_wiki.py 的单元测试（标准库 unittest，离线运行，共 23 例）。

每个用例在临时目录构造一个最小仓库 fixture（含 kernel/Cargo.toml、每个成员
的 manifest 与 docs/wiki/），对 fixture 运行校验并断言问题列表。每个缺口
都有"先失败、修正后通过"的对照。
"""

import shutil
import tempfile
import unittest
from pathlib import Path

import validate_wiki as vw

# 测试用迷你 workspace：[(成员路径, [package].name)]
DEFAULT_SPECS = [
    ("crates/devices", "devices"),
    ("crates/executor", "executor"),
    ("kernel", "kernel"),
]
PACKAGE_NAMES = [name for _, name in DEFAULT_SPECS]


def full_sections(text: str) -> str:
    """生成一个含全部必需章节的正文模板（各节非空）。"""
    out = [text]
    for i, sec in enumerate(vw.REQUIRED_SECTIONS):
        out.append(f"\n## {sec}\n\n内容 {i}：{sec} 的说明正文。\n")
    return "\n".join(out)


def make_fixture(root: Path, specs=None, package_pages=None):
    """构造最小合法 wiki。

    specs: [(成员路径, [package].name)]，决定 workspace 与包页面名。
    package_pages: 要写入的包页面名列表（默认 = specs 的 package name）；
    传 None 之外的值可构造"缺页"场景。
    """
    specs = specs if specs is not None else DEFAULT_SPECS
    member_lines = ",\n".join(f'    "{m}"' for m, _ in specs)
    (root / "kernel").mkdir(parents=True)
    (root / "kernel" / "Cargo.toml").write_text(
        f"[workspace]\nresolver = '2'\nmembers = [\n{member_lines},\n]\n",
        encoding="utf-8",
    )
    for member, name in specs:
        mdir = root / "kernel" / member
        mdir.mkdir(parents=True)
        (mdir / "Cargo.toml").write_text(
            f'[package]\nname = "{name}"\nversion = "0.1.0"\nedition = "2021"\n',
            encoding="utf-8",
        )

    wiki = root / "docs" / "wiki"
    pkg_dir = wiki / "modules" / "packages"
    kernel_dir = wiki / "modules" / "kernel"
    tool_dir = wiki / "modules" / "tooling"
    for d in (pkg_dir, kernel_dir, tool_dir):
        d.mkdir(parents=True)

    pages = [name for _, name in specs] if package_pages is None else package_pages
    for name in pages:
        body = full_sections(f"# {name}\n\n{name} 包职责摘要。")
        if name == "devices":
            body += "\n\n## 扩展说明\n\n对 devices 的补充链接：[架构](../../architecture.md)。\n"
        (pkg_dir / f"{name}.md").write_text(body, encoding="utf-8")

    for name in vw.CORE_SUBDOMAINS:
        (kernel_dir / f"{name}.md").write_text(full_sections(f"# {name}\n\n子域摘要。"), encoding="utf-8")
    for name in vw.TOOLING_PAGES:
        (tool_dir / f"{name}.md").write_text(full_sections(f"# {name}\n\ntooling 摘要。"), encoding="utf-8")

    index_lines = ["# 模块索引", "", "## 包"]
    for name in pages:
        index_lines.append(f"- [{name}](packages/{name}.md)")
    index_lines += ["", "## 核心子域"]
    for name in vw.CORE_SUBDOMAINS:
        index_lines.append(f"- [{name}](kernel/{name}.md)")
    index_lines += ["", "## tooling"]
    for name in vw.TOOLING_PAGES:
        index_lines.append(f"- [{name}](tooling/{name}.md)")
    (wiki / "modules" / "index.md").write_text("\n".join(index_lines), encoding="utf-8")

    for name in vw.CROSS_CUTTING_PAGES:
        (wiki / name).write_text(f"# {name}\n\n入口页。\n", encoding="utf-8")
    return wiki


def error_lines(result) -> list:
    return [e for e in result["issues"]]


class WikiValidatorTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="wiki-test-"))

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    # ---- 正向基线 ----

    def test_complete_wiki_passes(self):
        root = self.tmp
        make_fixture(root)
        result = vw.validate(root)
        self.assertEqual(result["issues"], [])
        self.assertEqual(result["n_pkg_pages"], 3)
        self.assertEqual(result["exp_pkg"], 3)
        self.assertEqual(result["n_wiki_pages"], 3 + 7 + 2 + 1 + 8)  # 包+子域+tooling+索引+横切

    # ---- 包页 ----

    def test_missing_package_page(self):
        root = self.tmp
        make_fixture(root, package_pages=["devices", "executor"])  # 缺 kernel
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("缺少包页面" in i and "kernel.md" in i for i in issues), issues)
        # 修正后通过
        (root / "docs" / "wiki" / "modules" / "packages" / "kernel.md").write_text(
            full_sections("# kernel"), encoding="utf-8"
        )
        index = root / "docs" / "wiki" / "modules" / "index.md"
        text = index.read_text(encoding="utf-8").replace(
            "## 核心子域", "- [kernel](packages/kernel.md)\n\n## 核心子域"
        )
        index.write_text(text, encoding="utf-8")
        self.assertEqual(vw.validate(root)["issues"], [])

    def test_orphan_package_page(self):
        root = self.tmp
        make_fixture(root)
        (root / "docs" / "wiki" / "modules" / "packages" / "ghost.md").write_text(
            full_sections("# ghost"), encoding="utf-8"
        )
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("孤立包页面" in i and "ghost" in i for i in issues), issues)
        # 修正后通过
        (root / "docs" / "wiki" / "modules" / "packages" / "ghost.md").unlink()
        self.assertEqual(vw.validate(root)["issues"], [])

    def test_dir_name_differs_from_package_name(self):
        """包页面按 [package].name 命名；目录名与 name 不同时必须按 name 检查。"""
        root = self.tmp
        specs = DEFAULT_SPECS + [("crates/my-lib", "my_lib")]
        make_fixture(root, specs=specs)  # 写 packages/my_lib.md -> 通过
        result = vw.validate(root)
        self.assertEqual(result["issues"], [])
        # 负向：按目录名 my-lib 建页 -> 缺 my_lib、孤立 my-lib
        pkg = root / "docs" / "wiki" / "modules" / "packages"
        (pkg / "my_lib.md").unlink()
        (pkg / "my-lib.md").write_text(full_sections("# my-lib"), encoding="utf-8")
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("缺少包页面" in i and "my_lib.md" in i for i in issues), issues)
        self.assertTrue(any("孤立包页面" in i and "my-lib.md" in i for i in issues), issues)
        # 修正后通过：恢复按 [package].name 命名的页面
        (pkg / "my-lib.md").unlink()
        (pkg / "my_lib.md").write_text(full_sections("# my_lib"), encoding="utf-8")
        self.assertEqual(vw.validate(root)["issues"], [])

    def test_duplicate_package_name(self):
        root = self.tmp
        specs = DEFAULT_SPECS + [("crates/dup", "dup"), ("filesystem/dup2", "dup")]
        make_fixture(root, specs=specs)
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("重复包名" in i and "dup" in i for i in issues), issues)
        # 修正后通过：把第二个改名为 dup2（dup 与 dup2 并存）
        (root / "kernel" / "filesystem" / "dup2" / "Cargo.toml").write_text(
            '[package]\nname = "dup2"\nversion = "0.1.0"\nedition = "2021"\n',
            encoding="utf-8",
        )
        pkg = root / "docs" / "wiki" / "modules" / "packages"
        (pkg / "dup2.md").write_text(full_sections("# dup2"), encoding="utf-8")
        index = root / "docs" / "wiki" / "modules" / "index.md"
        text = index.read_text(encoding="utf-8").replace(
            "## 核心子域", "- [dup2](packages/dup2.md)\n\n## 核心子域"
        )
        index.write_text(text, encoding="utf-8")
        self.assertEqual(vw.validate(root)["issues"], [])

    def test_missing_member_manifest(self):
        root = self.tmp
        specs = DEFAULT_SPECS + [("crates/nomanifest", "nomanifest")]
        make_fixture(root, specs=specs)
        # 删除该成员的 manifest -> 报错（同时该包页变成孤立）
        (root / "kernel" / "crates" / "nomanifest" / "Cargo.toml").unlink()
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("缺少 manifest" in i and "nomanifest" in i for i in issues), issues)
        self.assertTrue(any("孤立包页面" in i and "nomanifest" in i for i in issues), issues)
        # 修正后通过：恢复 manifest
        (root / "kernel" / "crates" / "nomanifest" / "Cargo.toml").write_text(
            '[package]\nname = "nomanifest"\nversion = "0.1.0"\nedition = "2021"\n',
            encoding="utf-8",
        )
        self.assertEqual(vw.validate(root)["issues"], [])

    # ---- 固定模块页（子域 / tooling）----

    def test_missing_subdomain_page(self):
        root = self.tmp
        make_fixture(root)
        (root / "docs" / "wiki" / "modules" / "kernel" / "memory.md").unlink()
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("缺少kernel 核心子域页面" in i and "memory" in i for i in issues), issues)
        # 修正后通过
        (root / "docs" / "wiki" / "modules" / "kernel" / "memory.md").write_text(
            full_sections("# memory"), encoding="utf-8"
        )
        self.assertEqual(vw.validate(root)["issues"], [])

    def test_missing_tooling_page(self):
        root = self.tmp
        make_fixture(root)
        (root / "docs" / "wiki" / "modules" / "tooling" / "build.md").unlink()
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("缺少tooling页面" in i and "build" in i for i in issues), issues)
        # 修正后通过
        (root / "docs" / "wiki" / "modules" / "tooling" / "build.md").write_text(
            full_sections("# build"), encoding="utf-8"
        )
        self.assertEqual(vw.validate(root)["issues"], [])

    def test_orphan_fixed_module_page(self):
        root = self.tmp
        make_fixture(root)
        (root / "docs" / "wiki" / "modules" / "kernel" / "extra.md").write_text(
            full_sections("# extra"), encoding="utf-8"
        )
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("孤立kernel 核心子域页面" in i and "extra" in i for i in issues), issues)
        # 修正后通过
        (root / "docs" / "wiki" / "modules" / "kernel" / "extra.md").unlink()
        self.assertEqual(vw.validate(root)["issues"], [])

    # ---- 横切页 ----

    def test_missing_cross_cutting_page(self):
        root = self.tmp
        make_fixture(root)
        (root / "docs" / "wiki" / "incidents.md").unlink()
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("缺少横切页面" in i and "incidents.md" in i for i in issues), issues)
        # 修正后通过
        (root / "docs" / "wiki" / "incidents.md").write_text("# incidents\n\n入口页。\n", encoding="utf-8")
        self.assertEqual(vw.validate(root)["issues"], [])

    def test_orphan_cross_cutting_page(self):
        root = self.tmp
        make_fixture(root)
        (root / "docs" / "wiki" / "extra.md").write_text("# extra\n", encoding="utf-8")
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("孤立横切页面" in i and "extra" in i for i in issues), issues)
        # 修正后通过
        (root / "docs" / "wiki" / "extra.md").unlink()
        self.assertEqual(vw.validate(root)["issues"], [])

    def test_orphan_modules_root_page(self):
        root = self.tmp
        make_fixture(root)
        (root / "docs" / "wiki" / "modules" / "extra.md").write_text("# extra\n", encoding="utf-8")
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("孤立模块索引页面" in i and "extra" in i for i in issues), issues)
        # 修正后通过
        (root / "docs" / "wiki" / "modules" / "extra.md").unlink()
        self.assertEqual(vw.validate(root)["issues"], [])

    # ---- 索引链接 ----

    def test_index_missing_package_link(self):
        root = self.tmp
        make_fixture(root)
        index = root / "docs" / "wiki" / "modules" / "index.md"
        text = index.read_text(encoding="utf-8").replace(
            "- [kernel](packages/kernel.md)", "- [kernel](packages/krenel.md)"
        )
        index.write_text(text, encoding="utf-8")
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("未链接packages页面" in i and "packages/kernel.md" in i for i in issues), issues)
        self.assertTrue(any("链接到未知模块页" in i for i in issues), issues)
        # 修正后通过
        text = index.read_text(encoding="utf-8").replace(
            "- [kernel](packages/krenel.md)", "- [kernel](packages/kernel.md)"
        )
        index.write_text(text, encoding="utf-8")
        self.assertEqual(vw.validate(root)["issues"], [])

    def test_subdomain_not_in_index(self):
        root = self.tmp
        make_fixture(root)
        index = root / "docs" / "wiki" / "modules" / "index.md"
        text = index.read_text(encoding="utf-8").replace(
            "- [memory](kernel/memory.md)", ""
        )
        index.write_text(text, encoding="utf-8")
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("未链接kernel页面" in i and "kernel/memory.md" in i for i in issues), issues)
        # 修正后通过
        text = index.read_text(encoding="utf-8").replace(
            "## 核心子域",
            "## 核心子域\n- [memory](kernel/memory.md)",
        )
        index.write_text(text, encoding="utf-8")
        self.assertEqual(vw.validate(root)["issues"], [])

    def test_tooling_not_in_index(self):
        root = self.tmp
        make_fixture(root)
        index = root / "docs" / "wiki" / "modules" / "index.md"
        text = index.read_text(encoding="utf-8").replace(
            "- [build](tooling/build.md)", ""
        )
        index.write_text(text, encoding="utf-8")
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("未链接tooling页面" in i and "tooling/build.md" in i for i in issues), issues)
        # 修正后通过
        text = index.read_text(encoding="utf-8").replace(
            "## tooling",
            "## tooling\n- [build](tooling/build.md)",
        )
        index.write_text(text, encoding="utf-8")
        self.assertEqual(vw.validate(root)["issues"], [])

    def test_duplicate_index_links_ok(self):
        root = self.tmp
        make_fixture(root)
        index = root / "docs" / "wiki" / "modules" / "index.md"
        text = index.read_text(encoding="utf-8") + "\n- [devices 再入口](packages/devices.md)\n"
        index.write_text(text, encoding="utf-8")
        result = vw.validate(root)
        self.assertEqual(result["issues"], [])

    # ---- 章节 ----

    def test_missing_section(self):
        root = self.tmp
        make_fixture(root)
        p = root / "docs" / "wiki" / "modules" / "packages" / "kernel.md"
        text = p.read_text(encoding="utf-8")
        text = text.replace("\n## 不变量与并发\n\n内容 4：不变量与并发 的说明正文。\n", "\n")
        p.write_text(text, encoding="utf-8")
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("缺少必需章节「不变量与并发」" in i for i in issues), issues)

    def test_empty_section(self):
        root = self.tmp
        make_fixture(root)
        p = root / "docs" / "wiki" / "modules" / "packages" / "kernel.md"
        text = p.read_text(encoding="utf-8")
        text = text.replace("\n## 维护检查\n\n内容 9：维护检查 的说明正文。\n", "\n## 维护检查\n\n")
        p.write_text(text, encoding="utf-8")
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("章节「维护检查」为空" in i for i in issues), issues)

    def test_todo_only_section(self):
        root = self.tmp
        make_fixture(root)
        p = root / "docs" / "wiki" / "modules" / "packages" / "kernel.md"
        text = p.read_text(encoding="utf-8")
        text = text.replace("\n## 维护检查\n\n内容 9：维护检查 的说明正文。\n", "\n## 维护检查\n\nTODO\n")
        p.write_text(text, encoding="utf-8")
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("仅含占位标记" in i for i in issues), issues)

    # ---- 链接 ----

    def test_broken_link(self):
        root = self.tmp
        make_fixture(root)
        p = root / "docs" / "wiki" / "modules" / "packages" / "devices.md"
        text = p.read_text(encoding="utf-8")
        text = text.replace("[架构](../../architecture.md)", "[架构](../no-such-page.md)")
        p.write_text(text, encoding="utf-8")
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("链接目标不存在" in i and "no-such-page" in i for i in issues), issues)

    def test_out_of_repo_link(self):
        root = self.tmp
        make_fixture(root)
        p = root / "docs" / "wiki" / "modules" / "packages" / "devices.md"
        text = p.read_text(encoding="utf-8")
        text = text.replace("[架构](../../architecture.md)", "[越界](../../../../../../../etc/passwd)")
        p.write_text(text, encoding="utf-8")
        issues = error_lines(vw.validate(root))
        self.assertTrue(any("逃逸仓库根" in i for i in issues), issues)

    def test_chinese_filename_link_ok(self):
        root = self.tmp
        make_fixture(root)
        # 中文文件名目标放在 docs/ 下（不在任何受目录约束的 wiki 目录内）
        (root / "docs" / "中文页面.md").write_text("# 中文页面\n", encoding="utf-8")
        p = root / "docs" / "wiki" / "modules" / "packages" / "devices.md"
        text = p.read_text(encoding="utf-8")
        text = text.replace("[架构](../../architecture.md)", "[中文页面](../../../中文页面.md)")
        p.write_text(text, encoding="utf-8")
        result = vw.validate(root)
        self.assertEqual(result["issues"], [])

    def test_external_url_not_checked(self):
        root = self.tmp
        make_fixture(root)
        p = root / "docs" / "wiki" / "modules" / "packages" / "devices.md"
        text = p.read_text(encoding="utf-8")
        text = text.replace("[架构](../../architecture.md)",
                            "[外部](https://example.com/spec)")
        p.write_text(text, encoding="utf-8")
        result = vw.validate(root)
        self.assertEqual(result["issues"], [])
        self.assertIn("https://example.com/spec", result["ext_urls"])

    def test_link_with_anchor_ok(self):
        root = self.tmp
        make_fixture(root)
        p = root / "docs" / "wiki" / "modules" / "packages" / "devices.md"
        text = p.read_text(encoding="utf-8")
        text = text.replace("[架构](../../architecture.md)", "[架构](../../architecture.md#section)")
        p.write_text(text, encoding="utf-8")
        result = vw.validate(root)
        self.assertEqual(result["issues"], [])

    def test_code_block_not_parsed_as_link(self):
        root = self.tmp
        make_fixture(root)
        p = root / "docs" / "wiki" / "modules" / "packages" / "devices.md"
        text = p.read_text(encoding="utf-8")
        text += "\n```\n[不存在的链接](no-such-file.md)\n```\n"
        p.write_text(text, encoding="utf-8")
        result = vw.validate(root)
        self.assertEqual(result["issues"], [])

    # ---- 正则兜底（Python < 3.11）----

    def test_regex_fallback_without_tomllib(self):
        """tomllib 不可用时，members 与 [package].name 都由正则解析。"""
        root = self.tmp
        make_fixture(root)
        saved = vw.tomllib
        vw.tomllib = None
        try:
            issues = []
            packages = vw.workspace_packages(root, issues)
            self.assertEqual(sorted(n for _, n in packages), sorted(PACKAGE_NAMES))
            self.assertEqual(issues, [])
            result = vw.validate(root)
            self.assertEqual(result["issues"], [])
        finally:
            vw.tomllib = saved


if __name__ == "__main__":
    unittest.main()
