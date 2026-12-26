> 免责声明（AI 编写说明）
>
> 本项目（包括姊妹项目 mu300-f50-wan-guard）均由 AI 编写完成，代码虽已在真机做过基础测试，但仅供参考，不保证适用于所有固件、内核与网络环境。插件涉及订阅配置改写、OpenClash/mihomo 重启等系统级操作，使用前请务必备份好自己的配置与订阅链接；因使用本项目产生的任何直接或间接损失，作者不承担任何责任，使用风险自负。

# 订阅管家（多订阅管家）for MU300 / 中兴 F50 OpenClash

## 首次使用速览（5 分钟跑起来）

1. **准备环境**：中兴 F50 / MU300 OpenWrt，OpenClash（mihomo 普通内核或 Smart 内核均可）已安装并至少有一份可用 YAML 配置；系统具备 `python3`、`ruby`（含 `yaml` 模块）、`curl`。
2. **下载并安装**（仓库已公开，可在路由器直接下载，或电脑下载后用 `scp` 传到 `/tmp`）：

   ```sh
   cd /tmp
   # 路由器能直连 GitHub 时一键下载；不能直连就电脑下载后用 scp 上传为 /tmp/sub-manager.tar.gz
   curl -L -o sub-manager.tar.gz https://github.com/li2819966-ai/mu300-f50-sub-manager/releases/download/v1.0.0/mu300-f50-sub-manager-1.0.0.tar.gz
   tar -xzf sub-manager.tar.gz && cd mu300-f50-sub-manager-1.0.0
   sh install.sh        # 缺依赖可加 --install-deps（需软件源可用）
   ```
3. **导入或添加订阅**：浏览器先登录 LuCI（`http://<路由器IP>`），进入左侧 **VPN → 订阅管家**。点「导入 OpenClash 订阅」一键导入原生订阅，或手动「添加订阅」填写名称与链接。
4. **重建并应用**：点击「重建并应用」。脚本会把全部订阅写成多个 `proxy-providers` 写入当前 YAML，随后通过 `clash_meta -t` 内核校验（失败自动回滚）并按配置重启 OpenClash 生效。
5. **独立使用不需要辅助探测组**：单独使用订阅管家时**不需要** `_节点探测`、`_出口探测` 这类辅助组，默认也不会向你的 YAML 添加它们。只有当你同时安装了姊妹项目 `mu300-f50-wan-guard`（蜂窝会话质量守护）需要抽样探测组时，才按下方 4.2 节把 `ensure_probe_groups` 设为 `1`，让重建时顺带补齐这两个组和本地回环监听 `17891/17892`。


`mu300-f50-sub-manager` 是一个面向 **中兴 F50（型号 MU300）** 等运行 OpenWrt + OpenClash(mihomo) 设备的**多机场订阅合并与管理插件**。

它解决的问题很直接：很多人手上不止一个机场订阅，而 OpenClash 原生的「订阅信息 / 配置列表」更偏向**一份配置对应一套订阅、切换生效配置**。如果你希望把多条机场订阅**同时合并成多个 `proxy-providers`**，写进**当前正在生效的那一份 YAML**，自动下发到策略组里共同使用，并且一眼看清每家机场的存活、延迟、流量和到期情况，这个插件就是为此设计的。

> 适用对象与边界
> - **主打机型**：中兴 F50、中兴 MU300（UMS9620，OpenWrt `armsr/armv8` 移植固件，如 OpenWrt 25.12 系）。
> - **内核兼容性**：普通 mihomo（官方 Meta）内核和 Smart 内核都可以。本插件只调用标准 mihomo API（`/proxies`、`/providers/proxies`、节点测活）和内核 `-t` 配置校验，不用 Smart 专属接口；只有 YAML 里写了 `type: smart`、`uselightgbm` 等 Smart 专属字段时才必须用 Smart 内核（普通内核把这类组改成 `url-test` 即可，仓库完整模板已默认按通用写法处理）。
> - **核心依赖**：OpenClash（mihomo / `clash_meta` 内核）、Python 3、Ruby（`ruby-yaml`，OpenClash 通常自带）、`curl`、`uci`、`ubus`、LuCI（uhttpd）。
> - **脚本本身不依赖特定架构**（纯 Python / Ruby / Shell），在其它同样使用 mihomo + LuCI uhttpd 的 OpenWrt 设备上通常也可用；但未经其他机型逐一实测。
> - 本仓库**不包含** config-guard（配置漂移守护）、TG 群消息监听等外围私人脚本。

---

## 界面预览

以下截图取自中兴 F50（MU300）LuCI 后台「**VPN → 订阅管家**」（猫点饭主题），同时展示面板自身的深色与浅色模式。订阅名称、订阅链接与历史记录中的机场名称均已打码。

### 深色模式

![订阅管家深色模式预览](docs/images/sub-manager-preview-dark.png)

### 浅色模式

![订阅管家浅色模式预览](docs/images/sub-manager-preview-light.png)

---

## 1. 功能一览

- **多订阅合并为并存 `proxy-providers`**
  - 每条订阅保存在 OpenClash UCI（`/etc/config/openclash`）的匿名 `ocsub` 段中（`@ocsub[N]`），包括名称、URL、provider 本地路径、拉取出口 `download_proxy`、可选健康检查周期与附加排除正则。
  - 重建时读取 `openclash.config.config_path` 指向的**当前生效源 YAML**，把全部 `ocsub` 订阅合并写入它的 `proxy-providers`，不改动同目录下其他备用 YAML。
- **策略组自动同步**
  - `proxy-groups` 中原有 `use` 已覆盖全部旧 provider 的组，会自动更新为最新订阅列表。
  - 若 YAML 中已存在 `_节点探测`、`_出口探测` 组，默认会把它们的 `use` 同步为最新订阅列表（`ensure_probe_groups` 默认为 `0`，不会自动新建这两个组）；也可以通过 `sync_groups` 指定额外组名（例如 `智能选择`）。
  - 若模板里有顶层 `x-use: &1 [...]` 锚点，会**原地替换数组内容**，所有通过 `use: *1` 引用该锚点的组都会自动拿到最新列表。
  - 默认给节点名加上「订阅名-」前缀（`override.additional-prefix`），避免不同机场的节点重名冲突（可用 `prefix_nodes=0` 关闭）。
- **防重启风暴与防误清空**
  - 健康检查默认从 `900s` 起按订阅序号每次错开 `120s`（`hc_base`、`hc_step` 可调），避免所有机场在同一秒全量测速。
  - **空列表保护**：普通同步在订阅数为 0 时直接拒绝执行，防止误把 `proxy-providers` 全部清空。
  - 先用 mihomo 内核执行 `clash -t` 校验生成结果；校验失败不写盘、自动回滚 UCI 改动。
  - 写入前备份到 `/root/ocsubs-backup/`（最多保留 10 份带时间戳备份），使用同分区临时文件 + `os.replace` 原子替换。
  - 结构化比较新旧 YAML（`Ruby YAML.load(..., aliases: true)`）：**配置无实质变化时不写 YAML、不重启 OpenClash**；仅 `subscribe_info` 元数据变化也不重启内核。
  - 所有 apply 重建通过 `flock` 串行化，后台重启也通过非阻塞文件锁保证同一时间最多一个重启流程。
- **一键从 OpenClash 原生订阅导入**
  - 页面「**导入 OpenClash 订阅**」会读取 OpenClash 原生 `subscribe_info` 各段的 URL 列表，解析链接末尾的 `#name=` 作为默认名称（未带名称则用域名），自动清洗名称并去重（已存在的 URL 直接跳过）。合并后默认只回写当前生效配置对应的 `subscribe_info` 段，其他备用配置的段保持原样。
  - 导入过程**只触发一次重建**；若重建或内核 `-t` 校验失败，会自动撤销本次新增的 `ocsub` 段。
- **监控面板（LuCI 内嵌，也可直接访问）**
  - 每 60 秒通过 mihomo 控制器 API 采集：每家节点数、存活数、近期平均延迟、套餐已用/总流量、百分比进度条、到期剩余天数、`updatedAt`。
  - 自动记录**节点数变化历史**（最近 60 条，如 `机场A: 45 → 52（+7 个节点）`）。
  - 页面只展示**脱敏后的订阅链接**（隐藏 `token/key/secret/skt/sub/OwO/access_token` 等参数与路径令牌）。
- **安全加固（开源版新增）**
  - CGI 只接受 `POST application/json`，校验 `Origin` 与 `Host` 一致（防跨站请求），并校验 LuCI 登录 Cookie（`sysauth_http` / `sysauth_https`）对应的 ubus 会话具备 `openclash` UCI 读取权限。
  - 未登录请求返回 `401`，页面顶部和提示消息会引导先登录 `/cgi-bin/luci`。
  - mihomo API 的 `external-controller` 端口和 `secret` 从生效配置中**自动读取**（连接失败时自动重新读取重试），代码里不硬编码任何密钥。

---

## 2. 安装

### 2.1 获取代码/压缩包

仓库已公开，无需登录 GitHub。任选一种方式：

**方式一：路由器直接下载（路由器能直连 GitHub 时最省事）**

```sh
cd /tmp
curl -L -o sub-manager.tar.gz https://github.com/li2819966-ai/mu300-f50-sub-manager/releases/download/v1.0.0/mu300-f50-sub-manager-1.0.0.tar.gz
tar -xzf sub-manager.tar.gz
cd mu300-f50-sub-manager-1.0.0
sh install.sh
```

**方式二：电脑下载后上传到路由器**（路由器不能直连 GitHub 时）：

1. 在电脑浏览器打开 [Releases 页面](https://github.com/li2819966-ai/mu300-f50-sub-manager/releases)，下载 `mu300-f50-sub-manager-1.0.0.tar.gz`（或 `Source code (tar.gz)`）；
2. 用电脑把压缩包传到路由器 `/tmp/`：

   ```bash
   scp mu300-f50-sub-manager-1.0.0.tar.gz root@192.168.1.1:/tmp/sub-manager.tar.gz  # IP 替换为你的路由器
   ```

3. SSH 登录路由器解压并安装：

   ```sh
   cd /tmp
   tar -xzf sub-manager.tar.gz
   cd mu300-f50-sub-manager-*
   sh install.sh
   ```

> 仓库根目录本身就是完整安装包，`Source code (tar.gz)` 解压后同样可直接 `sh install.sh`。若点的是 `Code -> Download ZIP`，请先在电脑解压，再用 `scp -r` 把整个目录传到路由器 `/tmp/` 后运行 `sh install.sh`（OpenWrt 默认不带 `unzip`）。`install.sh` 不依赖自身可执行位，用 `sh install.sh` 运行即可。

### 2.2 依赖缺失时

`install.sh` 会先检查 `python3`、`ruby`（含 `yaml` 扩展）、`curl`、`uci`、`ubus` 和 OpenClash。若缺依赖：

- OpenWrt 25.12（`apk`）：`apk update && apk add python3 ruby ruby-yaml curl`
- 使用 `opkg` 的 OpenWrt：把 `apk update && apk add` 换成 `opkg update && opkg install`。

或加参数自动安装依赖：

```sh
sh install.sh --install-deps
```

### 2.3 安装脚本会做什么、不会做什么

- **会**：把文件安装到对应系统路径并设置正确权限（脚本 `0755`，页面/JSON `0644`），安装前把被覆盖的旧文件备份到 `/root/mu300-f50-sub-manager-backup/<时间>/`；reload `rpcd`（必要时重启 `rpcd` 以注册 `ocsubs` ubus 插件）、刷新 LuCI 缓存、reload `uhttpd`；启用并启动 `sub-manager` 守护服务。
- **不会**：**不会修改或重建你当前的 OpenClash YAML，不会重启 OpenClash，也不会清空或改写现有 `ocsub` / `subscribe_info`**。首次合并必须由你在页面上主动触发「导入」或「重建配置」。

### 2.4 完整 OpenClash 配置模板

仓库 `examples/openclash-full-template.yaml` 是一份面向中兴 F50 / MU300 多机场场景的**完整配置模板**（订阅地址与密钥均为占位值），包含：

- 7 个 `http` 类型 `proxy-providers`（占位名 `机场A`～`机场G`）；
- 香港 / 台湾 / 新加坡 / 日本 / 美国 / 英国 / 韩国 / 其它 / 家宽住宅等地区与特征分组，以及 `AI`、`YouTube`、`Google`、`GitHub`、`Telegram`、`Netflix` 等常用分流组；
- 完整的 `dns`、`sniffer`、`rule-providers`、分流 `rules`，以及 `_节点探测`、`_出口探测` 组和本地回环监听 `17891` / `17892`（搭配「蜂窝会话质量守护」开箱即用）。

**占位值与内核兼容性**：
- 模板里的订阅地址（`url`）和 `secret` 均为占位值（`url` 形如 `https://example.com/sub?token=YOUR_SUB_TOKEN_A`，`secret` 为 `please-change-this-secret`），使用前请换成你自己的；图标 `icon` 字段已省略，可按需在策略组里自行添加。
- `智能选择` 与各 `XX-自动选择` 组统一使用标准 mihomo 的 `type: url-test`（不依赖 `uselightgbm` 等 Smart 专属字段），**普通 mihomo 内核与 Smart 内核执行 `-t` 校验均可通过**。如果你用 Smart 内核且想用 Smart 自动优选，可把这两类组的 `type` 改为 `smart`。

**怎么用**：
1. 把模板上传到路由器 `/etc/openclash/config/`（例如命名为 `multi-sub.yaml`）；
2. 把 `proxy-providers` 里 `机场A`～`机场G` 的 `url` 换成你的真实订阅链接（订阅数不足 7 个可删多余项，同时删掉各策略组 `use` 里的同名项），并把顶层 `secret` 改成你的随机密钥；
   - 也可以先保留占位项，在 OpenClash 里切换生效配置后，用本插件「导入 OpenClash 订阅」或「添加订阅」再点「重建配置」，自动把 `proxy-providers` 和各组 `use` 改写成你的订阅列表；
3. 在 OpenClash「配置管理」选中这份配置并应用/重启，然后登录 LuCI 进入 **VPN → 订阅管家**。模板里 `_节点探测`、`_出口探测` 已存在，订阅管家每次重建都会自动同步它们的 `use`。

---

## 3. 首次使用与日常操作

1. 浏览器登录路由器 LuCI（`http://<路由器IP>/cgi-bin/luci`），左侧菜单 **VPN → 订阅管家**（菜单也可能在系统默认的 `admin/vpn` 分组下），也可直接打开 `http://<路由器IP>/sub-manager.html`。
2. **首次使用推荐流程**：
   - 如果你已经在 OpenClash 里填过多条订阅，先点「**导入 OpenClash 订阅**」——它们会进入本插件的订阅列表并合并为多个 provider 同时生效。
   - 如果是全新配置，先点「**添加订阅**」逐条添加名称与链接，然后再点「**重建配置**」。
3. 页面按钮说明：
   - **刷新测活**：立即触发一次监控数据重采集（采集的是 mihomo 已知的 alive 状态，不会让所有机场重新并发全量测速）。
   - **添加订阅**：名称不超过 32 字符，不能包含空格、引号或 `|`；链接须为 `http(s)://`。
   - **编辑 / 删除**：在每张订阅卡片底部操作。编辑名称会同步更新 provider 名称；重命名或换链接都会自动重建。
   - **重建配置**：手动按当前订阅列表重建并同步 `subscribe_info`。
4. 检查任务服务状态与日志：
   ```sh
   /etc/init.d/sub-manager status
   logread | grep -i sub-manager
   cat /tmp/log/sub-manager.log
   ```

### 关于 OpenClash 原生定时订阅更新

本插件把源订阅链接保留在 UCI `ocsub`（并同步到生效配置的 `subscribe_info`），真正的合并结果直接写在源 YAML 的 `proxy-providers` 中。建议注意以下边界：

- **不要在 OpenClash 的「订阅转换 / 在线转换」里对同一个 YAML 同时开启在线转换**，否则转换服务输出会覆盖本插件写入的 `proxy-providers`。
- 如需让机场节点定期更新，可以直接调用 `ocsubs sync` 或在面板重建（此时各 provider 的 HTTP URL 不变，mihomo 会按自身 `interval` 定期拉取订阅；`proxy-providers.interval` 默认 3600 秒）。
- 如需定时手动触发重建（例如每 2 小时检查一次链接内容是否有变化），可自行在 `/etc/crontabs/root` 加一条 cron 执行：
  `echo '{}' | /usr/libexec/rpcd/ocsubs sync >/dev/null 2>&1`（配置无变化时不会重启 OpenClash）。

---

## 4. 配置文件与 UCI 参数

### 4.1 单条订阅字段（`openclash.@ocsub[N]`）

| UCI 字段 | 说明 | 默认值 |
| --- | --- | --- |
| `name` | 订阅显示名，同时作为 mihomo provider 名（重命名前请勿重复） | 必填 |
| `url` | 订阅链接（`http`/`https`） | 必填 |
| `path` | provider 缓存文件相对路径 | `./proxy_provider/<名称>.yaml` |
| `ipver` | 元信息字段（页面展示用） | `dual` |
| `download_proxy` | **拉取订阅 URL 走哪个出口**：`DIRECT` 表示直连下载，也可填策略组名（如 `节点选择`，适合订阅链接被墙的机场） | `DIRECT` |
| `hc_interval` | 单独指定该机场健康检查周期秒数 | 空（按全局错峰公式） |
| `exclude_extra` | 该订阅额外排除的节点名正则（拼接在通用过滤词后，如想额外排除 `官方|测试`） | 空 |
| `inline_b64` | Base64 编码的内联 provider YAML（高级用法；非空时以内联 provider 形式写入） | 空 |

页面目前暴露了名称与链接的新增/编辑；`download_proxy`、`hc_interval`、`exclude_extra` 可在 SSH 下用 `uci set openclash.@ocsub[0].download_proxy='节点选择'` 等命令调整，再执行 `echo '{}' | /usr/libexec/rpcd/ocsubs sync`。

### 4.2 全局可选设置（`openclash.ocsub`）

注意：`ocsub_settings` 只是全局配置段的类型名，不要和单条订阅的类型 `ocsub` 混淆。默认不存在该命名段，代码使用内置默认值；如需修改先执行一次：

```sh
uci -q get openclash.ocsub >/dev/null 2>&1 || uci set openclash.ocsub=ocsub_settings
```

| 参数 | 默认值 | 作用 |
| --- | --- | --- |
| `hc_base` | `900` | 第一家机场健康检查周期（秒） |
| `hc_step` | `120` | 每家错开的秒数（第 N 家默认 `hc_base + N*hc_step`） |
| `prefix_nodes` | `1` | `1` 给节点加 `订阅名-` 前缀，`0` 不加 |
| `auto_restart` | `1` | `1` YAML 有实质变化时后台重启 OpenClash；`0` 只写 YAML 不自动重启（适合先手动检查） |
| `subscribe_info_sync` | `active` | `active` 只同步当前生效配置对应 `name` 的原生订阅段；`all` 同步到所有配置；`off` 不同步 `subscribe_info` |
| `ensure_probe_groups` | `0` | 设为 `1` 时，重建自动补齐 `_节点探测`、`_出口探测` 隐藏选择组以及仅监听 `127.0.0.1` 的本地端口 `17891`/`17892`。单独使用订阅管家保持默认 `0` 即可，搭配「蜂窝会话质量守护」时设为 `1` |
| `sync_groups` | 空（列表） | 额外强制把 `use` 同步为全部订阅的策略组名，可用 `uci add_list` 添加多个 |

修改后执行 `uci commit openclash`（除 `subscribe_info_sync` 等写 UCI 的参数外，大多数参数在下一次 `ocsubs sync` 时生效）。

### 4.3 命令行用法（rpcd 后端）

`/usr/libexec/rpcd/ocsubs` 同时支持直接命令行调用与标准 `rpcd` ubus 调用：

```sh
# 查看列表
/usr/libexec/rpcd/ocsubs getlist

# 添加（JSON 从 stdin 传入）
echo '{"name":"机场A","url":"https://example.com/sub?token=xxx"}' | /usr/libexec/rpcd/ocsubs add

# 编辑（可只传 newurl 或 newname）
echo '{"name":"机场A","newurl":"https://example.com/sub?token=yyy"}' | /usr/libexec/rpcd/ocsubs edit

# 预览（生成并校验临时 YAML，但不写盘、不重启；成功后查看返回的 preview 路径）
/usr/libexec/rpcd/ocsubs preview

# 同步生效（配置无变化不重启）
/usr/libexec/rpcd/ocsubs sync

# 从 OpenClash 原生 subscribe_info 导入
echo '{}' | /usr/libexec/rpcd/ocsubs import

# 删除
echo '{"name":"机场A"}' | /usr/libexec/rpcd/ocsubs remove
```

所有返回均为 JSON：成功 `{"status":"ok","message":"..."}`，失败 `{"status":"error","message":"具体原因"}`。

### 4.4 搭配「蜂窝会话质量守护」使用效果最佳

`wan-guard` 通过 `_节点探测` 组从各机场抽样测速。如果你已经自己维护了 YAML 模板，只需保证模板中有 `_节点探测`（`type: select`、`use` 引用全部机场 provider），本插件默认就会把它同步为最新订阅列表。

如果连监听端口和隐藏组也想交给本插件自动维护，把 `openclash.ocsub.ensure_probe_groups` 设为 `1` 即可。仓库提供两份配置参考：`examples/openclash-multi-sub.example.yaml` 是极简合并模板（自带 `x-use` 锚点、探测组、本地出口监听和基础分流规则）；`examples/openclash-full-template.yaml` 是包含多机场、地区/分流组与探测监听的完整配置模板（普通 mihomo 与 Smart 内核均通过 `-t` 校验），直接改订阅 URL 和 `secret` 即可上手（**使用前请务必修改 `secret`**）。

---

## 5. 升级与卸载

- **升级**：解压新版后直接运行 `sh install.sh`。脚本会备份被覆盖的文件并重启 `sub-manager` 守护，不会清空你的 UCI 订阅列表，也不会自动重启 OpenClash。
- **卸载**：
  ```sh
  sh uninstall.sh
  ```
  默认只删除插件文件并停止守护，**保留 OpenClash 当前 YAML、UCI 订阅段和历史备份**。
  如需连同 UCI 里所有 `ocsub` 段一起清除：
  ```sh
  sh uninstall.sh --purge
  ```
  卸载不会自动重启 OpenClash。若要把 OpenClash 从多 provider 模式恢复为原生单订阅模式，请在卸载前先把源 YAML 恢复为你自己的模板，或在 OpenClash 中原生重新应用订阅配置并重启服务。
  插件升级前的旧文件备份在 `/root/mu300-f50-sub-manager-backup/`，合并前的 YAML 备份在 `/root/ocsubs-backup/`，确认无误后可手动清理。

---

## 6. 安全与排障说明

1. **不要对公网开放 LuCI / uhttpd 端口**。虽然本插件 CGI 已要求 LuCI 会话登录，但页面数据文件 `/tmp/sub-manager.json` 通过 `/www/sub-manager.json` 软链静态提供（包含机场名称、流量、延迟等统计），公网暴露会泄露这些信息。远程查看请走 VPN/内网穿透或带认证的反代。
2. **别把真实订阅链接提交到公开 Issue 或截图里**：`/usr/libexec/rpcd/ocsubs getlist` 返回的是完整原始链接（页面内部编辑功能需要），不要把它贴到公开地方。
3. **中文脚本换行必须是 LF**：如果你用 Windows 编辑器改过后缀为无扩展名的脚本（如 `ocsubs`）再传回路由器，请确认没有存成 CRLF（否则 shebang 会变成 `/usr/bin/python3\r`，报 `not found` / Errno 2）。本仓库 `.gitattributes` 已强制所有文本使用 LF。
4. **重建失败排查**：
   - 看页面弹出的具体错误信息（「内核校验失败」后面就是 mihomo `-t` 报出的具体行号/字段）。
   - 查看 `logread` 或 `/tmp/log/sub-manager.log`。
   - 若提示「找不到生效配置文件」，检查 `uci get openclash.config.config_path` 是否指向真实存在的 YAML。
   - 若 mihomo API 报 401/连接失败，守护进程会重新从生效 YAML 读取 `external-controller` 和 `secret`；若你改过端口但 YAML 里没写 `secret`，确认 OpenClash 运行配置已同步。

## License

MIT License，见 [LICENSE](./LICENSE)。
