"""运行配置：全部从环境变量读，部署到 NAS 时在 docker-compose.yml 里填。"""
import os
from dataclasses import dataclass


@dataclass(frozen=True)
class Settings:
    database_url: str = os.getenv(
        "AIZG_DATABASE_URL", "postgresql+psycopg://aizg:aizg@localhost:5432/aizg"
    )
    # 登录令牌签名用的密钥，部署时一定要换成随机长字符串
    secret_key: str = os.getenv("AIZG_SECRET_KEY", "dev-secret-change-me")
    # 登录令牌有效期（小时）
    token_hours: int = int(os.getenv("AIZG_TOKEN_HOURS", "720"))


settings = Settings()
