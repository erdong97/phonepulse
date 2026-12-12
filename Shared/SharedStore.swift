import Darwin
import Foundation

/// App 与小组件之间通过 App Group 共享数据。
/// 免费账号侧载时 App Group 不可用：两边各自读写自己的存储，App 本身不受影响，只是小组件读不到 App 里填写的设置。
enum SharedStore {
    /// 优先用签名里实际带上的 App Group（全能签等工具会注入自己的 group 标识，
    /// 与写死的不一致时共享容器不可用）；读不到时回退到 project.yml 里声明的那个。
    static let appGroupID: String = signedAppGroup() ?? "group.io.github.adrian-0925.phonepulse"

    /// SecTask 系列 API 不在 iOS 公开 SDK 头文件里，动态查找符号调用。
    private static func signedAppGroup() -> String? {
        guard let handle = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_NOW),
              let createSym = dlsym(handle, "SecTaskCreateFromSelf"),
              let copySym = dlsym(handle, "SecTaskCopyValueForEntitlement") else {
            return nil
        }
        typealias CreateFn = @convention(c) (UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer?
        typealias CopyFn = @convention(c) (
            UnsafeMutableRawPointer, CFString, UnsafeMutablePointer<UnsafeMutableRawPointer?>?
        ) -> UnsafeMutableRawPointer?
        let create = unsafeBitCast(createSym, to: CreateFn.self)
        let copy = unsafeBitCast(copySym, to: CopyFn.self)
        guard let task = create(nil),
              let valuePtr = copy(task, "com.apple.security.application-groups" as CFString, nil) else {
            return nil
        }
        let value = Unmanaged<CFTypeRef>.fromOpaque(valuePtr).takeRetainedValue()
        return (value as? [String])?.first
    }

    enum Key {
        static let snapshot = "latestSnapshot"
        static let batteryCapacityOverride = "batteryCapacityOverride"
        static let batteryHealthPercent = "batteryHealthPercent"
        static let batteryCycleCount = "batteryCycleCount"
        static let liveActivityFocus = "liveActivityFocus"
        /// 灵动岛是否开着（App 写，控制中心按钮读；只有 App Group 可用时两边才读得到同一份）
        static let liveActivityRunning = "liveActivityRunning"
    }

    static let defaults: UserDefaults = UserDefaults(suiteName: appGroupID) ?? .standard

    /// App Group 是否真的可用。免费账号侧载时通常不可用：UserDefaults(suiteName:) 仍会返回对象，但两边各存各的
    static let isAppGroupAvailable: Bool =
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) != nil

    static func save(_ snapshot: MetricsSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: Key.snapshot)
    }

    static func load() -> MetricsSnapshot? {
        guard let data = defaults.data(forKey: Key.snapshot) else { return nil }
        return try? JSONDecoder().decode(MetricsSnapshot.self, from: data)
    }
}
