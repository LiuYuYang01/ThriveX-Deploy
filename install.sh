#!/usr/bin/env bash

# 一行安装（将仓库推到 Git 后）：
#   curl -fsSL https://raw.githubusercontent.com/<用户>/ThriveX-Deploy/master/install.sh \
#     | DEPLOY_REPO=https://github.com/<用户>/ThriveX-Deploy.git bash
#

set -euo pipefail

INSTALL_DIR="${INSTALL_DIR:-$HOME/ThriveX-Deploy}"
BLOG_PORT="${BLOG_PORT:-9001}"
ADMIN_PORT="${ADMIN_PORT:-9002}"
SERVER_PORT="${SERVER_PORT:-9003}"
PUBLIC_API_URL="${PUBLIC_API_URL:-http://localhost:${SERVER_PORT}/api}"
CACHE_CLIENT_STALE="${CACHE_CLIENT_STALE:-300}"
PROJECT_API_INTERNAL="${PROJECT_API_INTERNAL:-http://server:9003/api}"
SKIP_MIRROR="${SKIP_MIRROR:-0}"
MIRROR="${MIRROR:-docker.m.daocloud.io}"
NONINTERACTIVE="${NONINTERACTIVE:-0}"

BLOG_REPO="${BLOG_REPO:-https://github.com/LiuYuYang01/ThriveX-Blog.git}"
ADMIN_REPO="${ADMIN_REPO:-https://github.com/LiuYuYang01/ThriveX-Admin.git}"
SERVER_REPO="${SERVER_REPO:-https://github.com/LiuYuYang01/ThriveX-Server.git}"
BLOG_REF="${BLOG_REF:-main}"
ADMIN_REF="${ADMIN_REF:-main}"
SERVER_REF="${SERVER_REF:-master}"

DEPLOY_REPO="${DEPLOY_REPO:-}"
DEPLOY_REF="${DEPLOY_REF:-master}"
DEFAULT_DEPLOY_REPO="https://github.com/LiuYuYang01/ThriveX-Deploy.git"

MYSQL_ROOT_PASSWORD="${MYSQL_ROOT_PASSWORD:-}"
MYSQL_DATABASE="${MYSQL_DATABASE:-thrivex}"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log()  { printf "${CYAN}🚀${NC} %s\n" "$*"; }
ok()   { printf "${GREEN}✅${NC} %s\n" "$*"; }
warn() { printf "${YELLOW}⚠️${NC} %s\n" "$*"; }
die()  { printf "${RED}❌${NC} %s\n" "$*" >&2; exit 1; }

need_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "缺少命令：$1"
}

is_remote_pipe() {
  [[ ! -f "${BASH_SOURCE[0]:-}" ]] || [[ "${BASH_SOURCE[0]}" == /dev/fd/* ]] || [[ "${BASH_SOURCE[0]}" == - ]]
}

can_prompt() {
  [[ "$NONINTERACTIVE" != "1" ]] && [[ -r /dev/tty && -w /dev/tty ]]
}

# 从终端提问（curl|bash 时 stdin 是脚本本身，必须读 /dev/tty）
ask() {
  local prompt="$1" default="${2:-}" reply=""
  if [[ -n "$default" ]]; then
    printf "%s [${YELLOW}%s${NC}]: " "$prompt" "$default" >/dev/tty
  else
    printf "%s: " "$prompt" >/dev/tty
  fi
  IFS= read -r reply </dev/tty || true
  if [[ -z "$reply" ]]; then
    printf '%s' "$default"
  else
    printf '%s' "$reply"
  fi
}

ask_secret() {
  local prompt="$1" default="${2:-}" reply=""
  if [[ -n "$default" ]]; then
    printf "%s [已设置，回车保留]: " "$prompt" >/dev/tty
  else
    printf "%s: " "$prompt" >/dev/tty
  fi
  IFS= read -r -s reply </dev/tty || true
  printf '\n' >/dev/tty
  if [[ -z "$reply" ]]; then
    printf '%s' "$default"
  else
    printf '%s' "$reply"
  fi
}

expand_tilde() {
  local path="$1"
  if [[ "$path" == "~" ]]; then
    printf '%s' "$HOME"
  elif [[ "$path" == ~/* ]]; then
    printf '%s' "$HOME/${path:2}"
  else
    printf '%s' "$path"
  fi
}

prompt_config() {
  local remote=0
  is_remote_pipe && remote=1

  if ! can_prompt; then
    if [[ "$remote" -eq 1 && -z "$DEPLOY_REPO" ]]; then
      DEPLOY_REPO="$DEFAULT_DEPLOY_REPO"
      warn "非交互模式：DEPLOY_REPO 使用默认 $DEPLOY_REPO"
    fi
    if [[ -z "$MYSQL_ROOT_PASSWORD" ]]; then
      MYSQL_ROOT_PASSWORD="thrivex_root_password"
      warn "非交互模式：MYSQL_ROOT_PASSWORD 使用默认值（生产请务必修改）"
    fi
    return
  fi

  echo
  printf "${CYAN}✨========================================${NC}\n"
  printf "${CYAN} ThriveX 配置向导${NC}\n"
  printf "${CYAN}========================================${NC}\n"
  echo ""
  echo "说明"
  echo "直接回车使用默认值"
  echo "密码输入时不会显示在屏幕上"
  echo ""
  echo "准备好了吗？我们开始把 ThriveX 跑起来。"
  echo

  if [[ "$remote" -eq 1 ]]; then
    DEPLOY_REPO="${DEPLOY_REPO:-$DEFAULT_DEPLOY_REPO}"
    log "当前：远程安装模式"
  else
    log "当前：本地仓库安装"
  fi

  BLOG_PORT="$(ask "博客端口" "$BLOG_PORT")"
  [[ "$BLOG_PORT" =~ ^[0-9]+$ ]] || die "博客端口必须是数字：$BLOG_PORT"

  ADMIN_PORT="$(ask "后台端口" "$ADMIN_PORT")"
  [[ "$ADMIN_PORT" =~ ^[0-9]+$ ]] || die "后台端口必须是数字：$ADMIN_PORT"

  SERVER_PORT="$(ask "接口端口" "$SERVER_PORT")"
  [[ "$SERVER_PORT" =~ ^[0-9]+$ ]] || die "接口端口必须是数字：$SERVER_PORT"
  # 未显式指定 PUBLIC_API_URL 时，随接口端口同步默认值
  if [[ -z "${PUBLIC_API_URL_CUSTOM:-}" ]]; then
    PUBLIC_API_URL="http://localhost:${SERVER_PORT}/api"
  fi

  CACHE_CLIENT_STALE="$(ask "接口客户端缓存时间秒数" "$CACHE_CLIENT_STALE")"
  [[ "$CACHE_CLIENT_STALE" =~ ^[0-9]+$ ]] || die "必须是数字：$CACHE_CLIENT_STALE"

  MYSQL_DATABASE="$(ask "数据库名" "$MYSQL_DATABASE")"
  [[ -n "$MYSQL_DATABASE" ]] || MYSQL_DATABASE="thrivex"

  MYSQL_ROOT_PASSWORD="$(ask_secret "MySQL 密码" "$MYSQL_ROOT_PASSWORD")"
  [[ -n "$MYSQL_ROOT_PASSWORD" ]] || MYSQL_ROOT_PASSWORD="thrivex_root_password"

  echo
  printf "${CYAN}📋========== 确认配置 ==========${NC}\n"
  printf "  %-22s %s\n" "博客端口" "$BLOG_PORT"
  printf "  %-22s %s\n" "后台端口" "$ADMIN_PORT"
  printf "  %-22s %s\n" "接口端口" "$SERVER_PORT"
  printf "  %-22s %ss\n" "接口客户端缓存" "$CACHE_CLIENT_STALE"
  printf "  %-22s %s\n" "数据库名" "$MYSQL_DATABASE"
  printf "  %-22s %s\n" "MySQL Root 密码" "******"
  echo

  local confirm
  confirm="$(ask "确认并开始安装？(Y/n)" "Y")"
  case "$confirm" in
    Y|y|yes|YES|"") ;;
    *) die "已取消安装" ;;
  esac
  echo
}

check_deps() {
  need_cmd git
  need_cmd docker
  if docker compose version >/dev/null 2>&1; then
    COMPOSE=(docker compose)
  elif command -v docker-compose >/dev/null 2>&1; then
    COMPOSE=(docker-compose)
  else
    die "未找到 docker compose"
  fi
  docker info >/dev/null 2>&1 || die "Docker 未运行"
  ok "依赖检查通过"
}


resolve_root() {
  if ! is_remote_pipe; then
    local script_dir
    script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    if [[ -f "$script_dir/docker-compose.yml" ]]; then
      ROOT="$script_dir"
      log "使用本地 Deploy 仓库：$ROOT"
      return
    fi
  fi

  ROOT="$INSTALL_DIR"
  mkdir -p "$ROOT"

  if [[ -n "$DEPLOY_REPO" ]]; then
    if [[ -d "$ROOT/.git" ]]; then
      log "更新 Deploy 仓库..."
      git -C "$ROOT" pull --ff-only || warn "Deploy pull 失败，继续"
    elif [[ -z "$(ls -A "$ROOT" 2>/dev/null || true)" ]]; then
      log "克隆 Deploy 仓库：$DEPLOY_REPO"
      git clone --depth 1 --branch "$DEPLOY_REF" "$DEPLOY_REPO" "$ROOT" \
        || git clone --depth 1 "$DEPLOY_REPO" "$ROOT"
    fi
  fi

  [[ -f "$ROOT/docker-compose.yml" ]] || die "未找到 docker-compose.yml。请设置 DEPLOY_REPO 或在本仓库内执行 bash install.sh"
  log "安装目录：$ROOT"
}

setup_env() {
  cd "$ROOT"
  if [[ ! -f .env ]]; then
    cp .env.example .env
    ok "已生成 .env"
  else
    warn ".env 已存在，将按本次配置更新关键项"
  fi

  set_env_kv() {
    local key="$1" val="$2"
    [[ -z "$val" ]] && return
    local tmp
    tmp="$(mktemp)"
    if grep -q "^${key}=" .env; then
      KEY="$key" VAL="$val" awk '
      BEGIN { k = ENVIRON["KEY"]; v = ENVIRON["VAL"] }
      index($0, k "=") == 1 { print k "=" v; next }
      { print }
      ' .env >"$tmp"
      mv "$tmp" .env
    else
      printf '%s=%s\n' "$key" "$val" >> .env
      rm -f "$tmp"
    fi
  }

  set_env_kv BLOG_PORT "$BLOG_PORT"
 set_env_kv ADMIN_PORT "$ADMIN_PORT"
 set_env_kv SERVER_PORT "$SERVER_PORT"
 set_env_kv PUBLIC_API_URL "$PUBLIC_API_URL"
 set_env_kv MYSQL_DATABASE "$MYSQL_DATABASE"
 set_env_kv CACHE_CLIENT_STALE "$CACHE_CLIENT_STALE"
  set_env_kv PROJECT_API_INTERNAL "$PROJECT_API_INTERNAL"
  set_env_kv MYSQL_ROOT_PASSWORD "$MYSQL_ROOT_PASSWORD"
  ok "已写入 .env 配置"
}

sync_repo() {
  local name="$1" repo="$2" ref="$3" dir="$4"
  [[ -n "$repo" ]] || return

  if [[ -d "$dir/.git" ]]; then
    log "更新 ${name} 源码..."
    git -C "$dir" fetch --depth 1 origin "$ref" || warn "${name} fetch 失败，继续使用本地代码"
    if git -C "$dir" rev-parse --verify --quiet "origin/$ref" >/dev/null; then
      git -C "$dir" checkout -B "$ref" "origin/$ref" || warn "${name} checkout 失败，继续使用本地代码"
    else
      git -C "$dir" checkout "$ref" || warn "${name} checkout 失败，继续使用本地代码"
    fi
  elif [[ ! -e "$dir" || -z "$(ls -A "$dir" 2>/dev/null || true)" ]]; then
    log "克隆 ${name} 源码：$repo"
    git clone --depth 1 --branch "$ref" "$repo" "$dir" \
      || git clone --depth 1 "$repo" "$dir"
  else
    warn "${name} 目录已存在且不是 Git 仓库，跳过同步：$dir"
  fi
}

sync_sources() {
 cd "$ROOT"
 mkdir -p apps
 sync_repo "Blog" "$BLOG_REPO" "$BLOG_REF" "apps/ThriveX-Blog"
 sync_repo "Admin" "$ADMIN_REPO" "$ADMIN_REF" "apps/ThriveX-Admin"
 sync_repo "Server" "$SERVER_REPO" "$SERVER_REF" "apps/ThriveX-Server"
 [[ -f apps/ThriveX-Blog/package.json ]] || die "缺少 Blog 源码"
 [[ -f apps/ThriveX-Admin/package.json ]] || die "缺少 Admin 源码"
 [[ -f apps/ThriveX-Server/pom.xml ]] || die "缺少 Server 源码"
 [[ -f apps/ThriveX-Server/ThriveX.sql ]] || die "缺少数据库初始化脚本"
 ok "源码同步完成"
}

pull_with_mirror() {
  local image="$1"
  docker image inspect "$image" >/dev/null 2>&1 && return 0
  log "拉取 $image ..."
  if docker pull "$image" >/dev/null 2>&1; then
    return 0
  fi
  local mirrored
  case "$image" in
    */*) mirrored="${MIRROR}/${image}" ;;
    *)   mirrored="${MIRROR}/library/${image}" ;;
  esac
  warn "官方源失败，改用 $mirrored"
  docker pull "$mirrored"
  docker tag "$mirrored" "$image"
}

prepull_bases() {
  [[ "$SKIP_MIRROR" == "1" ]] && return
  log "预拉取基础镜像..."
  local images=(
    mysql:8.0
    node:20-alpine
    maven:3.9.9-eclipse-temurin-8
    eclipse-temurin:8-jre-alpine
  )
  local img
  for img in "${images[@]}"; do
    pull_with_mirror "$img" || warn "预拉取失败：$img"
  done
}

deploy() {
  cd "$ROOT"
  log "正在构建并启动服务，首次运行需要下载依赖和镜像，请稍等..."
  "${COMPOSE[@]}" build --pull=false || "${COMPOSE[@]}" build
  "${COMPOSE[@]}" up -d
  ok "服务已启动，正在进行健康检查"
}

wait_ready() {
 local i
 log "等待博客就绪：http://127.0.0.1:${BLOG_PORT}/"
 for i in $(seq 1 60); do
    if curl -fsS -o /dev/null -m 2 "http://127.0.0.1:${BLOG_PORT}/" 2>/dev/null; then
      ok "博客已就绪，ThriveX 可以访问啦"
      return 0
    fi
    sleep 3
  done
  warn "暂未探测到 200，服务可能仍在初始化。可稍后查看日志：docker compose logs -f"
}

print_summary() {
 echo
 printf "${GREEN}🎉========================================${NC}\n"
 printf "${GREEN} ThriveX 部署完成${NC}\n"
 printf "${GREEN}========================================${NC}\n"
 echo ""
 echo "项目文件"
 printf " %-10s %s\n" "目录" "$(pwd)"
 printf " %-10s %s\n" "配置" "$(pwd)/.env"
 echo ""
 echo "访问地址"
 printf " %-10s %s\n" "博客" "http://localhost:${BLOG_PORT}"
 printf " %-10s %s\n" "后台" "http://localhost:${ADMIN_PORT}"
 printf " %-10s %s\n" "接口" "http://localhost:${SERVER_PORT}/api"
 printf " %-10s %s\n" "文档" "http://localhost:${SERVER_PORT}/doc.html"
  echo ""
  echo "后台账号"
  printf "  %-10s %s\n" "用户名" "admin"
  printf "  %-10s %s\n" "密码" "123456"
  echo ""
  echo "常用命令"
  printf "  %-10s %s\n" "查看日志" "docker compose logs -f"
  printf "  %-10s %s\n" "停止服务" "docker compose down"
  echo ""
  printf "${YELLOW}🔒 生产环境请及时修改默认账号和数据库密码${NC}\n"
  printf "作者微信：liuyuyang2023\n"
}

main() {
  echo
  printf "${CYAN}🚀========================================${NC}\n"
  printf "${CYAN} ThriveX 一键部署${NC}\n"
  printf "${CYAN}========================================${NC}\n"
  echo
  check_deps
  prompt_config
  resolve_root
  setup_env
  sync_sources
  prepull_bases
  deploy
  wait_ready
  print_summary
}

main "$@"
