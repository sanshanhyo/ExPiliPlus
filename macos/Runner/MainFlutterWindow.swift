import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var desktopPictureInPicture: DesktopPictureInPicture?

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    // A native text responder can consume the configured search chord before
    // Flutter dispatches it. Give the shared application action first refusal.
    if let delegate = NSApp.delegate as? AppDelegate,
       delegate.handleDesktopSearchShortcut(event) {
      return true
    }
    return super.performKeyEquivalent(with: event)
  }

  private func applyOpaqueWindowAppearance() {
    // 恢复系统默认的不透明窗口背景
    self.isOpaque = true
    self.backgroundColor = .windowBackgroundColor

    // 正常显示标题栏时禁用透明效果
    if self.titleVisibility == .visible {
      self.titlebarAppearsTransparent = false
      self.styleMask.remove(.fullSizeContentView)
    }
  }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController.init()
    // 先不显示窗口
    self.isReleasedWhenClosed = false
    self.contentViewController = flutterViewController
    self.setFrame(self.frame, display: true)

    applyOpaqueWindowAppearance()

    let pictureInPicture = DesktopPictureInPicture(
      window: self, messenger: flutterViewController.engine.binaryMessenger
    )
    desktopPictureInPicture = pictureInPicture
    RegisterGeneratedPlugins(registry: pictureInPicture.pluginRegistry(wrapping: flutterViewController))
    if let delegate = NSApp.delegate as? AppDelegate {
      delegate.registerGifExport(with: flutterViewController)
      delegate.registerDesktopShortcuts(with: flutterViewController)
    }

    // 监听首帧渲染完成再显示窗口
    NotificationCenter.default.addObserver(
      forName: NSNotification.Name("io.flutter.embedding.engine.firstFrame"),
      object: flutterViewController.engine, queue: .main
    ) { [weak self] _ in
      guard let self else { return }
      // window_manager 配置完成后恢复不透明样式
      self.applyOpaqueWindowAppearance()
      self.makeKeyAndOrderFront(nil)
      NSApp.activate(ignoringOtherApps: true)
    }
    // 不在这里调用 makeKeyAndOrderFront
    super.awakeFromNib()
  }
}
