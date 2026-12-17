import Cocoa
import FlutterMacOS
import IOKit.hid
import UniformTypeIdentifiers

final class K743MacOsHidBridge: NSObject, FlutterStreamHandler {
  static let methodChannelName = "io.github.wizofoz244.k743studio/hid"
  static let eventChannelName = "io.github.wizofoz244.k743studio/hid_events"

  private static var associatedKey: UInt8 = 0
  private static let inputReportBufferCapacity = 520
  private static let maxReportLength = 4096
  private static let maxImageFileBytes = 25 * 1024 * 1024

  private var methodChannel: FlutterMethodChannel?
  private var eventChannel: FlutterEventChannel?
  private var eventSink: FlutterEventSink?

  private var manager: IOHIDManager?
  private var activeDevice: IOHIDDevice?
  private var activeProductId: Int = 0
  private let inputReportBuffer: UnsafeMutablePointer<UInt8>

  override init() {
    let ptr = UnsafeMutablePointer<UInt8>.allocate(capacity: Self.inputReportBufferCapacity)
    ptr.initialize(repeating: 0, count: Self.inputReportBufferCapacity)
    self.inputReportBuffer = ptr
    super.init()
  }

  deinit {
    disconnectDevice()
    inputReportBuffer.deinitialize(count: Self.inputReportBufferCapacity)
    inputReportBuffer.deallocate()
  }

  static func register(with controller: FlutterViewController) {
    let bridge = K743MacOsHidBridge()
    let mChannel = FlutterMethodChannel(
      name: methodChannelName,
      binaryMessenger: controller.engine.binaryMessenger
    )
    let eChannel = FlutterEventChannel(
      name: eventChannelName,
      binaryMessenger: controller.engine.binaryMessenger
    )
    bridge.methodChannel = mChannel
    bridge.eventChannel = eChannel
    eChannel.setStreamHandler(bridge)
    mChannel.setMethodCallHandler { [weak bridge] call, result in
      guard let bridge = bridge else {
        result(FlutterError(code: "DISPOSED", message: "HID bridge released.", details: nil))
        return
      }
      bridge.handle(call: call, result: result)
    }
    // Retain bridge for the lifetime of the window controller.
    objc_setAssociatedObject(
      controller,
      &Self.associatedKey,
      bridge,
      .OBJC_ASSOCIATION_RETAIN_NONATOMIC
    )
  }

  func onListen(
    withArguments arguments: Any?,
    eventSink events: @escaping FlutterEventSink
  ) -> FlutterError? {
    self.eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    self.eventSink = nil
    return nil
  }

  private func handle(call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "connect":
      connectDevice(result: result)
    case "disconnect":
      disconnectDevice()
      result(nil)
    case "sendFeatureReport":
      guard let args = call.arguments as? [String: Any],
            let reportId = args["reportId"] as? Int,
            let data = args["report"] as? FlutterStandardTypedData else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing reportId/report", details: nil))
        return
      }
      sendReport(type: kIOHIDReportTypeFeature, reportId: reportId, fullReport: data.data, minLen: 520, result: result)
    case "receiveFeatureReport":
      guard let args = call.arguments as? [String: Any],
            let reportId = args["reportId"] as? Int else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing reportId", details: nil))
        return
      }
      let length = (args["length"] as? Int) ?? 520
      receiveFeatureReport(reportId: reportId, length: length, result: result)
    case "sendOutputReport":
      guard let args = call.arguments as? [String: Any],
            let reportId = args["reportId"] as? Int,
            let data = args["report"] as? FlutterStandardTypedData else {
        result(FlutterError(code: "INVALID_ARGS", message: "Missing reportId/report", details: nil))
        return
      }
      sendReport(type: kIOHIDReportTypeOutput, reportId: reportId, fullReport: data.data, minLen: 20, result: result)
    case "pickImageFile":
      pickImageFile(result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func pickImageFile(result: @escaping FlutterResult) {
    DispatchQueue.main.async {
      let panel = NSOpenPanel()
      panel.canChooseFiles = true
      panel.canChooseDirectories = false
      panel.allowsMultipleSelection = false
      panel.canCreateDirectories = false
      panel.title = "Select Image or Animated GIF"
      panel.prompt = "Import"

      var contentTypes: [UTType] = [.png, .jpeg, .gif, .bmp]
      if let webp = UTType(filenameExtension: "webp") {
        contentTypes.append(webp)
      }
      panel.allowedContentTypes = contentTypes

      let completion: (NSApplication.ModalResponse) -> Void = { response in
        guard response == .OK, let url = panel.url else {
          result(nil)
          return
        }
        do {
          let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
          if values.isRegularFile == false {
            result(FlutterError(
              code: "INVALID_FILE",
              message: "Selected path is not a regular file.",
              details: nil
            ))
            return
          }
          if let fileSize = values.fileSize, fileSize > Self.maxImageFileBytes {
            result(FlutterError(
              code: "FILE_TOO_LARGE",
              message: "Image exceeds the 25 MB maximum size limit.",
              details: nil
            ))
            return
          }
          let data = try Data(contentsOf: url)
          if data.count > Self.maxImageFileBytes {
            result(FlutterError(
              code: "FILE_TOO_LARGE",
              message: "Image exceeds the 25 MB maximum size limit.",
              details: nil
            ))
            return
          }
          result([
            "name": url.lastPathComponent,
            "bytes": FlutterStandardTypedData(bytes: data),
          ])
        } catch {
          result(FlutterError(
            code: "FILE_READ_FAILED",
            message: "Failed to read selected image file: \(error.localizedDescription)",
            details: nil
          ))
        }
      }

      if let window = NSApp.keyWindow ?? NSApp.mainWindow {
        panel.beginSheetModal(for: window, completionHandler: completion)
      } else {
        panel.begin(completionHandler: completion)
      }
    }
  }

  private func connectDevice(result: @escaping FlutterResult) {
    disconnectDevice()

    let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
    let matching: [[String: Any]] = [
      [
        kIOHIDVendorIDKey as String: 0x258A,
        kIOHIDProductIDKey as String: 0x019D,
        kIOHIDPrimaryUsagePageKey as String: 0xFF02,
      ],
      [
        kIOHIDVendorIDKey as String: 0x258A,
        kIOHIDProductIDKey as String: 0x0150,
        kIOHIDPrimaryUsagePageKey as String: 0xFF02,
      ],
    ]
    IOHIDManagerSetDeviceMatchingMultiple(mgr, matching as CFArray)
    IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)

    let openStatus = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
    if openStatus != kIOReturnSuccess {
      IOHIDManagerUnscheduleFromRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
      result(FlutterError(
        code: "HID_OPEN_FAILED",
        message: "IOHIDManagerOpen failed (0x\(String(openStatus, radix: 16))). Check USB/Input Monitoring permissions.",
        details: nil
      ))
      return
    }

    guard let devSet = IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice>, !devSet.isEmpty else {
      IOHIDManagerUnscheduleFromRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
      IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
      result(FlutterError(
        code: "NO_DEVICE",
        message: "No Redragon K743 (VID 0x258A, PID 0x019D or 0x0150, UsagePage 0xFF02) found.",
        details: nil
      ))
      return
    }

    // Score devices: prefer Wired (0x019D) over 2.4GHz (0x0150), and Usage 0x0002 over 0x0001.
    var bestDevice: IOHIDDevice?
    var bestScore = -1
    var bestPid = 0x019D
    var bestName = "Redragon K743-RGB-PRO"

    for dev in devSet {
      let pid = (IOHIDDeviceGetProperty(dev, kIOHIDProductIDKey as CFString) as? NSNumber)?.intValue ?? 0
      let usage = (IOHIDDeviceGetProperty(dev, kIOHIDPrimaryUsageKey as CFString) as? NSNumber)?.intValue ?? 0
      var score = (pid == 0x019D) ? 20 : 10
      if usage == 0x0002 { score += 5 }
      if score > bestScore {
        bestScore = score
        bestDevice = dev
        bestPid = pid
        if let name = IOHIDDeviceGetProperty(dev, kIOHIDProductKey as CFString) as? String, !name.isEmpty {
          bestName = name
        }
      }
    }

    guard let chosen = bestDevice else {
      IOHIDManagerUnscheduleFromRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
      IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
      result(FlutterError(code: "NO_DEVICE", message: "No matching HID interface.", details: nil))
      return
    }

    let devOpen = IOHIDDeviceOpen(chosen, IOOptionBits(kIOHIDOptionsTypeNone))
    if devOpen != kIOReturnSuccess {
      IOHIDManagerUnscheduleFromRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
      IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
      result(FlutterError(
        code: "DEVICE_OPEN_FAILED",
        message: "IOHIDDeviceOpen failed (0x\(String(devOpen, radix: 16))). Close other keyboard apps and retry.",
        details: nil
      ))
      return
    }

    self.manager = mgr
    self.activeDevice = chosen
    self.activeProductId = bestPid

    let ctx = Unmanaged.passUnretained(self).toOpaque()
    IOHIDDeviceRegisterInputReportCallback(
      chosen,
      inputReportBuffer,
      Self.inputReportBufferCapacity,
      { context, _, _, _, reportId, report, reportLength in
        guard let context = context, reportLength > 0 else { return }
        let me = Unmanaged<K743MacOsHidBridge>.fromOpaque(context).takeUnretainedValue()
        let clampedLen = min(Int(reportLength), K743MacOsHidBridge.inputReportBufferCapacity)
        let full = Data(bytes: report, count: clampedLen)
        DispatchQueue.main.async {
          me.eventSink?([
            "type": "input",
            "reportId": Int(reportId),
            "report": FlutterStandardTypedData(bytes: full),
          ])
        }
      },
      ctx
    )

    IOHIDDeviceRegisterRemovalCallback(
      chosen,
      { context, _, _ in
        guard let context = context else { return }
        let me = Unmanaged<K743MacOsHidBridge>.fromOpaque(context).takeUnretainedValue()
        DispatchQueue.main.async {
          me.disconnectDevice()
          me.eventSink?(["type": "disconnected"])
        }
      },
      ctx
    )

    result([
      "productId": bestPid,
      "deviceName": bestName,
    ])
  }

  private func sendReport(
    type: IOHIDReportType,
    reportId: Int,
    fullReport: Data,
    minLen: Int,
    result: @escaping FlutterResult
  ) {
    guard let dev = activeDevice else {
      result(FlutterError(code: "NOT_CONNECTED", message: "HID device not connected.", details: nil))
      return
    }
    let totalLen = max(minLen, fullReport.count)
    guard totalLen >= 1 && totalLen <= Self.maxReportLength else {
      result(FlutterError(
        code: "INVALID_ARGS",
        message: "Invalid report length: \(totalLen)",
        details: nil
      ))
      return
    }
    var buf = [UInt8](repeating: 0, count: totalLen)
    fullReport.copyBytes(to: &buf, count: min(fullReport.count, totalLen))
    buf[0] = UInt8(reportId & 0xFF)

    let kr = buf.withUnsafeBytes { rawBuf -> IOReturn in
      guard let ptr = rawBuf.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
        return kIOReturnBadArgument
      }
      return IOHIDDeviceSetReport(dev, type, CFIndex(reportId), ptr, totalLen)
    }

    if kr != kIOReturnSuccess {
      result(FlutterError(
        code: "HID_WRITE_FAILED",
        message: "IOHIDDeviceSetReport failed (0x\(String(kr, radix: 16))).",
        details: nil
      ))
      return
    }
    result(nil)
  }

  private func receiveFeatureReport(reportId: Int, length: Int, result: @escaping FlutterResult) {
    guard let dev = activeDevice else {
      result(FlutterError(code: "NOT_CONNECTED", message: "HID device not connected.", details: nil))
      return
    }
    guard length >= 1 && length <= Self.maxReportLength else {
      result(FlutterError(
        code: "INVALID_ARGS",
        message: "Invalid feature report length: \(length)",
        details: nil
      ))
      return
    }
    var buf = [UInt8](repeating: 0, count: length)
    buf[0] = UInt8(reportId & 0xFF)
    var reportLen = CFIndex(length)

    let kr = buf.withUnsafeMutableBytes { rawBuf -> IOReturn in
      guard let ptr = rawBuf.baseAddress?.assumingMemoryBound(to: UInt8.self) else {
        return kIOReturnBadArgument
      }
      return IOHIDDeviceGetReport(dev, kIOHIDReportTypeFeature, CFIndex(reportId), ptr, &reportLen)
    }

    if kr != kIOReturnSuccess || reportLen < 0 {
      result(FlutterError(
        code: "HID_READ_FAILED",
        message: "IOHIDDeviceGetReport failed (0x\(String(kr, radix: 16))).",
        details: nil
      ))
      return
    }

    let outCount = min(Int(reportLen), buf.count)
    let full = Data(buf[0..<outCount])
    result(FlutterStandardTypedData(bytes: full))
  }

  private func disconnectDevice() {
    if let dev = activeDevice {
      IOHIDDeviceRegisterInputReportCallback(
        dev,
        inputReportBuffer,
        Self.inputReportBufferCapacity,
        nil,
        nil
      )
      IOHIDDeviceRegisterRemovalCallback(dev, nil, nil)
      IOHIDDeviceClose(dev, IOOptionBits(kIOHIDOptionsTypeNone))
      activeDevice = nil
    }
    if let mgr = manager {
      IOHIDManagerUnscheduleFromRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
      IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
      manager = nil
    }
    activeProductId = 0
  }
}
