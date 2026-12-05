# AI掌柜

农批档口自己的开单、赊账、还款系统，用来替换菜小秘。数据存在自家 NAS 上，接口开放，AI 也能直接调用。

现在完成的是**第 1 步：服务器**。电脑客户端（第 2 步）接着做。

## 服务器能做什么

| 功能 | 接口 |
|---|---|
| 登录（名字 + 4 位数字密码） | `POST /auth/login` |
| 员工 | `GET/POST /staff` |
| 买家、收货点、欠款汇总 | `/buyers`、`/buyers/{id}/summary` |
| 货品（分类 → 品名 → 规格）、库存 | `/categories`、`/products` |
| 改成本：先预览售价和报价单怎么变，再确认 | `POST /specs/{id}/cost-preview`、`PUT /specs/{id}/cost` |
| 客户报价单（每个货品单独设公式） | `/pricelists` |
| 开单自动带价：报价单 → 上次价 → 默认价 | `GET /price` |
| 开单、改单（票号不变，旧版留底）、作废 | `/orders` |
| 断网开单：每台设备先领一段票号 | `POST /tickets/block` |
| 还款（从最早的欠单冲起，或勾选单）、撤销还款 | `/payments` |
| 操作记录、店铺设置 | `/audit`、`/settings` |

服务器跑起来后，打开 `http://NAS地址:8000/docs` 能看到全部接口并直接试。

金额一律按「分」存（12.50 元 = 1250）。

## 在 NAS 上部署（绿联 UGOS Pro，Docker）

1. 把整个仓库放到 NAS 上，比如 `/volume1/docker/ai-zhanggui`。
2. 复制 `.env.example` 为 `.env`，把 `DB_PASSWORD` 和 `SECRET_KEY` 改成自己的随机长字符串。
3. 在这个目录运行 `docker compose up -d`。
4. 建第一个档主账号：
   ```bash
   docker compose exec server python -m app.cli add-owner 老板 1234
   ```
5. 导入菜小秘的买家名和货品（文件先拷到 NAS 的这个目录里）：
   ```bash
   docker compose cp 系统客户.csv server:/tmp/ && docker compose cp caixm_auto.py server:/tmp/
   docker compose exec server python -m scripts.import_caixm --buyers /tmp/系统客户.csv --catalog /tmp/caixm_auto.py
   ```
   只导名字，旧欠款留在菜小秘。货品的「1件=几包」和成本旧数据里没有，导进来后要在货品页补上。可以重复跑，同名的会跳过。

数据库文件在 `data/postgres`，备份这个目录即可。

## 本地开发

```bash
cd server
pip install -r requirements-dev.txt
python -m pytest -q                 # 需要本地 PostgreSQL：用户 aizg/aizg，库 aizg_test
python -m app.cli init-db           # 建表（库 aizg）
uvicorn app.main:app --reload
```

改了 `app/models.py` 之后：`alembic revision --autogenerate -m "说明"`，再 `python -m app.cli init-db`。
