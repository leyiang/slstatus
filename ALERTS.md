# 状态栏告警

本文记录当前 `config.h` 对应的告警行为。状态栏里的红色提示有两条实现路径：`scripts/alerts.sh` 负责温度、单核 CPU、进程 CPU 等检查；整体 CPU 和内存提示由 C 组件直接生成，不经过该脚本。

## 运行路径

`config.h` 将 `scripts/alerts.sh` 配置为一个 `run_command` 项。`slstatus` 每轮按 `args[]` 的顺序执行各项，目标更新间隔为 1000 毫秒。`run_command` 读取脚本的第一行输出；没有输出时，这一项不占用状态栏位置。

`alerts.sh` 依次调用下表中的检查。检查命中时，`emit_alert` 输出红底白字文本并退出脚本。因此每轮脚本最多输出一条告警，排在后面的检查本轮不会执行。只要条件持续满足，后续轮次会再次输出，并再次写日志；目前没有去重或冷却时间。

| 顺序 | 检查 | 当前条件 | 实现 |
| --- | --- | --- | --- |
| 1 | CPU 温度 | `coretemp` 核心温度平均值达到 55°C，连续 3 次检查；60°C 起显示“偏热”，75°C 起显示“过热” | `scripts/alerts/temp.sh` |
| 1 | NVMe 温度 | 最高 NVMe 温度达到 70°C，连续 3 次检查 | `scripts/alerts/temp.sh` |
| 2 | 单核 CPU | 任一核心在相邻两次 `/proc/stat` 采样间达到 90% | `scripts/alerts/cpu.sh` |
| 3 | 进程 CPU | `ps` 排出的最高 CPU 进程达到 90%，连续 3 次检查 | `scripts/alerts/cpu.sh` |
| 4 | 粉红噪声与音量 | `vol --status` 显示静音或 0%，且存在 `anoisesrc=color=pink` 进程 | `scripts/alerts/pink_volume.sh` |
| 5 | 在家运行开发服务 | `wlan0` 连接 `Future5G`，且前端 tmux 窗口、后端、Langfuse 或 Grafana 的本地 Compose 容器至少有一项仍在运行 | `scripts/alerts/home_dev.sh` |
| 6 | QEMU 虚拟机 | 存在 `qemu-system-*`、`qemu-kvm`、`qemu` 或 `kvm` 进程时，显示“有 QEMU 虚拟机运行中” | `scripts/alerts/qemu.sh` |

在家开启 Tailscale 的检查定义在 `scripts/alerts/tailscale.sh`，但 `alerts.sh` 中的调用目前被注释，因此不会触发。另有 `components/home_alert.c`，目前也没有在 `config.h` 的 `args[]` 中启用。

开发服务检查使用 `start_backend_dev.sh` 创建的 `yili-mobile-dev:frontend` tmux 窗口，以及运行中容器的 Compose 配置文件标签。Langfuse、Grafana 的附属容器也算作对应服务；只要有一项运行，就显示当前运行的服务名称。它排在温度、CPU 和粉红噪声告警之后，因此前面的检查触发时，本轮不会显示这条提醒。

QEMU 检查不受 Wi-Fi 或 libvirt 连接影响，按进程名检测系统虚拟机，不匹配 `qemu-img`、`qemu-nbd` 等辅助工具或命令行中包含 QEMU 的其他进程。所有匹配进程退出后，提醒在后续轮次消失；排在它前面的告警命中时，本轮优先显示前面的告警。

## 独立的 CPU 和内存提示

`config.h` 还配置了两个独立的状态栏项：

| 项目 | 当前阈值 | 显示内容 | 实现 |
| --- | --- | --- | --- |
| 整体 CPU | 使用率达到 40% | 红底的 `CPU: xx%` | `components/cpu.c` 中的 `cpu_perc_if_above` |
| 内存 | 使用率达到 80% | 红底的已用内存量 | `components/ram.c` 中的 `ram_used_only_if_above` |

这两项每轮独立判断，低于阈值时不显示。它们可以与 `alerts.sh` 的输出同时出现，也不会写入 alert 日志。Linux 上内存百分比按当前代码读取 `/proc/meminfo`：`MemFree` 和 `MemAvailable` 先后写入同一个变量，随后计算 `100 × (MemTotal − MemAvailable − Buffers − Cached) / MemTotal`。因此这里的 80% 应理解为**当前实现算出的值**，可能与其他系统监视工具的内存使用率不同。

## 计数、日志和限制

- 温度与进程 CPU 的“连续 3 秒”参数实际按**连续调用次数**计数，并非按真实经过时间计数。计数保存在 `/tmp/slstatus_temp_count.cache`、`/tmp/slstatus_temp_nvme_count.cache`、`/tmp/slstatus_cpu_proc.cache`；未达到条件时对应计数重置为 0。
- 单核 CPU 用 `/tmp/slstatus_cpu_cores.cache` 保存上次采样。首次检查只建立缓存，没有可比较的使用率。
- 进程 CPU 计数没有保存进程身份。连续三次最高进程可以是不同进程，只要每次都达到阈值就会触发。
- `check_temp_alert` 如果读不到 `coretemp`，会提前返回，本轮连 NVMe 温度也不会检查。
- `emit_alert` 将告警及当时可读取的 hwmon 温度追加到 `scripts/alerts/logs/YYYY-MM-DD.log`。脚本没有创建 `logs` 目录，使用前需要确保它存在。`emit_warn` 已定义，目前没有检查调用它。
- `slstatus` 的实际轮次间隔会受各项执行耗时影响；休眠被 `SIGUSR1` 中断时也可能提前开始下一轮。因此连续调用次数不保证对应相同秒数。

修改脚本的检查顺序或阈值请看 `scripts/alerts.sh`；修改整体 CPU、内存的阈值和显示格式请看 `config.h`。
