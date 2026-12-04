import Flutter
import UIKit

final class LiquidGlassBottomBarPlugin: NSObject, FlutterPlugin {
  static let channelName = "expiliplus/liquid_glass_bottom_bar"

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(LiquidGlassBottomBarPlugin(), channel: channel)
    if #available(iOS 26.0, *) {
      registrar.register(
        LiquidGlassBottomBarFactory(messenger: registrar.messenger()),
        withId: channelName
      )
    }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "isSupported" else {
      result(FlutterMethodNotImplemented)
      return
    }
    if #available(iOS 26.0, *) {
      result(UIDevice.current.userInterfaceIdiom == .phone)
    } else {
      result(false)
    }
  }
}

@available(iOS 26.0, *)
private final class LiquidGlassBottomBarFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?)
    -> FlutterPlatformView
  {
    LiquidGlassBottomBarView(
      frame: frame,
      viewId: viewId,
      messenger: messenger,
      arguments: args as? [String: Any] ?? [:]
    )
  }
}

@available(iOS 26.0, *)
private final class LiquidGlassBottomBarView: NSObject, FlutterPlatformView {
  private let channel: FlutterMethodChannel
  private let glassView: UIVisualEffectView
  private let isSearch: Bool
  private let stack = UIStackView()
  private let searchButton = UIButton(type: .custom)
  private var buttons: [LiquidGlassTabButton] = []
  private var selectedId = ""
  private var selectedColor = UIColor.tintColor

  init(frame: CGRect, viewId: Int64, messenger: FlutterBinaryMessenger, arguments: [String: Any]) {
    channel = FlutterMethodChannel(
      name: "\(LiquidGlassBottomBarPlugin.channelName)/\(viewId)",
      binaryMessenger: messenger
    )
    isSearch = arguments["role"] as? String == "search"
    let effect = UIGlassEffect(style: .regular)
    effect.isInteractive = true
    glassView = UIVisualEffectView(effect: effect)
    glassView.frame = frame
    glassView.cornerConfiguration = .capsule()
    glassView.accessibilityIdentifier = isSearch ? "expiliplus.glass.search.container" : "expiliplus.glass.tabs"
    super.init()

    if isSearch {
      searchButton.translatesAutoresizingMaskIntoConstraints = false
      searchButton.setImage(UIImage(systemName: "magnifyingglass"), for: .normal)
      searchButton.setPreferredSymbolConfiguration(
        UIImage.SymbolConfiguration(pointSize: 22, weight: .medium), forImageIn: .normal
      )
      searchButton.tintColor = .label
      searchButton.accessibilityIdentifier = "expiliplus.glass.search"
      searchButton.addTarget(self, action: #selector(search), for: .touchUpInside)
      glassView.contentView.addSubview(searchButton)
      NSLayoutConstraint.activate([
        searchButton.leadingAnchor.constraint(equalTo: glassView.contentView.leadingAnchor),
        searchButton.trailingAnchor.constraint(equalTo: glassView.contentView.trailingAnchor),
        searchButton.topAnchor.constraint(equalTo: glassView.contentView.topAnchor),
        searchButton.bottomAnchor.constraint(equalTo: glassView.contentView.bottomAnchor),
      ])
    } else {
      stack.translatesAutoresizingMaskIntoConstraints = false
      stack.axis = .horizontal
      stack.distribution = .fillEqually
      glassView.contentView.addSubview(stack)
      NSLayoutConstraint.activate([
        stack.leadingAnchor.constraint(equalTo: glassView.contentView.leadingAnchor, constant: 4),
        stack.trailingAnchor.constraint(equalTo: glassView.contentView.trailingAnchor, constant: -4),
        stack.topAnchor.constraint(equalTo: glassView.contentView.topAnchor, constant: 4),
        stack.bottomAnchor.constraint(equalTo: glassView.contentView.bottomAnchor, constant: -4),
      ])
    }
    update(arguments)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "update" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let arguments = call.arguments as? [String: Any] else {
        result(FlutterError(code: "invalid_arguments", message: "Missing bottom bar state.", details: nil))
        return
      }
      self?.update(arguments)
      result(nil)
    }
  }

  deinit {
    channel.setMethodCallHandler(nil)
  }

  func view() -> UIView {
    glassView
  }

  private func update(_ arguments: [String: Any]) {
    glassView.overrideUserInterfaceStyle = arguments["isDark"] as? Bool == true ? .dark : .light
    if isSearch {
      searchButton.accessibilityLabel = arguments["searchLabel"] as? String
      return
    }

    let items = (arguments["items"] as? [[String: Any]] ?? []).compactMap { item -> (String, String)? in
      guard let id = item["id"] as? String, let label = item["label"] as? String else { return nil }
      return (id, label)
    }
    if buttons.map(\.itemId) != items.map(\.0) {
      for button in buttons {
        stack.removeArrangedSubview(button)
        button.removeFromSuperview()
      }
      buttons = items.map { id, _ in
        let button = LiquidGlassTabButton(itemId: id)
        button.addTarget(self, action: #selector(selectTab(_:)), for: .touchUpInside)
        stack.addArrangedSubview(button)
        return button
      }
    }
    if let argb = arguments["selectedColor"] as? NSNumber {
      let value = argb.uint32Value
      selectedColor = UIColor(
        red: CGFloat((value >> 16) & 0xff) / 255,
        green: CGFloat((value >> 8) & 0xff) / 255,
        blue: CGFloat(value & 0xff) / 255,
        alpha: CGFloat((value >> 24) & 0xff) / 255
      )
    }
    selectedId = arguments["selectedId"] as? String ?? ""
    let badgeCount = max(0, (arguments["badgeCount"] as? NSNumber)?.intValue ?? 0)
    let badgeDot = arguments["badgeDot"] as? Bool == true
    let textScale = min(1.3, max(0.8, (arguments["textScale"] as? NSNumber)?.doubleValue ?? 1))
    for (button, item) in zip(buttons, items) {
      button.configure(
        label: item.1,
        selected: item.0 == selectedId,
        selectedColor: selectedColor,
        badgeCount: item.0 == "dynamics" ? badgeCount : 0,
        badgeDot: badgeDot,
        textScale: textScale
      )
    }
  }

  @objc private func search() {
    channel.invokeMethod("search", arguments: nil)
  }

  @objc private func selectTab(_ sender: LiquidGlassTabButton) {
    // Send selected tabs too so Flutter can retain its refresh and scroll-to-top behavior.
    channel.invokeMethod("select", arguments: sender.itemId)
  }
}

@available(iOS 26.0, *)
private final class LiquidGlassTabButton: UIControl {
  let itemId: String
  private let symbol = UIImageView()
  private let title = UILabel()
  private let badge = UILabel()
  private var badgeMinimumWidth: NSLayoutConstraint!
  private var badgeHeight: NSLayoutConstraint!

  init(itemId: String) {
    self.itemId = itemId
    super.init(frame: .zero)
    isAccessibilityElement = true
    accessibilityIdentifier = "expiliplus.glass.tab.\(itemId)"
    cornerConfiguration = .capsule()
    symbol.translatesAutoresizingMaskIntoConstraints = false
    symbol.contentMode = .scaleAspectFit
    title.translatesAutoresizingMaskIntoConstraints = false
    title.textAlignment = .center
    title.adjustsFontSizeToFitWidth = true
    title.minimumScaleFactor = 0.8
    title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    badge.translatesAutoresizingMaskIntoConstraints = false
    badge.backgroundColor = .systemRed
    badge.textColor = .white
    badge.textAlignment = .center
    badge.font = .systemFont(ofSize: 10, weight: .semibold)
    badge.layer.cornerRadius = 7
    badge.clipsToBounds = true
    badge.isAccessibilityElement = false
    addSubview(symbol)
    addSubview(title)
    addSubview(badge)
    badgeMinimumWidth = badge.widthAnchor.constraint(greaterThanOrEqualToConstant: 14)
    badgeHeight = badge.heightAnchor.constraint(equalToConstant: 14)
    NSLayoutConstraint.activate([
      symbol.centerXAnchor.constraint(equalTo: centerXAnchor),
      symbol.topAnchor.constraint(equalTo: topAnchor, constant: 3),
      symbol.widthAnchor.constraint(equalToConstant: 23),
      symbol.heightAnchor.constraint(equalToConstant: 22),
      title.topAnchor.constraint(equalTo: symbol.bottomAnchor, constant: 1),
      title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
      title.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
      title.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
      badge.leadingAnchor.constraint(equalTo: symbol.trailingAnchor, constant: -3),
      badge.topAnchor.constraint(equalTo: topAnchor, constant: 1),
      badgeMinimumWidth,
      badgeHeight,
    ])
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  func configure(label: String, selected: Bool, selectedColor: UIColor, badgeCount: Int,
                 badgeDot: Bool, textScale: Double) {
    isSelected = selected
    title.text = label
    title.font = .systemFont(ofSize: 12 * textScale, weight: selected ? .semibold : .medium)
    title.textColor = selected ? selectedColor : .label
    symbol.tintColor = title.textColor
    symbol.image = UIImage(systemName: symbolName(selected: selected))?
      .applyingSymbolConfiguration(UIImage.SymbolConfiguration(pointSize: 22, weight: .medium))
    backgroundColor = selected ? .secondarySystemFill : .clear
    accessibilityLabel = label
    accessibilityTraits = selected ? [.button, .selected] : [.button]
    accessibilityValue = badgeCount > 0 ? NumberFormatter.localizedString(from: NSNumber(value: badgeCount), number: .decimal) : nil
    badge.isHidden = badgeCount == 0
    badge.text = badgeDot ? nil : (badgeCount > 99 ? "99+" : "\(badgeCount)")
    badgeMinimumWidth.constant = badgeDot ? 7 : 14
    badgeHeight.constant = badgeDot ? 7 : 14
    badge.layer.cornerRadius = badgeDot ? 3.5 : 7
  }

  private func symbolName(selected: Bool) -> String {
    switch itemId {
    case "home": return selected ? "house.fill" : "house"
    case "dynamics": return "circle.dotted.circle"
    case "mine": return selected ? "person.fill" : "person"
    default: return "circle"
    }
  }
}
