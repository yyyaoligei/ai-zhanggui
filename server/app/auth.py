"""员工登录：姓名 + 4 位数字密码，换一个签名令牌。"""
from __future__ import annotations

import base64
import hashlib
import hmac
import os
import time

from fastapi import Depends, Header, HTTPException
from sqlalchemy.orm import Session

from .config import settings
from .db import get_db
from .models import Staff


def hash_pin(pin: str, salt: bytes | None = None) -> str:
    salt = salt or os.urandom(16)
    h = hashlib.pbkdf2_hmac("sha256", pin.encode(), salt, 100_000)
    return base64.b64encode(salt).decode() + "$" + base64.b64encode(h).decode()


def check_pin(pin: str, stored: str) -> bool:
    salt_b64, _ = stored.split("$", 1)
    return hmac.compare_digest(hash_pin(pin, base64.b64decode(salt_b64)), stored)


def make_token(staff_id: int) -> str:
    exp = int(time.time()) + settings.token_hours * 3600
    body = f"{staff_id}.{exp}"
    sig = hmac.new(settings.secret_key.encode(), body.encode(), hashlib.sha256).hexdigest()
    return f"{body}.{sig}"


def read_token(token: str) -> int | None:
    try:
        staff_id, exp, sig = token.split(".")
    except ValueError:
        return None
    body = f"{staff_id}.{exp}"
    good = hmac.new(settings.secret_key.encode(), body.encode(), hashlib.sha256).hexdigest()
    if not hmac.compare_digest(good, sig) or int(exp) < time.time():
        return None
    return int(staff_id)


def current_staff(
    authorization: str | None = Header(default=None), db: Session = Depends(get_db)
) -> Staff:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(401, "请先登录")
    staff_id = read_token(authorization.removeprefix("Bearer "))
    staff = db.get(Staff, staff_id) if staff_id else None
    if not staff or not staff.active:
        raise HTTPException(401, "登录已失效，请重新登录")
    return staff


def owner_only(staff: Staff = Depends(current_staff)) -> Staff:
    if staff.role != "owner":
        raise HTTPException(403, "只有档主能做这个操作")
    return staff
