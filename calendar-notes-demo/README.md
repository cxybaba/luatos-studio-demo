# 客厅日程屏

电脑运行 **Python 3.9+ HTTP 服务 + SQLite**，LuatOS 只读取 HTTP JSON 并显示。左侧始终显示北京时间及今天，右侧按周浏览和点日期查看明细。Lua 不包含 SQL，不建库，也不生成样例。

## 交互流程

**实线**：Demo 已实现，电脑端服务、CLI 和 Studio 本机模拟器均可联调。**虚线**：后续接入方案，飞书机器人和 Workspace 尚未接入本项目。

```mermaid
flowchart TB
    U["用户"]
    S["LuatOS 设备 / Studio 本机模拟器"]
    B["飞书机器人"]
    W["aitest Workspace：解析指令、校验权限"]
    subgraph PC["家庭电脑"]
        API["只读 HTTP 服务"]
        CLI["本机日程 CLI"]
        DB[("SQLite：sqlite-server/calendar.db")]
        API -->|"按日期范围查库"| DB
        CLI <-->|"本机增删改查"| DB
    end
    U <-->|"点屏、切周 / 显示日程"| S
    S -->|"GET /api/v1/events"| API
    API -->|"返回 JSON 日程"| S
    U -->|"本机直接管理日程"| CLI
    U -. 发消息管理日程 .-> B
    B -. 派发消息 .-> W
    W -. 授权后调用电脑侧 CLI .-> CLI
    CLI -. 返回执行结果 .-> W
    W -. 回传结果 .-> B
    B -. 回复用户 .-> U
```

- **看日程**：设备切周或定时刷新时主动发起 GET，家庭电脑查库并返回 JSON。设备只负责展示，不持有数据库文件或写权限。
- **改日程**：目前可在家庭电脑直接用 CLI 写库；屏幕下一次成功刷新时读到变化。将来接飞书时，由 Workspace 校验权限，再委托电脑侧执行 CLI，执行完成后回消息。Workspace 若不与数据库同机，还需另行设计受控执行通道；不向公网暴露数据库或写入口。

## 目录结构

```text
calendar-notes-demo/
├── main.lua、memo_feed.lua、memo_scene.lua、memo_ui.lua  # Studio 工程文件
├── sqlite-server/
│   ├── agenda_server.py  # HTTP 服务和本机管理 CLI
│   └── calendar.db      # 运行 init 后生成，只保存在本机
├── run-demo-assets/
└── tests/check_e2e.py
```

## 本机联调

在仓库根目录运行（只用 Python 标准库）：

```sh
cd calendar-notes-demo/sqlite-server
python3 agenda_server.py init --demo
python3 agenda_server.py serve
```

数据库默认存放在脚本旁的 `sqlite-server/calendar.db`，与命令执行目录无关。`init --demo` 只给新库写入虚构日程（首次运行的北京时间前 35 天至后 125 天）。重复初始化不会重新播种；要起一个无样例的新库，使用 `python3 agenda_server.py --db /path/to/private.db init`。服务默认只监听 `127.0.0.1:8765`，没有网络写接口。数据库由 Git 忽略，不放进 Studio 工程。已有旧库时，先停服务并备份，再把旧库迁到新位置，或通过 `--db` 指定其绝对路径。

把 `main.lua`、`memo_feed.lua`、`memo_scene.lua`、`memo_ui.lua` 导入 Studio，并通过 **Studio 助手的本机模拟器**运行（Air8607、1024×600）。默认 URL 是 `http://127.0.0.1:8765`，对应运行模拟器的电脑。仅浏览云端源码不会启动电脑上的 Python 服务。

电脑侧 CLI 支持增删改查，操作后不必重启服务或屏幕。例如将日期换成屏幕正在浏览的日期：

```sh
python3 agenda_server.py create --day 2026-12-04 --start 19:00 --title '联调日程'
python3 agenda_server.py list --from 2026-12-04 --to 2026-12-04
python3 agenda_server.py update 328 --day 2026-12-04 --start 19:30 --title '改到 19:30'
python3 agenda_server.py delete 328
```

示例 `328` 应替换成 `create` 返回的 ID。`update` 完整替换单次日程，不扩展重复系列；`repeat_label` 仅供显示。每个日程有日期、起止时间、标题、分类和稳定 ID。CLI 限制每天 32 条，通过参数绑定写入数据库。后续 Workspace 可在明确权限下调用电脑侧 CLI，本项目没有改动飞书或 Workspace。

## 局域网设备接入

1. **硬件**：设备先连家庭网并拿到 IPv4。核对实物和配套固件；[普通 Air8607](https://docs.openluat.com/air8607/product/)本身不带网络，[Air8607C1 的 W 系列底板](https://docs.openluat.com/air8607ws/air8607-ws-guide.html)通过 Air6205 / AirLink 联网。不能从 Studio 的型号标签推断实体屏已联网。
2. **电脑**：为电脑做 DHCP 地址保留。在 `sqlite-server/` 运行 `python3 agenda_server.py serve --bind <电脑局域网IP>`，启动前通过环境变量 `AGENDA_READ_TOKEN` 设置随机只读 token（至少 16 字节，推荐 32 字节随机值，使用十六进制等 URL 安全字符）。监听非 `127.0.0.1` 时服务会要求 token；防火墙只放行需要的来源，不开公网端口。这个标准库自带 HTTP 服务用于可信内网联调；真实日程建议由同机反向代理终止 HTTPS，后端仅绑定回环地址，设备应校验服务端证书。鉴权 token 不会加密 HTTP 传输。
3. **屏幕**：在私有项目中设置 `memo_feed.lua` 的 `BASE_URL` 和 `READ_TOKEN`。应用用 `socket.adapter()` 检查就绪，默认使用固件默认网卡，必要时按板型设置 `ADAPTER`。切周立即请求；每 15 秒刷新，失败每 3 秒重试。失败时保留已加载的日程（仅内存、不跨重启），未取到的日期不会当成「无日程」。没有内置兜底数据。

只读契约为 `GET /api/v1/events?from=YYYY-MM-DD&to=YYYY-MM-DD`，请求跨度 1–7 天（含首尾）；返回含 `from`、`to` 及 `events` 数组的 UTF-8 JSON。无事项时为 `events: []`。写 HTTP 请求得到 `405`，写入只从电脑本机 CLI 进行。

## 验证

`tests/check_e2e.py --simulator <luatos-lua 绝对路径> --out <未存在的隔离目录>` 会拉起真实 Python 服务和本机原生模拟器，用固定日期复测。联调使用本机回环地址，未验证用户家庭网络或实体屏。
