import Foundation

/// Tracks how many fingers rest on the trackpad through the private MultitouchSupport framework
/// (there is no public API for touches outside of our own windows).
/// The framework is loaded at runtime because the SDK ships no stubs for it.
final class TouchMonitor {
    static let shared = TouchMonitor()

    private typealias ContactCallback = @convention(c) (
        UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32
    ) -> Int32
    private typealias CreateListFn = @convention(c) () -> Unmanaged<CFMutableArray>?
    private typealias RegisterFn = @convention(c) (UnsafeMutableRawPointer?, ContactCallback) -> Void
    private typealias StartFn = @convention(c) (UnsafeMutableRawPointer?, Int32) -> Void
    private typealias StopFn = @convention(c) (UnsafeMutableRawPointer?) -> Void

    private var createList: CreateListFn?
    private var register: RegisterFn?
    private var unregister: RegisterFn?
    private var start: StartFn?
    private var stop: StopFn?

    private var devices: [UnsafeMutableRawPointer] = []
    private var deviceList: CFMutableArray?

    private let lock = NSLock()
    private var counts: [UnsafeMutableRawPointer: Int] = [:]

    // Layout of the framework's per-finger struct (96 bytes).
    private static let fingerStride = 96
    private static let stateOffset = 20
    private static let stateMakeTouch: Int32 = 4
    private static let stateTouching: Int32 = 5

    private static let callback: ContactCallback = { device, data, count, _, _ in
        TouchMonitor.shared.handle(device: device, data: data, count: Int(count))
        return 0
    }

    private init() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let handle = dlopen(path, RTLD_NOW) else {
            NSLog("Touch4Cursor: cannot load MultitouchSupport")
            return
        }
        func sym<T>(_ name: String, _: T.Type) -> T? {
            guard let ptr = dlsym(handle, name) else { return nil }
            return unsafeBitCast(ptr, to: T.self)
        }
        createList = sym("MTDeviceCreateList", CreateListFn.self)
        register = sym("MTRegisterContactFrameCallback", RegisterFn.self)
        unregister = sym("MTUnregisterContactFrameCallback", RegisterFn.self)
        start = sym("MTDeviceStart", StartFn.self)
        stop = sym("MTDeviceStop", StopFn.self)
    }

    /// Fingers on the most occupied trackpad right now. Safe to call from any thread.
    var fingerCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return counts.values.max() ?? 0
    }

    /// (Re)attaches to all trackpads: also needed after sleep and when a trackpad is reconnected.
    func restart() {
        stopMonitoring()
        guard let createList, let register, let start,
              let list = createList()?.takeRetainedValue() else { return }
        deviceList = list
        for i in 0..<CFArrayGetCount(list) {
            guard let raw = CFArrayGetValueAtIndex(list, i) else { continue }
            let device = UnsafeMutableRawPointer(mutating: raw)
            register(device, TouchMonitor.callback)
            start(device, 0)
            devices.append(device)
        }
    }

    func stopMonitoring() {
        for device in devices {
            unregister?(device, TouchMonitor.callback)
            stop?(device)
        }
        devices.removeAll()
        deviceList = nil
        lock.lock()
        counts.removeAll()
        lock.unlock()
    }

    // Runs on the framework's thread.
    private func handle(device: UnsafeMutableRawPointer?, data: UnsafeMutableRawPointer?, count: Int) {
        guard let device else { return }
        var touching = 0
        if let data {
            for i in 0..<count {
                let state = data.load(fromByteOffset: i * Self.fingerStride + Self.stateOffset, as: Int32.self)
                if state == Self.stateMakeTouch || state == Self.stateTouching { touching += 1 }
            }
        }
        lock.lock()
        counts[device] = touching
        lock.unlock()
    }
}
