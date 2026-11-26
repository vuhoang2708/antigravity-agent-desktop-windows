"""Cổng tự kiểm tiền phát hành cho repo công khai antigravity-agent-desktop-windows."""

from __future__ import annotations

import json
import pathlib
import re
import sys

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent

SKIP_DIRS = {".git", "__pycache__", "node_modules"}

FORBIDDEN_EXTS = {".exe", ".bak", ".png", ".jpg", ".jpeg", ".pdf"}

ALLOWED_PLUGIN_JSON_KEYS = {
    "name",
    "displayName",
    "version",
    "description",
    "logo",
    "suggestedPrompts",
    "author",
    "homepage",
    "repository",
    "disabled",
}

FORBIDDEN_STRINGS = [
    "vu" + ".hoang",
    "lp" + "bs",
    "scratch" + "\\tools",
    "Teaching" + " DH",
    "b686" + "e35c",
    "f506" + "7a52",
    "80db" + "1e06",
    "1a21" + "3506",
    "w-593" + "198",
    "mcp_config_20261125" + "_pre_headed",
]

SECRET_REGEXES = [
    ("Google API key", re.compile(r"AIza[0-9A-Za-z\-_]{35}")),
    ("OpenAI/Stripe style key", re.compile(r"sk-[0-9A-Za-z]{20,}")),
    ("GitHub PAT", re.compile(r"ghp_[0-9A-Za-z]{36}")),
    ("Private key block", re.compile(r"BEGIN [A-Z ]*PRIVATE KEY")),
]

EMAIL_REGEX = re.compile(r"[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,}")
ALLOWED_EMAILS = {"user@example.com"}


def iter_repo_files(root: pathlib.Path) -> list[pathlib.Path]:
    out: list[pathlib.Path] = []
    for path in sorted(root.rglob("*")):
        if any(part in SKIP_DIRS for part in path.relative_to(root).parts):
            continue
        if path.is_file():
            out.append(path)
    return out


def check_frontmatter(text: str, rel: str, errors: list[str]) -> None:
    lines = text.splitlines()
    if not lines or lines[0].strip() != "---":
        errors.append(f"{rel}: thiếu YAML frontmatter mở đầu '---'")
        return
    try:
        end_idx = lines.index("---", 1)
    except ValueError:
        errors.append(f"{rel}: thiếu YAML frontmatter kết thúc '---'")
        return
    block = "\n".join(lines[1:end_idx])
    if "name:" not in block or "description:" not in block:
        errors.append(f"{rel}: YAML frontmatter thiếu 'name:' hoặc 'description:'")


def main() -> int:
    errors: list[str] = []
    files = iter_repo_files(REPO_ROOT)

    for path in files:
        rel = path.relative_to(REPO_ROOT).as_posix()
        name_lower = path.name.lower()

        if (
            path.suffix.lower() in FORBIDDEN_EXTS
            or ".bak." in name_lower
            or name_lower == ".env"
            or name_lower.startswith(".env.")
            or rel == "plugin/mcp_config.json"
        ):
            errors.append(f"{rel}: tệp/đuôi tệp bị cấm trong repo công khai")
            continue

        raw = path.read_bytes()
        has_bom = raw.startswith(b"\xef\xbb\xbf")
        if has_bom and path.suffix.lower() != ".ps1":
            errors.append(f"{rel}: phát hiện UTF-8 BOM (chỉ cho phép BOM trên .ps1 cho PowerShell 5.1)")
        if has_bom:
            raw_for_decode = raw[3:]
        else:
            raw_for_decode = raw

        try:
            text = raw_for_decode.decode("utf-8")
        except UnicodeDecodeError as exc:
            errors.append(f"{rel}: không giải mã được UTF-8 ({exc})")
            continue

        lower_text = text.lower()
        for bad in FORBIDDEN_STRINGS:
            if bad.lower() in lower_text:
                errors.append(f"{rel}: phát hiện chuỗi nội bộ/PII bị cấm ({bad})")

        for label, rx in SECRET_REGEXES:
            if rx.search(text):
                errors.append(f"{rel}: phát hiện nghi vấn bí mật ({label})")

        for email in EMAIL_REGEX.findall(text):
            if email.lower() not in ALLOWED_EMAILS:
                errors.append(f"{rel}: phát hiện địa chỉ email ({email})")

        if path.suffix.lower() == ".json":
            try:
                parsed = json.loads(text)
            except json.JSONDecodeError as exc:
                errors.append(f"{rel}: JSON không hợp lệ ({exc})")
                continue

            if rel == "plugin/plugin.json":
                if not isinstance(parsed, dict):
                    errors.append(f"{rel}: phải là JSON object")
                else:
                    unknown = set(parsed.keys()) - ALLOWED_PLUGIN_JSON_KEYS
                    if unknown:
                        errors.append(f"{rel}: chứa top-level field không hợp lệ: {sorted(unknown)}")
                    prompts = parsed.get("suggestedPrompts", [])
                    if not isinstance(prompts, list) or len(prompts) != 3:
                        errors.append(f"{rel}: suggestedPrompts nên có đúng 3 câu gợi ý")

        if rel.startswith("plugin/skills/") and path.name == "SKILL.md":
            check_frontmatter(text, rel, errors)

    if errors:
        print("SANITIZE_CHECK_FAILED:")
        for err in errors:
            print(f" - {err}")
        return 1

    print(f"ALL_CHECKS_PASSED (files_checked={len(files)})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
