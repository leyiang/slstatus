# slstatus / vol 调试交接

## 当前状态

用户在 Ubuntu + dwm + slstatus 环境中使用 `/home/yiang/.local/bin/vol` 调节音量。目标是：

```text
vol 修改音量
  -> pkill -USR1 -x slstatus
  -> slstatus 立即重新读取状态
  -> dwm 状态栏立即显示新音量
```

当前仓库的 `slstatus.c` 曾有一个实验性修改：增加 `SIGUSR1` 的 pending-refresh 处理。这个修改在 VM 中解决了音量刷新竞态，但用户随后反馈“alert working not properly”。截至本交接文档写入时，工作区里的 `slstatus.c` 已经恢复为不含 `refresh_pending` 的版本；后续 agent 必须先定位告警回归，再决定是否以更安全的方式重新实现。

当前尚未提交 commit。

## 宿主机限制

用户明确要求：不要在宿主机运行 slstatus、dwm 或 vol，使用 QEMU/libvirt VM 验证。

允许在宿主机上做以下事情：

- 只读查看源码、脚本和配置；
- 启动/查询 VM；
- 通过 SSH/SCP 把源码和测试夹具放入 VM；
- 读取 VM 返回的编译结果、日志和 X11 状态。

不要在宿主机直接执行：

- `/home/yiang/.local/bin/vol`；
- `slstatus`；
- `dwm`；
- 本机的 `pkill -USR1 -x slstatus`。

本次调试使用了 VM-only 的临时脚本和模拟音频命令；这些不应被安装到宿主机。

## QEMU/libvirt 使用方法

VM 信息来自 `/home/yiang/source/dwm/AGENTS.md`：

- domain：`ubuntu24.04`
- 默认 IP：`192.168.122.48`
- 用户：`test`
- 密码：`test`

先查询 VM：

```sh
virsh dominfo ubuntu24.04
virsh domifaddr ubuntu24.04
virsh domiflist ubuntu24.04
```

如果 VM 是 `shut off`，启动：

```sh
virsh start ubuntu24.04
```

等 DHCP/SSH 就绪后，使用 dwm 仓库已有脚本查看图形会话：

```sh
cd /home/yiang/source/dwm
./tests/vm-debug.sh status
```

该脚本默认使用 `192.168.122.48`。如果地址变化，可以覆盖环境变量：

```sh
VM_IP=192.168.122.50 VM_USER=test VM_PASS=test ./tests/vm-debug.sh status
```

脚本中的 `make qemu`、`deploy` 主要用于部署 dwm 的 qemu 配置版本；slstatus 没有现成的 VM 部署脚本，需要手动 SCP 源码后在 VM 内编译。

VM 图形会话由 `/usr/local/bin/start_dwm` 启动，内容是：

```sh
#!/bin/bash
exec dwm >> /tmp/dwm.log 2>&1
```

用户本地 dwm 自动启动脚本 `/home/yiang/.dwm/autostart.sh` 是：

```sh
nitrogen --restore &
slstatus &
```

所以正常启动的 slstatus 进程通信名应为精确的 `slstatus`，`pkill -x slstatus` 的匹配方式本身是合理的。

## 已检查的关键代码

`/home/yiang/.local/bin/vol` 中的刷新函数：

```python
def refresh_slstatus():
    subprocess.run(
        ["/usr/bin/pkill", "-USR1", "-x", "slstatus"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )
```

它在音量变化路径中被调用，例如：

- `volume_mute_toggle()`；
- `volume_up()`；
- `volume_down()`；
- `set_default_volume()`；
- `set_volume()`。

注意边界情况：`volume_up()` 在已经达到 100% 时会提前返回，因此该路径不会执行 `refresh_slstatus()`；这通常不是问题，因为音量没有发生变化。

原始 `slstatus.c` 的行为：

```c
static void
terminate(const int signo)
{
	if (signo != SIGUSR1)
		done = 1;
}
```

`SIGUSR1` 不会让 slstatus 退出，但也不会留下任何“需要再次刷新”的标记。主循环执行所有 `args` 后写入 X11 root window，然后按 `interval` 等待。

`config.h` 的相关状态组件顺序是：

```c
{ run_command, "%s", "vol --status" },
{ run_command, "%s", "/home/yiang/source/slstatus/scripts/alerts.sh" },
{ cpu_perc_if_above, ... },
{ ram_used_only_if_above, ... },
{ run_command, "%2s", "getBatteryInfo" },
```

也就是说，slstatus 的一次强制刷新会重新执行告警脚本；这点对后续回归分析很重要。

## 原始问题的真实复现

第一次在 VM 中只测试空闲时发送信号，结果是 `pkill` 正常工作。之后制造了更准确的竞态：让 `vol --status` 在 slstatus 计算过程中阻塞 500 ms，然后在阻塞期间执行真实 `vol` 代码中的音量设置和 `pkill`。

旧代码的现象：

```text
slstatus 开始执行 status 组件
status 组件进入 500 ms 阻塞
真实 vol 修改音量并执行 pkill -USR1 -x slstatus
当前这一轮完成后仍可能写入旧音量
0.55 秒左右读取 X11 root WM_NAME：仍是旧的 50%
下一次 interval 周期后才变成 55%
```

这证明 `pkill` 不是完全失效，而是存在信号到达状态计算期间时刷新请求丢失的竞态。

在 VM 中看到过的核心日志形态：

```text
status_block_start
status_block_end
status_end
```

音量修改发生在 `status_block_start` 和 `status_block_end` 之间。

## 当前实验性修复

之前实验性版本的 `slstatus.c` diff 只有以下逻辑；当前工作区不再包含这段 diff：

```c
static volatile sig_atomic_t refresh_pending;
```

信号处理器：

```c
if (signo != SIGUSR1)
	done = 1;
else
	refresh_pending = 1;
```

状态计算完成后：

```c
if (!done) {
	if (refresh_pending) {
		refresh_pending = 0;
		continue;
	}

	/* calculate remaining interval and nanosleep */
	refresh_pending = 0;
}
```

目的：如果 `SIGUSR1` 在状态组件执行期间到达，当前计算结束后跳过剩余的 interval，立即再执行一整轮。

## VM 验证结果

VM 原本没有 `make`、`slstatus`、`vol` 或 `pactl`。在 VM 内安装过：

```text
build-essential
libx11-dev
```

当前源码曾复制到：

```text
/home/test/slstatus-src
```

并在 VM 内成功执行：

```sh
make -C /home/test/slstatus-src
```

真实 `/home/yiang/.local/bin/vol` 被复制为 VM 中的 `/home/test/bin/vol-real`。因为 VM 没有宿主机的完整音频环境，测试夹具提供了：

- 最小的 `mylib` Python 包；
- VM-only 的模拟 `pactl`，用文件保存 50%/55% 状态；
- VM-only 的 `rmpc`；
- wrapper 记录 `action_start`、`status_start`、`status_end` 时间。

重要：音频硬件部分是模拟的，但 `vol-real` 中的 Python 逻辑、`refresh_slstatus()`、真实 `/usr/bin/pkill`、真实 slstatus 和 VM 的真实 X11 root window 都参与了测试。

修复后的竞态测试连续运行 3 次，均显示：

```text
0.1 秒：仍是旧值，因为人工阻塞尚未结束
约 0.75 秒：已经显示新值
没有等待下一个 1 秒 tick
PASS: pending refresh completed before the next 1-second tick
```

空闲场景下，真实 vol 触发后到 X11 root window 发现新值的轮询测量约为 136 ms。这个数字包含了测试脚本调用 `xprop` 的开销，不能当作真实桌面精确延迟。

## 告警回归：当前未解决

用户在宿主机安装当前 pending-refresh 版本后反馈：

> alert working not properly

目前没有足够信息知道具体是：

- 告警过早触发；
- 告警持续时间/计数不正确；
- 告警文字显示异常；
- 告警日志增长异常；
- 音量刷新时告警消失；
- 还是其他现象。

但从代码可以确认一个高概率原因：告警脚本把“调用次数”当作“秒数/连续采样次数”。

`scripts/alerts/temp.sh`：

```sh
TEMP_COUNT_CACHE="/tmp/slstatus_temp_count.cache"
_sustained_alert() {
	_count=$((_count + 1))
	printf '%s' "$_count" > "$_cache"
	[ "$_count" -ge "$_req" ] && emit_alert ...
}
```

上面省略了实际告警文本；关键点是每次调用都会把计数加一，而注释把 required count 当作 sustained seconds。

`scripts/alerts/cpu.sh` 也存在类似性质：

- `CPU_CORE_CACHE` 保存上一次 `/proc/stat` 快照；
- `CPU_PROC_CACHE` 按调用次数累计高 CPU 次数；
- `check_cpu_proc_alert 90 3` 实际上是连续三次调用，而不是严格三秒。

pending-refresh 会让一次音量按键在原本的 1 秒周期之外额外执行完整 `alerts.sh`。快速连续按音量键时，告警缓存会被额外推进，CPU 采样时间间隔也会变得极短。因此当前修复很可能解决了音量竞态，却破坏了告警脚本对“每秒调用一次”的隐含假设。

这只是高概率解释，不是已经被用户现象证实的最终根因。后续 agent 必须在 VM 中加日志/夹具验证它。

## 下一步建议

### 1. 先获取告警回归的具体症状

如果可以和用户继续交互，优先询问一个具体事实：哪个告警不正常、预期是什么、实际是什么，以及是否伴随音量键快速连续触发。

如果不能等待用户，先用 VM 构造以下可测场景：

```text
高 CPU/高温条件保持固定
只执行周期刷新
只发送 SIGUSR1
快速连续发送 SIGUSR1
比较 /tmp/slstatus_*cache 和 alerts 输出
```

### 2. 做对照测试

至少比较三个版本：

1. 原始 slstatus：没有 pending refresh；
2. 当前 pending-refresh 版本；
3. 候选修复版本。

告警测试必须记录：

- `alerts.sh` 每次调用的单调时间戳；
- 每个 cache 文件修改前后的值；
- `alerts.sh` 输出；
- `vol` 的 `pkill` 时间；
- slstatus 写 X11 root window 的时间。

日志只能放在 VM 的 `/tmp`，调试日志使用唯一前缀，例如 `[DEBUG-alert-refresh]`，最终清理。

### 3. 可能的设计方向

不要直接假设“完整重跑所有组件”永远安全。可考虑：

- 让告警缓存使用真实时间戳，而不是调用次数；
- 让告警脚本在同一秒内只采样/累计一次；
- 为状态组件增加更新频率或“可由 SIGUSR1 刷新”的分类；
- 缓存慢速/有副作用的告警组件，只在正常周期刷新；
- 让音量变化只刷新音量组件，同时复用其他组件的最近结果。

其中最后两项涉及 slstatus 状态组件架构，改动较大；应先用测试证明最小必要方案。`minimal-change` 原则仍适用：不要为了理论上的所有状态类型引入大型框架。

## 清理和注意事项

调试期间创建过的临时脚本已经从宿主机 `/tmp` 清理，也删除了 VM 中的 wrapper、模拟 `pactl`、模拟 `mylib` 和测试日志。VM 中曾保留 `/home/test/slstatus-src` 编译副本，方便继续接手；确认不再需要后再删除。

当前仓库工作区有用户改动，不能覆盖或重置：

```text
M .gitignore
M config.h
M scripts/alerts.sh
?? .codex
?? DESIGN.md
?? scripts/ai_credit_template.sh
?? scripts/alerts/
```

`slstatus.c` 当前没有 pending-refresh 修改；不要使用 `git reset --hard` 或覆盖其他文件。完成告警回归修复后，再单独检查 `git diff --check`、在 VM 编译并运行回归测试。
