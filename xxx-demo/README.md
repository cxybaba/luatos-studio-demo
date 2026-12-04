# 客厅日程屏

这是独立运行的 **LuatOS Lua + SQLite 演示**。屏幕只查询本地 SQLite；库中仅有虚构日程，不连接飞书或 Workspace，也没有后台服务。

- 左侧显示北京时间和今日日程：优先展开有事项的「进行中」，否则展开有事项的「待开启」。空组保持收起，非空组可点标题切换并上下滑动。
- 右侧周一到周日每天一行，最多预览两项；点日期可上下滑动查看完整清单。切周或打开弹窗不影响左侧。
- 有结束时间的事项在开始时刻（含）至结束时刻（不含）显示为进行中；只有开始时间则到点后显示为已完结。

## 运行演示

把 `main.lua`、`memo_scene.lua`、`memo_ui.lua`、`memo_store.lua` 放在 ZIP 根目录，导入 LuatOS Studio（Air8607 模拟项目，1024×600）。需要运行时提供 AirUI 和原生 `sqlite3`。首次启动会在可写文件系统上创建 `/calendar_demo.db`（电脑模拟器映射到项目目录），以当前北京时间为基准，写入前 35 天到后 125 天内的虚构事项。再次打开不会覆盖修改或补回已删事项。超出已播种日期时没有示例日程；不会在前端临时造数据。

`agenda_events` 表一行是一次日程：`id`、`day`（`YYYY-MM-DD`）、`start_at`、可空 `end_at`（`HH:MM`）、`title`、`category`（`home/learn/life`）、`repeat_label`，以及可选英文字段。`repeat_label` 只供显示，样例的重复日期在播种时已展开。表有日期/时间约束、按日期和开始时间排序的索引及稳定 ID。`memo_store.lua` 提供 `list(first,last)`（含首尾）、`create(event)`（返回 ID）、`update(id,event)`（完整替换）和 `delete(id)`；后二者在未命中时返回 `false`，失败返回 `nil,err`。UI 只调用 `list`。演示库限定单实例使用，不建议外部程序与嵌入式 VFS 同时打开同一文件改写；要手动核对或修改模拟器数据库，先关闭模拟器。

## 同局域网如何接入（接口预留，未部署）

**家庭电脑写 SQLite、屏幕走 HTTP(S) 只读。** 将电脑设为 DHCP 保留地址，运行部署在家庭电脑上的数据服务；Workspace 未来在授权后调用电脑侧的 CRUD，不用把数据库文件或写权限暴露给屏幕。端口只在可信家庭网对屏幕开放，不做公网转发。真实数据优先 TLS；受限于固件时，HTTP 只用于隔离可信网络及风险可接受的数据。

- **板级联网**：先按实物型号和匹配固件完成联网。[Air8607 裸板](https://docs.openluat.com/air8607/product/)本身无网络；[Air8607C1 开发指南](https://docs.openluat.com/air8607c1/Air8607C1%E5%BC%80%E5%8F%91%E6%8C%87%E5%8D%97.html)说明 W 型底板使用 Air6205，S 型跳过联网。不能从 Studio 的项目标签推出真机能连 Wi-Fi。
- **LuatOS 取数**：在 `sys.taskInit` 中等待 `IP_READY` 并用 `socket.adapter(idx)` 检查具体网卡；然后用 `http.request('GET', url, headers, nil, {adapter=idx,timeout=5000}).wait()`。轮询即可，超时保留最后一次成功结果并退避。见官方 [HTTP API](https://docs.openluat.com/osapi/core/http/) 和 [socket API](https://docs.openluat.com/osapi/core/socket/)。
- **读取契约**：建议 `GET /api/v1/events?from=YYYY-MM-DD&to=YYYY-MM-DD`（含首尾，限制区间长度）。返回 UTF-8 JSON，顶层 `events` 数组，元素沿用上面的字段，按日期、开始时间、ID 排序；无结果返回空数组。屏幕分别读所选周和不在周内的今天。返回 `200` 才更新画面。
- **写入契约**：如未来需要供外部工具调用，电脑侧用 `POST /api/v1/events`（创建，`201` 锁定返回 ID）、`PUT /api/v1/events/{id}`（完整替换，`200`）、`DELETE /api/v1/events/{id}`（`204`）。参数无效返回 `400`，未命中返回 `404`；写入凭据与屏幕只读权限分开，优先限制在本机。此版只实现本地数据模块，没有开放 HTTP 路由、安装 Skill 或接入飞书。

从轮询改成 MQTT 可更快感知变更，但需要维护 Broker、订阅与重连；对一块屏、低频日程变化，先用 HTTP 轮询足够。电脑模拟器的 SQLite 与显示已经验证；真实固件的 `sqlite3` 可用性、存储和底板联网仍需真机试验。局域网 API 是待接入契约，不属于本版演示运行前提。
