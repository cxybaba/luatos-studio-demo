# 客厅日程屏

电脑运行 **Python 3.9+ HTTP 服务 + SQLite**，LuatOS 只读取 HTTP JSON 并显示。左侧始终显示北京时间及今天，右侧按周浏览和点日期查看明细。Lua 不包含 SQL，不建库，也不生成样例。

## 本机联调

在 `xxx-demo/` 中运行（只用 Python 标准库）：

```sh
python3 agenda_server.py --db calendar.db init --demo
python3 agenda_server.py --db calendar.db serve
```

`init --demo` 只给新库写入虚构日程（首次运行的北京时间前 35 天至后 125 天）。重复初始化不会重新播种；要起一个无样例的新库，使用另一个文件名和 `init`。服务默认只监听 `127.0.0.1:8765`，没有网络写接口。数据库文件不要放进 Studio 工程或提交到 Git。

把 `main.lua`、`memo_feed.lua`、`memo_scene.lua`、`memo_ui.lua` 导入 Studio，并通过 **Studio 助手的本机模拟器**运行（Air8607、1024×600）。默认 URL 是 `http://127.0.0.1:8765`，对应运行模拟器的电脑。仅浏览云端源码不会启动电脑上的 Python 服务。

电脑侧 CLI 支持增删改查，操作后不必重启服务或屏幕。例如将日期换成屏幕正在浏览的日期：

```sh
python3 agenda_server.py --db calendar.db create --day 2026-12-04 --start 19:00 --title '联调日程'
python3 agenda_server.py --db calendar.db list --from 2026-12-04 --to 2026-12-04
python3 agenda_server.py --db calendar.db update 328 --day 2026-12-04 --start 19:30 --title '改到 19:30'
python3 agenda_server.py --db calendar.db delete 328
```

示例 `328` 应替换成 `create` 返回的 ID。`update` 完整替换单次日程，不扩展重复系列；`repeat_label` 仅供显示。每个日程有日期、起止时间、标题、分类和稳定 ID。CLI 限制每天 32 条，通过参数绑定写入数据库。后续 Workspace 可在明确权限下调用电脑侧 CLI，本项目没有改动飞书或 Workspace。

## 局域网设备接入

1. **硬件**：设备先连家庭网并拿到 IPv4。核对实物和配套固件；[普通 Air8607](https://docs.openluat.com/air8607/product/)本身不带网络，[Air8607C1 的 W 系列底板](https://docs.openluat.com/air8607ws/air8607-ws-guide.html)通过 Air6205 / AirLink 联网。不能从 Studio 的型号标签推断实体屏已联网。
2. **电脑**：为电脑做 DHCP 地址保留。运行 `agenda_server.py --db calendar.db serve --bind <电脑局域网IP>`，启动前通过环境变量 `AGENDA_READ_TOKEN` 设置随机只读 token（至少 16 字节，推荐 32 字节随机值，使用十六进制等 URL 安全字符）。监听非 `127.0.0.1` 时服务会要求 token；防火墙只放行需要的来源，不开公网端口。这个标准库自带 HTTP 服务用于可信内网联调；真实日程建议由同机反向代理终止 HTTPS，后端仅绑定回环地址，设备应校验服务端证书。鉴权 token 不会加密 HTTP 传输。
3. **屏幕**：在私有项目中设置 `memo_feed.lua` 的 `BASE_URL` 和 `READ_TOKEN`。应用用 `socket.adapter()` 检查就绪，默认使用固件默认网卡，必要时按板型设置 `ADAPTER`。切周立即请求；每 15 秒刷新，失败每 3 秒重试。失败时保留已加载的日程（仅内存、不跨重启），未取到的日期不会当成「无日程」。没有内置兜底数据。

只读契约为 `GET /api/v1/events?from=YYYY-MM-DD&to=YYYY-MM-DD`，请求跨度 1–7 天（含首尾）；返回含 `from`、`to` 及 `events` 数组的 UTF-8 JSON。无事项时为 `events: []`。写 HTTP 请求得到 `405`，写入只从电脑本机 CLI 进行。

## 验证

`tests/check_e2e.py --simulator <luatos-lua 绝对路径> --out <未存在的隔离目录>` 会拉起真实 Python 服务和本机原生模拟器，用固定日期复测。联调使用本机回环地址，未验证用户家庭网络或实体屏。
