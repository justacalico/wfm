import AVFoundation
import Darwin
import Flutter
import UIKit

@_silgen_name("wfm_filmcraft_start")
private func wfmFilmcraftStart() -> Int32

@_silgen_name("wfm_filmcraft_stop")
private func wfmFilmcraftStop() -> Int32

@_silgen_name("wfm_filmcraft_is_open")
private func wfmFilmcraftIsOpen() -> Int32

final class DeviceBridge: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "wfm/device",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(DeviceBridge(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "isPad":
      result(UIDevice.current.userInterfaceIdiom == .pad)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

final class FilmcraftEmbeddedBridge: NSObject, FlutterPlugin {
  private var hostWindow: UIWindow?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "wfm/filmcraft",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(FilmcraftEmbeddedBridge(), channel: channel)
    DeviceBridge.register(with: registrar)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "start":
      guard
        let message = call.arguments as? [String: Any],
        let env = message["env"] as? [String: String],
        let args = message["args"] as? [String]
      else {
        result(false)
        return
      }
      result(start(env: env, args: args))
    case "stop":
      result(wfmFilmcraftStop() != 0)
    case "isOpen":
      let open = wfmFilmcraftIsOpen() != 0
      if !open {
        restoreHostWindow()
      }
      result(open)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static let miniPads: Set<String> = [
    "iPad2,5", "iPad2,6", "iPad2,7",
    "iPad4,4", "iPad4,5", "iPad4,6", "iPad4,7", "iPad4,8", "iPad4,9",
    "iPad5,1", "iPad5,2",
    "iPad11,1", "iPad11,2",
    "iPad14,1", "iPad14,2",
    "iPad16,1", "iPad16,2",
  ]

  private func machineIdentifier() -> String {
    var systemInfo = utsname()
    uname(&systemInfo)
    return withUnsafeBytes(of: &systemInfo.machine) { bytes in
      String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
    }
  }

  private func hostFormFactor() -> String {
    switch UIDevice.current.userInterfaceIdiom {
    case .phone:
      return "phone"
    case .pad:
      return Self.miniPads.contains(machineIdentifier()) ? "small-tablet" : "tablet"
    default:
      return "phone"
    }
  }

  private func start(env: [String: String], args: [String]) -> Bool {
    var env = env
    env["WFM_HOST_FORM_FACTOR"] = hostFormFactor()
    let launch: [String: Any] = ["env": env, "args": args]
    guard JSONSerialization.isValidJSONObject(launch),
      let data = try? JSONSerialization.data(withJSONObject: launch, options: [])
    else {
      return false
    }
    let temporaryDirectory = NSTemporaryDirectory()
    let separator = temporaryDirectory.hasSuffix("/") ? "" : "/"
    let path = temporaryDirectory + separator + "wfm-filmcraft-launch.json"
    do {
      try data.write(to: URL(fileURLWithPath: path), options: .atomic)
    } catch {
      return false
    }
    let windowScenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let currentHost = windowScenes.flatMap { $0.windows }.first { $0.isKeyWindow }
    guard wfmFilmcraftStart() == 0 else {
      return false
    }
    configureAudioSession()
    hostWindow = currentHost
    return true
  }

  private func configureAudioSession() {
    let session = AVAudioSession.sharedInstance()
    #if compiler(>=6.2)
    let bluetooth: AVAudioSession.CategoryOptions = .allowBluetoothHFP
    #else
    let bluetooth: AVAudioSession.CategoryOptions = .allowBluetooth
    #endif
    try? session.setCategory(
      .playAndRecord,
      mode: .default,
      options: [bluetooth, .allowBluetoothA2DP, .allowAirPlay, .defaultToSpeaker, .mixWithOthers]
    )
    try? session.setActive(true)
  }

  private func restoreHostWindow() {
    try? AVAudioSession.sharedInstance().setActive(
      false,
      options: .notifyOthersOnDeactivation
    )
    hostWindow?.makeKeyAndVisible()
    hostWindow = nil
  }
}
