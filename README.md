# ThriveX-Deploy

独立的 **Docker 一键部署** 仓库。通过 Git clone 拉取上游：

- [ThriveX-Blog](https://github.com/LiuYuYang01/ThriveX-Blog)
- [ThriveX-Admin](https://github.com/LiuYuYang01/ThriveX-Admin)
- [ThriveX-Server](https://github.com/LiuYuYang01/ThriveX-Server)


## 一行安装

将本仓库推到 GitHub/Gitee 后：

```bash
curl -fsSL https://cdn.jsdelivr.net/gh/LiuYuYang01/ThriveX-Deploy@master/install.sh \
  | bash
```

或本机已有本仓库：

```bash
bash install.sh
```

安装过程会**交互式询问**安装目录、博客端口、后台端口、接口端口、缓存时间、数据库密码等（直接回车用默认值）。

无人值守 / CI：

```bash
NONINTERACTIVE=1 \
 BLOG_PORT=9001 \
 ADMIN_PORT=9002 \
 SERVER_PORT=9003 \
 CACHE_CLIENT_STALE=300 \
 MYSQL_ROOT_PASSWORD='your_root_pass' \
 DEPLOY_REPO=https://github.com/LiuYuYang01/ThriveX-Deploy.git \
 bash install.sh
```

## 手动步骤

```bash
bash install.sh
# 等价于：问答配置 → clone 三个 apps → 写入 .env → docker compose up -d --build
```

访问（端口以安装时配置为准）：

| 入口 | 地址 |
|------|------|
| 博客 | http://localhost:9001 |
| 后台 | http://localhost:9002 |
| API 文档 | http://localhost:9003/doc.html |

## 目录说明

```text
ThriveX-Deploy/
├── install.sh              # 一键脚本
├── docker-compose.yml
├── .env.example
└── apps/                    # git clone 的上游代码（已 gitignore）
    ├── ThriveX-Blog/
    ├── ThriveX-Admin/
    └── ThriveX-Server/
```

## 常用命令

```bash
docker compose ps
docker compose logs -f
docker compose down          # 停服务，保留数据
docker compose down -v       # 清空数据卷（危险）
```

## 与业务仓库的关系

| 仓库 | 用途 |
|------|------|
| ThriveX-Blog / Admin / Server | 业务源码；继续用各自方式开发、部署 |
| **ThriveX-Deploy**（本仓库） | 仅负责 Docker Compose 一键部署 |

Compose 使用上游仓库自带 Dockerfile；若上游更新导致构建失败，优先在对应业务仓库修复 Dockerfile。
