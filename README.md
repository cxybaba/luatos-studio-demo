# LuatOS Studio 示例集

这里收录可以独立导入 [LuatOS Studio](https://ui.luatos.com/web/index.html) 的 Lua 示例。每个项目放在自己的目录里，项目入口为 `main.lua`。

## 项目索引

| 项目 | 演示内容 | 运行环境 |
| --- | --- | --- |
| [十字路口信号灯](#十字路口信号灯)（[`traffic-light-demo/`](./traffic-light-demo/)） | 四向灯态、车道倒计时、车辆排队与通行 | 支持 AirUI 的 LuatOS Studio 模拟器，1024 × 600 |
| [客厅备忘录屏](#客厅备忘录屏)（[`xxx-demo/`](./xxx-demo/)） | 出门清单定时显示、到家清单、家庭电脑桥接 | AirUI 模拟器 1024 × 600；联网联调需 Python |

## 客厅备忘录屏

手机通过飞书 Agent 管理备忘录，家中电脑将事项保存到本地 SQLite，客厅屏通过只读接口同步。比如次日 **08:00** 显示钥匙、工牌、水杯和作业本；在飞书说「我到家了」后显示家务与亲子学习清单。不采集定位。

- [在 Studio 运行与连接家庭电脑](./xxx-demo/README.md)：不接网络服务也能试用两个内置情景。连接模式可用本机命令验证真实写入与屏幕刷新。
- [给飞书 Agent 的接入约定](./xxx-demo/AGENT.md)：本机命令支持新增、修改、查询、完成、删除、确认到家。真实飞书部署需另配授权 Agent；这版验证了模拟器和本机桥接，尚未验证真机。

| 07:59 · 等待展示 | 08:00 · 出门清单 |
| --- | --- |
| [![定时提醒未到点，屏幕不显示正文](./xxx-demo/run-demo-assets/waiting-before-0800.png)](./xxx-demo/run-demo-assets/waiting-before-0800.png) | [![八点自动出现两条出门提醒](./xxx-demo/run-demo-assets/scheduled-at-0800.png)](./xxx-demo/run-demo-assets/scheduled-at-0800.png) |
| **18:25 · 确认到家** | **第二页 · 使用说明** |
| [![到家提醒显示晾衣服和读书](./xxx-demo/run-demo-assets/arrival-evening.png)](./xxx-demo/run-demo-assets/arrival-evening.png) | [![屏幕上的飞书管理流程](./xxx-demo/run-demo-assets/usage-guide.png)](./xxx-demo/run-demo-assets/usage-guide.png) |

## 十字路口信号灯

用俯视图同时展示东、南、西、北四个入口。每个入口都有左转、直行和右转三条车道，共 **12 条进场车道**。图中紫车左转、蓝车直行、橙车右转；右侧面板显示各车道的灯色与倒计时。红色数字表示距离下次变绿的时间，黄色和绿色数字表示当前灯色的剩余时间。

车辆从道路边缘持续进入；入口排满时，新车在画面外等待。绿灯允许车辆越过停止线，同一车道上的车辆保持间距。黄灯和全红期间，已进入路口的车辆继续驶离，其他车辆停在停止线前。右上角统计已驶出画面的车辆数。

### 运行演示

[查看运行录屏（约 65 秒，MP4）](./traffic-light-demo/run-demo-assets/traffic-light-demo.mp4)。录屏保留模拟器画面，已去除网页边栏、账号信息、日志和音轨。

**00:22 · 南北左转**：紫色车辆沿左转轨迹通过路口，直行和右转车辆在停止线前等待。

![南北左转绿灯，紫色车辆沿转弯轨迹通过路口](./traffic-light-demo/run-demo-assets/north-south-left-turn.png)

| 00:32 · 全红清空 | 00:39 · 东西直行和右转 |
| --- | --- |
| [![全红阶段四个入口均在等候](./traffic-light-demo/run-demo-assets/all-red-clearance.png)](./traffic-light-demo/run-demo-assets/all-red-clearance.png) | [![东西直行和右转放行，南北车辆排队](./traffic-light-demo/run-demo-assets/east-west-through-and-right.png)](./traffic-light-demo/run-demo-assets/east-west-through-and-right.png) |

### 灯序

| 顺序 | 放行车道 | 绿灯 | 黄灯 | 全红 |
| --- | --- | ---: | ---: | ---: |
| 1 | 南北直行、右转 | 11 秒 | 3 秒 | 3 秒 |
| 2 | 南北左转 | 7 秒 | 3 秒 | 3 秒 |
| 3 | 东西直行、右转 | 11 秒 | 3 秒 | 3 秒 |
| 4 | 东西左转 | 7 秒 | 3 秒 | 3 秒 |

完整循环为 **60 秒**，模拟启动和重置时先显示全红。这是用于观察车流的简化模型，不用于控制实际交通设备。

### 在模拟器里运行

1. 克隆或下载本仓库。把 `traffic-light-demo/` 里的三个 Lua 文件打成一个 ZIP，确保 `main.lua` 位于压缩包根目录。安装了 `zip` 的终端可在仓库根目录执行：

   ```sh
   (cd traffic-light-demo && zip ../traffic-light-demo.zip main.lua traffic_cycle.lua traffic_ui.lua)
   ```

2. 在 [LuatOS Studio](https://ui.luatos.com/web/index.html) 登录，安装并启动 Studio 助手。用左侧的 **导入项目** 上传准备好的 ZIP，再打开项目进行模拟预览。
3. 用 **暂停／继续** 查看当前灯态，点 **下一相位** 跳到下一相位并停住，或点 **重置** 恢复初始车流和灯序。

### 从哪读源码

| 文件 | 职责 |
| --- | --- |
| [`main.lua`](./traffic-light-demo/main.lua) | 初始化 AirUI、启动每 100 毫秒更新一次的定时器，并绑定操作按钮。 |
| [`traffic_cycle.lua`](./traffic-light-demo/traffic_cycle.lua) | 定义灯序、行车轨迹、跟车间距和补车规则，并提供倒计时与轨迹校验。改灯时可从这里入手。 |
| [`traffic_ui.lua`](./traffic-light-demo/traffic_ui.lua) | 绘制路口、车辆和灯态面板。源码布局与交通规则分开，可以单独修改配色与界面。 |
