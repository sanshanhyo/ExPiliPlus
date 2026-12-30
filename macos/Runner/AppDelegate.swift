import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  @IBOutlet private weak var findMenuItem: NSMenuItem?
  private var gifExportChannel: FlutterMethodChannel?
  private var gifExportSession: GifExportSession?
  private var desktopShortcutChannel: FlutterMethodChannel?
  private var searchKeyEquivalent = "f"
  private var searchModifiers: NSEvent.ModifierFlags = .command
  private var recordingShortcut = false
  private var defaultRefresh = false

  func handleDesktopSearchShortcut(_ event: NSEvent) -> Bool {
    let modifiers: NSEvent.ModifierFlags = [.command, .control, .option, .shift]
    // AppKit can consume Command-R before Flutter receives the key event.
    if defaultRefresh, !recordingShortcut, event.type == .keyDown,
       event.modifierFlags.intersection(modifiers) == .command,
       event.charactersIgnoringModifiers?.lowercased() == "r",
       let channel = desktopShortcutChannel {
      if let input = NSApp.keyWindow?.firstResponder as? NSTextInputClient,
         input.hasMarkedText() { return false }
      if !event.isARepeat { channel.invokeMethod("refresh", arguments: nil) }
      return true
    }
    guard !recordingShortcut,
          !searchKeyEquivalent.isEmpty,
          event.type == .keyDown,
          event.modifierFlags.intersection(modifiers) == searchModifiers,
          event.charactersIgnoringModifiers?.lowercased() == searchKeyEquivalent,
          let findMenuItem else { return false }
    if event.isARepeat { return true }
    focusDesktopSearch(findMenuItem)
    return true
  }

  func registerDesktopShortcuts(with flutterViewController: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "io.github.sanshanhyo.expiliplus/desktop_shortcuts",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    desktopShortcutChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self, call.method == "setSearchBinding",
            let values = call.arguments as? [String: Any],
            let modifiers = values["modifiers"] as? Int,
            let recording = values["recording"] as? Bool else {
        result(FlutterMethodNotImplemented)
        return
      }
      self.searchKeyEquivalent = (values["key"] as? String)?.lowercased() ?? ""
      self.searchModifiers = []
      if modifiers & 1 != 0 { self.searchModifiers.insert(.command) }
      if modifiers & 2 != 0 { self.searchModifiers.insert(.shift) }
      if modifiers & 4 != 0 { self.searchModifiers.insert(.option) }
      if modifiers & 8 != 0 { self.searchModifiers.insert(.control) }
      self.recordingShortcut = recording
      self.defaultRefresh = values["defaultRefresh"] as? Bool ?? false
      self.findMenuItem?.keyEquivalent = recording ? "" : self.searchKeyEquivalent
      self.findMenuItem?.keyEquivalentModifierMask = self.searchModifiers
      result(nil)
    }
  }

  @IBAction func focusDesktopSearch(_ sender: NSMenuItem) {
    let window = NSApp.keyWindow
    let responder = window?.firstResponder
    if let input = responder as? NSTextInputClient, input.hasMarkedText() {
      return
    }

    let nativeFind = #selector(NSTextView.performFindPanelAction(_:))
    guard window?.contentViewController is FlutterViewController,
          let channel = desktopShortcutChannel else {
      NSApp.sendAction(nativeFind, to: nil, from: sender)
      return
    }

    channel.invokeMethod("focusSearch", arguments: nil) { [weak window, weak responder] reply in
      guard (reply as? Bool) != true,
            let window,
            NSApp.keyWindow === window,
            window.firstResponder === responder else { return }
      // Preserve the native Find action on screens with no app search field.
      NSApp.sendAction(nativeFind, to: nil, from: sender)
    }
  }

  func registerGifExport(with flutterViewController: FlutterViewController) {
    guard gifExportChannel == nil else { return }
    let channel = FlutterMethodChannel(
      name: "io.github.sanshanhyo.expiliplus/gif_export",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    gifExportChannel = channel
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handleGifExport(call, result: result)
    }
  }

  private func handleGifExport(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "generate":
      guard gifExportSession == nil else {
        result(FlutterError(code: "busy", message: "A GIF export is already running.", details: nil))
        return
      }
      guard let arguments = call.arguments as? [String: Any] else {
        result(FlutterError(code: "invalid_arguments", message: "Missing GIF export arguments.", details: nil))
        return
      }
      let session = GifExportSession(arguments: arguments)
      gifExportSession = session
      session.generate(
        onProgress: { [weak self] progress in
          DispatchQueue.main.async {
            self?.gifExportChannel?.invokeMethod("progress", arguments: progress)
          }
        },
        completion: { [weak self] exportResult in
          DispatchQueue.main.async {
            self?.gifExportSession = nil
            switch exportResult {
            case .success(let outputPath):
              result(outputPath)
            case .failure(let error):
              result(error.flutterError)
            }
          }
        }
      )
    case "cancel":
      gifExportSession?.cancel()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag {
      for window in NSApp.windows {
        if !window.isVisible {
          window.setIsVisible(true)
        }
        window.makeKeyAndOrderFront(self)
        NSApp.activate(ignoringOtherApps: true)
      }
    }
    return true
  }
}

private extension GifExportError {
  var flutterError: FlutterError {
    switch self {
    case .invalidArguments:
      return FlutterError(code: "invalid_arguments", message: "Invalid GIF export arguments.", details: nil)
    case .cancelled:
      return FlutterError(code: "cancelled", message: "GIF export was cancelled.", details: nil)
    case .assetUnreadable(let details):
      return FlutterError(code: "asset_unreadable", message: "The video source cannot be read by macOS.", details: details)
    case .outputCreation:
      return FlutterError(code: "output_creation_failed", message: "The GIF output could not be created.", details: nil)
    case .frameGeneration(let message):
      return FlutterError(code: "frame_generation_failed", message: message, details: nil)
    case .outputFinalize:
      return FlutterError(code: "output_finalize_failed", message: "The GIF output could not be finalized.", details: nil)
    }
  }
}
