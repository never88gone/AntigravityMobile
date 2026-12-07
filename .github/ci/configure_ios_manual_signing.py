#!/usr/bin/env python3
"""在 CI 环境下仅将 ios/Runner.xcodeproj/project.pbxproj 中 Runner 的 Release/Profile 配置切换为 Manual 签名。"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PBX = ROOT / "ios" / "Runner.xcodeproj" / "project.pbxproj"

PROFILE_NAME = "thl_antigravity_ios_appstore"
BUNDLE_ID = "com.never88gone.antigravitymobile"


def main() -> None:
    text = PBX.read_text(encoding="utf-8")

    # 严格匹配单个 XCBuildConfiguration 块（不允许跨越到下一个 };\n\t\t\tname =）
    pattern = re.compile(
        r"(buildSettings = \{[^}]*?\};\n\s*name = (Release|Profile);)",
        re.DOTALL,
    )

    updated_count = 0

    def replacer(match: re.Match) -> str:
        nonlocal updated_count
        block = match.group(1)
        if f"PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};" not in block:
            return block
        updated_count += 1
        block = re.sub(r"\n\s*CODE_SIGN_STYLE = [^;]+;", "", block)
        block = re.sub(r"\n\s*CODE_SIGN_IDENTITY[^;]+;", "", block)
        block = re.sub(r"\n\s*PROVISIONING_PROFILE_SPECIFIER = [^;]+;", "", block)
        inject = (
            '\n\t\t\t\tCODE_SIGN_IDENTITY = "Apple Distribution";'
            '\n\t\t\t\t"CODE_SIGN_IDENTITY[sdk=iphoneos*]" = "Apple Distribution";'
            "\n\t\t\t\tCODE_SIGN_STYLE = Manual;"
            f'\n\t\t\t\tPROVISIONING_PROFILE_SPECIFIER = "{PROFILE_NAME}";'
        )
        return block.replace(
            f"PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};",
            f"PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID};{inject}",
        )

    updated = pattern.sub(replacer, text)
    if updated_count != 2:
        raise RuntimeError(f"期望精确替换 Runner 的 Release 与 Profile 共 2 处配置，实际匹配 {updated_count} 处")
    PBX.write_text(updated, encoding="utf-8")
    print(f"已将 iOS Runner Release/Profile 精确配置为 Manual 签名 ({updated_count} blocks updated)。")


if __name__ == "__main__":
    main()
