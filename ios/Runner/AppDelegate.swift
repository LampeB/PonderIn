import AVFoundation
import Flutter
import Speech
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var systemSpeech: SystemSpeechCapture?
  private var deviceSpeech: DeviceSpeech?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let registrar = registrar(forPlugin: "PonderInNativeBridge") {
      systemSpeech = SystemSpeechCapture(messenger: registrar.messenger())
      deviceSpeech = DeviceSpeech(messenger: registrar.messenger())
      SttDiagnosticStorage.register(messenger: registrar.messenger())
      FlutterMethodChannel(
        name: "ponderin/device_time_zone",
        binaryMessenger: registrar.messenger()
      ).setMethodCallHandler { call, result in
        if call.method == "get" {
          result(TimeZone.autoupdatingCurrent.identifier)
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

private enum SttDiagnosticStorage {
  private static let directories = ["stt_corpus", "stt_logs"]

  static func register(messenger: FlutterBinaryMessenger) {
    // Reapply the exclusion to diagnostic directories from earlier builds
    // even when this launch does not enable diagnostics.
    for name in directories {
      do {
        _ = try prepare(name, create: false)
      } catch {
        NSLog("Could not exclude the existing STT diagnostic directory from backup")
      }
    }
    FlutterMethodChannel(
      name: "ponderin/stt_diagnostics_storage", binaryMessenger: messenger
    ).setMethodCallHandler { call, result in
      guard call.method == "prepare" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let name = call.arguments as? String, directories.contains(name) else {
        result(FlutterError(code: "stt_directory", message: "Unknown STT directory", details: nil))
        return
      }
      do {
        result(try prepare(name, create: true)?.path)
      } catch {
        result(FlutterError(
          code: "stt_backup_exclusion",
          message: "Could not confirm STT backup exclusion",
          details: nil))
      }
    }
  }

  private static func prepare(_ name: String, create: Bool) throws -> URL? {
    let manager = FileManager.default
    let documents = try manager.url(
      for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: create)
    var directory = documents.appendingPathComponent(name, isDirectory: true)
    if !manager.fileExists(atPath: directory.path) {
      guard create else { return nil }
      try manager.createDirectory(at: directory, withIntermediateDirectories: false)
    }
    let kind = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
    guard kind.isDirectory == true, kind.isSymbolicLink == false else {
      throw CocoaError(.fileReadUnknown)
    }
    var attributes = URLResourceValues()
    attributes.isExcludedFromBackup = true
    try directory.setResourceValues(attributes)
    // Read the flag independently of the URL used to set it.
    let checked = try URL(fileURLWithPath: directory.path, isDirectory: true)
      .resourceValues(forKeys: [.isExcludedFromBackupKey])
    guard checked.isExcludedFromBackup == true else {
      throw CocoaError(.fileWriteUnknown)
    }
    return directory
  }
}

private class SystemSpeechCapture {
  private class Session {
    let id: Int
    let recognizer: SFSpeechRecognizer
    let engine = AVAudioEngine()
    let request = SFSpeechAudioBufferRecognitionRequest()
    let previousCategory: AVAudioSession.Category
    let previousMode: AVAudioSession.Mode
    let previousOptions: AVAudioSession.CategoryOptions
    var task: SFSpeechRecognitionTask?
    var hasTap = false
    var changedAudioSession = false
    var releasing = false

    init(_ id: Int, recognizer: SFSpeechRecognizer, audio: AVAudioSession) {
      self.id = id
      self.recognizer = recognizer
      previousCategory = audio.category
      previousMode = audio.mode
      previousOptions = audio.categoryOptions
    }
  }

  private let channel: FlutterMethodChannel
  private var active: Session?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "ponderin/system_speech", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterMethodNotImplemented)
        return
      }
      self.handle(call, result: result)
    }
  }

  private func handle(_ call: FlutterMethodCall, result: FlutterResult) {
    if call.method == "supportsOnDeviceRecognition" {
      let args = call.arguments as? [String: Any]
      guard let locale = args?["locale"] as? String else {
        result(false)
        return
      }
      result(availableRecognizer(locale: locale, onDevice: true) != nil)
      return
    }
    guard let args = call.arguments as? [String: Any], let id = args["session"] as? Int else {
      result(FlutterError(code: "system_speech", message: "Missing session ID", details: nil))
      return
    }
    do {
      switch call.method {
      case "listen":
        guard let locale = args["locale"] as? String else {
          result(false)
          return
        }
        result(try start(id, locale: locale, onDevice: args["onDevice"] as? Bool ?? false))
      case "stop":
        guard let session = active, session.id == id else {
          result(false)
          return
        }
        try stop(session)
        result(true)
        channel.invokeMethod("released", arguments: ["session": id])
      default:
        result(FlutterMethodNotImplemented)
      }
    } catch {
      result(FlutterError(code: "system_speech", message: error.localizedDescription, details: nil))
    }
  }

  private func availableRecognizer(locale: String, onDevice: Bool) -> SFSpeechRecognizer? {
    guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: locale)),
      recognizer.isAvailable,
      !onDevice || recognizer.supportsOnDeviceRecognition
    else { return nil }
    return recognizer
  }

  private func start(_ id: Int, locale: String, onDevice: Bool) throws -> Bool {
    guard active == nil,
      let recognizer = availableRecognizer(locale: locale, onDevice: onDevice)
    else { return false }

    let audio = AVAudioSession.sharedInstance()
    let session = Session(id, recognizer: recognizer, audio: audio)
    active = session
    try audio.setCategory(.record, mode: .measurement)
    session.changedAudioSession = true
    try audio.setActive(true)
    session.request.requiresOnDeviceRecognition = onDevice
    session.request.shouldReportPartialResults = true
    let input = session.engine.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.channelCount > 0, format.sampleRate > 0 else {
      throw NSError(domain: "PonderInSystemSpeechCapture", code: 1)
    }
    input.installTap(onBus: 0, bufferSize: 1024, format: format) {
      [request = session.request] buffer, _ in
      request.append(buffer)
    }
    session.hasTap = true
    session.engine.prepare()
    try session.engine.start()
    session.task = recognizer.recognitionTask(with: session.request) {
      [weak self, weak session] result, error in
      DispatchQueue.main.async {
        guard let self = self, let session = session,
          self.active === session, !session.releasing
        else { return }
        if let error = error as NSError?, result?.isFinal != true {
          self.channel.invokeMethod("error", arguments: [
            "session": id, "message": "error_recognition",
            "iosErrorCode": error.code,
          ])
          return
        }
        if let result = result {
          let alternatives = result.transcriptions.map { transcription -> [String: Any] in
            let segments = transcription.segments
            let confidence = segments.isEmpty
              ? -1.0
              : Double(segments.reduce(0) { $0 + $1.confidence }) / Double(segments.count)
            return ["words": transcription.formattedString, "confidence": confidence]
          }
          self.channel.invokeMethod("result", arguments: [
            "session": id, "alternates": alternatives, "isFinal": result.isFinal,
          ])
          if result.isFinal {
            self.channel.invokeMethod("status", arguments: ["session": id, "status": "done"])
          }
        }
      }
    }
    return true
  }

  private func stop(_ session: Session) throws {
    session.releasing = true
    session.engine.stop()
    if session.hasTap {
      session.engine.inputNode.removeTap(onBus: 0)
      session.hasTap = false
    }
    if let task = session.task {
      session.request.endAudio()
      task.cancel()
      session.task = nil
    }
    if session.changedAudioSession {
      let audio = AVAudioSession.sharedInstance()
      try audio.setActive(false, options: .notifyOthersOnDeactivation)
      try audio.setCategory(
        session.previousCategory, mode: session.previousMode, options: session.previousOptions)
    }
    active = nil
  }
}
