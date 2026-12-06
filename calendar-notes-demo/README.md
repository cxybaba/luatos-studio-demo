# 客厅备忘屏

客厅备忘屏在支持 AirUI 的 LuatOS Studio 模拟器中运行，画面分辨率为 1024 × 600。备忘数据由 HTTP 服务提供，局域网设备接入时访问配置的局域网地址；默认本机联调只用回环地址。电脑运行 **Python 3.9+ HTTP 服务 + SQLite**，LuatOS 只读取 HTTP JSON 并显示。Lua 不包含 SQL，不建库，也不生成样例。

## 功能与演示

左栏「今日备忘」顶部按时、分、秒显示北京时间，秒数每秒更新，日程分组仍按分钟判断。标题旁显示当天日程总项数。列表按「进行中、待开启、已完结」分组，点击标题可展开或收起；每项显示紧凑、居中的分类标签。右栏「一周备忘」从周一到周日每天一张卡，可切换周次或返回本周。每天最多用两列预览四项，右侧保留总项数。两栏预览均只显示开始时间，点击日期可查看含结束时间（如有）的完整清单。明细复用左栏分类标签；「工作日」「每周二、四」等明确的重复规则显示为浅灰标签，「这周」等相对时间不作为标签。当天确实没有数据时，卡片和明细内容区居中显示「暂无备忘」；加载中和断网提示保持独立。今日备忘和日期明细各自支持上下滑动。

未填写结束时间的日程，从开始起显示「进行中」5 分钟。例如 22:00 开始，22:05 起归入「已完结」。这只影响今日备忘的显示分组，不会补写结束时间；填过结束时间的仍按实际填写的时间判断。午夜后左栏切换到新一天，不延续前一天的日程。

**以下为 LuatOS Studio 本机模拟器的 1024 × 600 实拍。** 截图使用虚构日程和固定的北京时间 `2026-12-04 12:25:00`，不读取本机日程库。

| 一周备忘和今日备忘（含时分秒） | 日期明细（60 字标题完整换行） |
| --- | --- |
| [![显示同字号时分秒的今日备忘和周览](./run-demo-assets/calendar-week.png)](./run-demo-assets/calendar-week.png) | [![右侧日程明细展示分类、重复标签和完整的 60 字标题](./run-demo-assets/calendar-popup.png)](./run-demo-assets/calendar-popup.png) |
| **跨年周** | **使用说明** |
| [![浏览跨年一周，左栏仍显示今天](./run-demo-assets/calendar-cross-year.png)](./run-demo-assets/calendar-cross-year.png) | [![演示屏的使用说明](./run-demo-assets/calendar-guide.png)](./run-demo-assets/calendar-guide.png) |

[查看日期弹窗滑动到列表底部的截图](./run-demo-assets/calendar-popup-scroll.png)。

## 交互流程

**实线**：Demo 已实现，电脑端服务、CLI 和 Studio 本机模拟器均可联调。**虚线**：飞书和本机 CodeBuddy 的接入方案，尚未实现。

```mermaid
flowchart TB
    U["用户"]
    S["LuatOS 设备 / Studio 本机模拟器"]
    B["飞书机器人"]
    subgraph PC["家庭电脑"]
        L["飞书 WebSocket 监听程序（待接入）"]
        C["本机 CodeBuddy CLI（待接入）"]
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
    B -. 通过 WebSocket 推送消息事件 .-> L
    L -. 校验发送人并去重后提交消息 .-> C
    C -. 理解意图并调用受限日程命令 .-> CLI
    CLI -. 返回执行结果 .-> C
    C -. 返回处理结果 .-> L
    L -. 调用飞书 API 回帖 .-> B
    B -. 回复用户 .-> U
```

- **看日程**：设备切周或定时刷新时主动发起 GET，家庭电脑查库并返回 JSON。设备只负责展示，不持有数据库文件或写权限。
- **改日程（已实现）**：在家庭电脑直接使用日程 CLI 写库；屏幕下一次成功刷新时读到变化。
- **从飞书改日程（待接入）**：家庭电脑上的监听程序主动连接飞书 WebSocket。收到消息后，先校验发送人和会话权限，并按消息 ID 去重，再把消息交给同一台电脑上的 CodeBuddy CLI。CodeBuddy 解析意图，通过受限的日程命令调用本机 CLI；监听程序根据实际执行结果调用飞书 API 回帖。接入时只向 CodeBuddy 开放日程工具；工具端按白名单校验操作和参数，再用固定参数调用日程 CLI，不把聊天文本拼接成系统命令。监听程序需在电脑上常驻，不向公网开放数据库或写入口。

## 目录结构

```text
calendar-notes-demo/
├── main.lua、memo_feed.lua、memo_scene.lua、memo_ui.lua  # Studio 工程文件
├── sqlite-server/
│   ├── agenda_server.py  # HTTP 服务和本机管理 CLI
│   └── calendar.db      # 运行 init 后生成，只保存在本机
├── run-demo-assets/
└── tests/               # 模拟器联调及日程分组边界验证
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

标题最多 60 个 Unicode 字符，重复标签仍最多 40 个。版本 1 的 SQLite 库用 `python3 agenda_server.py migrate` 原地升级（自定义路径时沿用原 `--db`）；迁移在单个事务中保留记录、ID 和编号序列，不会重新播种。升级后请重启服务和使用新版 `memo_feed.lua` 的模拟器，再写入长标题。

电脑侧 CLI 支持增删改查，日常数据修改后不必重启服务或屏幕。例如将日期换成屏幕正在浏览的日期：

```sh
python3 agenda_server.py create --day 2026-12-04 --start 19:00 --title '联调日程'
python3 agenda_server.py list --from 2026-12-04 --to 2026-12-04
python3 agenda_server.py update 328 --day 2026-12-04 --start 19:30 --title '改到 19:30'
python3 agenda_server.py delete 328
```

示例 `328` 应替换成 `create` 返回的 ID。`update` 完整替换单次日程，不扩展重复系列；`repeat_label` 仅供显示。每个日程有日期、起止时间、标题、分类和稳定 ID。CLI 限制每天 32 条，通过参数绑定写入数据库。

## 局域网设备接入

1. **硬件**：设备先连家庭网并拿到 IPv4。核对实物和配套固件；[普通 Air8607](https://docs.openluat.com/air8607/product/)本身不带网络，[Air8607C1 的 W 系列底板](https://docs.openluat.com/air8607ws/air8607-ws-guide.html)通过 Air6205 / AirLink 联网。不能从 Studio 的型号标签推断实体屏已联网。
2. **电脑**：为电脑做 DHCP 地址保留。在 `sqlite-server/` 运行 `python3 agenda_server.py serve --bind <电脑局域网IP>`，启动前通过环境变量 `AGENDA_READ_TOKEN` 设置随机只读 token（至少 16 字节，推荐 32 字节随机值，使用十六进制等 URL 安全字符）。监听非 `127.0.0.1` 时服务会要求 token；防火墙只放行需要的来源，不开公网端口。这个标准库自带 HTTP 服务用于可信内网联调；真实日程建议由同机反向代理终止 HTTPS，后端仅绑定回环地址，设备应校验服务端证书。鉴权 token 不会加密 HTTP 传输。
3. **屏幕**：在私有项目中设置 `memo_feed.lua` 的 `BASE_URL` 和 `READ_TOKEN`。应用用 `socket.adapter()` 检查就绪，默认使用固件默认网卡，必要时按板型设置 `ADAPTER`。

### 刷新规则

- 左栏始终显示北京时间当天的日程；右栏定时刷新当前选中的周，不会自动跳回本周。
- 启动即读取。之后每轮完成后等 **3 秒**再次读取，失败也按这个间隔重试；请求串行执行，慢响应不会叠加请求。
- 点击「上周 / 下周 / 本周」不等定时器，优先请求新选中的周。若已有请求在进行，结束后立即取最新选中的周。
- 所选周包含今天时复用同一次响应；浏览其他周时，另外查一次今天。取数失败时保留已加载的内存缓存；未取到的日期不当作「无日程」。没有内置兜底数据。

只读契约为 `GET /api/v1/events?from=YYYY-MM-DD&to=YYYY-MM-DD`，请求跨度 1–7 天（含首尾）；返回含 `from`、`to` 及 `events` 数组的 UTF-8 JSON。无事项时为 `events: []`。写 HTTP 请求得到 `405`，写入只从电脑本机 CLI 进行。

## 验证

`tests/check_e2e.py --simulator <luatos-lua 绝对路径> --out <未存在的隔离目录>` 会拉起真实 Python 服务和本机原生模拟器，用固定日期复测。上方 5 张演示图来自测试输出中与 `run-demo-assets/` 同名的 PNG。联调使用本机回环地址，未验证用户家庭网络或实体屏。
