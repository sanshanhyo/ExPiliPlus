import AVKit
import Accelerate
import Cocoa
import FlutterMacOS

/// Presents the existing mpv texture in the macOS Picture in Picture window.
/// Calls from the method channel and MediaKit's texture registry run on the main thread.
final class DesktopPictureInPicture {
  private let channel: FlutterMethodChannel
  private weak var window: NSWindow?
  private var session: PictureInPictureSession?

  init(window: NSWindow, messenger: FlutterBinaryMessenger) {
    self.window = window
    channel = FlutterMethodChannel(
      name: "io.github.sanshanhyo.expiliplus/desktop_pip", binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(FlutterMethodNotImplemented) }
      self.handle(call, result: result)
    }
  }

  func pluginRegistry(wrapping registry: FlutterPluginRegistry) -> FlutterPluginRegistry {
    VideoPluginRegistry(registry: registry) { [weak self] textures in
      textures.onFrame = { [weak self, weak textures] textureID in
        guard let session = self?.session, session.textureID == textureID,
          let texture = textures?.texture(textureID)
        else { return }
        session.receiveFrame(from: texture)
      }
      textures.onUnregister = { [weak self] textureID in
        guard let session = self?.session, session.textureID == textureID else { return }
        session.stop()
      }
      self?.textures = textures
    }
  }

  private var textures: VideoTextureRegistry?

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    guard let id = (arguments["id"] as? NSNumber)?.int64Value else {
      return result(FlutterMethodNotImplemented)
    }
    switch call.method {
    case "start":
      guard session == nil, AVPictureInPictureController.isPictureInPictureSupported(),
        let textureID = (arguments["textureId"] as? NSNumber)?.int64Value,
        let texture = textures?.texture(textureID), let window,
        let session = PictureInPictureSession(id: id, textureID: textureID, window: window)
      else { return result(false) }
      self.session = session
      session.sendEvent = { [weak self] method, arguments, reply in
        guard let self else {
          reply?(nil)
          return
        }
        self.channel.invokeMethod(method, arguments: arguments, result: reply)
      }
      session.onEnd = { [weak self, weak session] in
        guard let self, self.session === session else { return }
        self.session = nil
      }
      session.start(arguments: arguments, texture: texture, completion: result)
    case "update":
      if let session, session.id == id { session.update(arguments) }
      result(nil)
    case "stop":
      guard let session, session.id == id else { return result(nil) }
      session.stop { result(nil) }
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

// The proxy is scoped to MediaKitVideo. Other plugins and Flutter's own
// texture consumers continue to use their regular registrar.
private final class VideoPluginRegistry: NSObject, FlutterPluginRegistry {
  private let registry: FlutterPluginRegistry
  private let configure: (VideoTextureRegistry) -> Void

  init(registry: FlutterPluginRegistry, configure: @escaping (VideoTextureRegistry) -> Void) {
    self.registry = registry
    self.configure = configure
  }

  func registrar(forPlugin pluginKey: String) -> FlutterPluginRegistrar {
    let registrar = registry.registrar(forPlugin: pluginKey)
    guard pluginKey == "MediaKitVideoPlugin" else { return registrar }
    let textures = VideoTextureRegistry(registry: registrar.textures)
    configure(textures)
    return VideoPluginRegistrar(registrar: registrar, textures: textures)
  }

  func valuePublished(byPlugin pluginKey: String) -> NSObject? {
    registry.valuePublished(byPlugin: pluginKey)
  }
}

private final class VideoPluginRegistrar: NSObject, FlutterPluginRegistrar {
  private let registrar: FlutterPluginRegistrar
  let textures: FlutterTextureRegistry

  init(registrar: FlutterPluginRegistrar, textures: FlutterTextureRegistry) {
    self.registrar = registrar
    self.textures = textures
  }

  var messenger: FlutterBinaryMessenger { registrar.messenger }
  var view: NSView? { registrar.view }
  var viewController: NSViewController? { registrar.viewController }

  func addMethodCallDelegate(_ delegate: FlutterPlugin, channel: FlutterMethodChannel) {
    registrar.addMethodCallDelegate(delegate, channel: channel)
  }

  func addApplicationDelegate(_ delegate: FlutterAppLifecycleDelegate) {
    registrar.addApplicationDelegate(delegate)
  }

  func register(_ factory: FlutterPlatformViewFactory, withId factoryId: String) {
    registrar.register(factory, withId: factoryId)
  }

  func publish(_ value: NSObject) { registrar.publish(value) }

  func lookupKey(forAsset asset: String) -> String { registrar.lookupKey(forAsset: asset) }

  func lookupKey(forAsset asset: String, fromPackage package: String) -> String {
    registrar.lookupKey(forAsset: asset, fromPackage: package)
  }
}

private final class VideoTextureRegistry: NSObject, FlutterTextureRegistry {
  private final class WeakTexture {
    weak var value: FlutterTexture?
    init(_ value: FlutterTexture) { self.value = value }
  }

  private let registry: FlutterTextureRegistry
  private var textures: [Int64: WeakTexture] = [:]
  var onFrame: ((Int64) -> Void)?
  var onUnregister: ((Int64) -> Void)?

  init(registry: FlutterTextureRegistry) { self.registry = registry }

  func texture(_ id: Int64) -> FlutterTexture? { textures[id]?.value }

  func register(_ texture: FlutterTexture) -> Int64 {
    let id = registry.register(texture)
    if id != 0 { textures[id] = WeakTexture(texture) }
    return id
  }

  func textureFrameAvailable(_ id: Int64) {
    registry.textureFrameAvailable(id)
    onFrame?(id)
  }

  func unregisterTexture(_ id: Int64) {
    registry.unregisterTexture(id)
    textures.removeValue(forKey: id)
    onUnregister?(id)
  }
}

private final class SampleBufferView: NSView {
  let displayLayer = AVSampleBufferDisplayLayer()

  override func makeBackingLayer() -> CALayer { displayLayer }

  // AVKit only needs this view for its source layer. All pointer input belongs
  // to the Flutter player and its controls.
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private final class PictureInPictureSession: NSObject {
  private enum Phase { case waitingForFrame, starting, active, stopping, ended }

  let id: Int64
  let textureID: Int64
  var sendEvent: ((String, [String: Any], FlutterResult?) -> Void)?
  var onEnd: (() -> Void)?

  private weak var window: NSWindow?
  private let sourceView: SampleBufferView
  private var displayLayer: AVSampleBufferDisplayLayer { sourceView.displayLayer }
  private let timebase: CMTimebase
  private var controller: AVPictureInPictureController!
  private var phase = Phase.waitingForFrame
  private var possibleObservation: NSKeyValueObservation?
  private var timeout: DispatchWorkItem?
  private var startCompletion: FlutterResult?
  private var stopCompletions: [() -> Void] = []
  private var stopRequested = false
  private var didStart = false

  private var playing = false
  private var buffering = false
  private var live = false
  private var duration = CMTime.zero
  private var speed = 1.0
  private var frameInFlight = false
  private var hasFrame = false
  private var lastFrameTime: CFTimeInterval = 0

  private let frameQueue = DispatchQueue(
    label: "io.github.sanshanhyo.expiliplus.desktop-pip.frames", qos: .userInteractive
  )
  // The pool and format description are accessed exclusively on frameQueue.
  private let frameCopies = PictureInPictureFrameCopies()

  init?(id: Int64, textureID: Int64, window: NSWindow) {
    guard window.isVisible, let content = window.contentView, let host = content.superview
    else { return nil }
    var timebase: CMTimebase?
    guard
      CMTimebaseCreateWithSourceClock(
        allocator: nil, sourceClock: CMClockGetHostTimeClock(), timebaseOut: &timebase
      ) == noErr, let timebase
    else { return nil }

    self.id = id
    self.textureID = textureID
    self.window = window
    self.timebase = timebase
    sourceView = SampleBufferView(frame: .zero)
    super.init()

    // Anchor the system animation in the app window. Flutter remains above
    // the source view and continues to render the inline player itself.
    sourceView.wantsLayer = true
    displayLayer.videoGravity = .resizeAspect
    displayLayer.controlTimebase = timebase
    host.addSubview(sourceView, positioned: .below, relativeTo: content)
    let source = AVPictureInPictureController.ContentSource(
      sampleBufferDisplayLayer: displayLayer, playbackDelegate: self
    )
    controller = AVPictureInPictureController(contentSource: source)
    controller.delegate = self
  }

  func start(arguments: [String: Any], texture: FlutterTexture, completion: @escaping FlutterResult)
  {
    startCompletion = completion
    update(arguments)
    possibleObservation = controller.observe(\.isPictureInPicturePossible) { [weak self] _, _ in
      DispatchQueue.main.async { self?.startIfReady() }
    }
    setTimeout(seconds: 2) { [weak self] in self?.finish() }
    receiveFrame(from: texture)
  }

  func update(_ values: [String: Any]) {
    let newPlaying = values["playing"] as? Bool ?? false
    let newBuffering = values["buffering"] as? Bool ?? false
    let newLive = values["live"] as? Bool ?? false
    let newDuration = CMTime(value: milliseconds(values["duration"]), timescale: 1000)
    let invalidate =
      playing != newPlaying || buffering != newBuffering || live != newLive
      || duration != newDuration
    playing = newPlaying
    buffering = newBuffering
    live = newLive
    duration = newDuration
    let reportedSpeed = (values["speed"] as? NSNumber)?.doubleValue ?? 1
    speed = reportedSpeed.isFinite && reportedSpeed > 0 ? reportedSpeed : 1
    let position = CMTime(value: milliseconds(values["position"]), timescale: 1000)
    let rate = playing && !buffering ? speed : 0
    let reportedTime = duration > .zero ? min(position, duration) : position
    let clock = CMClockGetTime(CMClockGetHostTimeClock())
    CMTimebaseSetRateAndAnchorTime(
      timebase, rate: rate, anchorTime: reportedTime, immediateSourceTime: clock
    )
    if invalidate { controller.invalidatePlaybackState() }
  }

  private func milliseconds(_ value: Any?) -> Int64 {
    max(0, (value as? NSNumber)?.int64Value ?? 0)
  }

  private func startIfReady() {
    guard phase == .waitingForFrame, hasFrame, controller.isPictureInPicturePossible else { return }
    phase = .starting
    possibleObservation?.invalidate()
    possibleObservation = nil
    // A system start can complete asynchronously. Cancellation here also covers
    // implementations that report support but never call their delegate.
    setTimeout(seconds: 3) { [weak self] in self?.finish() }
    controller.startPictureInPicture()
  }

  func stop(completion: (() -> Void)? = nil) {
    guard phase != .ended else {
      completion?()
      return
    }
    if let completion { stopCompletions.append(completion) }
    stopRequested = true
    switch phase {
    case .waitingForFrame: finish()
    case .starting, .stopping: break
    case .active: stopActive()
    case .ended: break
    }
  }

  private func stopActive() {
    phase = .stopping
    setTimeout(seconds: 2) { [weak self] in self?.finish() }
    controller.stopPictureInPicture()
  }

  private func setTimeout(seconds: Double, action: @escaping () -> Void) {
    timeout?.cancel()
    let work = DispatchWorkItem(block: action)
    timeout = work
    DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
  }

  private func finish() {
    guard phase != .ended else { return }
    phase = .ended
    timeout?.cancel()
    timeout = nil
    possibleObservation?.invalidate()
    possibleObservation = nil
    controller.delegate = nil
    if controller.isPictureInPictureActive { controller.stopPictureInPicture() }
    controller.contentSource = nil
    sourceView.removeFromSuperview()

    onEnd?()
    onEnd = nil
    startCompletion?(false)
    startCompletion = nil
    if didStart { sendEvent?("stopped", ["id": id], nil) }
    stopCompletions.forEach { $0() }
    stopCompletions.removeAll()
  }

  private func layoutSource(width: Int, height: Int) {
    guard let content = window?.contentView, let host = sourceView.superview else { return }
    let bounds = host.convert(content.bounds, from: content).insetBy(dx: 12, dy: 12)
    guard bounds.width > 0, bounds.height > 0 else { return }
    // AVKit animates the system window out of this rectangle. Keep it compact
    // so the animation does not briefly cover the entire playback page.
    let scale = min(
      min(bounds.width, 320) / CGFloat(width), min(bounds.height, 180) / CGFloat(height))
    let size = CGSize(width: CGFloat(width) * scale, height: CGFloat(height) * scale)
    sourceView.frame = CGRect(
      x: bounds.maxX - size.width,
      y: host.isFlipped ? bounds.minY : bounds.maxY - size.height,
      width: size.width, height: size.height
    )
  }

  func receiveFrame(from texture: FlutterTexture) {
    guard phase != .ended, !frameInFlight else { return }
    let now = CACurrentMediaTime()
    guard !hasFrame || now - lastFrameTime >= 1 / 30.0,
      let image = texture.copyPixelBuffer()?.takeRetainedValue()
    else { return }
    let width = CVPixelBufferGetWidth(image)
    let height = CVPixelBufferGetHeight(image)
    guard width > 0, height > 0 else { return }
    lastFrameTime = now
    frameInFlight = true
    if !hasFrame { layoutSource(width: width, height: height) }
    let presentationTime = CMTimebaseGetTime(timebase)
    let copies = frameCopies
    frameQueue.async { [weak self] in
      let sample = copies.makeSample(from: image, presentationTime: presentationTime)
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        self.frameInFlight = false
        guard self.phase != .ended, let sample, self.enqueue(sample) else { return }
        self.hasFrame = true
        self.startIfReady()
      }
    }
  }

  private func enqueue(_ sample: CMSampleBuffer) -> Bool {
    if #available(macOS 14, *) {
      let renderer = displayLayer.sampleBufferRenderer
      if renderer.status == .failed || renderer.requiresFlushToResumeDecoding { renderer.flush() }
      guard renderer.isReadyForMoreMediaData else { return false }
      renderer.enqueue(sample)
      return renderer.status != .failed
    }
    if displayLayer.status == .failed || displayLayer.requiresFlushToResumeDecoding {
      displayLayer.flush()
    }
    guard displayLayer.isReadyForMoreMediaData else { return false }
    displayLayer.enqueue(sample)
    return displayLayer.status != .failed
  }
}

extension PictureInPictureSession: AVPictureInPictureControllerDelegate {
  func pictureInPictureControllerDidStartPictureInPicture(
    _ pictureInPictureController: AVPictureInPictureController
  ) {
    guard phase == .starting else { return }
    if stopRequested {
      stopActive()
      return
    }
    timeout?.cancel()
    timeout = nil
    phase = .active
    didStart = true
    startCompletion?(true)
    startCompletion = nil
  }

  func pictureInPictureController(
    _ pictureInPictureController: AVPictureInPictureController,
    failedToStartPictureInPictureWithError error: Error
  ) {
    finish()
  }

  func pictureInPictureControllerDidStopPictureInPicture(
    _ pictureInPictureController: AVPictureInPictureController
  ) {
    finish()
  }

  func pictureInPictureController(
    _ pictureInPictureController: AVPictureInPictureController,
    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler:
      @escaping (Bool) -> Void
  ) {
    guard let window else { return completionHandler(false) }
    if window.isMiniaturized { window.deminiaturize(nil) }
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    completionHandler(true)
  }
}

extension PictureInPictureSession: AVPictureInPictureSampleBufferPlaybackDelegate {
  func pictureInPictureController(
    _ pictureInPictureController: AVPictureInPictureController, setPlaying newValue: Bool
  ) {
    guard phase == .active else { return }
    playing = newValue
    CMTimebaseSetRate(timebase, rate: playing && !buffering ? speed : 0)
    pictureInPictureController.invalidatePlaybackState()
    sendEvent?("setPlaying", ["id": id, "playing": newValue], nil)
  }

  func pictureInPictureControllerTimeRangeForPlayback(
    _ pictureInPictureController: AVPictureInPictureController
  ) -> CMTimeRange {
    if live { return CMTimeRange(start: .negativeInfinity, duration: .positiveInfinity) }
    return duration > .zero ? CMTimeRange(start: .zero, duration: duration) : .invalid
  }

  func pictureInPictureControllerIsPlaybackPaused(
    _ pictureInPictureController: AVPictureInPictureController
  ) -> Bool { !playing }

  func pictureInPictureController(
    _ pictureInPictureController: AVPictureInPictureController,
    didTransitionToRenderSize newRenderSize: CMVideoDimensions
  ) {}

  func pictureInPictureController(
    _ pictureInPictureController: AVPictureInPictureController,
    skipByInterval interval: CMTime,
    completion: @escaping () -> Void
  ) {
    guard phase == .active, !live, interval.seconds.isFinite, let sendEvent else {
      return completion()
    }
    let milliseconds = interval.seconds * 1000
    guard let offset = Int64(exactly: milliseconds.rounded()) else { return completion() }
    sendEvent("skip", ["id": id, "offset": offset]) { _ in completion() }
  }

  func pictureInPictureControllerShouldProhibitBackgroundAudioPlayback(
    _ pictureInPictureController: AVPictureInPictureController
  ) -> Bool { false }
}

// mpv recycles its texture buffers. Retaining one in AVKit would allow mpv to
// write over a frame the system window is still displaying. Snapshot on a
// serial worker into an independent, bounded pool only while PiP is requested.
private final class PictureInPictureFrameCopies {
  private var pool: CVPixelBufferPool?
  private var size = CGSize.zero
  private var format: CMVideoFormatDescription?

  func makeSample(from image: CVPixelBuffer, presentationTime: CMTime) -> CMSampleBuffer? {
    let width = Double(CVPixelBufferGetWidth(image))
    let height = Double(CVPixelBufferGetHeight(image))
    let scale = min(1, 1280 / max(width, height))
    let newSize = CGSize(
      width: max(1, (width * scale).rounded()), height: max(1, (height * scale).rounded())
    )
    if pool == nil || size != newSize {
      pool = nil
      format = nil
      size = newSize
      let attributes: [CFString: Any] = [
        kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey: Int(size.width),
        kCVPixelBufferHeightKey: Int(size.height),
        kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary,
        kCVPixelBufferMetalCompatibilityKey: true,
      ]
      CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
    }
    let allocationLimit = [kCVPixelBufferPoolAllocationThresholdKey: 8] as CFDictionary
    var copy: CVPixelBuffer?
    guard let pool,
      CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(nil, pool, allocationLimit, &copy)
        == kCVReturnSuccess, let copy
    else { return nil }

    guard copyOpaqueFrame(from: image, to: copy) else { return nil }

    if format == nil {
      CMVideoFormatDescriptionCreateForImageBuffer(
        allocator: nil, imageBuffer: copy, formatDescriptionOut: &format
      )
    }
    guard let format else { return nil }
    var timing = CMSampleTimingInfo(
      duration: .invalid, presentationTimeStamp: presentationTime, decodeTimeStamp: .invalid
    )
    var sample: CMSampleBuffer?
    guard
      CMSampleBufferCreateReadyWithImageBuffer(
        allocator: nil, imageBuffer: copy, formatDescription: format,
        sampleTiming: &timing, sampleBufferOut: &sample
      ) == noErr, let sample
    else { return nil }

    // mpv already paces frames. Display the latest snapshot immediately.
    if let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true),
      CFArrayGetCount(attachments) > 0,
      let pointer = CFArrayGetValueAtIndex(attachments, 0)
    {
      let dictionary = unsafeBitCast(pointer, to: CFMutableDictionary.self)
      CFDictionarySetValue(
        dictionary,
        Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
        Unmanaged.passUnretained(kCFBooleanTrue).toOpaque()
      )
    }
    return sample
  }

  private func copyOpaqueFrame(from source: CVPixelBuffer, to destination: CVPixelBuffer) -> Bool {
    guard CVPixelBufferGetPixelFormatType(source) == kCVPixelFormatType_32BGRA,
      CVPixelBufferLockBaseAddress(source, .readOnly) == kCVReturnSuccess
    else { return false }
    defer { CVPixelBufferUnlockBaseAddress(source, .readOnly) }
    guard CVPixelBufferLockBaseAddress(destination, []) == kCVReturnSuccess else { return false }
    defer { CVPixelBufferUnlockBaseAddress(destination, []) }
    guard let sourceAddress = CVPixelBufferGetBaseAddress(source),
      let destinationAddress = CVPixelBufferGetBaseAddress(destination)
    else { return false }

    let input = vImage_Buffer(
      data: sourceAddress,
      height: vImagePixelCount(CVPixelBufferGetHeight(source)),
      width: vImagePixelCount(CVPixelBufferGetWidth(source)),
      rowBytes: CVPixelBufferGetBytesPerRow(source)
    )
    let output = vImage_Buffer(
      data: destinationAddress,
      height: vImagePixelCount(CVPixelBufferGetHeight(destination)),
      width: vImagePixelCount(CVPixelBufferGetWidth(destination)),
      rowBytes: CVPixelBufferGetBytesPerRow(destination)
    )
    // The software renderer supplies BGR0, with an unused fourth channel.
    // Preserve the RGB bytes through scaling and set the last byte to opaque.
    let alphaChannel: UInt8 = 0x1
    let flags = vImage_Flags(kvImageNoFlags)
    if input.height == output.height && input.width == output.width {
      return vImageOverwriteChannelsWithScalar_ARGB8888(255, [input], [output], alphaChannel, flags)
        == kvImageNoError
    }
    guard vImageScale_ARGB8888([input], [output], nil, flags) == kvImageNoError else {
      return false
    }
    return vImageOverwriteChannelsWithScalar_ARGB8888(255, [output], [output], alphaChannel, flags)
      == kvImageNoError
  }
}
