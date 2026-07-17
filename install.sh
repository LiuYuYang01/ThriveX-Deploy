#!/usr/bin/env bash
#
# ThriveX 一键部署脚本
#
# 用法：
#   本地：bash install.sh
#   远程：curl -fsSL <脚本地址> | bash
#
# 一行安装示例：
#   curl -fsSL https://raw.githubusercontent.com/<用户>/ThriveX-Deploy/master/install.sh \
#     | DEPLOY_REPO=https://github.com/<用户>/ThriveX-Deploy.git bash
#

# 出错立即退出；未定义变量报错；管道中任一命令失败即失败
set -euo pipefail

# ==================== 默认配置（可用环境变量覆盖） ====================

INSTALL_DIR="${INSTALL_DIR:-$HOME/ThriveX-Deploy}"   # 远程安装时的目标目录
BLOG_PORT="${BLOG_PORT:-9001}"                       # 博客端口
ADMIN_PORT="${ADMIN_PORT:-9002}"                     # 后台端口
SERVER_PORT="${SERVER_PORT:-9003}"                   # 接口端口
PUBLIC_API_URL="${PUBLIC_API_URL:-http://localhost:${SERVER_PORT}/api}"
CACHE_CLIENT_STALE="${CACHE_CLIENT_STALE:-300}"      # 前端接口缓存秒数
PROJECT_API_INTERNAL="${PROJECT_API_INTERNAL:-http://server:9003/api}"  # 容器内访问后端
SKIP_MIRROR="${SKIP_MIRROR:-0}"                      # 设为 1 跳过镜像预拉取
MIRROR="${MIRROR:-docker.m.daocloud.io}"             # Docker 镜像加速地址
NONINTERACTIVE="${NONINTERACTIVE:-0}"                # 设为 1 跳过提问，全用默认值

# 三个业务仓库地址与分支
BLOG_REPO="${BLOG_REPO:-https://github.com/LiuYuYang01/ThriveX-Blog.git}"
ADMIN_REPO="${ADMIN_REPO:-https://github.com/LiuYuYang01/ThriveX-Admin.git}"
SERVER_REPO="${SERVER_REPO:-https://github.com/LiuYuYang01/ThriveX-Server.git}"
BLOG_REF="${BLOG_REF:-main}"
ADMIN_REF="${ADMIN_REF:-main}"
SERVER_REF="${SERVER_REF:-master}"

# 部署仓库（远程 curl|bash 时用来拉取 docker-compose 等文件）
DEPLOY_REPO="${DEPLOY_REPO:-}"
DEPLOY_REF="${DEPLOY_REF:-master}"
DEFAULT_DEPLOY_REPO="https://github.com/LiuYuYang01/ThriveX-Deploy.git"

MYSQL_ROOT_PASSWORD="${MYSQL_ROOT_PASSWORD:-}"
MYSQL_DATABASE="${MYSQL_DATABASE:-thrivex}"

# 终端颜色
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

# ==================== 日志输出 ====================

log()  { printf "${CYAN}🚀${NC} %s\n" "$*"; }   # 普通进度
ok()   { printf "${GREEN}✅${NC} %s\n" "$*"; }  # 成功
warn() { printf "${YELLOW}⚠️${NC} %s\n" "$*"; } # 警告
die()  { printf "${RED}❌${NC} %s\n" "$*" >&2; exit 1; }  # 失败并退出

# 检查某个命令是否存在，没有就退出
need_cmd() {
  command -v "$1" >/dev/null 2>&1 || die "缺少命令：$1"
}

# 是否通过 curl|bash 远程管道执行（不是本地文件）
is_remote_pipe() {
  [[ ! -f "${BASH_SOURCE[0]:-}" ]] || [[ "${BASH_SOURCE[0]}" == /dev/fd/* ]] || [[ "${BASH_SOURCE[0]}" == - ]]
}

# 能否跟用户交互提问（非交互模式、或没有终端时返回否）
can_prompt() {
  [[ "$NONINTERACTIVE" != "1" ]] && [[ -r /dev/tty && -w /dev/tty ]]
}

# 清理用户输入：去掉 Windows 回车符和首尾空格
normalize_reply() {
  local s="${1//$'\r'/}"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

# 向用户提问；直接回车则用默认值
# 注意：curl|bash 时标准输入是脚本本身，所以必须从 /dev/tty 读
ask() {
  local prompt="$1" default="${2:-}" reply=""
  if [[ -n "$default" ]]; then
    printf "%s [${YELLOW}%s${NC}]: " "$prompt" "$default" >/dev/tty
  else
    printf "%s: " "$prompt" >/dev/tty
  fi
  IFS= read -r reply </dev/tty || true
  reply="$(normalize_reply "$reply")"
  if [[ -z "$reply" ]]; then
    printf '%s' "$default"
  else
    printf '%s' "$reply"
  fi
}

# 提问密码（输入时屏幕不显示）
ask_secret() {
  local prompt="$1" default="${2:-}" reply=""
  if [[ -n "$default" ]]; then
    printf "%s [已设置，回车保留]: " "$prompt" >/dev/tty
  else
    printf "%s: " "$prompt" >/dev/tty
  fi
  IFS= read -r -s reply </dev/tty || true
  printf '\n' >/dev/tty
  reply="$(normalize_reply "$reply")"
  if [[ -z "$reply" ]]; then
    printf '%s' "$default"
  else
    printf '%s' "$reply"
  fi
}

# 把路径里的 ~ 展开成用户主目录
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

# ==================== 配置向导 ====================

# 交互收集端口、数据库等配置；非交互则用默认值
prompt_config() {
  local remote=0
  is_remote_pipe && remote=1

  # 不能提问时：补齐必要默认值后直接返回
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
  # 接口端口变了，同步更新对外 API 地址
  if [[ -z "${PUBLIC_API_URL_CUSTOM:-}" ]]; then
    PUBLIC_API_URL="http://localhost:${SERVER_PORT}/api"
  fi

  CACHE_CLIENT_STALE="$(ask "接口客户端缓存时间秒数" "$CACHE_CLIENT_STALE")"
  [[ "$CACHE_CLIENT_STALE" =~ ^[0-9]+$ ]] || die "必须是数字：$CACHE_CLIENT_STALE"

  MYSQL_DATABASE="$(ask "数据库名" "$MYSQL_DATABASE")"
  [[ -n "$MYSQL_DATABASE" ]] || MYSQL_DATABASE="thrivex"

  MYSQL_ROOT_PASSWORD="$(ask_secret "MySQL 密码" "$MYSQL_ROOT_PASSWORD")"
  [[ -n "$MYSQL_ROOT_PASSWORD" ]] || MYSQL_ROOT_PASSWORD="thrivex_root_password"

  # 汇总给用户确认一遍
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

# ==================== Docker 检测与安装 ====================

# 判断当前系统：linux / macos / windows
detect_os() {
  case "$(uname -s 2>/dev/null)" in
    Linux*)  printf 'linux' ;;
    Darwin*) printf 'macos' ;;
    MINGW*|MSYS*|CYGWIN*) printf 'windows' ;;
    *)       printf 'unknown' ;;
  esac
}

# 用 root 权限执行命令（有 sudo 就用 sudo）
run_as_root() {
  if [[ "$(id -u 2>/dev/null || echo 1)" -eq 0 ]]; then
    "$@"
  elif command -v sudo >/dev/null 2>&1; then
    sudo "$@"
  else
    die "需要 root 权限执行：$*"
  fi
}

# 按系统自动安装 Docker
install_docker() {
  local os
  os="$(detect_os)"
  log "准备安装 Docker（系统：$os）..."

  case "$os" in
    linux)
      # 官方一键安装脚本
      need_cmd curl
      if curl -fsSL https://get.docker.com | run_as_root sh; then
        ok "Docker 安装完成"
      else
        die "Docker 自动安装失败，请手动安装：https://docs.docker.com/engine/install/"
      fi
      # 开机自启并立刻启动
      if command -v systemctl >/dev/null 2>&1; then
        run_as_root systemctl enable --now docker >/dev/null 2>&1 || true
      elif command -v service >/dev/null 2>&1; then
        run_as_root service docker start >/dev/null 2>&1 || true
      fi
      # 普通用户加入 docker 组，以后不用每次 sudo
      if [[ "$(id -u 2>/dev/null || echo 1)" -ne 0 ]] && command -v usermod >/dev/null 2>&1; then
        run_as_root usermod -aG docker "$USER" >/dev/null 2>&1 || true
        warn "已尝试将当前用户加入 docker 组；若仍无权限，请重新登录后再试"
      fi
      ;;
    macos)
      if command -v brew >/dev/null 2>&1; then
        log "使用 Homebrew 安装 Docker Desktop..."
        brew install --cask docker || die "Homebrew 安装 Docker 失败"
        ok "Docker Desktop 已安装，正在尝试启动..."
        open -a Docker >/dev/null 2>&1 || true
        warn "请在菜单栏确认 Docker Desktop 已启动后再继续"
      else
        die "macOS 未检测到 Homebrew。请先安装 Docker Desktop：https://docs.docker.com/desktop/setup/install/mac-install/"
      fi
      ;;
    windows)
      die "Windows 请先安装并启动 Docker Desktop：https://docs.docker.com/desktop/setup/install/windows-install/"
      ;;
    *)
      die "当前系统暂不支持自动安装 Docker，请手动安装：https://docs.docker.com/get-docker/"
      ;;
  esac

  command -v docker >/dev/null 2>&1 || die "安装后仍未找到 docker 命令，请检查 PATH 或重新打开终端"
}

# 确保本机有 Docker；没有就询问是否安装
ensure_docker() {
  if command -v docker >/dev/null 2>&1; then
    ok "已检测到 Docker：$(docker --version 2>/dev/null | head -n1)"
    return 0
  fi

  warn "未检测到 Docker 环境"
  if ! can_prompt; then
    die "缺少 Docker。请先安装：https://docs.docker.com/get-docker/（或去掉 NONINTERACTIVE=1 以交互安装）"
  fi

  local os confirm
  os="$(detect_os)"

  case "$os" in
    windows)
      # Windows 无法在脚本里自动装，引导去官网
      confirm="$(ask "Windows 需手动安装 Docker Desktop，是否打开安装页面？(Y/n)" "Y")"
      case "$confirm" in
        Y|y|yes|YES|"")
          if command -v cmd.exe >/dev/null 2>&1; then
            cmd.exe /c start "" "https://docs.docker.com/desktop/setup/install/windows-install/" >/dev/null 2>&1 || true
          fi
          ;;
      esac
      die "请安装并启动 Docker Desktop 后重新运行本脚本：https://docs.docker.com/desktop/setup/install/windows-install/"
      ;;
    *)
      confirm="$(ask "是否现在安装 Docker？(Y/n)" "Y")"
      case "$confirm" in
        Y|y|yes|YES|"") ;;
        *) die "已取消。请先安装 Docker 后重试：https://docs.docker.com/get-docker/" ;;
      esac
      install_docker
      ;;
  esac
}

# Docker 装了但没开：尝试启动，并等待就绪
ensure_docker_running() {
  if docker info >/dev/null 2>&1; then
    return 0
  fi

  warn "Docker 已安装但未运行"
  local os
  os="$(detect_os)"

  case "$os" in
    linux)
      log "尝试启动 Docker 服务..."
      if command -v systemctl >/dev/null 2>&1; then
        run_as_root systemctl start docker >/dev/null 2>&1 || true
      elif command -v service >/dev/null 2>&1; then
        run_as_root service docker start >/dev/null 2>&1 || true
      fi
      ;;
    macos)
      open -a Docker >/dev/null 2>&1 || true
      ;;
  esac

  local i
  log "等待 Docker 就绪..."
  for i in $(seq 1 30); do
    if docker info >/dev/null 2>&1; then
      ok "Docker 已就绪"
      return 0
    fi
    sleep 2
  done

  die "Docker 仍未运行。请手动启动 Docker / Docker Desktop 后重试"
}

# 检查 git、Docker、Compose 是否齐全
check_deps() {
  need_cmd git
  ensure_docker
  # 优先用新版 docker compose，否则退回 docker-compose
  if docker compose version >/dev/null 2>&1; then
    COMPOSE=(docker compose)
  elif command -v docker-compose >/dev/null 2>&1; then
    COMPOSE=(docker-compose)
  else
    die "未找到 docker compose。请安装 Docker Compose 插件或 docker-compose"
  fi
  ensure_docker_running
  ok "依赖检查通过"
}

# ==================== 安装目录与配置文件 ====================

# 确定项目根目录：本地仓库直接用；远程安装则克隆到 INSTALL_DIR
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

# 生成或更新 .env（把向导里填的配置写进去）
setup_env() {
  cd "$ROOT"
  if [[ ! -f .env ]]; then
    cp .env.example .env
    ok "已生成 .env"
  else
    warn ".env 已存在，将按本次配置更新关键项"
  fi

  # 写入或更新 .env 里的某一行 KEY=VALUE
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

# ==================== 源码同步 ====================

# 拉取或更新单个业务仓库
# 参数：显示名、仓库地址、分支、本地目录
sync_repo() {
  local name="$1" repo="$2" ref="$3" dir="$4"
  [[ -n "$repo" ]] || return

  if [[ -d "$dir/.git" ]]; then
    # 已有仓库：拉取最新代码
    log "更新 ${name} 源码..."
    git -C "$dir" fetch --depth 1 origin "$ref" || warn "${name} fetch 失败，继续使用本地代码"
    if git -C "$dir" rev-parse --verify --quiet "origin/$ref" >/dev/null; then
      git -C "$dir" checkout -B "$ref" "origin/$ref" || warn "${name} checkout 失败，继续使用本地代码"
    else
      git -C "$dir" checkout "$ref" || warn "${name} checkout 失败，继续使用本地代码"
    fi
  elif [[ ! -e "$dir" || -z "$(ls -A "$dir" 2>/dev/null || true)" ]]; then
    # 目录空或不存在：克隆
    log "克隆 ${name} 源码：$repo"
    git clone --depth 1 --branch "$ref" "$repo" "$dir" \
      || git clone --depth 1 "$repo" "$dir"
  else
    warn "${name} 目录已存在且不是 Git 仓库，跳过同步：$dir"
  fi
}

# 同步 Blog / Admin / Server 三个源码仓库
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

# ==================== 镜像与部署 ====================

# 拉取一个 Docker 镜像；官方源失败则走国内镜像加速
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

# 提前拉好构建常用的基础镜像，加快首次构建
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

# 构建镜像并后台启动全部服务
deploy() {
  cd "$ROOT"
  log "正在构建并启动服务，首次运行需要下载依赖和镜像，请稍等..."
  "${COMPOSE[@]}" build --pull=false || "${COMPOSE[@]}" build
  "${COMPOSE[@]}" up -d
  ok "服务已启动，正在进行健康检查"
}

# 轮询博客首页，确认服务已能访问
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

# 打印访问地址、默认账号和常用命令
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

# ==================== 主流程 ====================

main() {
  echo
  printf "${CYAN}🚀========================================${NC}\n"
  printf "${CYAN} ThriveX 一键部署${NC}\n"
  printf "${CYAN}========================================${NC}\n"
  echo
  check_deps      # 1. 检查 git / Docker
  prompt_config   # 2. 询问端口、密码等
  resolve_root    # 3. 定位或克隆部署目录
  setup_env       # 4. 写入 .env
  sync_sources    # 5. 拉取业务源码
  prepull_bases   # 6. 预拉基础镜像
  deploy          # 7. 构建并启动
  wait_ready      # 8. 等博客可访问
  print_summary   # 9. 打印结果
}

main "$@"
