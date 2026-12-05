"""命令行小工具。

    python -m app.cli init-db                 建表 / 升级到最新表结构（就是 alembic upgrade head）
    python -m app.cli add-owner 老板 1234      加一个档主账号（名字 + 4 位数字密码）
    python -m app.cli ensure-owner            还没有任何账号时，按环境变量 AIZG_OWNER_NAME / AIZG_OWNER_PIN 建档主
"""
from __future__ import annotations

import os
import sys

from sqlalchemy import select

from .auth import hash_pin
from .db import SessionLocal
from .models import Staff


def init_db() -> None:
    from pathlib import Path

    from alembic import command
    from alembic.config import Config

    cfg = Config(str(Path(__file__).resolve().parent.parent / "alembic.ini"))
    command.upgrade(cfg, "head")
    print("表结构已是最新")


def add_owner(name: str, pin: str) -> None:
    if not (len(pin) == 4 and pin.isdigit()):
        sys.exit("密码要 4 位数字")
    with SessionLocal() as db:
        if db.scalar(select(Staff).where(Staff.name == name)):
            sys.exit(f"已经有叫「{name}」的员工了")
        db.add(Staff(name=name, pin_hash=hash_pin(pin), role="owner"))
        db.commit()
    print(f"档主「{name}」加好了")


def ensure_owner() -> None:
    """NAS 上第一次启动时自动建档主，不用进容器敲命令。已经有账号就什么都不做。"""
    name = os.getenv("AIZG_OWNER_NAME", "").strip()
    pin = os.getenv("AIZG_OWNER_PIN", "").strip()
    if not name or not pin:
        return
    with SessionLocal() as db:
        if db.scalar(select(Staff.id).limit(1)) is not None:
            return
    add_owner(name, pin)


def main(argv: list[str]) -> None:
    if argv[:1] == ["init-db"]:
        init_db()
    elif argv[:1] == ["ensure-owner"]:
        ensure_owner()
    elif argv[:1] == ["add-owner"] and len(argv) == 3:
        add_owner(argv[1], argv[2])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
