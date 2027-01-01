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

  // AppKit restores its own spacing after titlebar layout and fullscreen transitions.
  @objc private func alignSidebarControls() {
    guard styleMask.contains(.fullSizeContentView), !styleMask.contains(.fullScreen),
          titlebarAppearsTransparent,
          let close = standardWindowButton(.closeButton),
          let mini = standardWindowButton(.miniaturizeButton),
          let zoom = standardWindowButton(.zoomButton),
          let container = close.superview,
          mini.superview === container, zoom.superview === container else { return }

    // Match DesktopChrome.sideBarWidth without changing native hit areas or height.
    let center = container.convert(NSPoint(x: 32, y: 0), from: nil).x
    let step = max(19, close.frame.width, mini.frame.width, zoom.frame.width)
    for (button, x) in [(close, center - step), (mini, center), (zoom, center + step)] {
      let left = x - button.frame.width / 2
      if abs(button.frame.minX - left) > 0.1 {
        button.setFrameOrigin(NSPoint(x: left, y: button.frame.minY))
      }
    }
  }

  override func awakeFromNib() {
    // ExPiliplus.app and Yuri.app share one data container. Do this before
    // starting the Flutter engine. The Dev bundle has a different identifier.
    if let identifier = Bundle.main.bundleIdentifier {
      let current = NSRunningApplication.current
      if let existing = NSRunningApplication.runningApplications(
        withBundleIdentifier: identifier
      ).first(where: { other in
        guard other.processIdentifier != current.processIdentifier,
              !other.isTerminated else { return false }
        if other.isFinishedLaunching { return true }
        if let previous = other.launchDate, let now = current.launchDate,
           previous != now { return previous < now }
        return other.processIdentifier < current.processIdentifier
      }) {
        existing.activate(options: [.activateAllWindows])
        exit(EXIT_SUCCESS)
      }
    }

    NotificationCenter.default.addObserver(
      self, selector: #selector(alignSidebarControls),
      name: NSWindow.didUpdateNotification, object: self
    )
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
