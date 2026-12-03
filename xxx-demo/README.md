# 客厅日程屏

左边固定显示北京时间与**今天**的日程；右边是按周一到周日排列的月历。点日期，在右栏弹出该日的完整日程列表（含时间、标题和重复规则），关闭后回到原浏览月份。切月和打开弹窗都不改变左栏。右上角可切月、回到今天与打开使用说明。家庭、学习、生活用不同颜色标记，一格超过两条会显示 `+N`。

## Studio 模拟器预览

将 `main.lua`、`memo_scene.lua`、`memo_ui.lua` 打包进 ZIP 根目录，导入 LuatOS Studio（Air8607，1024×600，AirUI）。不要把 Python、SQLite 或截图放进 Studio ZIP。

默认直接进入日历，展示内置的虚构日程，例如图书馆还书、游泳练习、整理绿植。示例根据模拟器系统时间计算显示日期，不读取飞书日历，也不包含真实个人、组织或日程数据。首页没有联网模式切换或快进按钮。演示截图在 [`run-demo-assets/`](run-demo-assets/)。

## 使用本机桥接与飞书 Agent

在家中电脑上准备 Python 3.9+（仅用标准库），克隆本目录并启动服务。下面的数据库路径是示例，必须是绝对路径；Agent 与服务使用同一数据库。

```sh
export MEMO_DB="$HOME/living-room-memo.sqlite3"
python3 -B bridge.py today
python3 -B bridge.py serve
```

在本地副本中设置 `main.lua` 的 `URL` 为 `http://127.0.0.1:8765/v2/calendar`，启动模拟器。默认 `URL=''` 时始终只用虚构数据；配置地址后则只显示桥接清单，不混用样例。屏幕约每 3 秒拉取当前所看月份，也会预取相邻月份。短暂断连时保留已获取的内容，没有缓存在屏幕上的月份会留空，不会用虚构数据替代。

用另一个终端（同样设置 `MEMO_DB`）验证 Agent 的写入入口；将参数日期换成本机 `today` 查询结果对应的日期：

```sh
python3 -B bridge.py event-add --day 2026-12-01 --time 18:40 --text='游泳练习' --category learn --repeat weekly --interval 2 --weekdays 2,4 --until 2027-03-31
python3 -B bridge.py event-list --month 2026-12
python3 -B test_calendar.py
```

参阅 [Agent 接入与重复规则](AGENT.md)。重复类型包括每天、工作日、自定义周几、每月某日、每月第几个星期几、每年；支持自定义间隔与截止日，本版不做单次例外或农历。旧 `/v1/screen` 定时及到家提醒接口仍保留；新月历可提前浏览旧待办，到家时间未确认时标为「到家后」。

跨设备使用时，桥接只在可信的私有局域网监听；用 `--host <电脑局域网IP>` 并设置 24–128 位随机 `MEMO_SCREEN_KEY`，在设备的本地 Lua 副本设置 `URL` 与 `KEY`。HTTP 示例不适合不受信任的网络；不要做公网转发，也不要把改有密钥的文件传到 Studio 或 Git。未经授权的 Agent 不应接入个人数据库。

本版验证了 Studio 源码校验、电脑原生模拟器与本机桥接，没有实际操作飞书个人日历，也没有在 Air8607C11 真机验证。实际部署需完成飞书 Agent 私聊授权，以及适配硬件屏幕、触摸、网络和系统时间。
