# 观澜前端

Vue 3 管理与竞赛界面。使用 Node.js 22.12 及以上版本。在仓库根目录执行 `npm ci` 和 `npm run dev` 启动开发服务。`npm test` 运行测试，`npm run build` 检查 TypeScript 类型并生成 `dist/`。

## 一条命令发布

首次运行 `npm ci` 安装依赖。本地发布需要 Ruby。本地命令直接读取 `.github/workflows/deploy.yml` 的部署步骤，默认使用本机 SSH 配置。显式设置 `DEPLOY_SSH_KEY` 时，命令通过临时 SSH 代理使用该私钥。将下面的 `deploy` 用户名替换为服务器 SSH 账号，命令会自动构建、上传并切换到新版本。本地使用已有 SSH 密钥登录，对应公钥须加入服务器账号的 `~/.ssh/authorized_keys`。

```bash
DEPLOY_HOST=38.175.207.19 DEPLOY_SSH_PORT=7301 npm run deploy -- deploy
```

## 自动部署

推送到 `main` 后，GitHub Actions 安装依赖并运行 `npm run build:site` 生成 `dist/`，再通过 SSH 连接 `DEPLOY_HOST` 的 `DEPLOY_SSH_PORT` 端口上传构建产物。服务器解压完成后原子切换 `/var/www/guanlan_web/current`，由 Nginx 提供新版本。历次成功发布的版本目录均保留在 `releases/` 下。

### 首次配置服务器

在目标 Linux 服务器上准备 Nginx、兼容 POSIX 的登录 shell、tar、flock 和 GNU coreutils。下例适用于 Debian 或 Ubuntu 的 Nginx 布局，在仓库根目录执行。将 `DEPLOY_USER` 改为实际 SSH 登录账号。

```bash
DEPLOY_USER=deploy
sudo install -d -m 0755 -o "$DEPLOY_USER" /var/www/guanlan_web
```

首次启用 Nginx 站点时，在服务器的仓库根目录执行以下命令。更换网站端口时，更新 `deploy/nginx.conf` 的 `listen`，然后重新安装配置并重载 Nginx。

```bash
sudo install -m 0644 deploy/nginx.conf /etc/nginx/sites-available/guanlan_web
sudo ln -s /etc/nginx/sites-available/guanlan_web /etc/nginx/sites-enabled/guanlan_web
sudo nginx -t && sudo systemctl reload nginx
```

已有对应 IP 的虚拟主机时，将 `deploy/nginx.conf` 中的站点根目录、SPA 路由和 `/api/` 代理合并到现有配置。前端通过 `http://38.175.207.19:8081/` 提供服务，将 `/api/` 转发至 `127.0.0.1:8080` 的观澜后端。后端使用其他地址时，调整 `proxy_pass`。

### 配置 GitHub Actions

在仓库的 **Settings → Secrets and variables → Actions** 添加下列配置。

| 类型 | 名称 | 值 |
| --- | --- | --- |
| Variable | `DEPLOY_USER` | 对 `/var/www/guanlan_web` 有写权限的 SSH 账号 |
| Variable | `DEPLOY_HOST` | 部署服务器公网地址，当前为 `38.175.207.19` |
| Variable | `DEPLOY_SSH_PORT` | 部署服务器 SSH 端口，当前为 `7301` |
| Secret | `DEPLOY_SSH_KEY` | 专用无口令部署私钥，对应公钥已加入服务器账号的 `authorized_keys` |
| Secret | `DEPLOY_KNOWN_HOSTS` | 已核对的服务器主机公钥记录，格式为 `[主机]:端口 ssh-ed25519 公钥数据` |

配置完成后，推送或合并 PR 到 `main` 即可触发发布。服务器更换主机密钥后，核对新指纹并更新 `DEPLOY_KNOWN_HOSTS`。本地发布从当前用户的 `~/.ssh/known_hosts` 读取可信主机记录。
