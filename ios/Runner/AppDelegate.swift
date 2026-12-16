import Flutter
import UIKit
import workmanager_apple

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    WorkmanagerPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    WorkmanagerPlugin.registerLaunchHandlers()
    WorkmanagerPlugin.registerPeriodicTask(
      withIdentifier: "app.podpine.podpine.backgroundRefresh",
      // Matches Android's 6-hour period; iOS treats it as a floor.
      earliestBeginInSeconds: NSNumber(value: 6 * 60 * 60)
    )
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(
      forPlugin: "PodpineStorage"
    ) else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "app.podpine.podpine/storage",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      if call.method == "isCharging" {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let state = UIDevice.current.batteryState
        // Left on, monitoring keeps posting battery notifications.
        UIDevice.current.isBatteryMonitoringEnabled = false
        result(state == .charging || state == .full)
        return
      }
      if call.method == "excludeFromBackup" {
        guard
          let arguments = call.arguments as? [String: Any],
          let path = arguments["path"] as? String
        else {
          result(FlutterError(code: "bad_arguments", message: "path", details: nil))
          return
        }
        var url = URL(fileURLWithPath: path, isDirectory: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        do {
          try url.setResourceValues(values)
          result(nil)
        } catch {
          result(
            FlutterError(
              code: "backup_exclusion_failed",
              message: error.localizedDescription,
              details: nil
            )
          )
        }
        return
      }
      guard call.method == "availableBytes" else {
        result(FlutterMethodNotImplemented)
        return
      }
      do {
        let attributes = try FileManager.default.attributesOfFileSystem(
          forPath: NSHomeDirectory()
        )
        let freeBytes = attributes[.systemFreeSize] as? NSNumber
        result(freeBytes?.int64Value)
      } catch {
        result(
          FlutterError(
            code: "storage_unavailable",
            message: error.localizedDescription,
            details: nil
          )
        )
      }
    }
  }
}
