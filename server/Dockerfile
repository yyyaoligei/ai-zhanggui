FROM python:3.12-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 TZ=Asia/Shanghai
WORKDIR /srv
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY alembic.ini .
COPY migrations migrations
COPY app app
COPY scripts scripts
EXPOSE 8000
# 启动前先把表结构升到最新；第一次启动按 AIZG_OWNER_NAME / AIZG_OWNER_PIN 建档主
CMD ["sh", "-c", "python -m app.cli init-db && python -m app.cli ensure-owner && uvicorn app.main:app --host 0.0.0.0 --port 8000"]
