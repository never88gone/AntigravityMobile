#!/usr/bin/env python3
"""生成 1.0.0 固定展示版本与基于北京时间的单调递增构建号。"""
from datetime import datetime, timedelta, timezone

BASE_VERSION = "1.0.0"


def beijing_now() -> datetime:
    return datetime.now(timezone(timedelta(hours=8)))


def android_build_number() -> str:
    """9 位整数构建号 (YYDDDHHMM)，始终小于 Android 2147483647 上限。"""
    now = beijing_now()
    return f"{now.strftime('%y')}{now.strftime('%j')}{now.strftime('%H%M')}"


def apple_build_number() -> str:
    """14 位时间戳构建号 (YYYYMMDDHHMMSS)，供 iOS/macOS 上传 TestFlight 使用。"""
    return beijing_now().strftime("%Y%m%d%H%M%S")
