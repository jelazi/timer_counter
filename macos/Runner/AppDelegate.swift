import Cocoa
import FlutterMacOS
import UserNotifications

@main
class AppDelegate: FlutterAppDelegate, UNUserNotificationCenterDelegate {

  /// Keep a reference to the notification channel so we can call back to Dart.
  private var notifChannel: FlutterMethodChannel?

  /// Pomodoro notifications: shown silently (the app plays its own sounds) and,
  /// when tapped while a phase waits, reported back instead of raising the window.
  private var pomodoroChannel: FlutterMethodChannel?
  private var hideDockIcon = false

  /// Maps category identifier → reminder type string for "mute today" callback.
  private let categoryToType: [String: String] = [
    "REMIND_START": "start",
    "REMIND_STOP": "stop",
    "REMIND_BREAK": "break",
  ]

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  // MARK: - UNUserNotificationCenterDelegate

  // Allow notifications to show even when app is in foreground
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    NSLog("[WorkReminder] willPresent called for: %@", notification.request.identifier)
    if #available(macOS 11.0, *) {
      NSLog("[WorkReminder] Showing banner + list + sound")
      completionHandler([.banner, .list, .sound])
    } else {
      NSLog("[WorkReminder] macOS < 11, sound only")
      completionHandler([.sound])
    }
  }

  // Handle notification action (tap or "Don't remind today")
  func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let actionId = response.actionIdentifier
    let categoryId = response.notification.request.content.categoryIdentifier

    if categoryId.hasPrefix("POMODORO") {
      if categoryId == "POMODORO_AWAITING" && actionId == UNNotificationDefaultActionIdentifier {
        DispatchQueue.main.async { [weak self] in
          self?.pomodoroChannel?.invokeMethod("onStartPending", arguments: nil)
        }
      }
      completionHandler()
      return
    }

    if actionId == "MUTE_TODAY_ACTION" {
      // User tapped "Don't remind today" — send back to Dart
      if let type = categoryToType[categoryId] {
        DispatchQueue.main.async { [weak self] in
          self?.notifChannel?.invokeMethod("onMuteToday", arguments: type)
        }
      }
    } else {
      // Default tap — bring app to front
      DispatchQueue.main.async { [weak self] in
        guard let self = self else { return }
        if !self.hideDockIcon { NSApp.setActivationPolicy(.regular) }
        NSApp.activate(ignoringOtherApps: true)
        self.mainFlutterWindow?.makeKeyAndOrderFront(nil)
      }
    }
    completionHandler()
  }

  // MARK: - Register notification categories with "Don't remind today" action

  private func registerNotificationCategories() {
    let muteAction = UNNotificationAction(
      identifier: "MUTE_TODAY_ACTION",
      title: "Don't remind today",
      options: []
    )

    let categories: Set<UNNotificationCategory> = [
      UNNotificationCategory(identifier: "REMIND_START", actions: [muteAction], intentIdentifiers: [], options: []),
      UNNotificationCategory(identifier: "REMIND_STOP", actions: [muteAction], intentIdentifiers: [], options: []),
      UNNotificationCategory(identifier: "REMIND_BREAK", actions: [muteAction], intentIdentifiers: [], options: []),
      UNNotificationCategory(identifier: "POMODORO", actions: [], intentIdentifiers: [], options: []),
      UNNotificationCategory(identifier: "POMODORO_AWAITING", actions: [], intentIdentifiers: [], options: []),
    ]

    UNUserNotificationCenter.current().setNotificationCategories(categories)
  }

  // MARK: - Tray title

  /// The tray icon as the system_tray plugin set it, kept while the title carries it in the middle.
  private var trayIcon: NSImage?
  private weak var trayMenuDelegate: AnyObject?
  private var trayMenuColors: [String: NSNumber] = [:]

  /// The system_tray plugin keeps its status item private, so the button is found in the status bar window.
  private func trayButton() -> NSStatusBarButton? {
    func find(_ view: NSView?) -> NSStatusBarButton? {
      guard let view = view else { return nil }
      if let button = view as? NSStatusBarButton { return button }
      for child in view.subviews {
        if let button = find(child) { return button }
      }
      return nil
    }
    for window in NSApp.windows where String(describing: type(of: window)).contains("StatusBarWindow") {
      if let button = find(window.contentView) { return button }
    }
    return nil
  }

  private func setTrayTitle(leading: String, trailing: String, trailingColor: UInt32?, coloredText: String) -> Bool {
    guard let button = trayButton() else { return false }
    if trayIcon == nil, let icon = button.image { trayIcon = icon }
    let font = button.font ?? NSFont.menuBarFont(ofSize: 0)
    let color = trailingColor.map { readableCompanyColor($0) }
    let icon = trayIcon
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.labelColor]
    let taskAttributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color ?? NSColor.labelColor]
    let title = NSMutableAttributedString(string: leading, attributes: attributes)
    if !leading.isEmpty, let icon = icon {
      title.append(NSAttributedString(string: " ", attributes: attributes))
      let attachment = NSTextAttachment()
      attachment.image = icon
      attachment.bounds = CGRect(x: 0, y: ((font.capHeight - icon.size.height) / 2).rounded(), width: icon.size.width, height: icon.size.height)
      title.append(NSAttributedString(attachment: attachment))
      button.image = nil
    } else {
      button.image = icon
      button.imagePosition = .imageLeft
    }
    if !trailing.isEmpty {
      if title.length > 0 { title.append(NSAttributedString(string: " ", attributes: attributes)) }
      if !coloredText.isEmpty, trailing.hasPrefix(coloredText) {
        title.append(NSAttributedString(string: coloredText, attributes: taskAttributes))
        title.append(NSAttributedString(string: String(trailing.dropFirst(coloredText.count)), attributes: attributes))
      } else {
        title.append(NSAttributedString(string: trailing, attributes: attributes))
      }
    }
    button.attributedTitle = title
    return true
  }

  private func readableCompanyColor(_ argb: UInt32) -> NSColor {
    let company = NSColor(
      srgbRed: CGFloat((argb >> 16) & 255) / 255,
      green: CGFloat((argb >> 8) & 255) / 255,
      blue: CGFloat(argb & 255) / 255,
      alpha: 1
    )
    return NSColor(name: nil) { appearance in
      let dark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
      let background: CGFloat = dark ? 0.015 : 0.90
      let label = dark ? NSColor.white : NSColor.black
      func linear(_ channel: CGFloat) -> CGFloat {
        channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
      }
      for step in 0...10 {
        guard let color = company.blended(withFraction: CGFloat(step) / 10, of: label)?.usingColorSpace(.sRGB) else { continue }
        let luminance = 0.2126 * linear(color.redComponent) + 0.7152 * linear(color.greenComponent) + 0.0722 * linear(color.blueComponent)
        if (max(luminance, background) + 0.05) / (min(luminance, background) + 0.05) >= 4.5 { return color }
      }
      return label
    }
  }

  @objc private func colorTrayMenu(_ notification: Notification) {
    guard let menu = notification.object as? NSMenu,
          let delegate = trayMenuDelegate, menu.delegate === delegate else { return }
    func apply(_ menu: NSMenu, prefix: String) {
      for (index, item) in menu.items.enumerated() {
        let path = "\(prefix)\(index)"
        if let argb = trayMenuColors["\(path):\(item.title)"] {
          item.attributedTitle = NSAttributedString(string: item.title, attributes: [.foregroundColor: readableCompanyColor(argb.uint32Value)])
        }
        if let submenu = item.submenu { apply(submenu, prefix: path + "/") }
      }
    }
    apply(menu, prefix: "")
  }

  // MARK: - Application lifecycle

  override func applicationDidFinishLaunching(_ notification: Notification) {
    let controller = mainFlutterWindow?.contentViewController as! FlutterViewController

    // Set notification delegate
    UNUserNotificationCenter.current().delegate = self

    // Dock hide/show channel
    let dockChannel = FlutterMethodChannel(name: "com.timer_counter/dock", binaryMessenger: controller.engine.binaryMessenger)

    dockChannel.setMethodCallHandler { [weak self] (call: FlutterMethodCall, result: @escaping FlutterResult) in
      switch call.method {
      case "setHideDockIcon":
        let hide = call.arguments as? Bool ?? false
        self?.hideDockIcon = hide
        NSApp.setActivationPolicy(hide ? .accessory : .regular)
        result(nil)
      case "hideFromDock":
        NSApp.setActivationPolicy(.accessory)
        result(nil)
      case "showInDock":
        if self?.hideDockIcon != true { NSApp.setActivationPolicy(.regular) }
        DispatchQueue.main.async {
          NSApp.activate(ignoringOtherApps: true)
        }
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    NotificationCenter.default.addObserver(self, selector: #selector(colorTrayMenu(_:)), name: NSMenu.didBeginTrackingNotification, object: nil)
    let trayChannel = FlutterMethodChannel(name: "com.timer_counter/tray", binaryMessenger: controller.engine.binaryMessenger)
    trayChannel.setMethodCallHandler { [weak self] (call: FlutterMethodCall, result: @escaping FlutterResult) in
      switch call.method {
      case "setTitle":
        let args = call.arguments as? [String: Any] ?? [:]
        result(self?.setTrayTitle(
          leading: args["leading"] as? String ?? "",
          trailing: args["trailing"] as? String ?? "",
          trailingColor: (args["trailingColor"] as? NSNumber)?.uint32Value,
          coloredText: args["coloredText"] as? String ?? ""
        ) ?? false)
      case "setMenuColors":
        if self?.trayMenuDelegate == nil { self?.trayMenuDelegate = self?.trayButton()?.target }
        self?.trayMenuColors = call.arguments as? [String: NSNumber] ?? [:]
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let pomodoro = FlutterMethodChannel(name: "com.timer_counter/pomodoro", binaryMessenger: controller.engine.binaryMessenger)
    self.pomodoroChannel = pomodoro
    pomodoro.setMethodCallHandler { (call: FlutterMethodCall, result: @escaping FlutterResult) in
      switch call.method {
      case "show":
        guard let args = call.arguments as? [String: Any],
              let title = args["title"] as? String,
              let body = args["body"] as? String else {
          result(FlutterError(code: "BAD_ARGS", message: "Missing title or body", details: nil))
          return
        }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = (args["awaiting"] as? Bool ?? false) ? "POMODORO_AWAITING" : "POMODORO"
        let identifier = args["identifier"] as? String ?? "pomodoro"
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
        center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil)) { error in
          DispatchQueue.main.async {
            if let error = error {
              result(FlutterError(code: "NOTIFICATION_ERROR", message: error.localizedDescription, details: nil))
            } else {
              result(nil)
            }
          }
        }
      case "clear":
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["pomodoro_phase"])
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    // Notifications channel
    let channel = FlutterMethodChannel(name: "com.timer_counter/notifications", binaryMessenger: controller.engine.binaryMessenger)
    self.notifChannel = channel

    channel.setMethodCallHandler { [weak self] (call: FlutterMethodCall, result: @escaping FlutterResult) in
      switch call.method {
      case "requestPermission":
        NSLog("[WorkReminder] requestPermission called")
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
          DispatchQueue.main.async {
            if let error = error {
              NSLog("[WorkReminder] Permission error: %@", error.localizedDescription)
              result(FlutterError(code: "PERMISSION_ERROR", message: error.localizedDescription, details: nil))
            } else {
              NSLog("[WorkReminder] Permission granted: %@", granted ? "YES" : "NO")
              result(granted)
            }
          }
        }

      case "registerActions":
        self?.registerNotificationCategories()
        result(nil)

      case "showNotification":
        NSLog("[WorkReminder] showNotification called")
        if let args = call.arguments as? [String: Any],
           let title = args["title"] as? String,
           let body = args["body"] as? String {
          let identifier = args["identifier"] as? String ?? "work_reminder"
          let categoryIdentifier = args["categoryIdentifier"] as? String ?? ""

          NSLog("[WorkReminder] Creating notification: id=%@, cat=%@, title=%@", identifier, categoryIdentifier, title)

          let content = UNMutableNotificationContent()
          content.title = title
          content.body = body
          content.sound = .default
          content.categoryIdentifier = categoryIdentifier

          let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
          UNUserNotificationCenter.current().add(request) { error in
            DispatchQueue.main.async {
              if let error = error {
                NSLog("[WorkReminder] Notification error: %@", error.localizedDescription)
                result(FlutterError(code: "NOTIFICATION_ERROR", message: error.localizedDescription, details: nil))
              } else {
                NSLog("[WorkReminder] Notification added successfully: %@", identifier)
                result(nil)
              }
            }
          }
        } else {
          NSLog("[WorkReminder] Bad args for showNotification")
          result(FlutterError(code: "BAD_ARGS", message: "Missing title or body", details: nil))
        }

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
