# LuatOS Studio 示例集

这里收录可以独立导入 [LuatOS Studio](https://ui.luatos.com/web/index.html) 的 Lua 示例。每个项目放在自己的目录里，项目入口为 `main.lua`。

## 项目索引

| 项目 | 演示内容 | 运行环境 |
| --- | --- | --- |
| [十字路口信号灯](#十字路口信号灯)（[`traffic-light-demo/`](./traffic-light-demo/)） | 四向灯态、车道倒计时、车辆排队与通行 | 支持 AirUI 的 LuatOS Studio 模拟器，1024 × 600 |
| [客厅日程屏](#客厅日程屏)（[`calendar-notes-demo/`](./calendar-notes-demo/)） | 电脑 SQLite 服务、按日明细、一周总览 | Studio AirUI 模拟器（1024 × 600）+ 电脑端 Python 3.9+ |

## 客厅日程屏

左栏固定显示当前时间与今天的日程，按「进行中、待开启、已完结」分组，可点标题展开或收起。右栏从周一到周日每天一行，支持切换周次和返回本周。日期行预览最多两项，点日期弹出按时间排列的完整清单。两侧列表独立上下滑动，不用翻页。**示例日程均为虚构，截图用固定的演示时间复现。**

- [启动电脑端服务并在 Studio 联调](./calendar-notes-demo/README.md)

| 一周日程和今日安排 | 点击日期，右侧弹出日程列表 |
| --- | --- |
| [![一周日程和当天的虚构安排](./calendar-notes-demo/run-demo-assets/calendar-week.png)](./calendar-notes-demo/run-demo-assets/calendar-week.png) | [![右侧日程弹窗与保持不变的今日清单](./calendar-notes-demo/run-demo-assets/calendar-popup.png)](./calendar-notes-demo/run-demo-assets/calendar-popup.png) |
| **跨年周** | **使用说明** |
| [![浏览跨年一周，左栏仍显示今天](./calendar-notes-demo/run-demo-assets/calendar-cross-year.png)](./calendar-notes-demo/run-demo-assets/calendar-cross-year.png) | [![演示屏的使用说明](./calendar-notes-demo/run-demo-assets/calendar-guide.png)](./calendar-notes-demo/run-demo-assets/calendar-guide.png) |

[查看日期弹窗滑动到列表底部的截图](./calendar-notes-demo/run-demo-assets/calendar-popup-scroll.png)。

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
