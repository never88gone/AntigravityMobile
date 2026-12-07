#!/usr/bin/env python3
"""从 GitHub Secrets 环境变量临时生成 Android 签名文件与 android/key.properties，构建完成后自动清理。"""
import argparse
import base64
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def escape_prop(value: str) -> str:
    out = []
    for ch in value:
        if ch in "\\:=#! ":
            out.append("\\" + ch)
        else:
            out.append(ch)
    return "".join(out)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--clean", action="store_true")
    args = parser.parse_args()

    runner_temp = Path(os.environ.get("RUNNER_TEMP", "/tmp"))
    key_file = runner_temp / "thl-release.jks"
    prop_file = ROOT / "android" / "key.properties"

    if args.clean:
        for f in (key_file, prop_file):
            if f.exists():
                f.unlink()
        print("已清理临时 Android 签名凭证。")
        return

    b64 = os.environ.get("ANDROID_KEYSTORE_BASE64", "").strip()
    store_pwd = os.environ.get("ANDROID_KEYSTORE_PASSWORD", "").strip()
    alias = os.environ.get("ANDROID_KEY_ALIAS", "").strip()
    key_pwd = os.environ.get("ANDROID_KEY_PASSWORD", "").strip()

    if not all([b64, store_pwd, alias, key_pwd]):
        print("::warning::未完整配置 Android 签名 Secrets，将使用 Debug 签名构建。")
        return

    raw = base64.b64decode("".join(b64.split()), validate=True)
    key_file.write_bytes(raw)
    key_file.chmod(0o600)

    lines = [
        f"storeFile={escape_prop(key_file.as_posix())}\n",
        f"storePassword={escape_prop(store_pwd)}\n",
        f"keyAlias={escape_prop(alias)}\n",
        f"keyPassword={escape_prop(key_pwd)}\n",
    ]
    prop_file.write_text("".join(lines), encoding="ascii")
    prop_file.chmod(0o600)
    print("已注入临时 Android Release 签名配置。")


if __name__ == "__main__":
    main()
