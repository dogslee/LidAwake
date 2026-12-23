import AppKit

struct CommandResult {
    let status: Int32
    let stdout: String
    let stderr: String

    var succeeded: Bool { status == 0 }
}

enum SleepControl {
    static let pmsetPath = "/usr/bin/pmset"
    static let osascriptPath = "/usr/bin/osascript"

    static func run(_ executable: String, _ arguments: [String]) -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
            process.waitUntilExit()
            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            return CommandResult(
                status: process.terminationStatus,
                stdout: String(data: outData, encoding: .utf8) ?? "",
                stderr: String(data: errData, encoding: .utf8) ?? ""
            )
        } catch {
            return CommandResult(status: -1, stdout: "", stderr: error.localizedDescription)
        }
    }

    static func isDisabled() -> Bool {
        let result = run(pmsetPath, ["-g"])
        guard result.succeeded else { return false }

        for line in result.stdout.split(separator: "\n") {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\r" })
            if parts.count >= 2, String(parts[0]) == "SleepDisabled" {
                return String(parts[1]) == "1"
            }
        }
        return false
    }

    enum SetResult {
        case success
        case cancelled
        case failure(String)
    }

    static func setDisabled(_ disabled: Bool) -> SetResult {
        let value = disabled ? "1" : "0"
        let script = "do shell script \"\(pmsetPath) -a disablesleep \(value)\" with administrator privileges"
        let result = run(osascriptPath, ["-e", script])

        if result.succeeded {
            return isDisabled() == disabled ? .success : .failure("命令已执行，但系统状态没有变化。")
        }

        let message = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        if message.contains("(-128)") || message.contains("User canceled") || message.contains("用户取消") {
            return .cancelled
        }
        return .failure(message.isEmpty ? "osascript 退出码 \(result.status)" : message)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var statusMenuItem: NSMenuItem!
    private var toggleMenuItem: NSMenuItem!
    private var refreshMenuItem: NSMenuItem!
    private var timer: Timer?
    private var isDisabled = false
    private var isBusy = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.imagePosition = .imageOnly
            button.toolTip = "合盖防休眠"
        }

        let menu = NSMenu()
        menu.delegate = self

        statusMenuItem = NSMenuItem(title: "合盖防休眠：读取中…", action: nil, keyEquivalent: "")
        statusMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)
        menu.addItem(.separator())

        toggleMenuItem = NSMenuItem(title: "开启合盖防休眠", action: #selector(toggleSleepDisabled), keyEquivalent: "")
        toggleMenuItem.target = self
        menu.addItem(toggleMenuItem)

        refreshMenuItem = NSMenuItem(title: "刷新状态", action: #selector(refreshState), keyEquivalent: "r")
        refreshMenuItem.target = self
        menu.addItem(refreshMenuItem)

        menu.addItem(.separator())
        let quitItem = NSMenuItem(title: "退出 LidAwake", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        refreshState()

        timer = Timer.scheduledTimer(
            timeInterval: 3.0,
            target: self,
            selector: #selector(refreshState),
            userInfo: nil,
            repeats: true
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
    }

    func menuWillOpen(_ menu: NSMenu) {
        refreshState()
    }

    @objc private func refreshState() {
        guard !isBusy else { return }
        isDisabled = SleepControl.isDisabled()

        statusMenuItem.title = isDisabled ? "合盖防休眠：已开启" : "合盖防休眠：已关闭"
        toggleMenuItem.title = isDisabled
            ? "关闭合盖防休眠（恢复合盖睡眠）"
            : "开启合盖防休眠（禁止合盖睡眠）"

        let symbolName = isDisabled ? "bolt.circle.fill" : "moon.circle"
        let description = isDisabled ? "合盖防休眠已开启" : "合盖防休眠已关闭"
        let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: description)?
            .withSymbolConfiguration(configuration)
        image?.isTemplate = true

        if let button = statusItem.button {
            button.image = image
            button.toolTip = description
        }
    }

    @objc private func toggleSleepDisabled() {
        guard !isBusy else { return }

        let target = !isDisabled
        isBusy = true
        refreshMenuItem.isEnabled = false
        toggleMenuItem.isEnabled = false
        toggleMenuItem.title = target ? "正在开启…" : "正在关闭…"

        DispatchQueue.global(qos: .userInitiated).async {
            let result = SleepControl.setDisabled(target)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.isBusy = false
                self.refreshMenuItem.isEnabled = true
                self.toggleMenuItem.isEnabled = true

                switch result {
                case .success, .cancelled:
                    self.refreshState()
                case .failure(let message):
                    self.refreshState()
                    self.showError(message)
                }
            }
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func showError(_ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "无法修改合盖休眠设置"
        alert.informativeText = message
        alert.addButton(withTitle: "好")
        alert.runModal()
    }
}

let arguments = CommandLine.arguments
if arguments.contains("--status") {
    print(SleepControl.isDisabled() ? "1" : "0")
    exit(0)
}

if arguments.contains("--help") || arguments.contains("-h") {
    print("""
    LidAwake — 菜单栏合盖防休眠开关

    用法:
      LidAwake.app            启动菜单栏应用
      LidAwake --status       打印 SleepDisabled 状态（1 开启，0 关闭）
      LidAwake --help         显示帮助
    """)
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
