# ThriveX 一键部署

脚本运行：

```bash
curl -fsSL https://cdn.jsdelivr.net/gh/LiuYuYang01/ThriveX-Deploy@main/install.sh \
  | bash
```

本地运行：

```bash
bash install.sh
```



## 相关信息

| 入口 | 地址 |
|------|------|
| 博客 | http://localhost:9001 |
| 后台 | http://localhost:9002 |
| API 文档 | http://localhost:9003/doc.html |



## 常用命令

```bash
docker compose ps
docker compose logs -f
docker compose down          # 停服务，保留数据
docker compose down -v       # 清空数据卷（危险）
```



## 全流程

```bash
liuyu@LAPTOP ~/Downloads
$ curl -fsSL https://cdn.jsdelivr.net/gh/LiuYuYang01/ThriveX-Deploy@main/install.sh   | bash

🚀========================================
 ThriveX 一键部署
========================================

✅ 依赖检查通过

✨========================================
 ThriveX 配置向导
========================================

说明
直接回车使用默认值
密码输入时不会显示在屏幕上

准备好了吗？我们开始把 ThriveX 跑起来。

🚀 当前：远程安装模式
博客端口 [9001]: 9001
后台端口 [9002]: 9002
接口端口 [9003]: 9003
接口客户端缓存时间秒数 [300]: 1
数据库名 [thrivex]:
MySQL 密码:

📋========== 确认配置 ==========
  博客端口           9001
  后台端口           9002
  接口端口           9003
  接口客户端缓存  1s
  数据库名           thrivex
  MySQL Root 密码      ******

确认并开始安装？(Y/n) [Y]: y

🚀 克隆 Deploy 仓库：https://github.com/LiuYuYang01/ThriveX-Deploy.git
Cloning into 'C:/Users/liuyu/ThriveX-Deploy'...
fatal: Remote branch master not found in upstream origin
Cloning into 'C:/Users/liuyu/ThriveX-Deploy'...
remote: Enumerating objects: 8, done.
remote: Counting objects: 100% (8/8), done.
remote: Compressing objects: 100% (7/7), done.
remote: Total 8 (delta 0), reused 5 (delta 0), pack-reused 0 (from 0)
Receiving objects: 100% (8/8), 6.87 KiB | 6.87 MiB/s, done.
🚀 安装目录：/c/Users/liuyu/ThriveX-Deploy
✅ 已生成 .env
✅ 已写入 .env 配置
🚀 克隆 Blog 源码：https://github.com/LiuYuYang01/ThriveX-Blog.git
Cloning into 'apps/ThriveX-Blog'...
remote: Enumerating objects: 582, done.
remote: Counting objects: 100% (582/582), done.
remote: Compressing objects: 100% (447/447), done.
remote: Total 582 (delta 20), reused 368 (delta 8), pack-reused 0 (from 0)
Receiving objects: 100% (582/582), 19.91 MiB | 3.25 MiB/s, done.
Resolving deltas: 100% (20/20), done.
🚀 克隆 Admin 源码：https://github.com/LiuYuYang01/ThriveX-Admin.git
Cloning into 'apps/ThriveX-Admin'...
remote: Enumerating objects: 353, done.
remote: Counting objects: 100% (353/353), done.
remote: Compressing objects: 100% (294/294), done.
remote: Total 353 (delta 30), reused 200 (delta 7), pack-reused 0 (from 0)
Receiving objects: 100% (353/353), 4.90 MiB | 3.77 MiB/s, done.
Resolving deltas: 100% (30/30), done.
🚀 克隆 Server 源码：https://github.com/LiuYuYang01/ThriveX-Server.git
Cloning into 'apps/ThriveX-Server'...
remote: Enumerating objects: 325, done.
remote: Counting objects: 100% (325/325), done.
remote: Compressing objects: 100% (231/231), done.
remote: Total 325 (delta 129), reused 171 (delta 71), pack-reused 0 (from 0)
Receiving objects: 100% (325/325), 160.83 KiB | 1.41 MiB/s, done.
Resolving deltas: 100% (129/129), done.
✅ 源码同步完成
🚀 预拉取基础镜像...
🚀 正在构建并启动服务，首次运行需要下载依赖和镜像，请稍等...
#1 [internal] load local bake definitions

...

#52 DONE 0.0s
[+] build 3/3
 ✔ Image thrivex-blog   Built                                               4.1s
 ✔ Image thrivex-admin  Built                                               4.1s
 ✔ Image thrivex-server Built                                               4.1s
[+] up 4/4
 ✔ Container thrivex-mysql-1  Healthy                                      10.2s
 ✔ Container thrivex-server-1 Started                                       6.9s
 ✔ Container thrivex-admin-1  Started                                       6.6s
 ✔ Container thrivex-blog-1   Started                                       6.6s
✅ 服务已启动，正在进行健康检查
🚀 等待博客就绪：http://127.0.0.1:9001/
✅ 博客已就绪，ThriveX 可以访问啦

🎉========================================
 ThriveX 部署完成
========================================

项目文件
 目录     /c/Users/liuyu/ThriveX-Deploy
 配置     /c/Users/liuyu/ThriveX-Deploy/.env

访问地址
 博客     http://localhost:9001
 后台     http://localhost:9002
 接口     http://localhost:9003/api
 文档     http://localhost:9003/doc.html

后台账号
  用户名  admin
  密码     123456

常用命令
  查看日志 docker compose logs -f
  停止服务 docker compose down

🔒 生产环境请及时修改默认账号和数据库密码
作者微信：liuyuyang2023

liuyu@LAPTOP ~/Downloads
$

```

