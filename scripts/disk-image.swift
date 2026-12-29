// Lays out the window that opens with Folio.dmg: Folio, an arrow to the
// Applications folder, and the steps for the first start, which macOS blocks.
//
//     swift scripts/disk-image.swift <mounted disk image>
//
// Finder keeps a window's layout in a hidden file, .DS_Store. It has no public
// way to write one without taking over the screen, so this writes the file itself.
import AppKit

let disk = URL(filePath: CommandLine.arguments[1])
let size = CGSize(width: 640, height: 500)
let icons = ["Applications": CGPoint(x: 460, y: 115), "Folio.app": CGPoint(x: 180, y: 115)]
let steps = [
    ("Drag Folio onto Applications.", "Then open it from there."),
    ("macOS blocks it the first time. Click Done.", "Folio is not registered with Apple, so macOS can’t verify it."),
    ("Open System Settings > Privacy & Security.", "Scroll down, click Open Anyway next to Folio, and confirm."),
]

// MARK: The picture

let picture = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
picture.size = size
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: picture)

func draw(_ text: String, _ font: NSFont, _ color: NSColor, at point: CGPoint) {
    (text as NSString).draw(at: point, withAttributes: [.font: font, .foregroundColor: color])
}

// The lowest 30 points stay empty: some people's Finder shows a bar there.
// Finder writes the names of the icons in black or white, depending on the
// Mac's appearance. Both can be read on this blue.
NSColor(srgbRed: 0.36, green: 0.51, blue: 0.72, alpha: 1).setFill()
CGRect(origin: .zero, size: size).fill()
NSColor(srgbRed: 0.10, green: 0.14, blue: 0.22, alpha: 1).setFill()
CGRect(x: 0, y: 0, width: size.width, height: 275).fill()

let arrow = NSBezierPath()
arrow.move(to: CGPoint(x: 275, y: size.height - 115))
arrow.line(to: CGPoint(x: 362, y: size.height - 115))
arrow.move(to: CGPoint(x: 345, y: size.height - 98))
arrow.line(to: CGPoint(x: 363, y: size.height - 115))
arrow.line(to: CGPoint(x: 345, y: size.height - 132))
arrow.lineWidth = 6
arrow.lineCapStyle = .round
arrow.lineJoinStyle = .round
NSColor.white.setStroke()
arrow.stroke()

for (index, step) in steps.enumerated() {
    let y = 208 - CGFloat(index) * 60
    NSColor.white.setFill()
    NSBezierPath(ovalIn: CGRect(x: 44, y: y + 4, width: 32, height: 32)).fill()
    draw("\(index + 1)", .boldSystemFont(ofSize: 17), .black, at: CGPoint(x: 55, y: y + 9))
    draw(step.0, .boldSystemFont(ofSize: 16), .white, at: CGPoint(x: 94, y: y + 19))
    draw(step.1, .systemFont(ofSize: 13), NSColor(white: 1, alpha: 0.8), at: CGPoint(x: 94, y: y))
}
draw("You do this only once. Folio updates itself afterwards.", .systemFont(ofSize: 13), NSColor(white: 1, alpha: 0.8), at: CGPoint(x: 94, y: 48))
let pictureFile = disk.appending(path: ".background.png")
try picture.representation(using: .png, properties: [:])!.write(to: pictureFile)

// MARK: The layout

func bytes(_ number: Int) -> Data { withUnsafeBytes(of: UInt32(number).bigEndian) { Data($0) } }
func name(_ text: String) -> Data { bytes(text.utf16.count) + text.data(using: .utf16BigEndian)! }
func blob(_ data: Data) -> Data { Data("blob".utf8) + bytes(data.count) + data }
func list(_ values: [String: Any]) throws -> Data { try PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0) }

/// Finder finds the picture through an old kind of file reference, an alias.
func alias(to file: URL) -> Data {
    typealias MakeRef = @convention(c) (UnsafePointer<CChar>, UnsafeMutableRawPointer, UnsafeMutableRawPointer?) -> Int32
    typealias NewAlias = @convention(c) (UnsafeRawPointer?, UnsafeRawPointer, UnsafeMutablePointer<UnsafeMutablePointer<UnsafeMutableRawPointer>?>) -> Int16
    typealias HandleSize = @convention(c) (UnsafeRawPointer) -> Int
    let library = dlopen("/System/Library/Frameworks/CoreServices.framework/CoreServices", RTLD_NOW)
    func function<T>(_ name: String, _: T.Type) -> T { unsafeBitCast(dlsym(library, name)!, to: T.self) }
    var ref = [UInt8](repeating: 0, count: 80)
    var handle: UnsafeMutablePointer<UnsafeMutableRawPointer>?
    precondition(function("FSPathMakeRef", MakeRef.self)(file.path, &ref, nil) == 0)
    precondition(function("FSNewAlias", NewAlias.self)(nil, ref, &handle) == 0)
    return Data(bytes: handle!.pointee, count: function("GetHandleSize", HandleSize.self)(handle!))
}

let window = try list(["WindowBounds": "{{200, 200}, {\(Int(size.width)), \(Int(size.height) + 28)}}", "ShowSidebar": false, "ShowToolbar": false,
                       "ShowStatusBar": false, "ShowPathbar": false, "ShowTabView": false, "ContainerShowSidebar": false])
let view = try list(["viewOptionsVersion": 1, "backgroundType": 2, "backgroundImageAlias": alias(to: pictureFile), "iconSize": 96.0, "textSize": 13.0,
                     "arrangeBy": "none", "gridSpacing": 100.0, "gridOffsetX": 0.0, "gridOffsetY": 0.0, "labelOnBottom": true,
                     "showIconPreview": true, "showItemInfo": false,
                     "backgroundColorRed": 1.0, "backgroundColorGreen": 1.0, "backgroundColorBlue": 1.0])
// Sorted by file name, then by the four letters.
var records = [name(".") + Data("bwsp".utf8) + blob(window), name(".") + Data("icvp".utf8) + blob(view),
               name(".") + Data("vSrnlong".utf8) + bytes(1)]
for (file, place) in icons.sorted(by: { $0.key < $1.key }) {
    records.append(name(file) + Data("Iloc".utf8) + blob(bytes(Int(place.x)) + bytes(Int(place.y)) + bytes(0xFFFF_FFFF) + bytes(0xFFFF_0000)))
}

// One page with the records, a header that points to it, and a table of the
// blocks. Every block starts at a multiple of its size, a power of two.
let page = bytes(0) + bytes(records.count) + records.reduce(Data(), +)
precondition(page.count <= 4096)
let header = bytes(2) + bytes(0) + bytes(records.count) + bytes(1) + bytes(4096)
var table = bytes(3) + bytes(0) + bytes(2048 | 11) + bytes(32 | 5) + bytes(4096 | 12) + Data(count: 253 * 4)
table += bytes(1) + Data([4]) + Data("DSDB".utf8) + bytes(1)
for power in 0..<32 {
    let isFree = (6...10).contains(power) || (13...30).contains(power)
    table += isFree ? bytes(1) + bytes(1 << power) : bytes(0)
}
var store = bytes(1) + Data("Bud1".utf8) + bytes(2048) + bytes(2048) + bytes(2048) + Data(count: 16)
for (offset, block) in [(32, header), (2048, table), (4096, page)] {
    store += Data(count: offset + 4 - store.count) + block
}
store += Data(count: 8192 + 4 - store.count)
try store.write(to: disk.appending(path: ".DS_Store"))
