"""AI掌柜 服务器入口。"""
from fastapi import FastAPI

from .routers import goods, orders, people

app = FastAPI(title="AI掌柜", version="0.1.0", description="开单、赊账、还款、货品、报价单的服务器接口")
app.include_router(people.router)
app.include_router(goods.router)
app.include_router(orders.router)


@app.get("/health", tags=["设置"])
def health() -> dict:
    return {"ok": True}
