# 客厅备忘录屏

用手机和自己的飞书 Agent 聊天，家中电脑保存清单，客厅小屏从家庭局域网取得显示内容。前一晚记下次日 08:00 要带的东西；下班前记录家务或学习任务，到家后在飞书说「我到家了」，即可触发当天的到家清单。此方案不采集位置。

## 1. 只用 Studio 模拟器

将 `main.lua`、`memo_scene.lua`、`memo_ui.lua` 打包进 ZIP 根目录，导入 LuatOS Studio（Air8607，1024×600，有 AirUI 的模拟器）。不要把 Python、SQLite 文件和截图打包到 Studio。

启动后是离线情景演示：初始 **07:57**，只见两类提醒数量；点击「快进到 08:00」看出门清单，点「模拟到家」看晚间清单。右上角「使用说明」打开第二个页面；清单每页三条，可翻页。

## 2. 同一台电脑联调真实数据

需 Python 3.9+（只用标准库）和 LuatOS Studio 助手。在本目录执行，测试时填写 `today` 返回的日期，时间建议设为当前北京时间之后 1–2 分钟。

```sh
# 路径只是示例；给 Agent 和 bridge.py 使用同一个绝对路径。
export MEMO_DB="$HOME/living-room-memo.sqlite3"
python3 -B bridge.py today
python3 -B bridge.py serve
```

在另一个终端（同样设置 `MEMO_DB`），使用返回的日期替换 `YYYY-MM-DD`：

```sh
python3 -B bridge.py add --kind time --day YYYY-MM-DD --time 08:00 --text='带上钥匙和工牌'
python3 -B bridge.py add --kind arrival --day YYYY-MM-DD --text='陪孩子读书二十分钟'
python3 -B bridge.py list
python3 -B bridge.py arrived
# 下面的编号改为 list 返回的实际 ID。
python3 -B bridge.py done 1
```

模拟器点「连接家庭电脑」，每 2 秒轮询 `http://127.0.0.1:8765/v1/screen`，也可以点「立即刷新」。家庭电脑按 UTC+8 判断日期与时刻，正文只在当天到点或确认到家后进入接口，完成的事项立即退出待办。断网时标明离线，**继续显示最后一次同步的画面**；当天到家的确认不跨日。数据保存在 SQLite，电脑重启后可从原库恢复。

## 3. 接入自己的飞书 Agent 和客厅设备

- **飞书 → 家中电脑**：将 [Agent 接入约定](AGENT.md) 配给家中电脑上运行的 Agent，限制为授权用户私聊。Agent 调用本机命令写库，无需给互联网开端口。本项目不启动飞书监听器，也不包含租户权限配置或凭据。用命令行可以验证同一写入接口。
- **家中电脑 → 小屏**：电脑和客厅设备需要局域网可达。桥接默认只监听 `127.0.0.1`；跨设备时才在已信任的私有网段用 `--host <电脑局域网IP>`，并通过 `MEMO_SCREEN_KEY` 设置 24–128 位随机读密钥；在本地设备配置替换 `main.lua` 的 `URL`、`KEY`，可将 `START_LIVE` 改为 `true`。别把改有密钥的源码提交到云项目或 Git，也不要做端口转发；示例使用 HTTP，不适合不受信任的网络。可以在主机防火墙限制屏幕所在网段。电脑需在线、桥接服务需常驻，才能接收新事项与刷新。
- **实体屏**：Studio 项目保留 **Air8607**。如果实际用的是 **Air8607C11**，需要使用匹配的固件、完成屏幕与触摸初始化和联网配置（参考其底板的网络能力），不可直接刷当前模拟器工程。真机和真实飞书聊天没有在本次交付环境里验证。

## 文件与演示

| 文件 | 作用 |
| --- | --- |
| `main.lua` | 启动 AirUI、切换示例/桥接、轮询与离线恢复 |
| `memo_ui.lua` | 客厅清单页、说明页与翻页 |
| `memo_scene.lua` | 离线情景数据、联网数据校验 |
| `bridge.py` | Agent 本机 CLI、SQLite 数据与只读屏幕接口 |
| `run-demo-assets/` | 模拟器从本机桥接获取内容后的实测截图，以及说明页 |
