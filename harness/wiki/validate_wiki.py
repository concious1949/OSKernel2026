#!/usr/bin/env python3
"""docs/wiki 结构与链接校验器（仅 Python 标准库，离线可用）。

检查内容：
1. 解析 kernel/Cargo.toml 的 workspace 成员清单，再读取每个成员 manifest
   的 [package].name（Python < 3.11 的正则兜底同样解析 [package] 段，不
   使用目录 basename）；成员 manifest 缺失、缺少 [package].name、重复包名
   均报错。
2. 模块包页面按 [package].name 与成员一一对应：缺少与孤立均报错。
3. 目录精确约束：横切目录恰好 8 页，modules/ 根恰好 index.md，
   modules/kernel/ 恰好 7 个子域，modules/tooling/ 恰好 2 页；任何孤立
   Markdown 页面报错。
4. modules/index.md 必须至少链接全部包/子域/tooling 页面（重复链接允许）；
   链接指向 modules/ 内未知 .md 页面报错。
5. 所有模块页（包页 + 子域页 + tooling 页）包含全部必需章节且每节非空
   （允许显式写"不适用"及原因，不允许空节或裸 TODO）。
6. 本地 Markdown 链接目标存在且不逃逸仓库根；外部 URL 只统计不校验。
   首版不解析跨页标题锚点。
7. 数量动态计算：包、子域、tooling、模块页、Wiki 总页数均按实际清单
   计算期望值，不硬编码 19/7/2/37。

用法：
    python3 harness/wiki/validate_wiki.py [repo_root]
退出码：0 全部通过；1 存在结构或链接问题；2 用法/环境错误。

单元测试：harness/wiki/test_validate_wiki.py（make wiki-check 一并运行）。
"""

import argparse
import os
import re
import sys
from pathlib import Path

try:
    import tomllib
except ModuleNotFoundError:  # Python < 3.11
    tomllib = None

SCRIPT_DIR = Path(__file__).resolve().parent
DEFAULT_ROOT = SCRIPT_DIR.parents[1]  # harness/wiki -> 仓库根

# 相对 docs/wiki/ 的目录
WIKI_DIR = "docs/wiki"
MODULES_DIR = "modules"
PACKAGES_DIR = "modules/packages"
KERNEL_DIR = "modules/kernel"
TOOLING_DIR = "modules/tooling"

# 横切 8 页（docs/wiki/ 根目录的精确清单）
CROSS_CUTTING_PAGES = [
    "index.md",
    "architecture.md",
    "subsystems.md",
    "development.md",
    "verification.md",
    "incidents.md",
    "history.md",
    "log.md",
]

# 所有模块页统一的必需章节（顺序无关，标题精确匹配）
REQUIRED_SECTIONS = [
    "职责与边界",
    "源码布局与入口",
    "依赖与调用关系",
    "关键数据结构与流程",
    "不变量与并发",
    "架构和配置差异",
    "修改指南与影响面",
    "验证入口",
    "已知限制与证据",
    "维护检查",
]

# 固定的 7 个 kernel 核心子域页面与 2 个 tooling 页面
CORE_SUBDOMAINS = [
    "boot-trap",
    "tasks-process",
    "memory",
    "syscalls",
    "user-signal",
    "networking",
    "lifecycle-watchdog",
]
TOOLING_PAGES = ["build", "harness-final-2026"]

WORKSPACE_TOML = "kernel/Cargo.toml"

LINK_RE = re.compile(r"\[[^\]]*\]\(([^)]+)\)")
FENCE_RE = re.compile(r"^```.*$", re.MULTILINE)
URL_RE = re.compile(r"^(?:https?|ftp|mailto):", re.IGNORECASE)
ANCHOR_ONLY_RE = re.compile(r"^#")
EMPTY_SECTION_MARKERS = ("TODO", "TBD", "待补充", "待写")


def parse_package_name(manifest: Path):
    """读取成员 manifest 的 [package].name；缺失返回 None。
    tomllib 不可用时用正则解析 [package] 段内的 name（不依赖目录名）。"""
    text = manifest.read_text(encoding="utf-8")
    if tomllib is not None:
        try:
            data = tomllib.loads(text)
        except Exception:
            return None
        return data.get("package", {}).get("name")
    m = re.search(r"\[package\](?P<body>.*?)(?=\n\[|\Z)", text, re.S)
    if not m:
        return None
    nm = re.search(r'^\s*name\s*=\s*"([^"]+)"', m.group("body"), re.M)
    return nm.group(1) if nm else None


def workspace_packages(root: Path, issues: list):
    """解析 workspace 成员并读取每个成员的 [package].name。

    返回有序 [(member_dir, package_name)]；成员 manifest 缺失、缺少
    [package].name、重复包名写入 issues。"""
    path = root / WORKSPACE_TOML
    if tomllib is not None:
        with open(path, "rb") as f:
            data = tomllib.load(f)
        members = data.get("workspace", {}).get("members", [])
    else:  # 离线容器若为旧 Python，用正则兜底
        text = path.read_text(encoding="utf-8")
        block = re.search(r"members\s*=\s*\[(.*?)\]", text, re.S)
        members = re.findall(r'"([^"]+)"', block.group(1)) if block else []
    if not members:
        issues.append(f"{WORKSPACE_TOML}: 未解析出任何 workspace 成员")
        return []
    result = []
    seen = {}
    for member in members:
        member_dir = os.path.basename(member)
        manifest = root / "kernel" / member / "Cargo.toml"
        if not manifest.exists():
            issues.append(f"workspace 成员 {member} 缺少 manifest（{manifest}）")
            continue
        name = parse_package_name(manifest)
        if not name:
            issues.append(f"workspace 成员 {member} 的 Cargo.toml 缺少 [package].name")
            continue
        if name in seen:
            issues.append(f"重复包名 {name!r}：{seen[name]} 与 {member} 的 [package].name 相同")
            continue
        seen[name] = member
        result.append((member_dir, name))
    return result


def section_map(text: str):
    """返回 [(标题, 起始行号)]，只认二级标题。"""
    return [
        (m.group(1).strip(), text.count("\n", 0, m.start()) + 1)
        for m in re.finditer(r"^##\s+(.+)$", text, re.MULTILINE)
    ]


def section_bodies(text: str, sections):
    """把文本切成 [(标题, 行号, 正文)]。"""
    bodies = []
    lines = text.splitlines()
    for i, (title, lineno) in enumerate(sections):
        end = sections[i + 1][1] if i + 1 < len(sections) else None
        body = "\n".join(lines[lineno:end])
        bodies.append((title, lineno, body))
    return bodies


def check_required_sections(path: Path, issues: list):
    text = path.read_text(encoding="utf-8")
    sections = section_map(text)
    titles = {t for t, _ in sections}
    for required in REQUIRED_SECTIONS:
        if required not in titles:
            issues.append(f"{rel(path)}: 缺少必需章节「{required}」")
            continue
        for title, _lineno, body in section_bodies(text, sections):
            if title == required:
                stripped = body.strip()
                if not stripped:
                    issues.append(f"{rel(path)}: 章节「{required}」为空")
                elif any(marker in stripped for marker in EMPTY_SECTION_MARKERS) and len(stripped) < 40:
                    issues.append(f"{rel(path)}: 章节「{required}」仅含占位标记（{stripped[:30]}）")
                break


def strip_code_blocks(text: str):
    """去掉围栏代码块，避免其中的括号被误判为链接。"""
    lines = text.splitlines()
    out = []
    in_fence = False
    for line in lines:
        if FENCE_RE.match(line.strip()):
            in_fence = not in_fence
            out.append("")
            continue
        if not in_fence:
            out.append(line)
    return "\n".join(out)


def check_links(path: Path, root: Path, issues: list, ext_urls: list):
    text = strip_code_blocks(path.read_text(encoding="utf-8"))
    page_dir = path.parent
    for target in LINK_RE.findall(text):
        target = target.strip()
        if not target or ANCHOR_ONLY_RE.match(target):
            continue
        if URL_RE.match(target):
            ext_urls.append(target)
            continue
        target_path = target.split("#", 1)[0]  # 去掉本地锚点
        if not target_path:
            continue
        resolved = (page_dir / target_path).resolve()
        real_root = root.resolve()
        try:
            resolved.relative_to(real_root)
        except ValueError:
            issues.append(f"{rel(path)}: 链接 {target!r} 逃逸仓库根（{resolved}）")
            continue
        if not resolved.exists():
            issues.append(f"{rel(path)}: 链接目标不存在 {target!r}（{target_path}）")


def rel(path: Path) -> str:
    return path.as_posix()


def check_dir_exact(wiki: Path, subdir: str, expected_stems: list, label: str, issues: list) -> int:
    """目录必须恰好包含 expected_stems 对应的 .md 页面：缺一与多一都报错。"""
    d = wiki / subdir
    actual = sorted(p.stem for p in d.glob("*.md")) if d.exists() else []
    prefix = "" if subdir in (".", "") else subdir + "/"
    for name in sorted(set(expected_stems) - set(actual)):
        issues.append(f"缺少{label}页面：{prefix}{name}.md")
    for name in sorted(set(actual) - set(expected_stems)):
        issues.append(f"孤立{label}页面：{prefix}{name}.md（不在 {label} 清单中）")
    return len(actual)


def check_package_pages(root: Path, wiki: Path, issues: list):
    """包页面必须与 workspace 成员的 [package].name 一一对应。"""
    members = workspace_packages(root, issues)
    expected = [name for _, name in members]
    check_dir_exact(wiki, PACKAGES_DIR, expected, "包", issues)
    return expected


def check_module_index_links(wiki: Path, expected_pages: list, issues: list):
    """modules/index.md 至少链接全部预期模块页；指向 modules/ 内未知 .md
    报错。expected_pages 为相对 modules/ 的路径（packages/*.md 等）。"""
    index = wiki / "modules" / "index.md"
    if not index.exists():
        return
    text = strip_code_blocks(index.read_text(encoding="utf-8"))
    modules_root = (wiki / "modules").resolve()
    targets = set()
    for target in LINK_RE.findall(text):
        t = target.strip()
        if not t or ANCHOR_ONLY_RE.match(t) or URL_RE.match(t):
            continue
        t = t.split("#", 1)[0]
        resolved = (index.parent / t).resolve()
        try:
            resolved.relative_to(modules_root)
        except ValueError:
            continue  # modules/ 之外的链接由 check_links 校验存在性
        targets.add(resolved)
    for page in expected_pages:
        expected = (wiki / "modules" / page).resolve()
        if expected not in targets:
            kind = page.split("/")[0]
            issues.append(f"modules/index.md 未链接{kind}页面 {page}")
    known = {(wiki / "modules" / p).resolve() for p in expected_pages}
    for t in sorted(targets):
        if t.suffix != ".md":
            continue
        if t not in known:
            issues.append(f"modules/index.md 链接到未知模块页 {t.relative_to(wiki)}")
    return len(targets)


def validate(root: Path) -> dict:
    issues = []
    ext_urls = []
    root = root.resolve()
    wiki = root / WIKI_DIR

    # 目录精确约束：横切 8 页、modules/ 根、包页、子域、tooling
    n_cross_actual = check_dir_exact(
        wiki, ".", [p.removesuffix(".md") for p in CROSS_CUTTING_PAGES], "横切", issues
    )
    check_dir_exact(wiki, "modules", ["index"], "模块索引", issues)
    expected_packages = check_package_pages(root, wiki, issues)
    n_pkg_actual = check_dir_exact(wiki, PACKAGES_DIR, expected_packages, "包", issues)
    n_kernel_actual = check_dir_exact(wiki, KERNEL_DIR, CORE_SUBDOMAINS, "kernel 核心子域", issues)
    n_tooling_actual = check_dir_exact(wiki, TOOLING_DIR, TOOLING_PAGES, "tooling", issues)

    # modules/index.md 链接约束（包/子域/tooling 全覆盖，无未知模块页）
    expected_index_pages = (
        [f"packages/{name}.md" for name in expected_packages]
        + [f"kernel/{name}.md" for name in CORE_SUBDOMAINS]
        + [f"tooling/{name}.md" for name in TOOLING_PAGES]
    )
    check_module_index_links(wiki, expected_index_pages, issues)

    # 所有模块页的必需章节检查（包页 + 子域页 + tooling 页，不含 index.md）
    n_module_pages = n_pkg_actual + n_kernel_actual + n_tooling_actual
    if (wiki / "modules" / "index.md").exists():
        n_module_pages += 1  # modules/index.md 计入模块页总数
    for d in (wiki / PACKAGES_DIR, wiki / KERNEL_DIR, wiki / TOOLING_DIR):
        if not d.exists():
            continue
        for p in sorted(d.glob("*.md")):
            check_required_sections(p, issues)
            check_links(p, root, issues, ext_urls)

    # 横切 8 页与 modules/index.md 的链接校验（存在性 + 逃逸）
    for p in sorted(wiki.glob("*.md")):
        check_links(p, root, issues, ext_urls)
    index_md = wiki / "modules" / "index.md"
    if index_md.exists():
        check_links(index_md, root, issues, ext_urls)

    n_wiki_pages = len(list(wiki.rglob("*.md")))
    return {
        "root": root,
        "issues": issues,
        "ext_urls": sorted(set(ext_urls)),
        "n_pkg_pages": n_pkg_actual,
        "n_kernel_pages": n_kernel_actual,
        "n_tooling_pages": n_tooling_actual,
        "n_module_pages": n_module_pages,
        "n_wiki_pages": n_wiki_pages,
        "exp_pkg": len(expected_packages),
        "exp_kernel": len(CORE_SUBDOMAINS),
        "exp_tooling": len(TOOLING_PAGES),
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description="docs/wiki 结构与链接校验器（仅标准库）")
    parser.add_argument("root", nargs="?", default=str(DEFAULT_ROOT), help="仓库根目录")
    args = parser.parse_args(argv)
    root = Path(args.root)
    if not (root / WORKSPACE_TOML).exists():
        print(f"错误：{root} 不是仓库根（缺少 {WORKSPACE_TOML}）", file=sys.stderr)
        return 2
    result = validate(root)
    for issue in result["issues"]:
        print(f"ERROR: {issue}")
    if result["ext_urls"]:
        print(f"INFO: 外部 URL {len(result['ext_urls'])} 个未联网校验: "
              + ", ".join(result["ext_urls"][:10]))
    exp_module = result["exp_pkg"] + result["exp_kernel"] + result["exp_tooling"] + 1
    exp_wiki = len(CROSS_CUTTING_PAGES) + exp_module
    print(f"包页面 {result['n_pkg_pages']}/{result['exp_pkg']}，"
          f"kernel 子域 {result['n_kernel_pages']}/{result['exp_kernel']}，"
          f"tooling {result['n_tooling_pages']}/{result['exp_tooling']}，"
          f"模块页 {result['n_module_pages']}/{exp_module}，"
          f"Wiki 总页数 {result['n_wiki_pages']}/{exp_wiki}，"
          f"问题 {len(result['issues'])}")
    return 1 if result["issues"] else 0


if __name__ == "__main__":
    sys.exit(main())
