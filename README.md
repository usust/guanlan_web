# 观澜前端

Vue 3 管理与竞赛界面。使用 Node.js 22.12 及以上版本。在仓库根目录执行 `npm ci` 和 `npm run dev` 启动开发服务。`npm test` 运行测试，`npm run build` 检查 TypeScript 类型并生成 `dist/`。

## 一条命令发布

首次运行 `npm ci` 安装依赖。将下面的 `deploy` 用户名替换为服务器 SSH 账号，命令会自动构建、上传并验证首页。本地使用已有 SSH 密钥，也可以按 SSH 提示输入密码。

```bash
npm run deploy -- deploy
```

## 自动部署

推送到 `main` 后，GitHub Actions 运行测试和生产构建，再通过 SSH `38.175.207.19:7301` 上传构建产物。服务器在独立目录解包并校验传输完整性，原子切换 `/var/www/guanlan_web/current`，然后通过本机 Nginx 请求首页、逐字节比对本次构建。首页校验失败时恢复此前版本。发布时清理超过七天的旧版本，并保留当前和上一个版本。

### 首次配置服务器

在目标 Linux 服务器上准备 Nginx、Python 3 和 tar。下例适用于 Debian 或 Ubuntu 的 Nginx 布局，在仓库根目录执行。将 `DEPLOY_USER` 改为实际 SSH 登录账号。

```bash
DEPLOY_USER=deploy
sudo install -d -m 0755 -o "$DEPLOY_USER" /var/www/guanlan_web
```

部署账号有权限写入 Nginx 配置目录并重载服务时，在 **Actions → Deploy Guanlan Web → Run workflow** 选择 `main`，勾选「启用或更新观澜 Nginx 站点」。工作流从当前 Nginx 配置确定站点目录，安装 `deploy/nginx.conf` 后执行 `nginx -t` 和重载。后续推送自动发布。更换端口时修改 `deploy/nginx.conf` 的 `listen`，再手动运行一次并勾选同一选项；本机与公网校验会从这个配置读取端口。每次发布都会从 GitHub 运行器经公网比对首页和入口 JS、CSS。

如由服务器管理员手动配置站点，在服务器的仓库根目录执行：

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
| Secret | `DEPLOY_SSH_KEY` | 专用无口令部署私钥，对应公钥已加入服务器账号的 `authorized_keys` |
| Secret | `DEPLOY_PASSWORD` | 使用密码登录时填写该账号的密码；配置部署私钥时可留空 |

首次配置后，在 **Actions → Deploy Guanlan Web → Run workflow** 选择 `main` 立即发布。之后每次推送到 `main` 自动触发。仓库内的 `deploy/known_hosts` 固定了服务器的 Ed25519 主机公钥，服务器更换主机密钥后需先核对并更新此文件。
