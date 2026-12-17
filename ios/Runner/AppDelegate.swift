import AVFoundation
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
    let audioChannel = FlutterMethodChannel(
      name: "app.podpine.podpine/audio",
      binaryMessenger: registrar.messenger()
    )
    audioChannel.setMethodCallHandler { call, result in
      guard call.method == "scanLevels" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard
        let arguments = call.arguments as? [String: Any],
        let path = arguments["path"] as? String
      else {
        result(FlutterError(code: "bad_arguments", message: "path", details: nil))
        return
      }
      // Decoding an hour of audio takes a few seconds; keep it off the main
      // thread and at a priority that yields to playback.
      DispatchQueue.global(qos: .utility).async {
        do {
          let levels = try AudioLevelScanner.scan(path: path)
          DispatchQueue.main.async {
            result(FlutterStandardTypedData(bytes: levels))
          }
        } catch {
          DispatchQueue.main.async {
            result(
              FlutterError(
                code: "scan_failed",
                message: error.localizedDescription,
                details: nil
              )
            )
          }
        }
      }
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

/// Reads a local audio file's loudness for silence skipping: one byte per
/// 10 ms, the level in dBFS plus 100, clamped to 0...100.
enum AudioLevelScanner {
  struct ScanError: LocalizedError {
    let errorDescription: String?
  }

  /// AVFoundation resamples to this rate and mixes down to mono, which is
  /// plenty to tell speech from a pause and keeps the work small.
  static let sampleRate = 8_000
  static let samplesPerFrame = sampleRate / 100

  static func scan(path: String) throws -> Data {
    let asset = AVURLAsset(url: URL(fileURLWithPath: path))
    guard let track = asset.tracks(withMediaType: .audio).first else {
      throw ScanError(errorDescription: "No audio track")
    }
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(
      track: track,
      outputSettings: [
        AVFormatIDKey: kAudioFormatLinearPCM,
        AVSampleRateKey: sampleRate,
        AVNumberOfChannelsKey: 1,
        AVLinearPCMBitDepthKey: 16,
        AVLinearPCMIsFloatKey: false,
        AVLinearPCMIsBigEndianKey: false,
        AVLinearPCMIsNonInterleaved: false,
      ]
    )
    output.alwaysCopiesSampleData = false
    guard reader.canAdd(output) else {
      throw ScanError(errorDescription: "Unreadable audio track")
    }
    reader.add(output)
    guard reader.startReading() else {
      throw reader.error ?? ScanError(errorDescription: "Could not read audio")
    }

    var levels = Data()
    var sumOfSquares = 0.0
    var count = 0
    var samples = [Int16]()
    while let buffer = output.copyNextSampleBuffer() {
      guard let block = CMSampleBufferGetDataBuffer(buffer) else { continue }
      let length = CMBlockBufferGetDataLength(block)
      let sampleCount = length / MemoryLayout<Int16>.size
      if samples.count < sampleCount {
        samples = [Int16](repeating: 0, count: sampleCount)
      }
      let status = samples.withUnsafeMutableBytes { raw in
        CMBlockBufferCopyDataBytes(
          block,
          atOffset: 0,
          dataLength: sampleCount * MemoryLayout<Int16>.size,
          destination: raw.baseAddress!
        )
      }
      guard status == kCMBlockBufferNoErr else { continue }
      for index in 0..<sampleCount {
        let value = Double(samples[index]) / 32_768
        sumOfSquares += value * value
        count += 1
        if count == samplesPerFrame {
          levels.append(level(sumOfSquares / Double(count)))
          sumOfSquares = 0
          count = 0
        }
      }
    }
    if reader.status == .failed {
      throw reader.error ?? ScanError(errorDescription: "Could not read audio")
    }
    if count > 0 { levels.append(level(sumOfSquares / Double(count))) }
    return levels
  }

  static func level(_ meanSquare: Double) -> UInt8 {
    guard meanSquare > 0 else { return 0 }
    let decibels = 10 * log10(meanSquare)
    return UInt8(max(0, min(100, (decibels + 100).rounded())))
  }
}
