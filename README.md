# LidAwake

一个 macOS 菜单栏小工具：一键开启/关闭“合盖防休眠”（`pmset -a disablesleep`），让 MacBook 合盖后仍能继续提供远程服务。

> ⚠️ 这是对系统电源策略的全局修改。开启后电池供电时也不会休眠，请仅在插电、通风良好的环境下使用，不要合盖放进包里。

## 功能

- 菜单栏显示当前状态：
  - `moon.circle`：合盖防休眠已关闭
  - `bolt.circle.fill`：合盖防休眠已开启
- 一键切换 `sudo pmset -a disablesleep 1/0`
- 通过系统管理员授权对话框执行命令，不需要手动配置 sudoers
- 每 3 秒以及每次打开菜单时刷新状态，兼容在终端里手动修改 `pmset`
- 支持 `--status` 和 `--help` 命令行参数，便于脚本检查

## 系统要求

- macOS 13 及以上
- 需要 Xcode Command Line Tools（提供 `swiftc`）

## 构建

```bash
git clone https://github.com/dogslee/LidAwake.git
cd LidAwake
./scripts/build.sh
open build/LidAwake.app
```

## 安装到 /Applications

```bash
./scripts/install.sh
```

也可以指定安装目录：

```bash
./scripts/install.sh ~/Applications
```

安装后启动：

```bash
open /Applications/LidAwake.app
```

## 使用

1. 点击菜单栏的月亮/闪电图标。
2. 选择“开启合盖防休眠（禁止合盖睡眠）”。
3. 在弹出的系统授权对话框中输入管理员密码或使用 Touch ID。
4. 状态变为“已开启”后，合盖也不会进入休眠。

再次点击“关闭合盖防休眠（恢复合盖睡眠）”即可恢复原来的行为。

### 命令行

```bash
# 查看当前状态：1 = 已开启，0 = 已关闭
/Applications/LidAwake.app/Contents/MacOS/LidAwake --status

# 查看帮助
/Applications/LidAwake.app/Contents/MacOS/LidAwake --help
```

## 工作原理

应用通过 `/usr/bin/osascript` 执行：

```applescript
do shell script "/usr/bin/pmset -a disablesleep 1" with administrator privileges
```

关闭时把 `1` 换成 `0`。状态通过解析 `/usr/bin/pmset -g` 输出中的 `SleepDisabled` 行获得。

## 恢复手动控制

如果应用未运行，可以在终端里执行：

```bash
# 开启合盖防休眠
sudo pmset -a disablesleep 1

# 恢复合盖休眠
sudo pmset -a disablesleep 0

# 确认状态
pmset -g | grep SleepDisabled
```

## 注意事项

- `disablesleep` 是全局设置，会影响电池供电场景；长时间合盖运行可能导致机身发热和耗电。
- macOS 重启后，如果 `SleepDisabled` 恢复为 `0`，重新打开一次即可。
- 如果远程服务本身只监听 `127.0.0.1`，即使电脑不休眠，局域网/外网也无法访问；需要让服务监听 `0.0.0.0` 或使用端口转发。

## License

MIT
