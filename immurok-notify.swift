// Plays a sound and posts a notification when a HID device whose name starts with
// "immurok" connects to or disconnects from this Mac, and keeps a menu bar icon with
// a status dot: green while the device is connected, red while it is not.
// Relies on IOKit notifications, so it needs no Input Monitoring permission.
import AppKit
import IOKit

let namePrefix = "immurok"
let hostName = Host.current().localizedName ?? "this Mac"
let connectSound = "/System/Library/Sounds/Glass.aiff"
let disconnectSound = "/System/Library/Sounds/Basso.aiff"
let appPath = "/Applications/immurok.app"
// true: the immurok glyph with a dot in its corner. false: the dot alone, to sit next to the original icon.
let showGlyph = true

var present = Set<UInt64>()
var lastName = "immurok"
var armed = false

func productName(_ service: io_object_t) -> String? {
    IORegistryEntryCreateCFProperty(service, "Product" as CFString, kCFAllocatorDefault, 0)?
        .takeRetainedValue() as? String
}

func entryID(_ service: io_object_t) -> UInt64 {
    var id: UInt64 = 0
    IORegistryEntryGetRegistryEntryID(service, &id)
    return id
}

func launch(_ path: String, _ args: [String]) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    try? p.run()
}

func announce(connected: Bool) {
    launch("/usr/bin/afplay", [connected ? connectSound : disconnectSound])
    let message = connected ? "Connected to: \(hostName)" : "Disconnected from: \(hostName)"
    launch("/usr/bin/osascript", [
        "-e", "on run argv",
        "-e", "display notification (item 1 of argv) with title (item 2 of argv)",
        "-e", "end run",
        message, lastName,
    ])
    FileHandle.standardError.write("\(Date()) \(connected ? "connected" : "disconnected"): \(lastName)\n".data(using: .utf8)!)
}

// The glyph comes from the installed immurok app; without it only the dot is drawn.
func loadGlyph() -> NSImage? {
    let image = NSImage(size: NSSize(width: 18, height: 18))
    for suffix in ["", "@2x"] {
        let path = "\(appPath)/Contents/Resources/StatusBarIconTemplate\(suffix).png"
        guard let rep = NSImageRep(contentsOfFile: path) else { continue }
        rep.size = image.size
        image.addRepresentation(rep)
    }
    return image.representations.isEmpty ? nil : image
}

// The dot is coloured, so the icon cannot be a template image that the system tints:
// the glyph is tinted here, for a light or a dark menu bar.
func makeIcon(connected: Bool, appearance: NSAppearance) -> NSImage {
    let dark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    let dot: CGFloat = glyph == nil ? 9 : 7
    let size = NSSize(width: glyph == nil ? dot + 2 : 20, height: 18)
    let dotRect = glyph == nil
        ? NSRect(x: 1, y: (size.height - dot) / 2, width: dot, height: dot)
        : NSRect(x: size.width - dot, y: 0.5, width: dot, height: dot)
    let icon = NSImage(size: size)
    for scale in [1, 2] as [CGFloat] {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { continue }
        rep.size = size  // before creating the context, which takes its scale from it
        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { continue }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        appearance.performAsCurrentDrawingAppearance {
            if let glyph {
                let glyphRect = NSRect(origin: .zero, size: glyph.size)
                glyph.draw(in: glyphRect)
                (dark ? NSColor.white : NSColor.black).set()
                glyphRect.fill(using: .sourceIn)
                // Punch a gap between the glyph and the dot.
                context.compositingOperation = .destinationOut
                NSBezierPath(ovalIn: dotRect.insetBy(dx: -1.25, dy: -1.25)).fill()
                context.compositingOperation = .sourceOver
            }
            (connected ? NSColor.systemGreen : NSColor.systemRed).set()
            NSBezierPath(ovalIn: dotRect).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        icon.addRepresentation(rep)
    }
    return icon
}

final class MenuActions: NSObject {
    @objc func openApp() {
        NSWorkspace.shared.open(URL(fileURLWithPath: appPath))
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)

let glyph = showGlyph ? loadGlyph() : nil
let menuActions = MenuActions()
let stateItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
statusItem.autosaveName = "immurok-notify"
let menu = NSMenu()
menu.addItem(stateItem)
menu.addItem(.separator())
menu.addItem(withTitle: "Open immurok…", action: #selector(MenuActions.openApp), keyEquivalent: "")
    .target = menuActions
statusItem.menu = menu

var shownState = ""

func refreshStatusItem() {
    guard let button = statusItem.button else { return }
    let connected = !present.isEmpty
    let dark = button.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    let title = connected ? "\(lastName) — connected to: \(hostName)" : "\(lastName) — not connected"
    // The system reports menu bar appearance changes far more often than the bar really
    // changes, so redraw only when the icon would come out different.
    let state = "\(title)|\(dark)"
    guard state != shownState else { return }
    shownState = state
    button.image = makeIcon(connected: connected, appearance: button.effectiveAppearance)
    button.toolTip = title
    stateItem.title = title
}

// The menu bar changes appearance with the wallpaper, and the icon is tinted by hand.
let appearanceObservation = statusItem.button?.observe(\.effectiveAppearance) { _, _ in
    refreshStatusItem()
}

let onMatched: IOServiceMatchingCallback = { _, iterator in
    var becamePresent = false
    var service = IOIteratorNext(iterator)
    while service != 0 {
        if let name = productName(service), name.lowercased().hasPrefix(namePrefix) {
            if present.isEmpty { becamePresent = true }
            present.insert(entryID(service))
            lastName = name.replacingOccurrences(of: #"\s*\(\d+\)$"#, with: "", options: .regularExpression)
        }
        IOObjectRelease(service)
        service = IOIteratorNext(iterator)
    }
    refreshStatusItem()
    if becamePresent && armed { announce(connected: true) }
}

let onTerminated: IOServiceMatchingCallback = { _, iterator in
    var removed = false
    var service = IOIteratorNext(iterator)
    while service != 0 {
        if present.remove(entryID(service)) != nil { removed = true }
        IOObjectRelease(service)
        service = IOIteratorNext(iterator)
    }
    refreshStatusItem()
    if removed && present.isEmpty && armed { announce(connected: false) }
}

// Common modes, so the icon also updates while its menu is open.
let port = IONotificationPortCreate(kIOMainPortDefault)
CFRunLoopAddSource(CFRunLoopGetCurrent(),
                   IONotificationPortGetRunLoopSource(port).takeUnretainedValue(),
                   .commonModes)

var matchedIter: io_iterator_t = 0
var terminatedIter: io_iterator_t = 0
IOServiceAddMatchingNotification(port, kIOFirstMatchNotification,
                                 IOServiceMatching("IOHIDDevice"), onMatched, nil, &matchedIter)
IOServiceAddMatchingNotification(port, kIOTerminatedNotification,
                                 IOServiceMatching("IOHIDDevice"), onTerminated, nil, &terminatedIter)

// The first pass arms the iterators and records devices already connected, without announcing them.
onMatched(nil, matchedIter)
onTerminated(nil, terminatedIter)
armed = true
FileHandle.standardError.write("\(Date()) started on \(hostName), immurok present: \(!present.isEmpty)\n".data(using: .utf8)!)

app.run()
