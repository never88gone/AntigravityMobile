#!/usr/bin/env python3
"""自动为上传至 App Store Connect 的 1.0.0 构建设置中文测试说明、提交 Beta 审核并分发至 TestFlight 公开组。"""
import argparse
import base64
import json
import os
import plistlib
import ssl
import time
import urllib.error
import urllib.request
import zipfile
from pathlib import Path
from urllib.parse import urlencode

import certifi
import jwt

BASE = "https://api.appstoreconnect.apple.com/v1"
BUNDLE_ID = "com.never88gone.antigravitymobile"


def get_credentials() -> tuple[str, str, str]:
    key_id = os.environ.get("APP_STORE_CONNECT_KEY_ID", "").strip()
    issuer_id = os.environ.get("APP_STORE_CONNECT_ISSUER_ID", "").strip()
    raw_key = os.environ.get("APP_STORE_CONNECT_PRIVATE_KEY", "").strip()
    if not all([key_id, issuer_id, raw_key]):
        raise RuntimeError("缺少 APP_STORE_CONNECT_* Secrets 环境变量")
    if "BEGIN PRIVATE KEY" not in raw_key:
        raw_key = base64.b64decode(raw_key).decode("utf-8")
    return key_id, issuer_id, raw_key


def make_jwt(key_id: str, issuer_id: str, private_key: str) -> str:
    now = int(time.time())
    return jwt.encode(
        {"iss": issuer_id, "exp": now + 1200, "aud": "appstoreconnect-v1"},
        private_key,
        algorithm="ES256",
        headers={"kid": key_id},
    )


class ApiHttpError(RuntimeError):
    def __init__(self, code: int, method: str, url: str, body: str) -> None:
        super().__init__(f"HTTP {code} {method} {url}: {body}")
        self.code = code
        self.body = body


def api_request(path: str, token: str, method: str = "GET", body: dict | None = None) -> dict:
    ctx = ssl.create_default_context(cafile=certifi.where())
    url = path if path.startswith("https://") else BASE + path
    headers = {
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json",
        "Accept": "application/json",
    }
    data = json.dumps(body).encode("utf-8") if body is not None else None
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, context=ctx, timeout=35) as resp:
            raw = resp.read().decode("utf-8")
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as err:
        err_body = err.read().decode("utf-8", errors="replace")
        print(f"HTTP {err.code} {method} {url}: {err_body}", flush=True)
        raise ApiHttpError(err.code, method, url, err_body) from err


def request_retry(path: str, key_id: str, issuer_id: str, priv: str, method: str = "GET", body: dict | None = None) -> dict:
    for attempt in range(4):
        try:
            return api_request(path, make_jwt(key_id, issuer_id, priv), method=method, body=body)
        except (ApiHttpError, urllib.error.URLError, TimeoutError, ConnectionError) as err:
            transient = not isinstance(err, ApiHttpError) or err.code in (429, 500, 502, 503, 504)
            if method != "GET" or not transient or attempt == 3:
                raise
            time.sleep(2 ** (attempt + 1))
    return {}


def inspect_ipa(ipa_path: Path) -> dict:
    with zipfile.ZipFile(ipa_path, "r") as zf:
        for name in zf.namelist():
            if name.startswith("Payload/") and name.endswith(".app/Info.plist") and name.count("/") == 2:
                return plistlib.loads(zf.read(name))
    raise RuntimeError(f"无法在 {ipa_path} 中找到 Info.plist")


def find_or_create_public_group(req, app_id: str, group_name: str) -> dict:
    groups = req(f"/apps/{app_id}/betaGroups")["data"]
    public_groups = [
        g for g in groups
        if not g["attributes"].get("isInternalGroup")
        and g["attributes"].get("publicLinkEnabled")
    ]
    if group_name:
        named = [g for g in public_groups if g["attributes"].get("name") == group_name]
        if named:
            return named[0]
    if public_groups:
        return public_groups[0]

    # 若尚无启用公开链接的外部测试组，自动创建一个
    created = req(
        "/betaGroups",
        method="POST",
        body={
            "data": {
                "type": "betaGroups",
                "attributes": {
                    "name": group_name or "外部测试",
                    "publicLinkEnabled": True,
                    "hasAccessToAllBuilds": False,
                },
                "relationships": {
                    "app": {"data": {"type": "apps", "id": app_id}},
                },
            }
        },
    )
    return created["data"]


def ensure_beta_app_localization(req, app_id: str) -> None:
    app_locs = req(f"/apps/{app_id}/betaAppLocalizations")["data"]
    default_desc = (
        "糖葫芦重力 (THL Antigravity) 是跨平台 Antigravity CLI 移动控制台："
        "手机端远程连接桌面主机，随时切换多 Gemini Pro 会员账号、监控账号额度、预览工作区代码并续聊会话。"
    )
    zh = next((r for r in app_locs if r["attributes"].get("locale") == "zh-Hans"), None)
    if zh:
        attrs = zh.get("attributes", {})
        patch_attrs = {}
        if not attrs.get("description"):
            patch_attrs["description"] = default_desc
        if not attrs.get("feedbackEmail"):
            patch_attrs["feedbackEmail"] = "support@thltv.com"
        if patch_attrs:
            req(
                f"/betaAppLocalizations/{zh['id']}",
                method="PATCH",
                body={
                    "data": {
                        "type": "betaAppLocalizations",
                        "id": zh["id"],
                        "attributes": patch_attrs,
                    }
                },
            )
    elif not app_locs:
        req(
            "/betaAppLocalizations",
            method="POST",
            body={
                "data": {
                    "type": "betaAppLocalizations",
                    "attributes": {
                        "locale": "zh-Hans",
                        "description": default_desc,
                        "feedbackEmail": "support@thltv.com",
                    },
                    "relationships": {"app": {"data": {"type": "apps", "id": app_id}}},
                }
            },
        )


def select_build(response: dict, build_number: str, version: str) -> dict | None:
    included = {(row["type"], row["id"]): row for row in response.get("included", [])}
    for row in response.get("data", []):
        rel = row.get("relationships", {}).get("preReleaseVersion", {}).get("data") or {}
        pre = included.get((rel.get("type"), rel.get("id")), {}).get("attributes", {})
        if (
            row["attributes"].get("version") == build_number
            and pre.get("platform") == "IOS"
            and pre.get("version") == version
        ):
            return row
    return None


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--ipa", type=Path, required=True)
    parser.add_argument("--group-name", default="外部测试")
    parser.add_argument("--wait-seconds", type=int, default=900)
    parser.add_argument("--report", type=Path, required=True)
    args = parser.parse_args()

    info = inspect_ipa(args.ipa)
    if info.get("CFBundleIdentifier") != BUNDLE_ID:
        raise RuntimeError(f"Bundle ID 不匹配: {info.get('CFBundleIdentifier')}")

    version = str(info["CFBundleShortVersionString"])
    build_number = str(info["CFBundleVersion"])
    key_id, issuer_id, priv = get_credentials()

    def req(path: str, method: str = "GET", body: dict | None = None) -> dict:
        return request_retry(path, key_id, issuer_id, priv, method=method, body=body)

    apps = req("/apps?" + urlencode({"filter[bundleId]": BUNDLE_ID}))["data"]
    if not apps:
        print(f"::warning::App Store Connect 尚未创建 {BUNDLE_ID}，请先在网页端新建 App 后再重跑即可自动分发到 TestFlight 公开组。")
        return

    app_id = apps[0]["id"]
    deadline = time.monotonic() + args.wait_seconds
    build = None
    while time.monotonic() < deadline:
        resp = req(
            "/builds?"
            + urlencode({"filter[app]": app_id, "filter[version]": build_number, "include": "preReleaseVersion"})
        )
        build = select_build(resp, build_number, version)
        if build:
            state = build["attributes"].get("processingState")
            if state == "VALID":
                break
            if state in ("FAILED", "INVALID"):
                raise RuntimeError(f"App Store Connect 构建处理失败: {state}")
        print(f"等待 App Store Connect 处理 iOS 构建 {version} ({build_number})...", flush=True)
        time.sleep(25)

    if not build or build["attributes"].get("processingState") != "VALID":
        raise TimeoutError(f"等待构建 {build_number} 处理超时")

    build_id = build["id"]
    notes = (
        "糖葫芦重力 (THL Antigravity) v1.0.0 TestFlight 公测版：\n"
        "- 支持连接桌面端宿主机遥控 Antigravity CLI\n"
        "- 支持多 Gemini Pro 会员账号切换与实时额度监控\n"
        "- 支持工作区文件预览、历史会话续聊与局域网扫码配对"
    )
    locs = req(f"/builds/{build_id}/betaBuildLocalizations")["data"]
    zh = next((r for r in locs if r["attributes"].get("locale") == "zh-Hans"), None)
    if zh:
        req(
            f"/betaBuildLocalizations/{zh['id']}",
            method="PATCH",
            body={
                "data": {
                    "type": "betaBuildLocalizations",
                    "id": zh["id"],
                    "attributes": {"whatsNew": notes},
                }
            },
        )
    else:
        req(
            "/betaBuildLocalizations",
            method="POST",
            body={
                "data": {
                    "type": "betaBuildLocalizations",
                    "attributes": {"locale": "zh-Hans", "whatsNew": notes},
                    "relationships": {"build": {"data": {"type": "builds", "id": build_id}}},
                }
            },
        )

    ensure_beta_app_localization(req, app_id)
    group = find_or_create_public_group(req, app_id, args.group_name)
    group_builds = req(f"/betaGroups/{group['id']}/relationships/builds")["data"]
    if not any(b["id"] == build_id for b in group_builds):
        req(
            f"/betaGroups/{group['id']}/relationships/builds",
            method="POST",
            body={"data": [{"type": "builds", "id": build_id}]},
        )

    beta_detail = req(f"/builds/{build_id}/buildBetaDetail")["data"]
    review_note = None
    if beta_detail["attributes"].get("externalBuildState") == "READY_FOR_BETA_SUBMISSION":
        try:
            req(
                "/betaAppReviewSubmissions",
                method="POST",
                body={
                    "data": {
                        "type": "betaAppReviewSubmissions",
                        "relationships": {"build": {"data": {"type": "builds", "id": build_id}}},
                    }
                },
            )
        except ApiHttpError as err:
            if err.code == 422 and "ANOTHER_BUILD_IN_REVIEW" in err.body:
                review_note = "同版本线已有构建正在 Apple Beta 审核中，已先将该构建绑定至公开测试组，待当前审核完成后会自动或可再次提交生效。"
                print(f"::warning::{review_note}", flush=True)
            else:
                raise

    final_state = req(f"/builds/{build_id}/buildBetaDetail")["data"]["attributes"].get("externalBuildState")
    result = {
        "bundleId": BUNDLE_ID,
        "version": version,
        "buildNumber": build_number,
        "buildId": build_id,
        "groupName": group["attributes"].get("name"),
        "publicLink": group["attributes"].get("publicLink"),
        "externalBuildState": final_state,
    }
    if review_note:
        result["note"] = review_note
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(result, ensure_ascii=False), flush=True)


if __name__ == "__main__":
    main()
