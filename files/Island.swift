import SwiftUI
import AppKit
import AVFoundation
import CoreAudio
import IOKit.ps
import CoreMediaIO
import EventKit
import SQLite3
import WebKit
import AudioToolbox
import Carbon.HIToolbox

// MARK: - Tabs
enum Tab: String, CaseIterable {
    case music = "music.note"
    case calendar = "calendar"
    case weather = "cloud.sun.fill"
    case markets = "chart.line.uptrend.xyaxis"
    case timer = "timer"
    case focus = "target"
    case stopwatch = "stopwatch"
    case camera = "camera"
    case pets = "pawprint.fill"
    case airdrop = "square.and.arrow.up"
    case clipboard = "doc.on.clipboard"
    case ai = "sparkles"
    case notes = "note.text"
    case settings = "gearshape.fill"
    case palette = "command"    // opened with Option+Space, not shown in the tab bar
    case calls = "phone.fill"   // hidden tab, kept for the call HUD code

    var label: String {
        switch self {
        case .music: return "Music"
        case .calendar: return "Cal"
        case .weather: return "Weather"
        case .markets: return "Stocks"
        case .timer: return "Timer"
        case .focus: return "Focus"
        case .stopwatch: return "Watch"
        case .camera: return "Camera"
        case .pets: return "Pets"
        case .airdrop: return "AirDrop"
        case .clipboard: return "Clips"
        case .ai: return "AI"
        case .notes: return "Notes"
        case .settings: return "Prefs"
        case .palette: return "Search"
        case .calls: return "Calls"
        }
    }
}

// MARK: - Incoming Call Model
struct ActiveCall: Equatable {
    let appName: String
    let caller: String
    let subtitle: String
    let bundleID: String?
    let isIncoming: Bool
}

// MARK: - Pet Roster & Custom Sprite Loader
enum PetKind: String, CaseIterable, Identifiable {
    case cat, dog, fox, bunny, duck, panda, custom
    var id: String { rawValue }

    var title: String {
        switch self {
        case .cat: return "Calico Cat"
        case .dog: return "Golden Corgi"
        case .fox: return "Red Fox"
        case .bunny: return "Lop Bunny"
        case .duck: return "Mallard Duck"
        case .panda: return "Red Panda"
        case .custom: return "Custom Sprite"
        }
    }

    var badge: String {
        switch self {
        case .cat: return "🐱"
        case .dog: return "🐶"
        case .fox: return "🦊"
        case .bunny: return "🐰"
        case .duck: return "🦆"
        case .panda: return "🦝"
        case .custom: return "✨"
        }
    }

    var tagline: String {
        switch self {
        case .cat: return "cat.gif / built-in vector"
        case .dog: return "dog.gif / built-in vector"
        case .fox: return "fox.gif / built-in vector"
        case .bunny: return "bunny.gif / built-in vector"
        case .duck: return "duck.gif / built-in vector"
        case .panda: return "panda.gif / built-in vector"
        case .custom: return "Drop custom.gif or .png!"
        }
    }

    static var petsDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures/IslandPets")
    }

    func customSpriteURL() -> URL? {
        let dir = Self.petsDirectory
        for ext in ["gif", "png", "webp", "apng", "jpg"] {
            let url = dir.appendingPathComponent("\(rawValue).\(ext)")
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return nil
    }
}

struct AnimatedPetSprite: NSViewRepresentable {
    let url: URL
    let facingRight: Bool

    func makeNSView(context: Context) -> NSImageView {
        let iv = NSImageView()
        iv.imageScaling = .scaleProportionallyUpOrDown
        iv.animates = true
        iv.canDrawSubviewsIntoLayer = true
        iv.wantsLayer = true
        iv.image = NSImage(contentsOf: url)
        return iv
    }

    func updateNSView(_ nsView: NSImageView, context: Context) {
        if nsView.image == nil {
            nsView.image = NSImage(contentsOf: url)
        }
        nsView.animates = true
    }
}

// MARK: - Universal Media Bridge
final class UniversalMedia {
    typealias RegisterFn = @convention(c) (DispatchQueue) -> Void
    typealias GetInfoFn = @convention(c) (DispatchQueue, @escaping ([String: Any]) -> Void) -> Void
    typealias SendCmdFn = @convention(c) (UInt32, UnsafeMutableRawPointer?) -> Bool

    private let getInfo: GetInfoFn?
    private let sendCmd: SendCmdFn?

    init() {
        let path = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"
        if let handle = dlopen(path, RTLD_NOW) {
            if let regSym = dlsym(handle, "MRMediaRemoteRegisterForNowPlayingNotifications") {
                let reg = unsafeBitCast(regSym, to: RegisterFn.self)
                reg(DispatchQueue.global(qos: .utility))
            }
            if let sym = dlsym(handle, "MRMediaRemoteGetNowPlayingInfo") {
                getInfo = unsafeBitCast(sym, to: GetInfoFn.self)
            } else { getInfo = nil }
            if let sym = dlsym(handle, "MRMediaRemoteSendCommand") {
                sendCmd = unsafeBitCast(sym, to: SendCmdFn.self)
            } else { sendCmd = nil }
        } else {
            getInfo = nil
            sendCmd = nil
        }
    }

    func send(_ command: UInt32) -> Bool {
        sendCmd?(command, nil) ?? false
    }

    func fetchNowPlaying(completion: @escaping ([String: Any]) -> Void) {
        if let getInfo {
            getInfo(DispatchQueue.global(qos: .userInitiated)) { info in
                completion(info)
            }
        } else {
            completion([:])
        }
    }
}

// MARK: - Frosted Glass & Notch Contour
struct GlassBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

struct NotchContour: Shape {
    var topShoulder: CGFloat = 14
    var bottomRadius: CGFloat = 26

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width
        let h = rect.height
        let s = min(topShoulder, w * 0.12)
        let r = min(bottomRadius, h * 0.45)

        p.move(to: CGPoint(x: 0, y: 0))
        p.addQuadCurve(to: CGPoint(x: s, y: s), control: CGPoint(x: s, y: 0))
        p.addLine(to: CGPoint(x: s, y: h - r))
        p.addQuadCurve(to: CGPoint(x: s + r, y: h), control: CGPoint(x: s, y: h))
        p.addLine(to: CGPoint(x: w - s - r, y: h))
        p.addQuadCurve(to: CGPoint(x: w - s, y: h - r), control: CGPoint(x: w - s, y: h))
        p.addLine(to: CGPoint(x: w - s, y: s))
        p.addQuadCurve(to: CGPoint(x: w, y: 0), control: CGPoint(x: w - s, y: 0))
        p.closeSubpath()
        return p
    }
}

struct TriangleShape: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
        }
    }
}

// MARK: - Lifelike Full-Body Shaded Pets
struct PetAvatar: View {
    let kind: PetKind
    let time: Date
    var scale: CGFloat = 1.0
    var facingRight: Bool = true
    var isMoving: Bool = false

    var body: some View {
        let t = time.timeIntervalSince1970
        let stride = isMoving ? sin(t * 16.0) * 3.5 : 0.0
        let blink = Int(t * 3.5) % 24 == 0

        ZStack(alignment: .bottom) {
            // Soft realistic ambient ground shadow
            Ellipse()
                .fill(Color.black.opacity(0.38))
                .frame(width: 30, height: 6)
                .blur(radius: 1.5)
                .offset(y: 2)

            if let spriteURL = kind.customSpriteURL() {
                AnimatedPetSprite(url: spriteURL, facingRight: facingRight)
                    .frame(width: 40, height: 36)
            } else {
                switch kind {
                case .cat:
                    RealisticCat(t: t, blink: blink, stride: stride)
                case .dog:
                    RealisticCorgi(t: t, blink: blink, stride: stride)
                case .fox:
                    RealisticFox(t: t, blink: blink, stride: stride)
                case .bunny:
                    RealisticBunny(t: t, blink: blink, stride: stride)
                case .duck:
                    RealisticDuck(t: t, blink: blink, stride: stride)
                case .panda:
                    RealisticRedPanda(t: t, blink: blink, stride: stride)
                case .custom:
                    RealisticCat(t: t, blink: blink, stride: stride)
                        .hueRotation(.degrees(190))
                }
            }
        }
        .scaleEffect(x: facingRight ? scale : -scale, y: scale)
        .frame(width: 44 * scale, height: 38 * scale)
    }
}

struct GlossyEye: View {
    let iris: Color
    let blink: Bool
    var size: CGFloat = 4.6

    var body: some View {
        if blink {
            Capsule()
                .fill(Color(white: 0.12))
                .frame(width: size + 1, height: 1.4)
        } else {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [iris, Color.black], center: .center, startRadius: 0.5, endRadius: size * 0.6))
                    .frame(width: size, height: size)
                Circle()
                    .fill(Color.black)
                    .frame(width: size * 0.52, height: size * 0.62)
                // Dual specular catchlights for lifelike wet eye look
                Circle()
                    .fill(Color.white)
                    .frame(width: size * 0.34, height: size * 0.34)
                    .offset(x: -size * 0.16, y: -size * 0.18)
                Circle()
                    .fill(Color.white.opacity(0.75))
                    .frame(width: size * 0.18, height: size * 0.18)
                    .offset(x: size * 0.16, y: size * 0.16)
            }
        }
    }
}

struct RealisticCat: View {
    let t: Double
    let blink: Bool
    let stride: Double

    var body: some View {
        let tailWag = sin(t * 3.0) * 14
        let breathe = sin(t * 2.8) * 0.03

        ZStack {
            // Curled, tapered furry tail
            Path { p in
                p.move(to: CGPoint(x: 8, y: 24))
                p.addCurve(to: CGPoint(x: 1, y: 10), control1: CGPoint(x: -1, y: 24), control2: CGPoint(x: -3, y: 14))
            }
            .stroke(
                LinearGradient(colors: [Color(red: 0.85, green: 0.45, blue: 0.15), Color(red: 0.98, green: 0.68, blue: 0.32)], startPoint: .bottom, endPoint: .top),
                style: StrokeStyle(lineWidth: 4.5, lineCap: .round)
            )
            .rotationEffect(.degrees(tailWag), anchor: UnitPoint(x: 0.2, y: 0.8))

            // Back & Front Paws
            Capsule().fill(Color.white).frame(width: 5, height: 8).offset(x: -6 + stride, y: 11)
            Capsule().fill(Color(red: 0.96, green: 0.62, blue: 0.28)).frame(width: 5, height: 8).offset(x: 5 - stride, y: 11)

            // Plump shaded body + cream chest ruff
            Ellipse()
                .fill(LinearGradient(colors: [Color(red: 0.98, green: 0.64, blue: 0.28), Color(red: 0.78, green: 0.38, blue: 0.12)], startPoint: .top, endPoint: .bottom))
                .frame(width: 22, height: 17)
                .offset(x: -1, y: 5)
            Ellipse()
                .fill(Color(white: 0.96))
                .frame(width: 11, height: 11)
                .offset(x: 6, y: 5)

            // Head with outer + pink inner ears
            ZStack {
                HStack(spacing: 9) {
                    TriangleShape().fill(Color(red: 0.86, green: 0.44, blue: 0.14)).frame(width: 9, height: 10)
                        .overlay(TriangleShape().fill(Color.pink.opacity(0.65)).frame(width: 5, height: 6).offset(y: 1))
                    TriangleShape().fill(Color(red: 0.28, green: 0.24, blue: 0.22)).frame(width: 9, height: 10)
                        .overlay(TriangleShape().fill(Color.pink.opacity(0.65)).frame(width: 5, height: 6).offset(y: 1))
                }.offset(x: 1, y: -9)

                Ellipse()
                    .fill(RadialGradient(colors: [Color(red: 0.99, green: 0.68, blue: 0.34), Color(red: 0.82, green: 0.42, blue: 0.14)], center: .topLeading, startRadius: 2, endRadius: 15))
                    .frame(width: 23, height: 19)

                // Calico dark patch over left eye
                Circle()
                    .fill(Color(red: 0.22, green: 0.19, blue: 0.18))
                    .frame(width: 9, height: 8)
                    .offset(x: -5, y: -3)

                // White muzzle
                Ellipse().fill(Color(white: 0.97)).frame(width: 11, height: 7).offset(x: 3, y: 4)

                // Glossy emerald-gold eyes
                HStack(spacing: 6) {
                    GlossyEye(iris: Color(red: 0.35, green: 0.78, blue: 0.35), blink: blink, size: 4.5)
                    GlossyEye(iris: Color(red: 0.35, green: 0.78, blue: 0.35), blink: blink, size: 4.5)
                }.offset(x: 2, y: -1)

                // Pink nose + delicate whiskers
                TriangleShape().fill(Color.pink).frame(width: 3.5, height: 2.5).rotationEffect(.degrees(180)).offset(x: 3.5, y: 2.5)
                HStack(spacing: 11) {
                    VStack(spacing: 1.5) {
                        Capsule().fill(Color.white.opacity(0.75)).frame(width: 6, height: 0.6).rotationEffect(.degrees(8))
                        Capsule().fill(Color.white.opacity(0.75)).frame(width: 6, height: 0.6).rotationEffect(.degrees(-8))
                    }
                    VStack(spacing: 1.5) {
                        Capsule().fill(Color.white.opacity(0.75)).frame(width: 6, height: 0.6).rotationEffect(.degrees(-8))
                        Capsule().fill(Color.white.opacity(0.75)).frame(width: 6, height: 0.6).rotationEffect(.degrees(8))
                    }
                }.offset(x: 3, y: 4)
            }
            .offset(x: 5, y: -4)
            .scaleEffect(y: 1.0 + breathe)
        }
        .frame(width: 40, height: 34)
    }
}

struct RealisticCorgi: View {
    let t: Double
    let blink: Bool
    let stride: Double

    var body: some View {
        let hop = abs(sin(t * 5.5)) * 2.0
        let pant = Int(t * 7) % 2 == 0

        ZStack {
            // Cute stubby tail wag
            Circle()
                .fill(Color(red: 0.92, green: 0.64, blue: 0.28))
                .frame(width: 6, height: 6)
                .offset(x: -13, y: 3 + sin(t * 14) * 1.5)

            // Short Corgi paws
            Capsule().fill(Color.white).frame(width: 5.5, height: 7).offset(x: -7 + stride, y: 11)
            Capsule().fill(Color.white).frame(width: 5.5, height: 7).offset(x: 6 - stride, y: 11)

            // Golden-tan torso + white fluffy collar
            Ellipse()
                .fill(LinearGradient(colors: [Color(red: 0.95, green: 0.68, blue: 0.30), Color(red: 0.76, green: 0.45, blue: 0.16)], startPoint: .top, endPoint: .bottom))
                .frame(width: 24, height: 16)
                .offset(x: -1, y: 5)
            Ellipse().fill(Color.white).frame(width: 12, height: 12).offset(x: 7, y: 5)

            // Corgi Head
            ZStack {
                HStack(spacing: 10) {
                    Ellipse().fill(Color(red: 0.86, green: 0.54, blue: 0.20)).frame(width: 7, height: 12)
                        .overlay(Ellipse().fill(Color.pink.opacity(0.55)).frame(width: 4, height: 8))
                        .rotationEffect(.degrees(-14))
                    Ellipse().fill(Color(red: 0.86, green: 0.54, blue: 0.20)).frame(width: 7, height: 12)
                        .overlay(Ellipse().fill(Color.pink.opacity(0.55)).frame(width: 4, height: 8))
                        .rotationEffect(.degrees(14))
                }.offset(x: 1, y: -10)

                Ellipse()
                    .fill(RadialGradient(colors: [Color(red: 0.96, green: 0.70, blue: 0.32), Color(red: 0.80, green: 0.48, blue: 0.18)], center: .top, startRadius: 2, endRadius: 15))
                    .frame(width: 23, height: 19)

                // White blaze + cheeks
                Capsule().fill(Color.white).frame(width: 3.5, height: 11).offset(x: 3, y: -2)
                Ellipse().fill(Color.white).frame(width: 14, height: 8).offset(x: 3, y: 4)

                HStack(spacing: 6) {
                    GlossyEye(iris: Color(red: 0.38, green: 0.22, blue: 0.10), blink: blink, size: 4.5)
                    GlossyEye(iris: Color(red: 0.38, green: 0.22, blue: 0.10), blink: blink, size: 4.5)
                }.offset(x: 2.5, y: -1.5)

                // Panting pink tongue + glossy black nose
                Capsule().fill(Color(red: 0.98, green: 0.45, blue: 0.55)).frame(width: 4, height: pant ? 6 : 3.5).offset(x: 4, y: 7)
                Ellipse().fill(Color.black).frame(width: 4.5, height: 3.2).offset(x: 4, y: 2.5)
                    .overlay(Circle().fill(Color.white.opacity(0.6)).frame(width: 1.2, height: 1.2).offset(x: 3, y: 2))
            }
            .offset(x: 6, y: -4 - hop)
        }
        .frame(width: 40, height: 34)
    }
}

struct RealisticFox: View {
    let t: Double
    let blink: Bool
    let stride: Double

    var body: some View {
        let sway = sin(t * 3.5) * 10

        ZStack {
            // Luxurious white-tipped brush tail
            ZStack {
                Ellipse()
                    .fill(LinearGradient(colors: [Color(red: 0.92, green: 0.34, blue: 0.10), Color(red: 0.72, green: 0.22, blue: 0.06)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 18, height: 9)
                Circle().fill(Color.white).frame(width: 7, height: 7).offset(x: -6)
            }
            .offset(x: -13, y: 5)
            .rotationEffect(.degrees(sway))

            // Dark charcoal fox stockings (paws)
            Capsule().fill(Color(white: 0.16)).frame(width: 4.5, height: 8).offset(x: -6 + stride, y: 11)
            Capsule().fill(Color(white: 0.16)).frame(width: 4.5, height: 8).offset(x: 6 - stride, y: 11)

            // Sleek russet body
            Ellipse()
                .fill(LinearGradient(colors: [Color(red: 0.94, green: 0.38, blue: 0.12), Color(red: 0.74, green: 0.24, blue: 0.06)], startPoint: .top, endPoint: .bottom))
                .frame(width: 22, height: 15)
                .offset(x: -1, y: 5)
            Ellipse().fill(Color.white).frame(width: 10, height: 10).offset(x: 6, y: 5)

            // Fox Head
            ZStack {
                HStack(spacing: 9) {
                    TriangleShape().fill(Color(white: 0.16)).frame(width: 8, height: 11)
                        .overlay(TriangleShape().fill(Color.white.opacity(0.8)).frame(width: 4, height: 6).offset(y: 1))
                    TriangleShape().fill(Color(white: 0.16)).frame(width: 8, height: 11)
                        .overlay(TriangleShape().fill(Color.white.opacity(0.8)).frame(width: 4, height: 6).offset(y: 1))
                }.offset(x: 1, y: -9)

                Ellipse()
                    .fill(RadialGradient(colors: [Color(red: 0.96, green: 0.42, blue: 0.14), Color(red: 0.76, green: 0.26, blue: 0.08)], center: .top, startRadius: 2, endRadius: 14))
                    .frame(width: 22, height: 18)

                // White cheek ruffs
                Ellipse().fill(Color.white).frame(width: 10, height: 7).offset(x: -2, y: 4)
                Ellipse().fill(Color.white).frame(width: 10, height: 7).offset(x: 6, y: 4)

                HStack(spacing: 6) {
                    GlossyEye(iris: Color(red: 0.85, green: 0.55, blue: 0.10), blink: blink, size: 4.2)
                    GlossyEye(iris: Color(red: 0.85, green: 0.55, blue: 0.10), blink: blink, size: 4.2)
                }.offset(x: 2.5, y: -1)

                Circle().fill(Color.black).frame(width: 3.8, height: 3.2).offset(x: 4.5, y: 3)
            }
            .offset(x: 6, y: -4)
        }
        .frame(width: 42, height: 34)
    }
}

struct RealisticBunny: View {
    let t: Double
    let blink: Bool
    let stride: Double

    var body: some View {
        let bounce = abs(sin(t * 4.5)) * 2.5
        let earTilt = Int(t * 5) % 15 == 0 ? 18.0 : 5.0

        ZStack {
            // Fluffy cotton tail
            Circle().fill(Color.white).frame(width: 7, height: 7).offset(x: -11, y: 6)

            // Soft hind & front paws
            Ellipse().fill(Color(white: 0.92)).frame(width: 7, height: 4.5).offset(x: -5 + stride, y: 12)
            Capsule().fill(Color(white: 0.96)).frame(width: 4.5, height: 7).offset(x: 5 - stride, y: 11)

            // Plump bunny body
            Ellipse()
                .fill(RadialGradient(colors: [Color.white, Color(white: 0.84)], center: .topLeading, startRadius: 2, endRadius: 16))
                .frame(width: 21, height: 16)
                .offset(x: -1, y: 5)

            // Bunny Head + Long Shaded Ears
            ZStack {
                HStack(spacing: 5) {
                    Capsule().fill(Color(white: 0.94)).frame(width: 5.5, height: 15)
                        .overlay(Capsule().fill(Color.pink.opacity(0.45)).frame(width: 2.5, height: 10))
                        .rotationEffect(.degrees(-earTilt))
                    Capsule().fill(Color(white: 0.94)).frame(width: 5.5, height: 15)
                        .overlay(Capsule().fill(Color.pink.opacity(0.45)).frame(width: 2.5, height: 10))
                        .rotationEffect(.degrees(6))
                }.offset(x: 0, y: -12)

                Ellipse()
                    .fill(RadialGradient(colors: [Color.white, Color(white: 0.85)], center: .top, startRadius: 2, endRadius: 14))
                    .frame(width: 20, height: 17)

                HStack(spacing: 6) {
                    GlossyEye(iris: Color(red: 0.35, green: 0.22, blue: 0.18), blink: blink, size: 4.3)
                    GlossyEye(iris: Color(red: 0.35, green: 0.22, blue: 0.18), blink: blink, size: 4.3)
                }.offset(x: 2, y: -1)

                Circle().fill(Color.pink).frame(width: 3.5, height: 2.5).offset(x: 4, y: 2.5)
            }
            .offset(x: 5, y: -4 - bounce)
        }
        .frame(width: 40, height: 36)
    }
}

struct RealisticDuck: View {
    let t: Double
    let blink: Bool
    let stride: Double

    var body: some View {
        let waddle = sin(t * 7.0) * 5

        ZStack {
            // Webbed orange feet
            Ellipse().fill(Color.orange).frame(width: 7, height: 3.5).offset(x: -3 + stride, y: 12)
            Ellipse().fill(Color.orange).frame(width: 7, height: 3.5).offset(x: 3 - stride, y: 12)

            // Plumage body with wing detail
            Ellipse()
                .fill(LinearGradient(colors: [Color(white: 0.88), Color(red: 0.62, green: 0.56, blue: 0.50)], startPoint: .top, endPoint: .bottom))
                .frame(width: 23, height: 15)
                .offset(x: -2, y: 5)
            Ellipse()
                .fill(Color(red: 0.48, green: 0.42, blue: 0.38))
                .frame(width: 13, height: 8)
                .offset(x: -3, y: 4)

            // Iridescent emerald Mallard head + white neck ring
            ZStack {
                Capsule().fill(Color.white).frame(width: 11, height: 2.5).offset(y: 7)
                Circle()
                    .fill(RadialGradient(colors: [Color(red: 0.12, green: 0.68, blue: 0.42), Color(red: 0.04, green: 0.32, blue: 0.22)], center: .topLeading, startRadius: 1, endRadius: 11))
                    .frame(width: 15, height: 15)
                Ellipse()
                    .fill(LinearGradient(colors: [Color(red: 1.0, green: 0.82, blue: 0.15), Color.orange], startPoint: .top, endPoint: .bottom))
                    .frame(width: 10, height: 4.5)
                    .offset(x: 8, y: 2)
                GlossyEye(iris: Color(red: 0.25, green: 0.15, blue: 0.05), blink: blink, size: 3.8)
                    .offset(x: 2.5, y: -1.5)
            }
            .offset(x: 6, y: -5)
        }
        .rotationEffect(.degrees(waddle))
        .frame(width: 40, height: 34)
    }
}

struct RealisticRedPanda: View {
    let t: Double
    let blink: Bool
    let stride: Double

    var body: some View {
        let sway = sin(t * 3.0) * 8

        ZStack {
            // Ringed fluffy tail
            ZStack {
                Capsule()
                    .fill(Color(red: 0.76, green: 0.28, blue: 0.12))
                    .frame(width: 18, height: 8)
                HStack(spacing: 3) {
                    Capsule().fill(Color(red: 0.38, green: 0.12, blue: 0.05)).frame(width: 2.5, height: 7)
                    Capsule().fill(Color(red: 0.38, green: 0.12, blue: 0.05)).frame(width: 2.5, height: 7)
                    Capsule().fill(Color(red: 0.38, green: 0.12, blue: 0.05)).frame(width: 2.5, height: 7)
                }
            }
            .offset(x: -13, y: 5)
            .rotationEffect(.degrees(sway))

            // Dark espresso paws
            Capsule().fill(Color(red: 0.18, green: 0.08, blue: 0.05)).frame(width: 5.5, height: 8).offset(x: -6 + stride, y: 11)
            Capsule().fill(Color(red: 0.18, green: 0.08, blue: 0.05)).frame(width: 5.5, height: 8).offset(x: 6 - stride, y: 11)

            // Chestnut body
            Ellipse()
                .fill(LinearGradient(colors: [Color(red: 0.82, green: 0.32, blue: 0.14), Color(red: 0.45, green: 0.14, blue: 0.06)], startPoint: .top, endPoint: .bottom))
                .frame(width: 23, height: 16)
                .offset(x: -1, y: 5)

            // Red Panda Head with white eyebrows & cheek markings
            ZStack {
                HStack(spacing: 12) {
                    Circle().fill(Color.white).frame(width: 8, height: 8)
                        .overlay(Circle().fill(Color(red: 0.55, green: 0.20, blue: 0.08)).frame(width: 4.5, height: 4.5))
                    Circle().fill(Color.white).frame(width: 8, height: 8)
                        .overlay(Circle().fill(Color(red: 0.55, green: 0.20, blue: 0.08)).frame(width: 4.5, height: 4.5))
                }.offset(x: 1, y: -8.5)

                Ellipse()
                    .fill(RadialGradient(colors: [Color(red: 0.86, green: 0.36, blue: 0.16), Color(red: 0.62, green: 0.22, blue: 0.08)], center: .top, startRadius: 2, endRadius: 15))
                    .frame(width: 23, height: 19)

                // White eyebrows + muzzle
                HStack(spacing: 6) {
                    Capsule().fill(Color.white).frame(width: 4, height: 2)
                    Capsule().fill(Color.white).frame(width: 4, height: 2)
                }.offset(x: 2.5, y: -4.5)
                Ellipse().fill(Color.white).frame(width: 12, height: 8).offset(x: 3, y: 3.5)

                HStack(spacing: 6) {
                    GlossyEye(iris: Color(red: 0.25, green: 0.12, blue: 0.06), blink: blink, size: 4.3)
                    GlossyEye(iris: Color(red: 0.25, green: 0.12, blue: 0.06), blink: blink, size: 4.3)
                }.offset(x: 2.5, y: -1)

                Circle().fill(Color.black).frame(width: 3.8, height: 3.2).offset(x: 4, y: 2.5)
            }
            .offset(x: 5, y: -4)
        }
        .frame(width: 42, height: 34)
    }
}

// MARK: - Full-Screen Desktop Pet Playground Overlay
struct DesktopPlaygroundView: View {
    @ObservedObject var m: Model

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if m.playtimeActive {
                    VStack(spacing: 4) {
                        PetAvatar(kind: m.companionPet, time: m.now, scale: 2.1, facingRight: m.petFacingRight, isMoving: true)
                        Text("\(m.companionPet.title) • Press ESC to recall")
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.25), lineWidth: 1))
                            .foregroundColor(.white)
                    }
                    .position(
                        x: min(max(80, m.petScreenPos.x), geo.size.width - 80),
                        y: min(max(80, geo.size.height - m.petScreenPos.y), geo.size.height - 70)
                    )
                    .shadow(color: .black.opacity(0.45), radius: 10, y: 5)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .ignoresSafeArea()
    }
}

// All AppleScript runs on these two serial queues, never on the main thread and never
// more than one at a time. Every script also carries its own timeout.
enum Script {
    static let poll = DispatchQueue(label: "island.script.poll", qos: .utility)
    static let action = DispatchQueue(label: "island.script.action", qos: .userInitiated)

    @discardableResult
    static func runNow(_ source: String) -> NSAppleEventDescriptor? {
        var err: NSDictionary?
        let r = NSAppleScript(source: source)?.executeAndReturnError(&err)
        return err == nil ? r : nil
    }

    static func fire(_ source: String, then: (() -> Void)? = nil) {
        action.async {
            runNow(source)
            if let then { DispatchQueue.main.async(execute: then) }
        }
    }
}

struct NativeTrack {
    let player: String
    let title: String
    let artist: String
    let playing: Bool
    let position: Double
    let duration: Double
    var art: NSImage?
    var artURL: URL?
}

final class MediaReplyBox { var done = false }

// A 24 px copy of the cover: stretched and smoothed it makes a soft colour glow for free.
func tinyImage(_ img: NSImage) -> NSImage {
    let size = NSSize(width: 24, height: 24)
    let out = NSImage(size: size)
    out.lockFocus()
    img.draw(in: NSRect(origin: .zero, size: size), from: .zero, operation: .copy, fraction: 1)
    out.unlockFocus()
    return out
}

struct CitySuggestion: Identifiable {
    let id: String
    let name: String
    let detail: String
    let lat: Double
    let lon: Double
}

struct WeatherDay: Identifiable {
    let id: Int
    let date: Date
    let code: Int
    let hi: Double
    let lo: Double
}

func weatherSymbol(_ code: Int, _ day: Bool) -> String {
    switch code {
    case 0: return day ? "sun.max.fill" : "moon.stars.fill"
    case 1, 2: return day ? "cloud.sun.fill" : "cloud.moon.fill"
    case 3: return "cloud.fill"
    case 45, 48: return "cloud.fog.fill"
    case 51...57: return "cloud.drizzle.fill"
    case 61...67: return "cloud.rain.fill"
    case 71...77, 85, 86: return "cloud.snow.fill"
    case 80...82: return "cloud.heavyrain.fill"
    case 95...99: return "cloud.bolt.rain.fill"
    default: return "cloud.fill"
    }
}

func weatherText(_ code: Int) -> String {
    switch code {
    case 0: return "Clear"
    case 1, 2: return "Partly cloudy"
    case 3: return "Cloudy"
    case 45, 48: return "Foggy"
    case 51...57: return "Drizzle"
    case 61...67: return "Rain"
    case 71...77, 85, 86: return "Snow"
    case 80...82: return "Showers"
    case 95...99: return "Thunderstorm"
    default: return "Cloudy"
    }
}

struct WeatherInfo {
    let temp: Double
    let feels: Double
    let code: Int
    let isDay: Bool
    let hi: Double
    let lo: Double
    let hourly: [Double]
    let days: [WeatherDay]
    var symbol: String { weatherSymbol(code, isDay) }
    var summary: String { weatherText(code) }
}

struct VinylArt: View {
    let art: NSImage?
    let accent: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { ctx in
            ZStack {
                Circle().fill(Color(white: 0.2))
                if let art {
                    Image(nsImage: art).resizable().scaledToFill()
                } else {
                    Image(systemName: "music.note").font(.system(size: 9)).foregroundColor(accent)
                }
            }
            .frame(width: 22, height: 22)
            .clipShape(Circle())
            .overlay(Circle().stroke(accent.opacity(0.75), lineWidth: 1.2))
            .rotationEffect(.degrees(ctx.date.timeIntervalSinceReferenceDate * 24))
        }
        .frame(width: 22, height: 22)
    }
}

struct WaveBars: View {
    let accent: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { ctx in
            HStack(spacing: 2) {
                ForEach(0..<4, id: \.self) { idx in
                    let wave = abs(sin(ctx.date.timeIntervalSinceReferenceDate * 6 + Double(idx))) * 9 + 3
                    RoundedRectangle(cornerRadius: 1).fill(accent).frame(width: 2.5, height: wave)
                }
            }
        }
    }
}

struct AnimatedSmiley: View {
    let stamp: Date
    let color: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: Date().timeIntervalSince(stamp) > 1.3)) { ctx in
            FaceSmiley(progress: min(1, max(0, ctx.date.timeIntervalSince(stamp))), color: color)
        }
        .frame(width: 19, height: 19)
    }
}

// Live weather backdrop: sun rays, stars, drifting clouds, rain and drops on glass, snowfall, fog, lightning.
struct WeatherScene: View {
    let code: Int
    let isDay: Bool

    private func rnd(_ i: Int, _ salt: Double) -> Double {
        let x = sin(Double(i) * 12.9898 + salt * 78.233) * 43758.5453
        return x - floor(x)
    }

    private var isStorm: Bool { (95...99).contains(code) }
    private var isRain: Bool { (51...67).contains(code) || (80...82).contains(code) || isStorm }
    private var isSnow: Bool { (71...77).contains(code) || code == 85 || code == 86 }
    private var isFog: Bool { code == 45 || code == 48 }
    private var showSun: Bool { code <= 2 && isDay }
    private var showStars: Bool { code <= 2 && !isDay }
    private var cloudy: Bool { code >= 1 }

    private var tint: [Color] {
        if isStorm { return [Color(red: 0.16, green: 0.14, blue: 0.30).opacity(0.65), Color.clear] }
        if isRain { return [Color(red: 0.12, green: 0.22, blue: 0.40).opacity(0.55), Color.clear] }
        if isSnow { return [Color(red: 0.55, green: 0.65, blue: 0.80).opacity(0.28), Color.clear] }
        if isFog { return [Color.white.opacity(0.12), Color.clear] }
        if showSun { return [Color(red: 1.0, green: 0.62, blue: 0.20).opacity(0.38), Color.clear] }
        if showStars { return [Color(red: 0.10, green: 0.14, blue: 0.35).opacity(0.55), Color.clear] }
        return [Color(white: 0.5).opacity(0.18), Color.clear]
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: tint, startPoint: .top, endPoint: .bottom)
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { ctx in
                Canvas { gc, size in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    if showSun { sun(&gc, size, t) }
                    if showStars { stars(&gc, size, t) }
                    if cloudy { clouds(&gc, size, t) }
                    if isFog { fog(&gc, size, t) }
                    if isRain { rain(&gc, size, t) }
                    if isSnow { snow(&gc, size, t) }
                    if isStorm { lightning(&gc, size, t) }
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func sun(_ gc: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let c = CGPoint(x: size.width - 78, y: 64)
        let glow = Path(ellipseIn: CGRect(x: c.x - 170, y: c.y - 170, width: 340, height: 340))
        gc.fill(glow, with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.8, blue: 0.35).opacity(0.5), Color.clear]),
                                            center: c, startRadius: 0, endRadius: 170))
        for k in 0..<14 {
            let a = t * 0.18 + Double(k) * Double.pi / 7
            let r1 = 34.0
            let r2 = 52.0 + 8.0 * sin(t * 2 + Double(k))
            var p = Path()
            p.move(to: CGPoint(x: c.x + cos(a) * r1, y: c.y + sin(a) * r1))
            p.addLine(to: CGPoint(x: c.x + cos(a) * r2, y: c.y + sin(a) * r2))
            gc.stroke(p, with: .color(Color(red: 1, green: 0.88, blue: 0.5).opacity(0.5)),
                      style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
        }
        let disc = Path(ellipseIn: CGRect(x: c.x - 24, y: c.y - 24, width: 48, height: 48))
        gc.fill(disc, with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.95, blue: 0.7), Color(red: 1, green: 0.7, blue: 0.2)]),
                                            center: c, startRadius: 0, endRadius: 26))
    }

    private func stars(_ gc: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        for i in 0..<34 {
            let x = rnd(i, 1) * size.width
            let y = rnd(i, 2) * size.height * 0.7
            let twinkle = 0.25 + 0.65 * abs(sin(t * (0.8 + rnd(i, 3)) + Double(i)))
            let r = 0.8 + rnd(i, 4) * 1.4
            gc.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(Color.white.opacity(twinkle)))
        }
        let c = CGPoint(x: size.width - 78, y: 60)
        gc.fill(Path(ellipseIn: CGRect(x: c.x - 60, y: c.y - 60, width: 120, height: 120)),
                with: .radialGradient(Gradient(colors: [Color.white.opacity(0.22), Color.clear]), center: c, startRadius: 0, endRadius: 60))
        gc.fill(Path(ellipseIn: CGRect(x: c.x - 15, y: c.y - 15, width: 30, height: 30)),
                with: .radialGradient(Gradient(colors: [Color.white.opacity(0.95), Color(white: 0.8).opacity(0.85)]), center: c, startRadius: 0, endRadius: 16))
    }

    private func clouds(_ gc: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let dark = isRain || isStorm
        let base = dark ? Color(white: 0.55).opacity(0.22) : Color.white.opacity(0.14)
        gc.drawLayer { layer in
            layer.addFilter(.blur(radius: 9))
            for i in 0..<5 {
                let w = 120 + rnd(i, 1) * 90
                let speed = 6 + rnd(i, 2) * 9
                let span = size.width + 260
                let x = (t * speed + rnd(i, 3) * span).truncatingRemainder(dividingBy: span) - 130
                let y = 14 + rnd(i, 4) * 70
                for (dx, dy, k) in [(0.0, 0.0, 1.0), (0.32, -10.0, 0.8), (-0.3, -4.0, 0.7)] {
                    layer.fill(Path(ellipseIn: CGRect(x: x + dx * w, y: y + dy, width: w * k, height: 36 * k)), with: .color(base))
                }
            }
        }
    }

    private func fog(_ gc: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        gc.drawLayer { layer in
            layer.addFilter(.blur(radius: 14))
            for i in 0..<4 {
                let y = 30 + Double(i) * (size.height / 4.5)
                let x = sin(t * 0.18 + Double(i) * 1.7) * 60
                layer.fill(Path(roundedRect: CGRect(x: x - 60, y: y, width: size.width + 120, height: 26), cornerRadius: 13),
                           with: .color(Color.white.opacity(0.10)))
            }
        }
    }

    private func rain(_ gc: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let blue = Color(red: 0.66, green: 0.80, blue: 1.0)
        for i in 0..<52 {
            let speed = 280 + rnd(i, 1) * 200
            let len = 9 + rnd(i, 2) * 14
            let x0 = rnd(i, 3) * (size.width + 80) - 40
            let phase = rnd(i, 4) * (size.height + len) * 3
            let y = (t * speed + phase).truncatingRemainder(dividingBy: size.height + len) - len
            let x = x0 + y * 0.2
            var p = Path()
            p.move(to: CGPoint(x: x, y: y))
            p.addLine(to: CGPoint(x: x + len * 0.2, y: y + len))
            gc.stroke(p, with: .color(blue.opacity(0.25 + 0.35 * rnd(i, 5))), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        }
        // big drops sliding down the glass
        for i in 0..<9 {
            let x = rnd(i + 100, 1) * size.width
            let speed = 14 + rnd(i + 100, 2) * 22
            let r = 2.2 + rnd(i + 100, 3) * 2.2
            let y = (t * speed + rnd(i + 100, 4) * size.height * 2).truncatingRemainder(dividingBy: size.height + 40) - 20
            var trail = Path()
            trail.move(to: CGPoint(x: x, y: y - 22))
            trail.addLine(to: CGPoint(x: x, y: y))
            gc.stroke(trail, with: .color(blue.opacity(0.12)), style: StrokeStyle(lineWidth: r * 0.8, lineCap: .round))
            let drop = Path(ellipseIn: CGRect(x: x - r, y: y - r * 1.3, width: r * 2, height: r * 2.6))
            gc.fill(drop, with: .radialGradient(Gradient(colors: [Color.white.opacity(0.75), blue.opacity(0.35)]),
                                                center: CGPoint(x: x - r * 0.3, y: y - r * 0.6), startRadius: 0, endRadius: r * 2))
        }
    }

    private func snow(_ gc: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        for i in 0..<48 {
            let speed = 18 + rnd(i, 1) * 28
            let r = 1.2 + rnd(i, 2) * 2.2
            let x0 = rnd(i, 3) * size.width
            let phase = rnd(i, 4) * size.height * 2
            let y = (t * speed + phase).truncatingRemainder(dividingBy: size.height + 10) - 5
            let x = x0 + sin(t * 0.9 + Double(i)) * 10
            gc.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)),
                    with: .color(Color.white.opacity(0.5 + 0.4 * rnd(i, 5))))
        }
    }

    private func lightning(_ gc: inout GraphicsContext, _ size: CGSize, _ t: Double) {
        let phase = t.truncatingRemainder(dividingBy: 8.0)
        var flash = 0.0
        if phase < 0.12 { flash = 1 - phase / 0.12 }
        else if phase > 0.3 && phase < 0.4 { flash = 0.7 * (1 - (phase - 0.3) / 0.1) }
        if flash > 0 {
            gc.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color.white.opacity(0.22 * flash)))
        }
    }
}

struct StockSuggestion: Identifiable {
    let id: String
    let name: String
    let exch: String
}

struct ReminderItem: Identifiable {
    let id: String
    let title: String
    let due: Date?
}

// Shows an existing WKWebView (so Gemini keeps its page and login while you switch tabs)
struct WebContainer: NSViewRepresentable {
    let web: WKWebView
    func makeNSView(context: Context) -> WKWebView { web }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}

struct HUDState {
    let kind: String
    let value: Float
    let until: Date
}

struct NotifItem {
    let id: Int64
    let appID: String
    let title: String
    let body: String
    var appName = ""
    var icon: NSImage?
    var until = Date()
}

struct PaletteCommand: Identifiable {
    let title: String
    let icon: String
    let keywords: String
    var goTab: Tab? = nil
    let run: () -> Void
    var id: String { title }
}

// Reads system volume and the built-in display brightness
final class HUDSource {
    private typealias DSGet = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private var getBrightness: DSGet?

    init() {
        if let h = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW),
           let sym = dlsym(h, "DisplayServicesGetBrightness") {
            getBrightness = unsafeBitCast(sym, to: DSGet.self)
        }
    }

    func brightness() -> Float? {
        guard let getBrightness else { return nil }
        var v: Float = 0
        return getBrightness(CGMainDisplayID(), &v) == 0 ? v : nil
    }

    func setVolume(_ v: Float) -> Bool {
        var dev = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: AudioObjectPropertySelector(kAudioHardwarePropertyDefaultOutputDevice),
            mScope: AudioObjectPropertyScope(kAudioObjectPropertyScopeGlobal),
            mElement: AudioObjectPropertyElement(kAudioObjectPropertyElementMain))
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &dev) == noErr, dev != 0 else { return false }
        var vol = Float32(max(0, min(1, v)))
        var vaddr = AudioObjectPropertyAddress(
            mSelector: AudioObjectPropertySelector(kAudioHardwareServiceDeviceProperty_VirtualMainVolume),
            mScope: AudioObjectPropertyScope(kAudioDevicePropertyScopeOutput),
            mElement: AudioObjectPropertyElement(kAudioObjectPropertyElementMain))
        return AudioObjectSetPropertyData(dev, &vaddr, 0, nil, UInt32(MemoryLayout<Float32>.size), &vol) == noErr
    }

    func volume() -> Float? {
        var dev = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: AudioObjectPropertySelector(kAudioHardwarePropertyDefaultOutputDevice),
            mScope: AudioObjectPropertyScope(kAudioObjectPropertyScopeGlobal),
            mElement: AudioObjectPropertyElement(kAudioObjectPropertyElementMain))
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &dev) == noErr, dev != 0 else { return nil }
        var vol = Float32(0)
        var vsize = UInt32(MemoryLayout<Float32>.size)
        var vaddr = AudioObjectPropertyAddress(
            mSelector: AudioObjectPropertySelector(kAudioHardwareServiceDeviceProperty_VirtualMainVolume),
            mScope: AudioObjectPropertyScope(kAudioDevicePropertyScopeOutput),
            mElement: AudioObjectPropertyElement(kAudioObjectPropertyElementMain))
        guard AudioObjectGetPropertyData(dev, &vaddr, 0, nil, &vsize, &vol) == noErr else { return nil }
        return vol
    }
}

// Search box for the command palette (a real NSTextField so it can take focus and arrow keys)
struct PaletteField: NSViewRepresentable {
    let text: String
    let onChange: (String) -> Void
    let onMove: (Int) -> Void
    let onSubmit: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSTextField {
        let f = NSTextField()
        f.placeholderString = "Type a command…"
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = NSFont.systemFont(ofSize: 15)
        f.textColor = .white
        f.delegate = context.coordinator
        for delay in [0.05, 0.25] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { f.window?.makeFirstResponder(f) }
        }
        return f
    }

    func updateNSView(_ f: NSTextField, context: Context) {
        context.coordinator.parent = self
        if f.stringValue != text { f.stringValue = text }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: PaletteField
        init(_ p: PaletteField) { parent = p }
        func controlTextDidChange(_ n: Notification) {
            if let f = n.object as? NSTextField { parent.onChange(f.stringValue) }
        }
        func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
            switch sel {
            case #selector(NSResponder.insertNewline(_:)): parent.onSubmit(); return true
            case #selector(NSResponder.moveDown(_:)): parent.onMove(1); return true
            case #selector(NSResponder.moveUp(_:)): parent.onMove(-1); return true
            case #selector(NSResponder.cancelOperation(_:)): parent.onCancel(); return true
            default: return false
            }
        }
    }
}

func tokenText(_ n: Int) -> String {
    if n >= 1_000_000 { return String(format: "%.2fM", Double(n) / 1_000_000) }
    if n >= 1000 { return String(format: "%.1fk", Double(n) / 1000) }
    return "\(n)"
}

func defBool(_ key: String, _ fallback: Bool) -> Bool {
    UserDefaults.standard.object(forKey: key) as? Bool ?? fallback
}

func shortCountdown(_ d: TimeInterval) -> String {
    if d <= 0 { return "now" }
    let t = Int(d)
    if t >= 3600 { return "\(t / 3600)h \((t % 3600) / 60)m" }
    if t >= 60 { return "\(t / 60)m" }
    return "\(t)s"
}

let hhmmFormatter: DateFormatter = {
    let f = DateFormatter()
    f.timeStyle = .short
    f.dateStyle = .none
    return f
}()
func hhmm(_ d: Date) -> String { hhmmFormatter.string(from: d) }

struct CalEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let location: String
}

struct Quote: Identifiable {
    let id: String
    let price: Double
    let prev: Double
    let currency: String
    let closes: [Double]
    var pct: Double { prev == 0 ? 0 : (price - prev) / prev * 100 }
    var pctText: String { String(format: "%+.1f%%", pct) }
    var shortSymbol: String {
        let base = id.replacingOccurrences(of: "^", with: "").split(separator: ".").first.map(String.init) ?? id
        return String(base.prefix(5))
    }
    var priceText: String {
        let sym = ["INR": "₹", "USD": "$", "EUR": "€", "GBP": "£", "JPY": "¥"][currency] ?? (currency + " ")
        return sym + String(format: "%.2f", price)
    }
}

struct Headline: Identifiable {
    let id: String
    let title: String
    let link: URL?
}

final class RSSParser: NSObject, XMLParserDelegate {
    private var items: [Headline] = []
    private var inItem = false
    private var element = ""
    private var title = ""
    private var link = ""

    func parse(_ data: Data) -> [Headline] {
        let p = XMLParser(data: data)
        p.delegate = self
        p.parse()
        return items
    }
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        element = name
        if name == "item" { inItem = true; title = ""; link = "" }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard inItem else { return }
        if element == "title" { title += string } else if element == "link" { link += string }
    }
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        guard inItem, let str = String(data: CDATABlock, encoding: .utf8) else { return }
        if element == "title" { title += str }
    }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == "item" {
            inItem = false
            let l = link.trimmingCharacters(in: .whitespacesAndNewlines)
            let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { items.append(Headline(id: l.isEmpty ? t : l, title: t, link: URL(string: l))) }
        }
        element = ""
    }
}

struct Sparkline: Shape {
    let values: [Double]
    func path(in r: CGRect) -> Path {
        guard values.count > 1, let lo = values.min(), let hi = values.max(), hi > lo else { return Path() }
        var p = Path()
        for (i, v) in values.enumerated() {
            let x = r.width * CGFloat(i) / CGFloat(values.count - 1)
            let y = r.height * (1 - CGFloat((v - lo) / (hi - lo)))
            if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
        }
        return p
    }
}

final class SeekDrag: ObservableObject {
    @Published var value: Double?
}

struct SeekBar: View {
    let value: Double
    let enabled: Bool
    let accent: Color
    let onSeek: (Double) -> Void
    @StateObject private var dragState = SeekDrag()

    var body: some View {
        GeometryReader { geo in
            let w = max(1, geo.size.width)
            let drag = dragState.value
            let f = min(1, max(0, drag ?? value))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.18)).frame(height: 5)
                Capsule().fill(accent).frame(width: max(5, w * f), height: 5)
                Circle().fill(Color.white)
                    .frame(width: drag != nil ? 12 : 8, height: drag != nil ? 12 : 8)
                    .offset(x: min(max(0, w * f - 6), w - 12))
                    .opacity(enabled ? 1 : 0)
            }
            .frame(height: 14)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in if enabled { dragState.value = min(1, max(0, g.location.x / w)) } }
                    .onEnded { g in
                        if enabled { onSeek(min(1, max(0, g.location.x / w))) }
                        dragState.value = nil
                    }
            )
        }
        .frame(height: 14)
    }
}

// Camera in use anywhere on the Mac (what the green dot in the menu bar reports)
func cameraInUse() -> Bool {
    var addr = CMIOObjectPropertyAddress(
        mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
        mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
        mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    var size: UInt32 = 0
    guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, &size) == 0, size > 0 else { return false }
    var ids = [CMIODeviceID](repeating: 0, count: Int(size) / MemoryLayout<CMIODeviceID>.size)
    var used: UInt32 = 0
    guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, size, &used, &ids) == 0 else { return false }
    for id in ids {
        var run = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var flag: UInt32 = 0
        var got: UInt32 = 0
        if CMIOObjectGetPropertyData(id, &run, 0, nil, UInt32(MemoryLayout<UInt32>.size), &got, &flag) == 0, flag != 0 { return true }
    }
    return false
}

// Lets text fields in the settings tab receive typing
final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

// MARK: - App State Model
@MainActor final class Model: ObservableObject {
    @Published var expanded = false
    @Published var hovering = false
    @Published var tab = Tab.music {
        // A text field that disappears with its tab never reports "editing ended".
        didSet { if tab != oldValue && tab != .palette && textFocused { textFocused = false } }
    }
    private var lastInput = Date()
    private var hoverSince: Date?
    private var leaveSince: Date?
    @Published var pinned = false
    private var forceRelease = false
    @Published var now = Date()

    // Calls
    @Published var activeCall: ActiveCall?
    @Published var micActive = false
    @Published var callDetectionEnabled = true
    private var dismissedCallKey = ""

    // Pets & Screen Playtime
    @Published var activePets: [PetKind] = [.cat, .dog]
    @Published var companionPet: PetKind = .cat
    @Published var playtimeActive = false
    @Published var playtimeEnd: Date?
    @Published var petScreenPos = CGPoint(x: 500, y: 140)
    @Published var petFacingRight = true

    // Music
    @Published var title = ""
    @Published var artist = ""
    @Published var lyric = ""
    @Published var playing = false
    var legacyPlayer: String?
    @Published var position = 0.0
    @Published var duration = 1.0
    @Published var nextLyric = ""
    @Published var art: NSImage? { didSet { artTiny = art.map { tinyImage($0) } } }
    @Published var artTiny: NSImage?
    private var artKey = ""
    private var lastElapsedBase = 0.0
    private var lastElapsedTimestamp: Date?
    private var lyricFetchKey = ""
    private var fetchedLyricCache: [String: String] = [:]
    private var diskLyricCache: [String: String] = [:]
    @Published var timeKnown = true
    @Published var unlockStamp = Date()
    private var mediaRate = 1.0
    private var mediaBusy = false
    private var mediaBusySince = Date.distantPast
    private var thumbBusy = false
    private var thumbFailed = ""
    var browserSource: String?

    // Settings (saved between launches)
    @Published var showFace = defBool("showFace", true) { didSet { UserDefaults.standard.set(showFace, forKey: "showFace") } }
    @Published var showClock = defBool("showClock", true) { didSet { UserDefaults.standard.set(showClock, forKey: "showClock") } }
    @Published var showPets = defBool("showPets", true) { didSet { UserDefaults.standard.set(showPets, forKey: "showPets") } }
    @Published var showCalendar = defBool("showCalendar", true) { didSet { UserDefaults.standard.set(showCalendar, forKey: "showCalendar"); refreshCalendar() } }
    @Published var showMarkets = defBool("showMarkets", true) { didSet { UserDefaults.standard.set(showMarkets, forKey: "showMarkets") } }
    @Published var stockInBar = defBool("stockInBar", true) { didSet { UserDefaults.standard.set(stockInBar, forKey: "stockInBar") } }
    @Published var showPrivacy = defBool("showPrivacy", true) { didSet { UserDefaults.standard.set(showPrivacy, forKey: "showPrivacy") } }
    @Published var showFocus = defBool("showFocus", true) { didSet { UserDefaults.standard.set(showFocus, forKey: "showFocus") } }
    @Published var symbols = UserDefaults.standard.string(forKey: "symbols") ?? "" { didSet { UserDefaults.standard.set(symbols, forKey: "symbols") } }
    @Published var newsQuery = UserDefaults.standard.string(forKey: "newsQuery") ?? "technology" { didSet { UserDefaults.standard.set(newsQuery, forKey: "newsQuery") } }
    @Published var textFocused = false {
        didSet { if !textFocused && !hovering { setHover(false) } }
    }

    // Privacy, focus, volume
    @Published var micLive = false
    @Published var camLive = false
    @Published var focusOn = false
    @Published var focusReadable = true
    @Published var volume = 0.5
    private var volumeUntil = Date.distantPast
    private var lastSentVolume = -1.0

    // Calendar
    private let store = EKEventStore()
    @Published var events: [CalEvent] = []
    @Published var calendarGranted = false
    @Published var calendarDenied = false
    @Published var calendarSetupMissing = false

    // Markets
    @Published var quotes: [Quote] = []
    @Published var headlines: [Headline] = []
    @Published var marketsMode = 0

    // HUD (volume / brightness), notifications, command palette, AI usage
    @Published var hud: HUDState?
    private var lastVol: Float?
    private var hudBusy = false
    private var lastBright: Float?
    private let hudSource = HUDSource()

    @Published var notif: NotifItem?
    @Published var notifReadable = true
    @Published var showNotifs = defBool("showNotifs", true) { didSet { UserDefaults.standard.set(showNotifs, forKey: "showNotifs") } }
    private var lastNotifID: Int64 = -1
    private var notifBusy = false

    @Published var paletteQuery = ""
    @Published var paletteIndex = 0
    weak var panelRef: NSPanel?
    private var paletteHotKeyRef: EventHotKeyRef?

    @Published var aiTokens: Int?
    @Published var aiMessages = 0
    private var aiBusy = false

    // Weather, notes, haptics
    @Published var weather: WeatherInfo?
    @Published var showWeather = defBool("showWeather", true) { didSet { UserDefaults.standard.set(showWeather, forKey: "showWeather"); if showWeather { refreshWeather() } } }
    @Published var haptics = defBool("haptics", true) { didSet { UserDefaults.standard.set(haptics, forKey: "haptics") } }
    @Published var weatherCity = UserDefaults.standard.string(forKey: "weatherCity") ?? "" { didSet { UserDefaults.standard.set(weatherCity, forKey: "weatherCity") } }
    @Published var weatherQuery = "" { didSet { searchCities() } }
    @Published var citySuggestions: [CitySuggestion] = []
    var weatherLat = UserDefaults.standard.double(forKey: "weatherLat")
    var weatherLon = UserDefaults.standard.double(forKey: "weatherLon")
    @Published var notes = UserDefaults.standard.string(forKey: "notes") ?? "" { didSet { UserDefaults.standard.set(notes, forKey: "notes") } }

    // Call scanning
    private var lastCallScan = Date.distantPast
    private var callScanBusy = false
    private var browserInCallApp: String?

    var contentHeight: CGFloat { 290 }

    // Calendar screen, reminders
    @Published var calMonth = Date()
    @Published var calSelected = Date()
    @Published var calMode = 0            // 0 month view, 1 new event, 2 new reminder
    @Published var calList = 0 { didSet { if calList == 1 { refreshReminders() } } }
    @Published var eventDays: Set<Int> = []
    @Published var dayEvents: [CalEvent] = []
    @Published var newTitle = ""
    @Published var newStart = Date().addingTimeInterval(3600)
    @Published var newMinutes = 30
    @Published var newAlert = true
    @Published var reminders: [ReminderItem] = []
    @Published var remindersGranted = false
    @Published var calToast = ""

    // Stock picker
    @Published var stockQuery = "" { didSet { searchStocks() } }
    @Published var stockSuggestions: [StockSuggestion] = []

    // Focus sessions
    @Published var focusEnd: Date?
    @Published var focusPaused: TimeInterval?
    @Published var focusLength = 25
    @Published var focusBreak = false
    @Published var focusSessions = UserDefaults.standard.integer(forKey: "focus-" + Model.dayKey())
    @Published var focusShortcuts = defBool("focusShortcuts", false) { didSet { UserDefaults.standard.set(focusShortcuts, forKey: "focusShortcuts") } }
    var focusTotal: TimeInterval = 1500

    // Calls
    @Published var inCallApp: String?
    var callStart = Date()
    var notifCallUntil = Date.distantPast

    // AI web view
    @Published var aiService = "gemini"
    private var webViews: [String: WKWebView] = [:]

    var visibleTabs: [Tab] {
        Tab.allCases.filter { t in
            switch t {
            case .calls, .palette: return false
            case .calendar: return showCalendar
            case .weather: return showWeather
            case .markets: return showMarkets
            case .pets: return showPets
            default: return true
            }
        }
    }

    // Focus Timer & Stopwatch
    @Published var minutes = 25
    @Published var timerEnd: Date?
    @Published var swStart: Date?
    @Published var swTotal: TimeInterval = 0
    @Published var alert: String?

    // Battery, AirDrop, Clipboard
    @Published var battery: Int?
    @Published var charging = false
    @Published var files: [URL] = []
    @Published var clips: [String] = []
    private var clipCount = NSPasteboard.general.changeCount
    private var ticks = 0
    private var collapseWork: DispatchWorkItem?
    private let media = UniversalMedia()
    private var escHotKeyRef: EventHotKeyRef?
    private var escHandlerRef: EventHandlerRef?

    init() {
        let clockTimer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(clockTimer, forMode: .common)
        setupEscKeyMonitors()
        registerPaletteHotKey()
        NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .scrollWheel]) { [weak self] e in
            let isEsc = e.type == .keyDown && e.keyCode == 53
            Task { @MainActor in
                self?.lastInput = Date()
                if isEsc, self?.pinned == true { self?.pinned = false }
            }
            return e
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] note in
            let win = note.object as? NSWindow
            Task { @MainActor in
                guard let self, win === self.panelRef else { return }
                self.hovering = false
                self.setHover(false)
            }
        }
        // Replay the green Face-ID smile whenever the Mac is unlocked or wakes up.
        DistributedNotificationCenter.default().addObserver(forName: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.unlockStamp = Date()
                self.mediaBusy = false
                self.lastElapsedTimestamp = nil
                self.refreshMedia()
                self.refreshCallsAndMic()
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.unlockStamp = Date()
                self.mediaBusy = false
                self.lastElapsedTimestamp = nil
                self.refreshMedia()
                self.refreshCallsAndMic()
            }
        }
    }

    private func setupEscKeyMonitors() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let userData, let event else { return noErr }
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let model = Unmanaged<Model>.fromOpaque(userData).takeUnretainedValue()
            let which = hk.id
            Task { @MainActor in
                if which == 2 { model.togglePalette() } else { model.recallPet() }
            }
            return noErr
        }, 1, &eventType, selfPtr, &escHandlerRef)
    }

    private func registerEscHotKey() {
        guard escHotKeyRef == nil else { return }
        let hotKeyID = EventHotKeyID(signature: OSType(0x49534C44), id: 1)
        RegisterEventHotKey(UInt32(kVK_Escape), 0, hotKeyID, GetApplicationEventTarget(), 0, &escHotKeyRef)
    }

    private func unregisterEscHotKey() {
        if let ref = escHotKeyRef {
            UnregisterEventHotKey(ref)
            escHotKeyRef = nil
        }
    }

    // MARK: - Call Actions & Detection
    func focusCallApp() {
        guard let call = activeCall else { return }
        if let bid = call.bundleID,
           let app = NSRunningApplication.runningApplications(withBundleIdentifier: bid).first {
            app.activate(options: [.activateIgnoringOtherApps])
        } else if let app = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName == call.appName }) {
            app.activate(options: [.activateIgnoringOtherApps])
        }
        dismissCallBanner()
    }

    func dismissCallBanner() {
        if let call = activeCall {
            dismissedCallKey = "\(call.appName)|\(call.caller)"
        }
        withAnimation(.spring(response: 0.3)) {
            activeCall = nil
        }
    }

    func simulateIncomingCall() {
        dismissedCallKey = ""
        notifCallUntil = Date().addingTimeInterval(20)
        activeCall = ActiveCall(
            appName: "WhatsApp",
            caller: "Incoming Voice / Video Call",
            subtitle: "WhatsApp Desktop • Tap Answer to jump in",
            bundleID: "net.whatsapp.WhatsApp",
            isIncoming: true
        )
        NSSound(named: "Glass")?.play()
    }

    func refreshCallsAndMic() {
        guard callDetectionEnabled else {
            activeCall = nil
            micActive = false
            inCallApp = nil
            return
        }
        micActive = micLive

        // A ringing call comes from a notification or a browser tab title; it clears a few seconds after it stops.
        if activeCall != nil, Date() > notifCallUntil { activeCall = nil }

        // "On a call" = microphone is live while a calling app (or call tab) is open
        var name: String?
        if micActive {
            let known: [(String, String)] = [
                ("FaceTime", "com.apple.FaceTime"), ("WhatsApp", "net.whatsapp.WhatsApp"), ("Zoom", "us.zoom.xos"),
                ("Teams", "com.microsoft.teams2"), ("Discord", "com.hnc.Discord"), ("Slack", "com.tinyspeck.slackmacgap"),
                ("Webex", "Cisco-Systems.Spark"), ("Skype", "com.skype.skype"), ("Telegram", "ru.keepcoder.Telegram")
            ]
            name = known.first(where: { !NSRunningApplication.runningApplications(withBundleIdentifier: $0.1).isEmpty })?.0 ?? browserInCallApp
        }
        if name != inCallApp {
            inCallApp = name
            if name != nil { callStart = Date() }
        }

        scanBrowsersForCalls()
    }

    func scanBrowsersForCalls() {
        guard !callScanBusy, Date().timeIntervalSince(lastCallScan) >= 2 else { return }
        callScanBusy = true
        lastCallScan = Date()
        let mic = micActive
        Script.poll.async { [weak self] in
            var incoming: ActiveCall?
            var inCall: String?
            let sites = ["web.whatsapp.com", "messenger.com", "facebook.com/messages", "meet.google.com", "teams.microsoft.com",
                         "zoom.us", "discord.com", "web.telegram.org", "app.slack.com", "hangouts.google.com"]
            let browsers: [(String, String, String)] = [
                ("Safari", "com.apple.Safari", "name"), ("Google Chrome", "com.google.Chrome", "title"),
                ("Arc", "company.thebrowser.Browser", "title"), ("Brave Browser", "com.brave.Browser", "title"),
                ("Microsoft Edge", "com.microsoft.edgemac", "title")
            ]
            for (browser, bid, prop) in browsers {
                guard !NSRunningApplication.runningApplications(withBundleIdentifier: bid).isEmpty else { continue }
                let src = """
                with timeout of 3 seconds
                tell application "\(browser)"
                  set out to ""
                  repeat with w in windows
                    repeat with t in tabs of w
                      set out to out & (\(prop) of t) & "||" & (URL of t) & linefeed
                    end repeat
                  end repeat
                  return out
                end tell
                end timeout
                """
                guard let raw = Script.runNow(src)?.stringValue else { continue }
                for line in raw.components(separatedBy: "\n") where !line.isEmpty {
                    let p = line.components(separatedBy: "||")
                    let title = p.first ?? ""
                    let url = p.count > 1 ? p[1] : ""
                    guard sites.contains(where: { url.contains($0) }) else { continue }
                    let low = title.lowercased()
                    if incoming == nil, low.contains("incoming"), low.contains("call") || low.contains("video") || low.contains("voice") {
                        let service = url.contains("whatsapp") ? "WhatsApp Web" : (url.contains("messenger") ? "Messenger" : (url.contains("meet.google") ? "Google Meet" : browser))
                        var caller = title
                        if let r = title.range(of: " from ", options: .caseInsensitive) {
                            caller = String(title[r.upperBound...])
                        } else if let r = low.range(of: "incoming") {
                            caller = String(title[r.lowerBound...])
                        }
                        incoming = ActiveCall(appName: browser, caller: caller.trimmingCharacters(in: .whitespaces),
                                              subtitle: "Incoming call · \(service)", bundleID: bid, isIncoming: true)
                    }
                    if mic, inCall == nil {
                        if url.contains("meet.google.com/") { inCall = "Meet" }
                        else if url.contains("zoom.us/wc") { inCall = "Zoom" }
                        else if url.contains("web.whatsapp.com") { inCall = "WhatsApp" }
                        else if url.contains("teams.microsoft.com") { inCall = "Teams" }
                    }
                }
            }
            let foundIncoming = incoming
            let foundInCall = inCall
            DispatchQueue.main.async {
                guard let self else { return }
                self.callScanBusy = false
                self.browserInCallApp = foundInCall
                self.applyScannedCall(foundIncoming)
            }
        }
    }

    func applyScannedCall(_ call: ActiveCall?) {
        guard callDetectionEnabled else { return }
        if let c = call {
            let key = "\(c.appName)|\(c.caller)"
            guard key != dismissedCallKey else { return }
            if activeCall?.caller != c.caller {
                NSSound(named: "Glass")?.play()
                haptic()
            }
            notifCallUntil = Date().addingTimeInterval(4)
            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) { activeCall = c }
        } else if Date() > notifCallUntil {
            dismissedCallKey = ""
        }
    }

    nonisolated static func looksLikeCall(_ n: NotifItem) -> Bool {
        let id = n.appID.lowercased()
        let text = (n.title + " " + n.body).lowercased()
        if text.contains("missed") { return false }
        if id.contains("facetime") || id.contains("telephonyutilities") { return true }
        let apps = ["whatsapp", "zoom", "teams", "discord", "skype", "slack", "webex", "signal", "telegram"]
        return apps.contains(where: { id.contains($0) })
            && (text.contains("incoming") || text.contains("calling") || text.contains("ringing") || text.contains("call"))
    }

    func triggerCall(from n: NotifItem) {
        guard callDetectionEnabled else { return }
        var name = n.appID
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: n.appID) {
            name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
        }
        dismissedCallKey = ""
        notifCallUntil = Date().addingTimeInterval(30)
        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
            activeCall = ActiveCall(
                appName: name,
                caller: n.title.isEmpty ? (n.body.isEmpty ? "\(name) call" : n.body) : n.title,
                subtitle: n.body.isEmpty ? "Incoming \(name) call" : n.body,
                bundleID: n.appID,
                isIncoming: true
            )
        }
        NSSound(named: "Glass")?.play()
    }

    private func isDefaultMicRunning() -> Bool {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID) == noErr,
              deviceID != 0 else { return false }

        var isRunning: UInt32 = 0
        var runSize = UInt32(MemoryLayout<UInt32>.size)
        var runAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(deviceID, &runAddr, 0, nil, &runSize, &isRunning) == noErr else { return false }
        return isRunning != 0
    }

    // MARK: - Pets & Focus Actions
    func toggleDockPet(_ kind: PetKind) {
        if let idx = activePets.firstIndex(of: kind) {
            if activePets.count > 1 { activePets.remove(at: idx) }
        } else if activePets.count < 4 {
            activePets.append(kind)
        }
        companionPet = kind
    }

    func startFocus(seconds: TimeInterval) {
        now = Date()
        playtimeActive = false
        playtimeEnd = nil
        timerEnd = now.addingTimeInterval(seconds)
    }

    func startPetPlaytime(duration: TimeInterval = 60) {
        playtimeActive = true
        playtimeEnd = Date().addingTimeInterval(duration)
        if let screen = NSScreen.main {
            petScreenPos = CGPoint(x: screen.frame.midX, y: screen.frame.maxY - 90)
        }
        registerEscHotKey()
        NSSound(named: "Glass")?.play()
    }

    func recallPet() {
        unregisterEscHotKey()
        guard playtimeActive else { return }
        withAnimation(.spring(response: 0.3)) {
            playtimeActive = false
            playtimeEnd = nil
        }
    }

    var keepOpen: Bool {
        if pinned { return true }
        if forceRelease { return false }
        if textFocused { return true }
        guard panelRef?.isKeyWindow == true else { return false }
        return tab == .ai || tab == .notes || (tab == .calendar && calMode != 0)
    }

    func setHover(_ inside: Bool) {
        if inside { openIsland() } else { hovering = false }
    }

    func openIsland() {
        leaveSince = nil
        hovering = true
        guard !expanded else { return }
        haptic()
        withAnimation(.spring(response: 0.34, dampingFraction: 0.8)) { expanded = true }
    }

    func closeIsland() {
        hovering = false
        hoverSince = nil
        leaveSince = nil
        if tab == .palette { paletteQuery = ""; tab = .music }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) { expanded = false }
    }

    // Click the bar to pin the island open; click again (or press Esc) to let it close normally.
    func togglePin() {
        if pinned { pinned = false; return }
        pinned = true
        openIsland()
    }

    func regionRect(expandedState: Bool, margin: CGFloat) -> NSRect {
        guard let p = panelRef else { return .zero }
        let f = p.frame
        let notchH = max(28, NSScreen.main?.safeAreaInsets.top ?? 32)
        let w: CGFloat = expandedState ? 480 : Island.notchWidth() + (playing ? 270 : 170)
        let h: CGFloat = expandedState ? contentHeight + 175 : notchH
        // reaches above the screen edge, so pushing the mouse to the very top still counts
        return NSRect(x: f.midX - w / 2 - margin, y: f.maxY - h - margin, width: w + margin * 2, height: h + margin + 40)
    }

    func hoverStep() {
        guard activeCall == nil, notif == nil, alert == nil else { return }
        let loc = NSEvent.mouseLocation
        if !expanded {
            if regionRect(expandedState: false, margin: 4).contains(loc) {
                if hoverSince == nil { hoverSince = Date() }
                if Date().timeIntervalSince(hoverSince ?? Date()) > 0.12 { openIsland() }
            } else {
                hoverSince = nil
            }
            return
        }
        if textFocused && panelRef?.isKeyWindow != true { textFocused = false }
        let inside = regionRect(expandedState: true, margin: 16).contains(loc)
        forceRelease = !inside && !pinned && Date().timeIntervalSince(lastInput) > 10
        if inside { leaveSince = nil; hovering = true; return }
        hovering = false
        if keepOpen { leaveSince = nil; return }
        if leaveSince == nil { leaveSince = Date() }
        if Date().timeIntervalSince(leaveSince ?? Date()) > 0.3 { closeIsland() }
    }

    func tick() {
        ticks += 1
        let current = Date()
        // Publishing `now` redraws the whole island, so do it 5 times a second
        // unless an animation on screen needs more.
        let fast = playtimeActive || (expanded && ((tab == .stopwatch && swStart != nil) || tab == .pets))
        let publish = fast || ticks % 4 == 0
        if publish { now = current }

        if publish, playing, let ts = lastElapsedTimestamp {
            let computed = lastElapsedBase + current.timeIntervalSince(ts) * mediaRate
            position = duration > 1 ? min(duration, computed) : max(0, computed)
            let lines = lyricLines(at: position)
            if lines.0 != lyric || lines.1 != nextLyric { (lyric, nextLyric) = lines }
        }

        if let end = timerEnd, now >= end {
            timerEnd = nil
            startPetPlaytime(duration: 60)
        }

        if playtimeActive {
            if let pEnd = playtimeEnd, now >= pEnd {
                recallPet()
            } else {
                let mouse = NSEvent.mouseLocation
                let target = CGPoint(x: mouse.x, y: max(90, mouse.y - 45))
                let dx = target.x - petScreenPos.x
                let dy = target.y - petScreenPos.y
                if abs(dx) > 4 { petFacingRight = dx > 0 }
                petScreenPos.x += dx * 0.06
                petScreenPos.y += dy * 0.06
            }
        }

        if ticks % 20 == 0 {
            refreshMedia()
            refreshBattery()
            refreshCallsAndMic()
            refreshPrivacy()
        }
        if ticks % 100 == 0 { refreshVolume(); refreshFocus() }
        if ticks % 4 == 0 { pollHUD() }
        if ticks % 40 == 0 { pollNotifications() }
        if ticks % 1200 == 0 || (tab == .ai && ticks % 200 == 0) { refreshAI() }
        if let h = hud, now >= h.until { hud = nil }
        if let n = notif, now >= n.until, !hovering { notif = nil }
        if let e = focusEnd, now >= e { finishFocus() }
        if ticks % 600 == 0 { refreshCalendar() }
        if ticks == 40 { requestCalendarIfNeeded(); refreshQuotes(); refreshFocus(); refreshVolume() }
        if ticks == 80 { refreshNews() }
        if ticks > 80 && ticks % 1200 == 0 { refreshQuotes() }
        if ticks > 80 && ticks % 12000 == 0 { refreshNews() }
        if ticks == 100 || (ticks > 100 && ticks % 24000 == 0) { refreshWeather() }
        if ticks == 160 { _ = webView(for: "gemini") }
        hoverStep()
        checkClipboard()
    }

    func mouseInsideIsland() -> Bool {
        regionRect(expandedState: true, margin: 16).contains(NSEvent.mouseLocation)
    }

    func haptic() {
        guard haptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    func refreshBattery() {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let list = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
        guard let first = list.first,
              let d = IOPSGetPowerSourceDescription(info, first)?.takeUnretainedValue() as? [String: Any],
              let level = d[kIOPSCurrentCapacityKey] as? Int else { return }
        let plugged = d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        if battery != nil && plugged && !charging { NSSound(named: "Pop")?.play() }
        if !plugged, level <= 20, (battery ?? 100) > 20 { alert = "Battery low: \(level)%" }
        battery = level
        charging = plugged
    }

    func checkClipboard() {
        let board = NSPasteboard.general
        guard board.changeCount != clipCount else { return }
        clipCount = board.changeCount
        if board.types?.contains(NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) == true { return }
        guard let text = board.string(forType: .string), !text.isEmpty else { return }
        clips = Array(([text] + clips.filter { $0 != text }).prefix(5))
    }

    func airDrop() {
        NSApp.activate(ignoringOtherApps: true)
        NSSharingService(named: .sendViaAirDrop)?.perform(withItems: files)
    }

    // MARK: - Privacy dots, focus, volume
    func refreshPrivacy() {
        DispatchQueue.global(qos: .utility).async {
            let mic = Model.micRunningNow()
            let cam = cameraInUse()
            Task { @MainActor in
                self.micLive = mic
                self.camLive = cam
            }
        }
    }

    nonisolated static func micRunningNow() -> Bool {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID) == noErr,
              deviceID != 0 else { return false }
        var running: UInt32 = 0
        var runSize = UInt32(MemoryLayout<UInt32>.size)
        var runAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(deviceID, &runAddr, 0, nil, &runSize, &running) == noErr else { return false }
        return running != 0
    }

    func refreshFocus() {
        Task.detached {
            let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/DoNotDisturb/DB/Assertions.json")
            var on = false
            var readable = true
            if let data = try? Data(contentsOf: url) {
                if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let arr = obj["data"] as? [[String: Any]] {
                    on = arr.contains { (($0["storeAssertionRecords"] as? [Any])?.isEmpty == false) }
                }
            } else {
                readable = false
            }
            let result = (on, readable)
            await MainActor.run {
                self.focusOn = result.0
                self.focusReadable = result.1
            }
        }
    }

    func refreshVolume() {
        guard Date() > volumeUntil, let v = lastVol else { return }
        volume = Double(v)
    }

    func setVolume(_ v: Double) {
        volume = v
        volumeUntil = Date().addingTimeInterval(1.5)
        let src = hudSource
        Script.action.async {
            if !src.setVolume(Float(v)) { Script.runNow("set volume output volume \(Int(v * 100))") }
        }
    }

    // MARK: - Seek
    func seek(to seconds: Double) {
        let t = max(0, min(seconds, duration))
        position = t
        lastElapsedBase = t
        lastElapsedTimestamp = playing ? Date() : nil
        let stamp = String(format: "%.2f", t)
        if let p = legacyPlayer {
            Script.fire("tell application \"\(p)\" to set player position to \(stamp)")
        } else if let b = browserSource {
            let guardPaused = playing ? "false" : "true"
            let js = "(() => { const v = document.querySelector('video') || document.querySelector('audio'); if (v && (!v.paused || \(guardPaused))) v.currentTime = \(stamp); })()"
            let exec = b == "Safari" ? "do JavaScript \"\(js)\" in t" : "execute t javascript \"\(js)\""
            Script.fire("""
            with timeout of 4 seconds
            tell application "\(b)"
              repeat with w in windows
                repeat with t in tabs of w
                  set u to URL of t
                  if u contains "youtube.com/watch" or u contains "music.youtube.com" or u contains "open.spotify.com" then
                    try
                      \(exec)
                    end try
                  end if
                end repeat
              end repeat
            end tell
            end timeout
            """)
        }
    }

    // MARK: - Calendar
    var nextEvent: CalEvent? { events.first(where: { $0.end > now }) }
    var soonEvent: CalEvent? {
        guard showCalendar, let e = nextEvent else { return nil }
        return e.start.timeIntervalSince(now) <= 900 ? e : nil
    }

    // Asking for Calendar access without this text in Info.plist makes macOS kill the app.
    private var calendarKeyPresent: Bool {
        Bundle.main.object(forInfoDictionaryKey: "NSCalendarsFullAccessUsageDescription") != nil
    }

    func requestCalendarIfNeeded() {
        guard showCalendar else { return }
        guard calendarKeyPresent else { calendarSetupMissing = true; return }
        if EKEventStore.authorizationStatus(for: .event) == .notDetermined { requestCalendar() } else { refreshCalendar() }
    }

    func requestCalendar() {
        guard calendarKeyPresent else { calendarSetupMissing = true; return }
        NSApp.activate(ignoringOtherApps: true)
        let done: @Sendable (Bool, Error?) -> Void = { [weak self] _, _ in
            Task { @MainActor in self?.refreshCalendar() }
        }
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents(completion: done)
        } else {
            store.requestAccess(to: .event, completion: done)
        }
    }

    func refreshCalendar() {
        defer { loadMonth() }
        let st = EKEventStore.authorizationStatus(for: .event)
        var ok = false
        if #available(macOS 14.0, *) { ok = (st == .fullAccess) } else { ok = (st == .authorized) }
        calendarGranted = ok
        calendarDenied = (st == .denied || st == .restricted)
        guard ok, showCalendar else { events = []; return }
        let start = Date()
        let end = start.addingTimeInterval(36 * 3600)
        let found = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
            .filter { !$0.isAllDay }
            .sorted { $0.startDate < $1.startDate }
            .prefix(4)
        events = found.map {
            CalEvent(id: ($0.eventIdentifier ?? UUID().uuidString) + "\($0.startDate.timeIntervalSince1970)",
                     title: $0.title ?? "Event", start: $0.startDate, end: $0.endDate, location: $0.location ?? "")
        }
    }

    // MARK: - Stocks & news (the only online parts)
    func refreshQuotes() {
        guard showMarkets else { return }
        let syms = symbols.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces).uppercased() }
            .filter { !$0.isEmpty }
            .prefix(6)
        let list = Array(syms)
        Task.detached {
            var out: [Quote] = []
            for sym in list {
                if let q = await Model.fetchQuote(sym) { out.append(q) }
            }
            let result = out
            await MainActor.run { if !result.isEmpty || list.isEmpty { self.quotes = result } }
        }
    }

    func refreshNews() {
        guard showMarkets else { return }
        let q = newsQuery
        Task.detached {
            let items = await Model.fetchNews(q)
            await MainActor.run { if !items.isEmpty { self.headlines = items } }
        }
    }

    nonisolated static func fetchQuote(_ sym: String) async -> Quote? {
        guard let enc = sym.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(enc)?interval=5m&range=1d") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let chart = root["chart"] as? [String: Any],
              let results = chart["result"] as? [[String: Any]],
              let r = results.first,
              let meta = r["meta"] as? [String: Any],
              let price = meta["regularMarketPrice"] as? Double else { return nil }
        let prev = (meta["chartPreviousClose"] as? Double) ?? (meta["previousClose"] as? Double) ?? price
        let cur = meta["currency"] as? String ?? "USD"
        var closes: [Double] = []
        if let ind = r["indicators"] as? [String: Any],
           let qs = ind["quote"] as? [[String: Any]],
           let c = qs.first?["close"] as? [Any] {
            closes = c.compactMap { ($0 as? NSNumber)?.doubleValue }
        }
        return Quote(id: sym, price: price, prev: prev, currency: cur, closes: closes)
    }

    nonisolated static func fetchNews(_ query: String) async -> [Headline] {
        let q = query.trimmingCharacters(in: .whitespaces)
        var urlStr = q
        if !q.lowercased().hasPrefix("http") {
            let allowed = CharacterSet.urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+=#"))
            let enc = (q.isEmpty ? "top news" : q).addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
            urlStr = "https://news.google.com/rss/search?q=\(enc)&hl=en-IN&gl=IN&ceid=IN:en"
        }
        guard let url = URL(string: urlStr) else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        guard let (data, _) = try? await URLSession.shared.data(for: req) else { return [] }
        return Array(RSSParser().parse(data).prefix(6))
    }

    // MARK: - Volume / brightness HUD
    func pollHUD() {
        guard !hudBusy else { return }
        hudBusy = true
        let src = hudSource
        DispatchQueue.global(qos: .utility).async {
            let v = src.volume()
            let b = src.brightness()
            Task { @MainActor in
                self.hudBusy = false
                self.handleHUD(v, b)
            }
        }
    }

    private func handleHUD(_ vol: Float?, _ bright: Float?) {
        if let v = vol {
            if let last = lastVol, abs(v - last) > 0.004, Date() > volumeUntil, !expanded { showHUD("volume", v) }
            lastVol = v
        }
        if let b = bright {
            if let last = lastBright, abs(b - last) > 0.004, !expanded { showHUD("brightness", b) }
            lastBright = b
        }
    }

    func showHUD(_ kind: String, _ value: Float) {
        hud = HUDState(kind: kind, value: value, until: Date().addingTimeInterval(1.6))
    }

    // MARK: - Notifications (reads the Notification Center database; needs Full Disk Access)
    func pollNotifications() {
        guard showNotifs, !notifBusy else { return }
        notifBusy = true
        let lastID = lastNotifID
        Task.detached {
            let result = Model.readNotifications(after: lastID)
            await MainActor.run {
                self.notifBusy = false
                self.notifReadable = result.readable
                if let maxID = result.maxID { self.lastNotifID = maxID }
                if lastID >= 0, let callItem = result.items.last(where: { Model.looksLikeCall($0) }) {
                    self.triggerCall(from: callItem)
                }
                if lastID >= 0, var item = result.items.last(where: { !Model.looksLikeCall($0) }) {
                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.appID) {
                        item.appName = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
                        item.icon = NSWorkspace.shared.icon(forFile: url.path)
                    }
                    item.until = Date().addingTimeInterval(6)
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) { self.notif = item }
                    NSSound(named: "Pop")?.play()
                }
            }
        }
    }

    func openNotifApp(_ n: NotifItem) {
        if let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: n.appID) { NSWorkspace.shared.open(u) }
        notif = nil
    }

    nonisolated static func readNotifications(after lastID: Int64) -> (readable: Bool, maxID: Int64?, items: [NotifItem]) {
        let dir = NSHomeDirectory() + "/Library/Group Containers/group.com.apple.usernoted/db2"
        let fm = FileManager.default
        let tmp = NSTemporaryDirectory() + "island-notif"
        try? fm.removeItem(atPath: tmp)
        try? fm.createDirectory(atPath: tmp, withIntermediateDirectories: true)
        for name in ["db", "db-wal", "db-shm"] where fm.fileExists(atPath: dir + "/" + name) {
            try? fm.copyItem(atPath: dir + "/" + name, toPath: tmp + "/" + name)
        }
        var db: OpaquePointer?
        guard sqlite3_open_v2(tmp + "/db", &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else {
            sqlite3_close(db)
            return (false, nil, [])
        }
        defer { sqlite3_close(db) }

        var stmt: OpaquePointer?
        if lastID < 0 {
            var maxID: Int64 = 0
            if sqlite3_prepare_v2(db, "SELECT IFNULL(MAX(rec_id), 0) FROM record", -1, &stmt, nil) == SQLITE_OK,
               sqlite3_step(stmt) == SQLITE_ROW {
                maxID = sqlite3_column_int64(stmt, 0)
            }
            sqlite3_finalize(stmt)
            return (true, maxID, [])
        }

        let sql = "SELECT r.rec_id, a.identifier, r.data FROM record r LEFT JOIN app a ON a.app_id = r.app_id WHERE r.rec_id > \(lastID) ORDER BY r.rec_id"
        var items: [NotifItem] = []
        var maxID = lastID
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            while sqlite3_step(stmt) == SQLITE_ROW {
                let id = sqlite3_column_int64(stmt, 0)
                maxID = max(maxID, id)
                var appID = ""
                if let c = sqlite3_column_text(stmt, 1) { appID = String(cString: c) }
                var title = "", sub = "", body = ""
                if let blob = sqlite3_column_blob(stmt, 2) {
                    let data = Data(bytes: blob, count: Int(sqlite3_column_bytes(stmt, 2)))
                    if let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] {
                        if appID.isEmpty { appID = plist["app"] as? String ?? "" }
                        let req = plist["req"] as? [String: Any] ?? [:]
                        title = req["titl"] as? String ?? ""
                        sub = req["subt"] as? String ?? ""
                        body = req["body"] as? String ?? ""
                    }
                }
                if appID == "local.island" { continue }
                items.append(NotifItem(id: id, appID: appID, title: title.isEmpty ? sub : title, body: body))
            }
        }
        sqlite3_finalize(stmt)
        return (true, maxID, items)
    }

    // MARK: - Command palette (Option + Space)
    func registerPaletteHotKey() {
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey), EventHotKeyID(signature: OSType(0x49534C44), id: 2),
                            GetApplicationEventTarget(), 0, &paletteHotKeyRef)
    }

    func togglePalette() {
        if tab == .palette && expanded { closePalette(); return }
        paletteQuery = ""
        paletteIndex = 0
        tab = .palette
        textFocused = true
        withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) { expanded = true }
        NSApp.activate(ignoringOtherApps: true)
        panelRef?.makeKeyAndOrderFront(nil)
    }

    func closePalette() {
        paletteQuery = ""
        paletteIndex = 0
        tab = .music
        textFocused = false
    }

    func movePalette(_ d: Int) {
        let n = paletteResults.count
        guard n > 0 else { return }
        paletteIndex = (paletteIndex + d + n) % n
    }

    func runSelectedPalette() {
        let r = paletteResults
        guard !r.isEmpty else { return }
        runPalette(r[min(paletteIndex, r.count - 1)])
    }

    func runPalette(_ c: PaletteCommand) {
        let target = c.goTab
        c.run()
        paletteQuery = ""
        paletteIndex = 0
        if let t = target {
            tab = t
            hovering = true
            textFocused = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in self?.setHover(false) }
        } else {
            closePalette()
        }
    }

    var paletteResults: [PaletteCommand] {
        let words = paletteQuery.lowercased().split(separator: " ").map(String.init)
        let all = allCommands()
        let list = words.isEmpty ? all : all.filter { c in
            let hay = (c.title + " " + c.keywords).lowercased()
            return words.allSatisfy { hay.contains($0) }
        }
        return Array(list.prefix(6))
    }

    private func allCommands() -> [PaletteCommand] {
        var c: [PaletteCommand] = []
        let words = paletteQuery.split(separator: " ").map(String.init)
        if words.count >= 2, words[0].lowercased() == "stock" {
            let sym = words[1].uppercased()
            c.append(PaletteCommand(title: "Pin stock \(sym)", icon: "chart.line.uptrend.xyaxis", keywords: "stock") { [unowned self] in
                self.symbols = sym + ", " + self.symbols
                self.refreshQuotes()
            })
        }
        c += [
            PaletteCommand(title: "Play / Pause", icon: "playpause.fill", keywords: "music song") { [unowned self] in self.control("playpause") },
            PaletteCommand(title: "Next track", icon: "forward.fill", keywords: "music skip") { [unowned self] in self.control("next track") },
            PaletteCommand(title: "Previous track", icon: "backward.fill", keywords: "music back") { [unowned self] in self.control("previous track") },
            PaletteCommand(title: "Timer 5 min", icon: "timer", keywords: "start focus") { [unowned self] in self.minutes = 5; self.startFocus(seconds: 300) },
            PaletteCommand(title: "Timer 15 min", icon: "timer", keywords: "start focus") { [unowned self] in self.minutes = 15; self.startFocus(seconds: 900) },
            PaletteCommand(title: "Timer 25 min", icon: "timer", keywords: "start focus pomodoro") { [unowned self] in self.minutes = 25; self.startFocus(seconds: 1500) },
            PaletteCommand(title: "Timer 45 min", icon: "timer", keywords: "start focus") { [unowned self] in self.minutes = 45; self.startFocus(seconds: 2700) },
            PaletteCommand(title: "Cancel timer", icon: "xmark.circle", keywords: "stop") { [unowned self] in self.timerEnd = nil },
            PaletteCommand(title: "Start / pause stopwatch", icon: "stopwatch", keywords: "watch") { [unowned self] in self.toggleStopwatch() },
            PaletteCommand(title: "Reset stopwatch", icon: "arrow.counterclockwise", keywords: "watch") { [unowned self] in self.swStart = nil; self.swTotal = 0 },
            PaletteCommand(title: "Volume up", icon: "speaker.plus.fill", keywords: "louder sound") { [unowned self] in self.setVolume(min(1, self.volume + 0.1)) },
            PaletteCommand(title: "Volume down", icon: "speaker.minus.fill", keywords: "quieter sound") { [unowned self] in self.setVolume(max(0, self.volume - 0.1)) },
            PaletteCommand(title: "Mute", icon: "speaker.slash.fill", keywords: "silence sound") { [unowned self] in self.setVolume(0) },
            PaletteCommand(title: "Play with pet", icon: "pawprint.fill", keywords: "cat dog") { [unowned self] in self.startPetPlaytime(duration: 45) },
            PaletteCommand(title: "Go to Music", icon: "music.note", keywords: "tab", goTab: .music) {},
            PaletteCommand(title: "Go to Calendar", icon: "calendar", keywords: "tab meeting", goTab: .calendar) {},
            PaletteCommand(title: "Go to Stocks", icon: "chart.line.uptrend.xyaxis", keywords: "tab market", goTab: .markets) {},
            PaletteCommand(title: "Go to News", icon: "newspaper", keywords: "tab headlines", goTab: .markets) { [unowned self] in self.marketsMode = 1 },
            PaletteCommand(title: "Go to Clipboard", icon: "doc.on.clipboard", keywords: "tab clips", goTab: .clipboard) {},
            PaletteCommand(title: "Go to AirDrop", icon: "square.and.arrow.up", keywords: "tab share", goTab: .airdrop) {},
            PaletteCommand(title: "Go to Camera", icon: "camera", keywords: "tab mirror", goTab: .camera) {},
            PaletteCommand(title: "Go to AI", icon: "sparkles", keywords: "tab claude chatgpt gemini", goTab: .ai) {},
            PaletteCommand(title: "Go to Prefs", icon: "gearshape.fill", keywords: "tab settings", goTab: .settings) {},
            PaletteCommand(title: "Quit Island", icon: "power", keywords: "exit close") { NSApp.terminate(nil) }
        ]
        for clip in clips.prefix(3) {
            c.append(PaletteCommand(title: "Copy again: " + String(clip.prefix(36)), icon: "doc.on.doc", keywords: "clipboard paste " + clip) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(clip, forType: .string)
            })
        }
        return c
    }

    // MARK: - AI usage (Claude Code writes its usage to local log files)
    func refreshAI() {
        guard !aiBusy else { return }
        aiBusy = true
        DispatchQueue.global(qos: .utility).async {
            let r = Model.scanClaudeCode()
            Task { @MainActor in
                self.aiBusy = false
                self.aiTokens = r.0
                self.aiMessages = r.1
            }
        }
    }

    nonisolated static func scanClaudeCode() -> (Int?, Int) {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects")
        guard let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey]) else { return (nil, 0) }
        let startOfDay = Calendar.current.startOfDay(for: Date())
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var tokens = 0
        var msgs = 0
        var found = false
        for case let url as URL in en where url.pathExtension == "jsonl" {
            guard let mod = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
                  mod >= startOfDay else { continue }
            found = true
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            for line in text.split(separator: "\n") where line.contains("\"usage\"") {
                guard let data = line.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let ts = obj["timestamp"] as? String,
                      let d = iso.date(from: ts), d >= startOfDay,
                      let msg = obj["message"] as? [String: Any],
                      let u = msg["usage"] as? [String: Any] else { continue }
                tokens += (u["input_tokens"] as? Int ?? 0) + (u["output_tokens"] as? Int ?? 0)
                msgs += 1
            }
        }
        return (found ? tokens : nil, msgs)
    }

    // MARK: - Month view, new events and reminders
    nonisolated static func dayKey() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    var monthCells: [Date?] {
        let cal = Calendar.current
        guard let start = cal.date(from: cal.dateComponents([.year, .month], from: calMonth)),
              let range = cal.range(of: .day, in: .month, for: start) else { return [] }
        let lead = (cal.component(.weekday, from: start) - cal.firstWeekday + 7) % 7
        var cells: [Date?] = Array(repeating: nil, count: lead)
        for d in range { cells.append(cal.date(byAdding: .day, value: d - 1, to: start)) }
        return cells
    }

    func loadMonth() {
        guard calendarGranted, showCalendar else { eventDays = []; dayEvents = []; return }
        let cal = Calendar.current
        guard let start = cal.date(from: cal.dateComponents([.year, .month], from: calMonth)),
              let end = cal.date(byAdding: .month, value: 1, to: start) else { return }
        var days = Set<Int>()
        for e in store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil)) {
            days.insert(cal.component(.day, from: e.startDate))
        }
        eventDays = days
        loadDay()
    }

    func loadDay() {
        guard calendarGranted else { dayEvents = []; return }
        let cal = Calendar.current
        let start = cal.startOfDay(for: calSelected)
        guard let end = cal.date(byAdding: .day, value: 1, to: start) else { return }
        dayEvents = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
            .sorted { $0.startDate < $1.startDate }
            .prefix(5)
            .map {
                CalEvent(id: ($0.eventIdentifier ?? UUID().uuidString) + "\($0.startDate.timeIntervalSince1970)",
                         title: $0.title ?? "Event", start: $0.startDate, end: $0.endDate, location: $0.location ?? "")
            }
    }

    func selectDay(_ d: Date) { calSelected = d; loadDay() }

    func shiftMonth(_ by: Int) {
        if let d = Calendar.current.date(byAdding: .month, value: by, to: calMonth) { calMonth = d; loadMonth() }
    }

    private func nextHour() -> Date {
        let cal = Calendar.current
        let base = cal.date(bySetting: .minute, value: 0, of: Date()) ?? Date()
        return cal.date(byAdding: .hour, value: 1, to: base) ?? Date().addingTimeInterval(3600)
    }

    func openEventForm() {
        newTitle = ""
        newStart = Calendar.current.isDateInToday(calSelected) ? nextHour() : (Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: calSelected) ?? calSelected)
        calMode = 1
    }

    func openReminderForm() {
        newTitle = ""
        newStart = nextHour()
        calMode = 2
        if !remindersGranted { requestReminders() }
    }

    func toast(_ text: String) {
        calToast = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.calToast = "" }
    }

    func saveEvent() {
        let t = newTitle.trimmingCharacters(in: .whitespaces)
        guard calendarGranted, !t.isEmpty else { toast("Type a title first"); return }
        let ev = EKEvent(eventStore: store)
        ev.title = t
        ev.startDate = newStart
        ev.endDate = newStart.addingTimeInterval(Double(newMinutes) * 60)
        ev.calendar = store.defaultCalendarForNewEvents
        if newAlert { ev.addAlarm(EKAlarm(relativeOffset: -600)) }
        do {
            try store.save(ev, span: .thisEvent)
            calSelected = newStart
            calMonth = newStart
            calMode = 0
            newTitle = ""
            textFocused = false
            refreshCalendar()
            toast("Event added ✓")
        } catch {
            toast("Could not save the event")
        }
    }

    private var remindersKeyPresent: Bool {
        Bundle.main.object(forInfoDictionaryKey: "NSRemindersFullAccessUsageDescription") != nil
    }

    func requestReminders() {
        guard remindersKeyPresent else { toast("Rebuild with the new build.sh to use Reminders"); return }
        NSApp.activate(ignoringOtherApps: true)
        let done: @Sendable (Bool, Error?) -> Void = { [weak self] _, _ in
            Task { @MainActor in self?.refreshReminders() }
        }
        if #available(macOS 14.0, *) {
            store.requestFullAccessToReminders(completion: done)
        } else {
            store.requestAccess(to: .reminder, completion: done)
        }
    }

    func refreshReminders() {
        let st = EKEventStore.authorizationStatus(for: .reminder)
        var ok = false
        if #available(macOS 14.0, *) { ok = (st == .fullAccess) } else { ok = (st == .authorized) }
        remindersGranted = ok
        guard ok else { reminders = []; return }
        let pred = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: Date().addingTimeInterval(30 * 86400), calendars: nil)
        store.fetchReminders(matching: pred) { [weak self] list in
            let items = (list ?? []).prefix(5).map {
                ReminderItem(id: $0.calendarItemIdentifier, title: $0.title ?? "Reminder",
                             due: $0.dueDateComponents.flatMap { Calendar.current.date(from: $0) })
            }
            let result = Array(items)
            Task { @MainActor in self?.reminders = result }
        }
    }

    func saveReminder() {
        let t = newTitle.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { toast("Type what to remind you about"); return }
        guard remindersGranted else { requestReminders(); return }
        let r = EKReminder(eventStore: store)
        r.title = t
        r.calendar = store.defaultCalendarForNewReminders()
        r.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: newStart)
        r.addAlarm(EKAlarm(absoluteDate: newStart))
        do {
            try store.save(r, commit: true)
            calMode = 0
            calList = 1
            newTitle = ""
            textFocused = false
            refreshReminders()
            toast("Reminder added ✓")
        } catch {
            toast("Could not save the reminder")
        }
    }

    func completeReminder(_ id: String) {
        if let r = store.calendarItem(withIdentifier: id) as? EKReminder {
            r.isCompleted = true
            try? store.save(r, commit: true)
            refreshReminders()
        }
    }

    // MARK: - Stock picker
    var symbolList: [String] {
        symbols.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces).uppercased() }
            .filter { !$0.isEmpty }
    }

    private func reorderQuotes() {
        let list = symbolList
        quotes = list.compactMap { sym in quotes.first(where: { $0.id == sym }) }
    }

    func addStock(_ sym: String) {
        var list = symbolList
        let s = sym.uppercased()
        if !list.contains(s) { list.append(s) }
        symbols = list.prefix(6).joined(separator: ", ")
        stockQuery = ""
        stockSuggestions = []
        refreshQuotes()
    }

    func removeStock(_ sym: String) {
        symbols = symbolList.filter { $0 != sym }.joined(separator: ", ")
        reorderQuotes()
    }

    func pinStock(_ sym: String) {
        symbols = ([sym] + symbolList.filter { $0 != sym }).joined(separator: ", ")
        reorderQuotes()
    }

    func searchStocks() {
        let q = stockQuery.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { stockSuggestions = []; return }
        Task.detached {
            try? await Task.sleep(nanoseconds: 300_000_000)
            let still = await MainActor.run { self.stockQuery.trimmingCharacters(in: .whitespaces) == q }
            guard still else { return }
            let res = await Model.fetchSuggestions(q)
            await MainActor.run {
                if self.stockQuery.trimmingCharacters(in: .whitespaces) == q { self.stockSuggestions = res }
            }
        }
    }

    nonisolated static func fetchSuggestions(_ q: String) async -> [StockSuggestion] {
        guard let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://query2.finance.yahoo.com/v1/finance/search?q=\(enc)&quotesCount=6&newsCount=0") else { return [] }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let quotes = root["quotes"] as? [[String: Any]] else { return [] }
        return quotes.compactMap { d in
            guard let sym = d["symbol"] as? String else { return nil }
            let name = (d["shortname"] as? String) ?? (d["longname"] as? String) ?? sym
            return StockSuggestion(id: sym, name: name, exch: (d["exchDisp"] as? String) ?? "")
        }
    }

    // MARK: - Focus sessions
    func startFocusSession(asBreak b: Bool = false) {
        focusBreak = b
        focusTotal = b ? 300 : Double(focusLength * 60)
        focusPaused = nil
        focusEnd = Date().addingTimeInterval(focusTotal)
        if !b { runShortcut("Island Focus On") }
    }

    func pauseFocus() {
        if let e = focusEnd { focusPaused = max(0, e.timeIntervalSince(Date())); focusEnd = nil }
    }

    func resumeFocus() {
        if let r = focusPaused { focusEnd = Date().addingTimeInterval(r); focusPaused = nil }
    }

    func stopFocus() {
        let wasBreak = focusBreak
        focusEnd = nil
        focusPaused = nil
        focusBreak = false
        if !wasBreak { runShortcut("Island Focus Off") }
    }

    func finishFocus() {
        focusEnd = nil
        NSSound(named: "Glass")?.play()
        if focusBreak {
            focusBreak = false
            alert = "Break over. Ready for another round?"
        } else {
            focusSessions += 1
            UserDefaults.standard.set(focusSessions, forKey: "focus-" + Model.dayKey())
            alert = "Focus session done! Take a break 🎉"
            runShortcut("Island Focus Off")
        }
    }

    func runShortcut(_ name: String) {
        guard focusShortcuts else { return }
        Task.detached {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            p.arguments = ["run", name]
            try? p.run()
        }
    }

    // MARK: - Weather (Open-Meteo, no account needed)
    func setCity(_ c: CitySuggestion) {
        weatherLat = c.lat
        weatherLon = c.lon
        UserDefaults.standard.set(c.lat, forKey: "weatherLat")
        UserDefaults.standard.set(c.lon, forKey: "weatherLon")
        weatherCity = c.name
        weatherQuery = ""
        citySuggestions = []
        weather = nil
        refreshWeather()
    }

    func clearCity() {
        weatherCity = ""
        weather = nil
    }

    func searchCities() {
        let q = weatherQuery.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { citySuggestions = []; return }
        Task.detached {
            try? await Task.sleep(nanoseconds: 300_000_000)
            let still = await MainActor.run { self.weatherQuery.trimmingCharacters(in: .whitespaces) == q }
            guard still else { return }
            let res = await Model.fetchCities(q)
            await MainActor.run {
                if self.weatherQuery.trimmingCharacters(in: .whitespaces) == q { self.citySuggestions = res }
            }
        }
    }

    func refreshWeather() {
        guard showWeather, !weatherCity.isEmpty else { return }
        let lat = weatherLat
        let lon = weatherLon
        Task.detached {
            let w = await Model.fetchWeather(lat: lat, lon: lon)
            await MainActor.run { if let w { self.weather = w } }
        }
    }

    nonisolated static func fetchCities(_ q: String) async -> [CitySuggestion] {
        guard let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://geocoding-api.open-meteo.com/v1/search?name=\(enc)&count=5&language=en&format=json"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = root["results"] as? [[String: Any]] else { return [] }
        return results.compactMap { d in
            guard let name = d["name"] as? String, let lat = d["latitude"] as? Double, let lon = d["longitude"] as? Double else { return nil }
            let detail = [d["admin1"] as? String, d["country"] as? String].compactMap { $0 }.joined(separator: ", ")
            return CitySuggestion(id: "\(name)\(lat)\(lon)", name: name, detail: detail, lat: lat, lon: lon)
        }
    }

    nonisolated static func fetchWeather(lat: Double, lon: Double) async -> WeatherInfo? {
        let u = "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,apparent_temperature,weather_code,is_day&hourly=temperature_2m&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=5"
        guard let url = URL(string: u),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let cur = root["current"] as? [String: Any],
              let temp = cur["temperature_2m"] as? Double else { return nil }
        let feels = cur["apparent_temperature"] as? Double ?? temp
        let code = cur["weather_code"] as? Int ?? 3
        let isDay = (cur["is_day"] as? Int ?? 1) == 1
        let nowStr = cur["time"] as? String ?? ""

        var hourly: [Double] = []
        if let h = root["hourly"] as? [String: Any],
           let times = h["time"] as? [String],
           let temps = h["temperature_2m"] as? [Double] {
            let start = times.firstIndex(where: { $0 >= nowStr }) ?? 0
            hourly = Array(temps.dropFirst(start).prefix(12))
        }

        var days: [WeatherDay] = []
        var hi = temp
        var lo = temp
        if let d = root["daily"] as? [String: Any],
           let times = d["time"] as? [String],
           let codes = d["weather_code"] as? [Int],
           let his = d["temperature_2m_max"] as? [Double],
           let los = d["temperature_2m_min"] as? [Double] {
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd"
            if let h0 = his.first, let l0 = los.first { hi = h0; lo = l0 }
            for i in 1..<max(1, min(times.count, 5)) where i < codes.count && i < his.count && i < los.count {
                days.append(WeatherDay(id: i, date: f.date(from: times[i]) ?? Date(), code: codes[i], hi: his[i], lo: los[i]))
            }
        }
        return WeatherInfo(temp: temp, feels: feels, code: code, isDay: isDay, hi: hi, lo: lo, hourly: hourly, days: days)
    }

    // MARK: - AI web view
    func webView(for key: String) -> WKWebView {
        if let w = webViews[key] { return w }
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        let w = WKWebView(frame: .zero, configuration: cfg)
        w.setValue(false, forKey: "drawsBackground")
        w.wantsLayer = true
        w.allowsBackForwardNavigationGestures = true
        w.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15"
        if let u = URL(string: aiURL(key)) { w.load(URLRequest(url: u)) }
        webViews[key] = w
        return w
    }

    func aiURL(_ key: String) -> String {
        switch key {
        case "chatgpt": return "https://chatgpt.com"
        case "claude": return "https://claude.ai/new"
        default: return "https://gemini.google.com/app"
        }
    }

    func openAIInBrowser() {
        if let u = URL(string: aiURL(aiService)) { NSWorkspace.shared.open(u) }
    }

    var elapsed: TimeInterval { swTotal + (swStart.map { now.timeIntervalSince($0) } ?? 0) }

    func toggleStopwatch() {
        if swStart != nil { swTotal = elapsed; swStart = nil }
        else { swStart = Date(); now = Date() }
    }

    // MARK: - Universal Media Polling & Controls
    func control(_ action: String) {
        let cmd: UInt32
        switch action {
        case "playpause": cmd = 2
        case "next track": cmd = 4
        case "previous track": cmd = 5
        default: cmd = 2
        }

        if media.send(cmd) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { self.refreshMedia() }
            return
        }

        if let p = legacyPlayer {
            Script.fire("tell application \"\(p)\" to \(action)") { [weak self] in self?.refreshMedia() }
        }
    }

    func refreshMedia() {
        if mediaBusy && Date().timeIntervalSince(mediaBusySince) < 6 { return }
        mediaBusy = true
        mediaBusySince = Date()
        let box = MediaReplyBox()
        media.fetchNowPlaying { [weak self] info in
            DispatchQueue.main.async {
                guard let self, !box.done else { return }
                box.done = true
                self.handleNowPlaying(info)
            }
        }
        // The private MediaRemote call can stop answering. That must never freeze the other players.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, !box.done else { return }
            box.done = true
            self.pollBrowserAndApps(fallbackTitle: "", fallbackArtist: "", fallbackPlaying: false, fallbackArt: nil)
        }
    }

    private func handleNowPlaying(_ info: [String: Any]) {
        let mrTitle = info["kMRMediaRemoteNowPlayingInfoTitle"] as? String ?? ""
        let mrArtist = info["kMRMediaRemoteNowPlayingInfoArtist"] as? String
            ?? info["kMRMediaRemoteNowPlayingInfoAlbum"] as? String ?? ""
        let rate = (info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue ?? 0
        let dur = (info["kMRMediaRemoteNowPlayingInfoDuration"] as? NSNumber)?.doubleValue ?? 0
        let elap = (info["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? NSNumber)?.doubleValue ?? 0
        let ts = info["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date ?? Date()
        let artData = info["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data

        if !mrTitle.isEmpty && dur > 0 {
            mediaBusy = false
            applyMediaState(
                player: nil,
                title: mrTitle,
                artist: mrArtist.isEmpty ? "Browser / Media" : mrArtist,
                playing: rate > 0,
                position: rate > 0 ? min(dur, elap + Date().timeIntervalSince(ts) * rate) : elap,
                duration: dur,
                art: artData.flatMap { NSImage(data: $0) },
                rate: rate > 0 ? rate : 1
            )
        } else {
            pollBrowserAndApps(fallbackTitle: mrTitle, fallbackArtist: mrArtist, fallbackPlaying: rate > 0, fallbackArt: artData.flatMap { NSImage(data: $0) })
        }
    }

    private func loadRemoteArt(_ u: URL) {
        let key = artKey
        Task.detached {
            if let (d, _) = try? await URLSession.shared.data(from: u), let img = NSImage(data: d) {
                await MainActor.run { if self.artKey == key { self.art = img } }
            }
        }
    }

    private func pollBrowserAndApps(fallbackTitle: String, fallbackArtist: String, fallbackPlaying: Bool, fallbackArt: NSImage?) {
        let knownKey = artKey
        let jsMetrics = "(() => { const v = document.querySelector('video') || document.querySelector('audio'); if (!v || !isFinite(v.duration) || !v.duration) return ''; const ch = document.querySelector('#channel-name a, .ytd-channel-name a')?.innerText || ''; return v.currentTime + '|' + v.duration + '|' + (!v.paused) + '|' + ch.split('|').join(' ') + '|' + v.playbackRate; })()"

        Script.poll.async { [weak self] in
            var playingBrowser: BrowserTrack?
            var browserFallback: BrowserTrack?

            func browserScript(_ app: String, safari: Bool) -> String {
                let titleProp = safari ? "name" : "title"
                let exec = safari ? "do JavaScript \"\(jsMetrics)\" in t" : "execute t javascript \"\(jsMetrics)\""
                return """
                with timeout of 4 seconds
                tell application "\(app)"
                  set out to ""
                  repeat with w in windows
                    repeat with t in tabs of w
                      set u to URL of t
                      if u contains "youtube.com/watch" or u contains "music.youtube.com" or u contains "open.spotify.com" then
                        set js to ""
                        try
                          set js to \(exec)
                        end try
                        set out to out & (\(titleProp) of t) & "||" & u & "||" & js & linefeed
                      end if
                    end repeat
                  end repeat
                  return out
                end tell
                end timeout
                """
            }

            for app in ["Google Chrome", "Arc", "Brave Browser", "Microsoft Edge"] {
                guard NSWorkspace.shared.runningApplications.contains(where: { $0.localizedName == app }) else { continue }
                if let raw = Script.runNow(browserScript(app, safari: false))?.stringValue,
                   let tr = BrowserTrack.pick(from: raw, source: app) {
                    if tr.playing { playingBrowser = tr; break }
                    if browserFallback == nil { browserFallback = tr }
                }
            }
            if playingBrowser == nil, !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Safari").isEmpty {
                if let raw = Script.runNow(browserScript("Safari", safari: true))?.stringValue,
                   let tr = BrowserTrack.pick(from: raw, source: "Safari") {
                    if tr.playing { playingBrowser = tr } else if browserFallback == nil { browserFallback = tr }
                }
            }

            var natives: [NativeTrack] = []
            if playingBrowser == nil {
                for (name, bid) in [("Spotify", "com.spotify.client"), ("Music", "com.apple.Music")]
                where !NSRunningApplication.runningApplications(withBundleIdentifier: bid).isEmpty {
                    let raw = Script.runNow("""
                    with timeout of 3 seconds
                    tell application "\(name)"
                      if player state is stopped then return ""
                      return (name of current track) & linefeed & (artist of current track) & linefeed & (player position as text) & linefeed & (player state as text) & linefeed & (duration of current track as text)
                    end tell
                    end timeout
                    """)?.stringValue ?? ""
                    let parts = raw.components(separatedBy: "\n")
                    guard parts.count == 5 else { continue }
                    let t = parts[0]
                    let a = parts[1]
                    let pos = Double(parts[2].replacingOccurrences(of: ",", with: ".")) ?? 0
                    let len = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 1
                    var nt = NativeTrack(player: name, title: t, artist: a, playing: parts[3] == "playing",
                                         position: pos, duration: max(1, name == "Spotify" ? len / 1000 : len))
                    if knownKey != a + t {
                        if name == "Music" {
                            if let d = Script.runNow("with timeout of 3 seconds\ntell application \"Music\" to get data of artwork 1 of current track\nend timeout")?.data {
                                nt.art = NSImage(data: d)
                            }
                        } else if let urlStr = Script.runNow("tell application \"Spotify\" to get artwork url of current track")?.stringValue {
                            nt.artURL = URL(string: urlStr)
                        }
                    }
                    natives.append(nt)
                }
            }
            let chosenNative = natives.first(where: { $0.playing }) ?? natives.first
            let pb = playingBrowser
            let bf = browserFallback

            DispatchQueue.main.async {
                guard let self else { return }
                self.mediaBusy = false
                if let t = pb {
                    self.applyBrowser(t)
                } else if let n = chosenNative {
                    self.applyMediaState(player: n.player, title: n.title, artist: n.artist, playing: n.playing,
                                         position: n.position, duration: n.duration, art: n.art)
                    if n.art == nil, let u = n.artURL { self.loadRemoteArt(u) }
                } else if let t = bf {
                    self.applyBrowser(t)
                } else if !fallbackTitle.isEmpty {
                    self.applyMediaState(player: nil, title: fallbackTitle, artist: fallbackArtist, playing: fallbackPlaying,
                                         position: self.position, duration: self.duration, art: fallbackArt)
                } else {
                    self.legacyPlayer = nil
                    self.title = ""
                    self.artist = ""
                    self.lyric = ""
                    self.nextLyric = ""
                    self.art = nil
                    self.artKey = ""
                    self.playing = false
                    self.lastElapsedTimestamp = nil
                }
            }
        }
    }

    private func applyBrowser(_ tr: BrowserTrack) {
        applyMediaState(player: nil, title: tr.title, artist: tr.artist, playing: tr.playing,
                        position: tr.position ?? 0, duration: tr.duration ?? 1, art: nil,
                        rate: tr.rate, timeKnown: tr.position != nil)
        browserSource = tr.source
        let key = artKey
        if art == nil, let u = tr.thumb, thumbFailed != u.absoluteString, !thumbBusy {
            thumbBusy = true
            Task.detached {
                let img = (try? await URLSession.shared.data(from: u)).flatMap { NSImage(data: $0.0) }
                await MainActor.run {
                    self.thumbBusy = false
                    if let img { if self.artKey == key { self.art = img } } else { self.thumbFailed = u.absoluteString }
                }
            }
        }
    }

    private func applyMediaState(player: String?, title: String, artist: String, playing: Bool, position: Double, duration: Double, art: NSImage?, rate: Double = 1, timeKnown: Bool = true) {
        self.legacyPlayer = player
        if player != nil { self.browserSource = nil }
        self.title = title
        self.artist = artist
        self.playing = playing
        self.position = position
        self.duration = max(1, duration)
        self.timeKnown = timeKnown
        self.mediaRate = rate > 0 ? rate : 1
        self.lastElapsedBase = position
        self.lastElapsedTimestamp = (playing && timeKnown) ? Date() : nil

        let key = artist + title
        if key != self.artKey {
            self.artKey = key
            self.art = art
            self.fetchOnlineLyricsIfNeeded(title: title, artist: artist)
        } else if self.art == nil, let art {
            self.art = art
        }
        (self.lyric, self.nextLyric) = self.lyricLines(at: position)
    }

    private func fetchOnlineLyricsIfNeeded(title: String, artist: String) {
        let cleanTitle = cleanedTrackTitle(title)
        let cacheKey = "\(artist)|\(cleanTitle)"
        guard !cleanTitle.isEmpty, cacheKey != lyricFetchKey, fetchedLyricCache[cacheKey] == nil else { return }
        lyricFetchKey = cacheKey

        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music/Lyrics")
        let localFile = dir.appendingPathComponent("\(cleanTitle).lrc".replacingOccurrences(of: "/", with: "_"))
        if FileManager.default.fileExists(atPath: localFile.path) { return }

        let skipArtist = artist.contains("Chrome") || artist.contains("Arc") || artist.contains("Safari") || artist.contains("Brave") || artist.contains("Enable View")
        var comps = URLComponents(string: "https://lrclib.net/api/search")
        comps?.queryItems = [URLQueryItem(name: "q", value: skipArtist ? cleanTitle : "\(cleanTitle) \(artist)")]
        guard let url = comps?.url else { return }

        Task.detached {
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let items = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
                  let match = items.first(where: { ($0["syncedLyrics"] as? String)?.isEmpty == false }),
                  let synced = match["syncedLyrics"] as? String else { return }

            try? synced.write(to: localFile, atomically: true, encoding: .utf8)
            await MainActor.run {
                self.fetchedLyricCache[cacheKey] = synced
                (self.lyric, self.nextLyric) = self.lyricLines(at: self.position)
            }
        }
    }

    private func cleanedTrackTitle(_ raw: String) -> String {
        raw.replacingOccurrences(of: #"\s*[\(\[].*?(official|video|audio|lyrics|hd|4k|mv).*?[\)\]]"#, with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: " - YouTube", with: "")
            .trimmingCharacters(in: .whitespaces)
    }

    func lyricLines(at position: Double) -> (String, String) {
        guard !title.isEmpty else { return ("", "") }
        let cleanTitle = cleanedTrackTitle(title)
        let cacheKey = "\(artist)|\(cleanTitle)"
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Music/Lyrics")
        let candidates = [
            "\(artist) - \(title).lrc",
            "\(artist) - \(cleanTitle).lrc",
            "\(cleanTitle).lrc"
        ].map { $0.replacingOccurrences(of: "/", with: "_") }

        let text: String?
        if let c = fetchedLyricCache[cacheKey] {
            text = c
        } else if let c = diskLyricCache[cacheKey] {
            text = c.isEmpty ? nil : c
        } else {
            let found = candidates.compactMap({ try? String(contentsOf: dir.appendingPathComponent($0), encoding: .utf8) }).first
            diskLyricCache[cacheKey] = found ?? ""
            text = found
        }

        guard let text else { return ("Searching lyrics...", "") }

        var current = "♪"
        for line in text.components(separatedBy: .newlines) {
            guard line.hasPrefix("["), let close = line.firstIndex(of: "]") else { continue }
            let stamp = line[line.index(after: line.startIndex)..<close].split(separator: ":")
            guard stamp.count == 2, let m = Double(stamp[0]), let s = Double(stamp[1]) else { continue }
            let words = String(line[line.index(after: close)...])
            if m * 60 + s > position { return (current, words) }
            current = words
        }
        return (current, "")
    }
}

struct BrowserTrack {
    var title: String
    var artist: String
    var playing: Bool
    var position: Double?
    var duration: Double?
    var rate: Double
    var thumb: URL?
    var source = ""

    // Several YouTube tabs can be open: prefer the one that is actually playing.
    static func pick(from raw: String, source: String) -> BrowserTrack? {
        var all: [BrowserTrack] = []
        for line in raw.components(separatedBy: .newlines) where !line.isEmpty {
            let p = line.components(separatedBy: "||")
            guard p.count >= 2 else { continue }
            let title = p[0].replacingOccurrences(of: " - YouTube", with: "").trimmingCharacters(in: .whitespaces)
            let m = (p.count > 2 ? p[2] : "").components(separatedBy: "|")
            var t = BrowserTrack(title: title, artist: source, playing: false, position: nil, duration: nil, rate: 1, thumb: nil, source: source)
            if m.count >= 3, let pos = Double(m[0]), let dur = Double(m[1]), dur.isFinite, dur > 0 {
                t.position = pos
                t.duration = dur
                t.playing = m[2] == "true"
                if m.count >= 4, !m[3].isEmpty { t.artist = m[3] }
                if m.count >= 5, let r = Double(m[4]), r > 0 { t.rate = r }
            } else {
                t.artist = "\(source) · allow JavaScript from Apple Events for time"
            }
            if p[1].contains("youtube.com"), let r = p[1].range(of: "v=") {
                let id = p[1][r.upperBound...].prefix(while: { $0 != "&" })
                t.thumb = URL(string: "https://i.ytimg.com/vi/\(id)/mqdefault.jpg")
            }
            all.append(t)
        }
        return all.first(where: { $0.playing }) ?? all.first(where: { $0.position != nil }) ?? all.first
    }
}

// Face-ID style smiley (corner brackets + eyes + nose + smile)
struct FaceBrackets: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height, a = w * 0.30, c = w * 0.18
        var p = Path()
        p.move(to: CGPoint(x: 0, y: a)); p.addLine(to: CGPoint(x: 0, y: c))
        p.addQuadCurve(to: CGPoint(x: c, y: 0), control: .zero); p.addLine(to: CGPoint(x: a, y: 0))
        p.move(to: CGPoint(x: w - a, y: 0)); p.addLine(to: CGPoint(x: w - c, y: 0))
        p.addQuadCurve(to: CGPoint(x: w, y: c), control: CGPoint(x: w, y: 0)); p.addLine(to: CGPoint(x: w, y: a))
        p.move(to: CGPoint(x: w, y: h - a)); p.addLine(to: CGPoint(x: w, y: h - c))
        p.addQuadCurve(to: CGPoint(x: w - c, y: h), control: CGPoint(x: w, y: h)); p.addLine(to: CGPoint(x: w - a, y: h))
        p.move(to: CGPoint(x: a, y: h)); p.addLine(to: CGPoint(x: c, y: h))
        p.addQuadCurve(to: CGPoint(x: 0, y: h - c), control: CGPoint(x: 0, y: h)); p.addLine(to: CGPoint(x: 0, y: h - a))
        return p
    }
}

struct FaceFeatures: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height
        var p = Path()
        p.move(to: CGPoint(x: w * 0.33, y: h * 0.32)); p.addLine(to: CGPoint(x: w * 0.33, y: h * 0.45))
        p.move(to: CGPoint(x: w * 0.67, y: h * 0.32)); p.addLine(to: CGPoint(x: w * 0.67, y: h * 0.45))
        p.move(to: CGPoint(x: w * 0.5, y: h * 0.38)); p.addLine(to: CGPoint(x: w * 0.5, y: h * 0.56))
        p.addQuadCurve(to: CGPoint(x: w * 0.42, y: h * 0.58), control: CGPoint(x: w * 0.5, y: h * 0.6))
        p.move(to: CGPoint(x: w * 0.3, y: h * 0.68))
        p.addQuadCurve(to: CGPoint(x: w * 0.7, y: h * 0.68), control: CGPoint(x: w * 0.5, y: h * 0.92))
        return p
    }
}

struct FaceSmiley: View {
    let progress: Double
    let color: Color
    var body: some View {
        let p = CGFloat(progress)
        let style = StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round)
        ZStack {
            FaceBrackets().trim(from: 0, to: min(1, p * 1.6)).stroke(color, style: style)
            FaceFeatures().trim(from: 0, to: max(0, min(1, (p - 0.35) * 1.8))).stroke(color, style: style)
        }
        .scaleEffect(0.86 + 0.14 * min(1, p * 1.3))
        .shadow(color: color.opacity(0.5 * Double(min(1, p))), radius: 2)
    }
}

// MARK: - Camera
final class Camera: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "camera")
    @Published var flash = false
    @Published var statusText = ""

    func start() {
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
        }
        AVCaptureDevice.requestAccess(for: .video) { ok in
            guard ok else {
                DispatchQueue.main.async { self.statusText = "Enable Camera in System Settings" }
                return
            }
            self.queue.async {
                if self.session.inputs.isEmpty {
                    self.session.beginConfiguration()
                    self.session.sessionPreset = .photo
                    if let device = AVCaptureDevice.default(for: .video),
                       let input = try? AVCaptureDeviceInput(device: device),
                       self.session.canAddInput(input) {
                        self.session.addInput(input)
                    }
                    if self.session.canAddOutput(self.output) {
                        self.session.addOutput(self.output)
                    }
                    self.session.commitConfiguration()
                }
                if !self.session.isRunning {
                    self.session.startRunning()
                }
            }
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    func snap() {
        DispatchQueue.main.async {
            self.flash = true
            NSSound(named: "Tink")?.play()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                self.flash = false
            }
        }
        queue.async {
            if !self.session.isRunning {
                self.session.startRunning()
            }
            guard self.session.outputs.contains(self.output) else { return }
            let settings = AVCapturePhotoSettings()
            self.output.capturePhoto(with: settings, delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        guard let data = photo.fileDataRepresentation(),
              let dir = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first else { return }
        let url = dir.appendingPathComponent("Island-\(Int(Date().timeIntervalSince1970)).jpg")
        try? data.write(to: url)
        DispatchQueue.main.async {
            self.statusText = "Saved to Desktop!"
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                self.statusText = ""
            }
        }
    }
}

struct Preview: NSViewRepresentable {
    let camera: Camera
    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let layer = AVCaptureVideoPreviewLayer(session: camera.session)
        layer.videoGravity = .resizeAspectFill
        view.layer = layer
        view.wantsLayer = true
        camera.start()
        return view
    }
    func updateNSView(_ view: NSView, context: Context) {}
}

func clock(_ t: TimeInterval) -> String {
    guard t.isFinite else { return "--:--" }
    let total = max(0, Int(min(t, 359_999)))
    if total >= 3600 { return String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60) }
    return String(format: "%02d:%02d", total / 60, total % 60)
}

// MARK: - Main Island View
struct Island: View {
    @ObservedObject var m: Model
    @StateObject private var camera = Camera()

    var contentHeight: CGFloat { m.contentHeight }

    var open: Bool { m.expanded || m.alert != nil || m.activeCall != nil || m.notif != nil }
    var hasActiveActivity: Bool { m.playing || m.timerEnd != nil || m.swStart != nil || m.playtimeActive || m.micActive }
    let accent = Color(white: 0.96)
    let callGreen = Color(red: 0.15, green: 0.88, blue: 0.45)
    let faceGreen = Color(red: 0.20, green: 0.86, blue: 0.42)

    static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "h:mm"
        return f
    }()

    static func notchWidth() -> CGFloat {
        guard let s = NSScreen.main else { return 120 }
        if s.safeAreaInsets.top > 0, let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea {
            return max(100, s.frame.width - l.width - r.width)
        }
        return 120
    }

    var smileyProgress: Double { min(1, max(0, m.now.timeIntervalSince(m.unlockStamp) / 1.0)) }

    var body: some View {
        let notchHeight = max(28, NSScreen.main?.safeAreaInsets.top ?? 32)
        let notchW = Island.notchWidth()
        let compactW = notchW + (m.playing ? 270 : 170)

        ZStack(alignment: .top) {
            Color.clear
                .frame(width: open ? 480 : compactW + 20, height: open ? contentHeight + 175 : notchHeight + 10)
                .contentShape(Rectangle())

            VStack(spacing: 0) {
                if open {
                    Spacer().frame(height: notchHeight)
                    expandedView
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                } else {
                    compactBar(notchW: notchW)
                        .frame(height: notchHeight)
                        .padding(.horizontal, 16)
                        .contentShape(Rectangle())
                        .onTapGesture { m.togglePin() }
                }
            }
            .frame(width: open ? 480 : compactW)
            .animation(.spring(response: 0.32, dampingFraction: 0.82), value: compactW)
            .background(
                ZStack {
                    if open {
                        GlassBackground()
                        Color.black.opacity(0.62)
                        if m.tab == .weather, let w = m.weather {
                            WeatherScene(code: w.code, isDay: w.isDay)
                        } else {
                            if m.tab == .music, let tiny = m.artTiny {
                                Image(nsImage: tiny).resizable().interpolation(.high).scaledToFill()
                                    .saturation(1.1).opacity(0.16)
                            }
                            LinearGradient(colors: [Color.white.opacity(0.08), Color.clear], startPoint: .top, endPoint: .center)
                            LinearGradient(colors: [Color.clear, Color.black.opacity(0.4)], startPoint: .center, endPoint: .bottom)
                        }
                    } else {
                        Color.black
                    }
                }
            )
            .clipShape(NotchContour(topShoulder: open ? 16 : 10, bottomRadius: open ? 34 : 16))
            .overlay(
                NotchContour(topShoulder: open ? 16 : 10, bottomRadius: open ? 34 : 16)
                    .stroke(
                        LinearGradient(
                            colors: m.activeCall != nil
                                ? [callGreen.opacity(0.85), callGreen.opacity(0.2)]
                                : [Color.white.opacity(0.32), Color.white.opacity(0.06)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: m.activeCall != nil ? 1.5 : 1
                    )
            )
            .overlay(alignment: .bottom) {
                if open && m.activeCall == nil && m.showPets {
                    HStack(spacing: 6) {
                        ForEach(m.activePets) { pet in
                            TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { ctx in
                                PetAvatar(kind: pet, time: ctx.date, scale: 0.88)
                            }
                        }
                    }
                    .offset(y: 16)
                }
            }
            .shadow(color: m.activeCall != nil ? callGreen.opacity(0.35) : Color.black.opacity(open ? 0.55 : 0.25), radius: open ? 18 : 6, y: 6)
            .onChange(of: m.expanded) { isOpen in
                if !isOpen { camera.stop() }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            m.files += urls.filter { $0.isFileURL }
            return true
        } isTargeted: { over in
            if over { m.tab = .airdrop; m.setHover(true) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundColor(.white)
        .fontDesign(.rounded)
        .preferredColorScheme(.dark)
    }

    var compactPill: some View {
        HStack(spacing: 8) {
            if m.micActive {
                Circle()
                    .fill(callGreen)
                    .frame(width: 7, height: 7)
                Text("Call / Mic Active")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(callGreen)
            } else if m.playtimeActive {
                Text(m.companionPet.badge)
                Text("Playtime (ESC)")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(accent)
            } else if m.playing {
                HStack(spacing: 2) {
                    ForEach(0..<4, id: \.self) { idx in
                        let wave = abs(sin(m.now.timeIntervalSince1970 * 6 + Double(idx))) * 8 + 3
                        RoundedRectangle(cornerRadius: 1)
                            .fill(accent)
                            .frame(width: 2, height: wave)
                    }
                }
                Text(m.title)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
            } else if let end = m.timerEnd {
                Image(systemName: "timer").font(.system(size: 10)).foregroundColor(accent)
                Text(clock(end.timeIntervalSince(m.now).rounded(.up)))
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                    .foregroundColor(accent)
            } else if m.swStart != nil {
                Image(systemName: "stopwatch").font(.system(size: 10)).foregroundColor(accent)
                Text(clock(m.elapsed))
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
            }
            Spacer(minLength: 4)
            if let level = m.battery {
                Text("\(m.charging ? "⚡" : "")\(level)%")
                    .font(.system(size: 10, weight: .bold).monospacedDigit())
                    .foregroundColor(level <= 20 ? .red : .white.opacity(0.8))
            }
        }
    }

    func compactBar(notchW: CGFloat) -> some View {
        HStack(spacing: 0) {
            compactLeft.frame(maxWidth: .infinity, alignment: .leading)
            Spacer().frame(width: notchW)
            compactRight.frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    var compactLeft: some View {
        HStack(spacing: 6) {
            compactLeftMain
            privacyDots
        }
    }

    @ViewBuilder var privacyDots: some View {
        HStack(spacing: 3) {
            if m.showPrivacy && m.camLive { Circle().fill(Color.green).frame(width: 6, height: 6) }
            if m.showPrivacy && m.micLive { Circle().fill(Color.orange).frame(width: 6, height: 6) }
            if m.showFocus && m.focusOn {
                Image(systemName: "moon.fill").font(.system(size: 9)).foregroundColor(Color(red: 0.62, green: 0.52, blue: 1.0))
            }
        }
    }

    var idleSlots: [String] {
        var slots: [String] = []
        if m.showClock { slots.append("time") }
        if m.stockInBar && m.showMarkets && !m.quotes.isEmpty { slots.append("stock") }
        if m.showWeather && m.weather != nil { slots.append("weather") }
        return slots
    }

    @ViewBuilder var idleRight: some View {
        let slots = idleSlots
        let slot = slots.isEmpty ? "none" : slots[(Int(m.now.timeIntervalSince1970) / 5) % slots.count]
        if slot == "stock", let q = m.quotes.first {
            HStack(spacing: 3) {
                Text(q.shortSymbol).font(.system(size: 10, weight: .bold)).foregroundColor(.white.opacity(0.75))
                Text(q.pctText).font(.system(size: 10, weight: .bold).monospacedDigit())
                    .foregroundColor(q.pct >= 0 ? faceGreen : .red)
            }
        } else if slot == "weather", let w = m.weather {
            HStack(spacing: 3) {
                Image(systemName: w.symbol).symbolRenderingMode(.multicolor).font(.system(size: 11))
                Text("\(Int(w.temp.rounded()))°").font(.system(size: 13, weight: .semibold).monospacedDigit())
            }
        } else if slot == "time" {
            HStack(spacing: 3) {
                if m.charging { Image(systemName: "bolt.fill").font(.system(size: 9)).foregroundColor(faceGreen) }
                Text(Island.timeFormatter.string(from: m.now))
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
            }
        }
    }

    @ViewBuilder var compactLeftMain: some View {
        if let h = m.hud {
            Image(systemName: hudIcon(h)).font(.system(size: 13, weight: .semibold))
        } else if let app = m.inCallApp {
            HStack(spacing: 4) {
                Image(systemName: "phone.fill").font(.system(size: 11, weight: .bold)).foregroundColor(callGreen)
                Text(String(app.prefix(9))).font(.system(size: 10, weight: .semibold)).foregroundColor(callGreen)
            }
        } else if m.playtimeActive {
            Text(m.companionPet.badge).font(.system(size: 14))
        } else if m.playing {
            HStack(spacing: 6) {
                VinylArt(art: m.art, accent: accent)
                Text(m.title)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                    .frame(maxWidth: 92, alignment: .leading)
            }
        } else if m.focusEnd != nil {
            Image(systemName: m.focusBreak ? "cup.and.saucer.fill" : "target").font(.system(size: 12, weight: .bold)).foregroundColor(accent)
        } else if m.timerEnd != nil {
            Image(systemName: "timer").font(.system(size: 12, weight: .bold)).foregroundColor(accent)
        } else if m.swStart != nil {
            Image(systemName: "stopwatch").font(.system(size: 12, weight: .bold)).foregroundColor(accent)
        } else if m.soonEvent != nil {
            Image(systemName: "calendar").font(.system(size: 12, weight: .bold)).foregroundColor(.red)
        } else if m.showFace {
            AnimatedSmiley(stamp: m.unlockStamp, color: faceGreen)
        }
    }

    @ViewBuilder var compactRight: some View {
        if let h = m.hud {
            HStack(spacing: 5) {
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.25)).frame(width: 38, height: 4)
                    Capsule().fill(Color.white).frame(width: max(2, 38 * CGFloat(h.value)), height: 4)
                }
                Text("\(Int(h.value * 100))").font(.system(size: 10, weight: .bold).monospacedDigit())
            }
        } else if m.inCallApp != nil {
            Text(clock(m.now.timeIntervalSince(m.callStart)))
                .font(.system(size: 12, weight: .bold).monospacedDigit()).foregroundColor(callGreen)
        } else if m.playtimeActive {
            Text("ESC").font(.system(size: 10, weight: .heavy)).foregroundColor(accent)
        } else if m.playing {
            WaveBars(accent: accent)
        } else if let fe = m.focusEnd {
            Text(clock(fe.timeIntervalSince(m.now).rounded(.up)))
                .font(.system(size: 12, weight: .bold).monospacedDigit()).foregroundColor(accent)
        } else if let end = m.timerEnd {
            Text(clock(end.timeIntervalSince(m.now).rounded(.up)))
                .font(.system(size: 12, weight: .bold).monospacedDigit()).foregroundColor(accent)
        } else if m.swStart != nil {
            Text(clock(m.elapsed)).font(.system(size: 12, weight: .bold).monospacedDigit())
        } else if let e = m.soonEvent {
            Text(shortCountdown(e.start.timeIntervalSince(m.now)))
                .font(.system(size: 12, weight: .bold).monospacedDigit()).foregroundColor(.red)
        } else if m.now.timeIntervalSince(m.unlockStamp) < 1.8 {
            Image(systemName: "lock.open.fill").font(.system(size: 12, weight: .bold)).foregroundColor(faceGreen)
        } else {
            idleRight
        }
    }

    var settingsButton: some View {
        Button {
            m.haptic()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { m.tab = .settings }
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 32, height: 32)
                .background(Circle().fill(m.tab == .settings ? accent : Color.white.opacity(0.08)))
                .overlay(Circle().stroke(Color.white.opacity(0.1), lineWidth: 1))
                .foregroundColor(m.tab == .settings ? Color.black : Color.white.opacity(0.7))
        }
        .buttonStyle(.plain)
    }

    var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(m.visibleTabs.filter { $0 != .settings }, id: \.self) { t in
                Button {
                    if t != .camera { camera.stop() }
                    m.haptic()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { m.tab = t }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: t.rawValue).font(.system(size: 11, weight: .semibold))
                        if m.tab == t {
                            Text(t.label).font(.system(size: 10, weight: .bold)).lineLimit(1)
                        }
                    }
                    .padding(.horizontal, m.tab == t ? 11 : 8)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(m.tab == t ? accent : Color.clear))
                    .foregroundColor(m.tab == t ? Color.black : Color.white.opacity(0.6))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Color.white.opacity(0.08)))
        .overlay(Capsule().stroke(Color.white.opacity(0.1), lineWidth: 1))
    }

    func pill(_ title: String, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(prominent ? accent : Color.white.opacity(0.12))
                .foregroundColor(prominent ? Color.black : Color.white)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Color.white.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: Calendar
    @ViewBuilder var calendarTab: some View {
        if !m.calendarGranted {
            VStack(spacing: 10) {
                Image(systemName: "calendar.badge.clock").font(.system(size: 34)).foregroundColor(accent)
                Text(m.calendarSetupMissing ? "Calendar permission text is missing. Use the new build.sh and rebuild."
                     : (m.calendarDenied ? "Calendar access is off for Island." : "See your calendar, add events and reminders right here."))
                    .font(.caption).multilineTextAlignment(.center).foregroundColor(.white.opacity(0.75))
                pill(m.calendarDenied ? "Open Settings" : "Allow Calendar", prominent: true) {
                    if m.calendarDenied, let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                        NSWorkspace.shared.open(u)
                    } else {
                        m.requestCalendar()
                    }
                }
            }
        } else if m.calMode != 0 {
            eventForm
        } else {
            monthView
        }
    }

    var monthView: some View {
        let cal = Calendar.current
        let cells = m.monthCells
        let names = (0..<7).map { cal.veryShortWeekdaySymbols[($0 + cal.firstWeekday - 1) % 7] }
        return VStack(spacing: 5) {
            HStack(spacing: 8) {
                Text(m.calMonth.formatted(.dateTime.month(.wide).year())).font(.system(size: 14, weight: .bold))
                Spacer()
                iconBtn("chevron.left") { m.shiftMonth(-1) }
                iconBtn("chevron.right") { m.shiftMonth(1) }
                pill("+ Event", prominent: true) { m.openEventForm() }
                pill("+ Reminder") { m.openReminderForm() }
            }
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(names[i]).font(.system(size: 9, weight: .semibold)).foregroundColor(.white.opacity(0.45)).frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 1) {
                ForEach(0..<cells.count, id: \.self) { i in
                    if let d = cells[i] { dayCell(d) } else { Color.clear.frame(height: 22) }
                }
            }
            Picker("", selection: $m.calList) {
                Text("Events").tag(0)
                Text("Reminders").tag(1)
            }
            .pickerStyle(.segmented).labelsHidden().controlSize(.small)
            if !m.calToast.isEmpty {
                Text(m.calToast).font(.caption2.bold()).foregroundColor(accent)
            }
            if m.calList == 0 {
                if m.dayEvents.isEmpty {
                    Text("Nothing on " + m.calSelected.formatted(.dateTime.day().month(.abbreviated)))
                        .font(.caption2).foregroundColor(.white.opacity(0.5)).padding(.top, 2)
                }
                ForEach(m.dayEvents.prefix(2)) { e in
                    card {
                        HStack(spacing: 8) {
                            Text(hhmm(e.start)).font(.system(size: 10, weight: .bold).monospacedDigit()).foregroundColor(accent)
                            Text(e.title).font(.system(size: 11)).lineLimit(1)
                            Spacer()
                        }
                    }
                }
            } else {
                if !m.remindersGranted {
                    pill("Allow Reminders", prominent: true) { m.requestReminders() }
                } else if m.reminders.isEmpty {
                    Text("No reminders coming up").font(.caption2).foregroundColor(.white.opacity(0.5)).padding(.top, 2)
                }
                ForEach(m.reminders.prefix(2)) { r in
                    card {
                        HStack(spacing: 8) {
                            Button { m.completeReminder(r.id) } label: {
                                Image(systemName: "circle").font(.system(size: 13)).foregroundColor(accent)
                            }
                            .buttonStyle(.plain)
                            Text(r.title).font(.system(size: 11)).lineLimit(1)
                            Spacer()
                            if let due = r.due { Text(hhmm(due)).font(.system(size: 9)).foregroundColor(.white.opacity(0.5)) }
                        }
                    }
                }
            }
        }
    }

    func dayCell(_ d: Date) -> some View {
        let cal = Calendar.current
        let day = cal.component(.day, from: d)
        let isSel = cal.isDate(d, inSameDayAs: m.calSelected)
        let isToday = cal.isDateInToday(d)
        return Button { m.selectDay(d) } label: {
            ZStack {
                if isSel { Circle().fill(accent) } else if isToday { Circle().stroke(accent, lineWidth: 1) }
                Text("\(day)")
                    .font(.system(size: 11, weight: (isToday || isSel) ? .bold : .regular))
                    .foregroundColor(isSel ? Color.black : Color.white)
                if m.eventDays.contains(day) && !isSel {
                    Circle().fill(accent).frame(width: 3, height: 3).offset(y: 9)
                }
            }
            .frame(height: 22)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    var eventForm: some View {
        VStack(spacing: 10) {
            HStack {
                Text(m.calMode == 1 ? "New event" : "New reminder").font(.system(size: 16, weight: .bold))
                Spacer()
                if !m.calToast.isEmpty { Text(m.calToast).font(.caption2.bold()).foregroundColor(accent) }
            }
            TextField(m.calMode == 1 ? "Event title" : "Remind me to…", text: $m.newTitle,
                      onEditingChanged: { m.textFocused = $0 },
                      onCommit: { if m.calMode == 1 { m.saveEvent() } else { m.saveReminder() } })
                .textFieldStyle(.roundedBorder)
            HStack(spacing: 8) {
                Text(m.calMode == 1 ? "Starts" : "Due").font(.caption).foregroundColor(.white.opacity(0.6)).frame(width: 44, alignment: .leading)
                DatePicker("", selection: $m.newStart, displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.field).labelsHidden()
                Spacer()
            }
            if m.calMode == 1 {
                HStack(spacing: 8) {
                    Text("Length").font(.caption).foregroundColor(.white.opacity(0.6)).frame(width: 44, alignment: .leading)
                    Picker("", selection: $m.newMinutes) {
                        Text("15m").tag(15)
                        Text("30m").tag(30)
                        Text("1h").tag(60)
                        Text("2h").tag(120)
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 170)
                    Spacer()
                }
                Toggle("Alert me 10 minutes before", isOn: $m.newAlert)
                    .toggleStyle(.switch).controlSize(.mini).font(.system(size: 11))
            }
            Spacer(minLength: 0)
            HStack {
                pill("Cancel") { m.calMode = 0; m.textFocused = false }
                Spacer()
                pill(m.calMode == 1 ? "Save event" : "Save reminder", prominent: true) {
                    if m.calMode == 1 { m.saveEvent() } else { m.saveReminder() }
                }
            }
        }
    }

    // MARK: Stocks & news
    @ViewBuilder var marketsTab: some View {
        VStack(spacing: 8) {
            Picker("", selection: $m.marketsMode) {
                Text("Stocks").tag(0)
                Text("News").tag(1)
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 170)
            if m.marketsMode == 0 { stocksPane } else { newsPane }
        }
    }

    var stocksPane: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundColor(.white.opacity(0.5))
                TextField("Search any stock: TCS, Apple, Nifty…", text: $m.stockQuery, onEditingChanged: { m.textFocused = $0 })
                    .textFieldStyle(.plain).font(.system(size: 12))
                if !m.stockQuery.isEmpty {
                    iconBtn("xmark.circle.fill") { m.stockQuery = "" }.foregroundColor(.white.opacity(0.5))
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Color.white.opacity(0.09)).clipShape(Capsule())
            ScrollView(showsIndicators: false) {
                VStack(spacing: 5) {
                    if !m.stockQuery.isEmpty {
                        if m.stockSuggestions.isEmpty {
                            Text("Searching…").font(.caption2).foregroundColor(.white.opacity(0.5)).padding(.top, 14)
                        }
                        ForEach(m.stockSuggestions) { sg in
                            Button { m.addStock(sg.id) } label: {
                                HStack(spacing: 8) {
                                    Text(sg.id).font(.system(size: 11, weight: .bold))
                                    Text(sg.name).font(.system(size: 10)).lineLimit(1).foregroundColor(.white.opacity(0.6))
                                    Spacer()
                                    Text(sg.exch).font(.system(size: 9)).foregroundColor(.white.opacity(0.4))
                                    Image(systemName: "plus.circle.fill").foregroundColor(accent)
                                }
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(Color.white.opacity(0.07)).clipShape(RoundedRectangle(cornerRadius: 9))
                            }
                            .buttonStyle(.plain)
                        }
                    } else if m.symbolList.isEmpty {
                        Text("Search above to add the stocks you care about.\nThe first one is pinned to the island bar.")
                            .font(.caption2).multilineTextAlignment(.center).foregroundColor(.white.opacity(0.55)).padding(.top, 22)
                    } else {
                        ForEach(m.symbolList, id: \.self) { sym in stockRow(sym) }
                    }
                }
            }
        }
    }

    func stockRow(_ sym: String) -> some View {
        let q = m.quotes.first(where: { $0.id == sym })
        let pinned = m.symbolList.first == sym
        return HStack(spacing: 8) {
            Button { m.pinStock(sym) } label: {
                Image(systemName: pinned ? "pin.fill" : "pin").font(.system(size: 10))
                    .foregroundColor(pinned ? accent : Color.white.opacity(0.35))
            }
            .buttonStyle(.plain)
            Text(q?.shortSymbol ?? sym).font(.system(size: 12, weight: .bold)).frame(width: 54, alignment: .leading)
            if let q {
                Sparkline(values: q.closes)
                    .stroke(q.pct >= 0 ? faceGreen : Color.red, lineWidth: 1.3)
                    .frame(height: 18)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(q.priceText).font(.system(size: 12, weight: .semibold).monospacedDigit())
                    Text(q.pctText).font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundColor(q.pct >= 0 ? faceGreen : Color.red)
                }
                .frame(width: 84, alignment: .trailing)
            } else {
                Spacer()
                Text("Loading…").font(.caption2).foregroundColor(.white.opacity(0.5))
            }
            Button { m.removeStock(sym) } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundColor(.white.opacity(0.4))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Color.white.opacity(0.07)).clipShape(RoundedRectangle(cornerRadius: 10))
    }

    var newsPane: some View {
        VStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(["Technology", "Business", "India", "Sports", "World", "Science", "Markets"], id: \.self) { t in
                        let on = m.newsQuery.lowercased() == t.lowercased()
                        Button { m.newsQuery = t; m.refreshNews() } label: {
                            Text(t).font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 10).padding(.vertical, 4)
                                .background(on ? accent : Color.white.opacity(0.1))
                                .foregroundColor(on ? Color.black : Color.white)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            HStack(spacing: 6) {
                Image(systemName: "newspaper").font(.system(size: 11)).foregroundColor(.white.opacity(0.5))
                TextField("Or type any topic / RSS link", text: $m.newsQuery,
                          onEditingChanged: { m.textFocused = $0 },
                          onCommit: { m.refreshNews() })
                    .textFieldStyle(.plain).font(.system(size: 12))
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Color.white.opacity(0.09)).clipShape(Capsule())
            ScrollView(showsIndicators: false) {
                VStack(spacing: 5) {
                    if m.headlines.isEmpty {
                        Text("Loading headlines (needs internet)…").font(.caption2).foregroundColor(.white.opacity(0.55)).padding(.top, 16)
                    }
                    ForEach(m.headlines.prefix(5)) { h in
                        Button {
                            if let l = h.link { NSWorkspace.shared.open(l) }
                        } label: {
                            Text(h.title).font(.system(size: 11)).lineLimit(2).multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(Color.white.opacity(0.07)).clipShape(RoundedRectangle(cornerRadius: 9))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    // MARK: AI (Gemini lives right inside the island)
    @ViewBuilder var aiTab: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(["gemini", "chatgpt", "claude"], id: \.self) { key in
                    let on = m.aiService == key
                    Button { m.aiService = key } label: {
                        Text(key == "chatgpt" ? "ChatGPT" : key.capitalized)
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(on ? accent : Color.white.opacity(0.1))
                            .foregroundColor(on ? Color.black : Color.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                iconBtn("arrow.clockwise") { m.webView(for: m.aiService).reload() }
                iconBtn("arrow.up.right.square") { m.openAIInBrowser() }
            }
            ZStack {
                ProgressView().controlSize(.small)
                WebContainer(web: m.webView(for: m.aiService))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.12), lineWidth: 1))
            if let t = m.aiTokens {
                Text("Claude Code today: \(tokenText(t)) tokens · \(m.aiMessages) replies")
                    .font(.system(size: 9)).foregroundColor(.white.opacity(0.45))
            }
        }
    }

    // MARK: Focus
    @ViewBuilder var focusTab: some View {
        let remaining: TimeInterval = m.focusEnd.map { $0.timeIntervalSince(m.now) } ?? m.focusPaused ?? Double(m.focusLength * 60)
        let running = m.focusEnd != nil
        let started = running || m.focusPaused != nil
        let progress = started ? min(1, max(0, 1 - remaining / max(1, m.focusTotal))) : 0
        HStack(spacing: 20) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.1), lineWidth: 9)
                Circle().trim(from: 0, to: CGFloat(progress))
                    .stroke(LinearGradient(colors: [Color.white, Color(white: 0.55)], startPoint: .top, endPoint: .bottom),
                            style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 2) {
                    Text(clock(remaining.rounded(.up))).font(.system(size: 30, weight: .bold).monospacedDigit())
                    Text(m.focusBreak ? "BREAK" : (started ? "FOCUSING" : "READY"))
                        .font(.system(size: 9, weight: .heavy)).foregroundColor(.white.opacity(0.55))
                }
            }
            .frame(width: 132, height: 132)
            VStack(alignment: .leading, spacing: 10) {
                if !started {
                    HStack(spacing: 6) {
                        ForEach([15, 25, 45, 60], id: \.self) { n in
                            Button { m.focusLength = n } label: {
                                Text("\(n)m").font(.system(size: 10, weight: .bold))
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(m.focusLength == n ? accent : Color.white.opacity(0.1))
                                    .foregroundColor(m.focusLength == n ? Color.black : Color.white)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                HStack(spacing: 8) {
                    if !started {
                        pill("Start focus", prominent: true) { m.startFocusSession() }
                        pill("5 min break") { m.startFocusSession(asBreak: true) }
                    } else {
                        if running { pill("Pause") { m.pauseFocus() } } else { pill("Resume", prominent: true) { m.resumeFocus() } }
                        pill("Stop") { m.stopFocus() }
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sessions today").font(.system(size: 9, weight: .semibold)).foregroundColor(.white.opacity(0.5))
                    HStack(spacing: 4) {
                        ForEach(0..<max(4, min(10, m.focusSessions)), id: \.self) { i in
                            Circle().fill(i < m.focusSessions ? accent : Color.white.opacity(0.15)).frame(width: 8, height: 8)
                        }
                    }
                }
                if m.focusReadable {
                    Label(m.focusOn ? "Do Not Disturb is on" : "Do Not Disturb is off", systemImage: m.focusOn ? "moon.fill" : "moon")
                        .font(.system(size: 10)).foregroundColor(m.focusOn ? Color(red: 0.62, green: 0.52, blue: 1.0) : .white.opacity(0.5))
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Weather
    @ViewBuilder var weatherTab: some View {
        if m.weatherCity.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "cloud.sun.fill").symbolRenderingMode(.multicolor).font(.system(size: 34))
                Text("Pick your city to see the weather here").font(.caption).foregroundColor(.white.opacity(0.7))
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundColor(.white.opacity(0.5))
                    TextField("Search a city, e.g. Bengaluru", text: $m.weatherQuery, onEditingChanged: { m.textFocused = $0 })
                        .textFieldStyle(.plain).font(.system(size: 12))
                }
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Color.white.opacity(0.09)).clipShape(Capsule())
                ForEach(m.citySuggestions) { c in
                    Button { m.setCity(c) } label: {
                        HStack {
                            Text(c.name).font(.system(size: 12, weight: .semibold))
                            Text(c.detail).font(.system(size: 10)).foregroundColor(.white.opacity(0.55)).lineLimit(1)
                            Spacer()
                            Image(systemName: "plus.circle.fill").foregroundColor(accent)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color.white.opacity(0.07)).clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
        } else if let w = m.weather {
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(m.weatherCity).font(.system(size: 12, weight: .semibold)).foregroundColor(.white.opacity(0.65))
                    HStack(spacing: 8) {
                        Image(systemName: w.symbol).symbolRenderingMode(.multicolor).font(.system(size: 38))
                        Text("\(Int(w.temp.rounded()))°").font(.system(size: 54, weight: .bold))
                    }
                    Text("\(w.summary) · feels \(Int(w.feels.rounded()))°").font(.system(size: 11)).foregroundColor(.white.opacity(0.75))
                    Text("H \(Int(w.hi.rounded()))°   L \(Int(w.lo.rounded()))°").font(.system(size: 10, weight: .medium)).foregroundColor(.white.opacity(0.5))
                }
                VStack(spacing: 10) {
                    Sparkline(values: w.hourly)
                        .stroke(LinearGradient(colors: [Color.white.opacity(0.95), Color.white.opacity(0.5)], startPoint: .leading, endPoint: .trailing),
                                style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                        .frame(height: 50)
                    Text("Next 12 hours").font(.system(size: 9, weight: .semibold)).foregroundColor(.white.opacity(0.45))
                    HStack(spacing: 6) {
                        ForEach(w.days) { d in
                            VStack(spacing: 3) {
                                Text(d.date.formatted(.dateTime.weekday(.abbreviated))).font(.system(size: 9, weight: .semibold)).foregroundColor(.white.opacity(0.55))
                                Image(systemName: weatherSymbol(d.code, true)).symbolRenderingMode(.multicolor).font(.system(size: 14))
                                Text("\(Int(d.hi.rounded()))°").font(.system(size: 10, weight: .bold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.07)).clipShape(RoundedRectangle(cornerRadius: 9))
                        }
                    }
                    pill("Change city") { m.clearCity() }
                }
            }
        } else {
            VStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Loading weather (needs internet)…").font(.caption2).foregroundColor(.white.opacity(0.6))
            }
        }
    }

    // MARK: Notes
    var notesTab: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $m.notes)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .padding(8)
            if m.notes.isEmpty {
                Text("Jot something down. It is saved automatically.")
                    .font(.system(size: 13)).foregroundColor(.white.opacity(0.35))
                    .padding(.horizontal, 13).padding(.vertical, 16)
                    .allowsHitTesting(false)
            }
        }
        .background(Color.white.opacity(0.07))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(alignment: .bottomTrailing) {
            if !m.notes.isEmpty {
                Button { m.notes = "" } label: {
                    Text("Clear").font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.15)))
                }
                .buttonStyle(.plain)
                .padding(8)
            }
        }
    }

    func hudIcon(_ h: HUDState) -> String {
        if h.kind == "brightness" { return "sun.max.fill" }
        if h.value < 0.01 { return "speaker.slash.fill" }
        return h.value < 0.34 ? "speaker.wave.1.fill" : (h.value < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill")
    }

    func aiButton(_ name: String, _ url: String) -> some View {
        Button {
            if let u = URL(string: url) { NSWorkspace.shared.open(u) }
        } label: {
            Text(name).font(.caption.bold()).padding(.horizontal, 14).padding(.vertical, 6)
                .background(Color.white.opacity(0.12)).clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    func toggleRow(_ title: String, _ binding: Binding<Bool>) -> some View {
        Toggle(title, isOn: binding).toggleStyle(.switch).controlSize(.mini).font(.system(size: 11))
    }

    @ViewBuilder var expandedView: some View {
        if let call = m.activeCall {
            // High-Priority Universal Incoming Call HUD
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(callGreen.opacity(0.22))
                        .frame(width: 52, height: 52)
                    Image(systemName: "phone.arrow.up.right.fill")
                        .font(.title2)
                        .foregroundColor(callGreen)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(call.caller)
                        .font(.system(size: 15, weight: .bold))
                        .lineLimit(1)
                    Text(call.subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.7))
                        .lineLimit(1)
                }

                Spacer()

                HStack(spacing: 10) {
                    Button {
                        m.dismissCallBanner()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .frame(width: 34, height: 34)
                            .background(Color.red.opacity(0.85))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        m.focusCallApp()
                    } label: {
                        Image(systemName: "phone.fill")
                            .font(.system(size: 14, weight: .bold))
                            .frame(width: 38, height: 38)
                            .background(callGreen)
                            .foregroundColor(.black)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 16)
        } else if let n = m.notif {
            HStack(spacing: 12) {
                Group {
                    if let icon = n.icon {
                        Image(nsImage: icon).resizable()
                    } else {
                        Image(systemName: "bell.fill").resizable().padding(9).background(Color.white.opacity(0.12))
                    }
                }
                .frame(width: 42, height: 42)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(n.appName.isEmpty ? n.appID : n.appName)
                        .font(.system(size: 10, weight: .semibold)).foregroundColor(.white.opacity(0.55))
                    Text(n.title).font(.system(size: 13, weight: .bold)).lineLimit(1)
                    if !n.body.isEmpty {
                        Text(n.body).font(.system(size: 11)).foregroundColor(.white.opacity(0.8)).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                Button { m.notif = nil } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
                        .padding(8).background(Color.white.opacity(0.12)).clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 16)
            .contentShape(Rectangle())
            .onTapGesture { m.openNotifApp(n) }
        } else if let message = m.alert {
            VStack(spacing: 12) {
                Label(message, systemImage: "bell.fill")
                    .font(.headline)
                    .foregroundColor(accent)
                Button("Dismiss") { m.alert = nil }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                    .foregroundColor(.black)
            }
            .padding(.vertical, 12)
        } else {
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    ViewThatFits(in: .horizontal) {
                        tabBar
                        ScrollView(.horizontal, showsIndicators: false) { tabBar }
                    }
                    settingsButton
                }


                VStack(spacing: 10) {
                    switch m.tab {
                    case .music:
                        HStack(spacing: 12) {
                            ZStack {
                                LinearGradient(colors: [Color(white: 0.18), Color(white: 0.08)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                if let art = m.art {
                                    Image(nsImage: art).resizable().scaledToFill()
                                } else {
                                    Image(systemName: "music.note").font(.title2).foregroundColor(accent)
                                }
                            }
                            .frame(width: 58, height: 58)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.18), lineWidth: 1))

                            VStack(alignment: .leading, spacing: 3) {
                                Text(m.title.isEmpty ? "Nothing playing" : m.title)
                                    .font(.system(size: 14, weight: .bold))
                                    .lineLimit(1)
                                Text(m.title.isEmpty ? "Play YouTube, Spotify, or Music" : m.artist)
                                    .font(.system(size: 12))
                                    .foregroundColor(.white.opacity(0.65))
                                    .lineLimit(1)
                            }
                            Spacer()
                        }

                        VStack(spacing: 4) {
                            SeekBar(value: m.timeKnown ? min(m.position, m.duration) / m.duration : 0,
                                    enabled: m.timeKnown && !m.title.isEmpty, accent: accent) { frac in
                                m.seek(to: frac * m.duration)
                            }
                            HStack {
                                Text(m.timeKnown ? clock(m.position) : "--:--")
                                Spacer()
                                Text(m.title.isEmpty || !m.timeKnown ? "--:--" : clock(m.duration))
                            }
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.white.opacity(0.55))
                        }

                        ZStack {
                            HStack(spacing: 38) {
                                iconBtn("backward.fill") { m.control("previous track") }
                                iconBtn(m.playing ? "pause.circle.fill" : "play.circle.fill") { m.control("playpause") }
                                    .font(.system(size: 34))
                                    .foregroundColor(accent)
                                iconBtn("forward.fill") { m.control("next track") }
                            }
                            .font(.title3)
                            HStack(spacing: 5) {
                                Image(systemName: m.volume < 0.01 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                    .font(.system(size: 10))
                                    .foregroundColor(.white.opacity(0.6))
                                Slider(value: Binding(get: { m.volume }, set: { m.setVolume($0) }), in: 0...1)
                                    .controlSize(.mini)
                                    .tint(accent)
                                    .frame(width: 78)
                            }
                            .frame(maxWidth: .infinity, alignment: .trailing)
                        }

                        if !m.lyric.isEmpty {
                            VStack(spacing: 2) {
                                Text(m.lyric).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                                Text(m.nextLyric).font(.caption2).foregroundColor(.white.opacity(0.5)).lineLimit(1)
                            }
                        }

                    case .palette:
                        VStack(spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: "command").foregroundColor(accent)
                                PaletteField(text: m.paletteQuery,
                                             onChange: { m.paletteQuery = $0; m.paletteIndex = 0 },
                                             onMove: { m.movePalette($0) },
                                             onSubmit: { m.runSelectedPalette() },
                                             onCancel: { m.closePalette() })
                                    .frame(height: 22)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Color.white.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            ForEach(Array(m.paletteResults.enumerated()), id: \.element.id) { i, c in
                                Button { m.runPalette(c) } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: c.icon).frame(width: 18).foregroundColor(accent)
                                        Text(c.title).font(.system(size: 12)).lineLimit(1)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 10).padding(.vertical, 5)
                                    .background(i == m.paletteIndex ? accent.opacity(0.18) : Color.white.opacity(0.05))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer(minLength: 0)
                        }

                    case .ai:
                        aiTab

                    case .calendar:
                        calendarTab

                    case .markets:
                        marketsTab

                    case .focus:
                        focusTab

                    case .weather:
                        weatherTab

                    case .notes:
                        notesTab

                    case .settings:
                        ScrollView(showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 6) {
                                toggleRow("Face ID smiley", $m.showFace)
                                toggleRow("Clock in the bar", $m.showClock)
                                toggleRow("Calendar & meeting countdown", $m.showCalendar)
                                toggleRow("Stocks & news", $m.showMarkets)
                                toggleRow("Pinned stock in the bar", $m.stockInBar)
                                toggleRow("Camera / mic dots", $m.showPrivacy)
                                toggleRow("Focus (Do Not Disturb) moon", $m.showFocus)
                                toggleRow("Show notifications", $m.showNotifs)
                                toggleRow("Weather", $m.showWeather)
                                toggleRow("Haptic feedback", $m.haptics)
                                toggleRow("Focus sessions run my Shortcuts (Island Focus On / Off)", $m.focusShortcuts)
                                toggleRow("Pets under the island", $m.showPets)
                                toggleRow("Detect calls", $m.callDetectionEnabled)
                                HStack(spacing: 8) {
                                    Button("Refresh now") { m.refreshQuotes(); m.refreshNews(); m.refreshCalendar() }
                                    Button("Test call") { m.simulateIncomingCall() }
                                }
                                .font(.caption2).buttonStyle(.bordered)
                                if (m.showFocus && !m.focusReadable) || (m.showNotifs && !m.notifReadable) {
                                    Text("Notifications and the moon icon need Full Disk Access for Island (System Settings → Privacy & Security). Option + Space opens search.")
                                        .font(.system(size: 9)).foregroundColor(.orange)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 4)
                        }

                    case .pets:
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                            ForEach(PetKind.allCases) { kind in
                                let selected = m.activePets.contains(kind)
                                Button { m.toggleDockPet(kind) } label: {
                                    HStack(spacing: 8) {
                                        PetAvatar(kind: kind, time: m.now, scale: 0.72)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(kind.title)
                                                .font(.system(size: 11, weight: .bold))
                                                .lineLimit(1)
                                            Text(kind.tagline)
                                                .font(.system(size: 9))
                                                .foregroundColor(.white.opacity(0.6))
                                                .lineLimit(1)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 6)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(selected ? accent.opacity(0.16) : Color.white.opacity(0.06)))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(selected ? accent : Color.clear, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        HStack(spacing: 6) {
                            Text("Buddy: \(m.companionPet.badge)")
                                .font(.caption2)
                                .foregroundColor(.white.opacity(0.75))
                            Button("Sprites Folder") {
                                try? FileManager.default.createDirectory(at: PetKind.petsDirectory, withIntermediateDirectories: true)
                                NSWorkspace.shared.open(PetKind.petsDirectory)
                            }
                            .font(.caption2)
                            .buttonStyle(.bordered)
                            Spacer()
                            Button {
                                if m.playtimeActive { m.recallPet() } else { m.startPetPlaytime(duration: 45) }
                            } label: {
                                Text(m.playtimeActive ? "Recall (ESC)" : "Play on Screen")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(accent)
                                    .foregroundColor(.black)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                    case .timer:
                        Text(m.timerEnd.map { clock($0.timeIntervalSince(m.now).rounded(.up)) } ?? clock(Double(m.minutes * 60)))
                            .font(.system(size: 36, weight: .bold).monospacedDigit())
                            .foregroundColor(accent)

                        HStack(spacing: 8) {
                            ForEach([15, 25, 45], id: \.self) { preset in
                                Button("\(preset)m") { m.minutes = preset }
                                    .font(.caption2.bold())
                                    .buttonStyle(.bordered)
                            }
                            Button("10s Demo") { m.startFocus(seconds: 10) }
                                .font(.caption2.bold())
                                .buttonStyle(.bordered)
                                .tint(accent)
                        }

                        HStack(spacing: 20) {
                            iconBtn("minus.circle") { m.minutes = max(1, m.minutes - 1) }
                            Button {
                                if m.timerEnd == nil {
                                    m.startFocus(seconds: Double(m.minutes * 60))
                                } else {
                                    m.timerEnd = nil
                                }
                            } label: {
                                Text(m.timerEnd == nil ? "Start" : "Cancel")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 6)
                                    .background(m.timerEnd == nil ? accent : Color.red.opacity(0.85))
                                    .foregroundColor(m.timerEnd == nil ? .black : .white)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            iconBtn("plus.circle") { m.minutes += 1 }
                        }

                        Text("When timer finishes, \(m.companionPet.title) jumps out (press ESC to recall)")
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.6))

                    case .calls:
                        VStack(spacing: 12) {
                            Toggle("Auto-detect WhatsApp, FaceTime & Browser Calls", isOn: $m.callDetectionEnabled)
                                .font(.caption)
                                .toggleStyle(.switch)

                            HStack(spacing: 10) {
                                Image(systemName: m.micActive ? "mic.fill" : "mic.slash")
                                    .foregroundColor(m.micActive ? callGreen : .gray)
                                Text(m.micActive ? "Microphone is currently live in a call" : "No active call detected right now")
                                    .font(.caption2)
                                    .foregroundColor(.white.opacity(0.7))
                                Spacer()
                            }
                            .padding(10)
                            .background(Color.white.opacity(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 10))

                            Button {
                                m.simulateIncomingCall()
                            } label: {
                                Text("Test Incoming Call HUD")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 6)
                                    .background(callGreen)
                                    .foregroundColor(.black)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                    case .camera:
                        ZStack {
                            Preview(camera: camera)
                                .frame(height: 145)
                                .scaleEffect(x: -1, y: 1)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.2), lineWidth: 1))
                            if camera.flash {
                                RoundedRectangle(cornerRadius: 14)
                                    .fill(Color.white.opacity(0.85))
                                    .frame(height: 145)
                            }
                        }
                        HStack(spacing: 12) {
                            iconBtn("camera.circle.fill") { camera.snap() }
                                .font(.title)
                                .foregroundColor(accent)
                            if !camera.statusText.isEmpty {
                                Text(camera.statusText)
                                    .font(.caption2.bold())
                                    .foregroundColor(accent)
                            }
                        }

                    case .stopwatch:
                        TimelineView(.periodic(from: .now, by: 0.05)) { context in
                            let liveElapsed = m.swTotal + (m.swStart.map { context.date.timeIntervalSince($0) } ?? 0)
                            Text(clock(liveElapsed) + String(format: ".%d", Int(max(0, liveElapsed) * 10) % 10))
                                .font(.system(size: 38, weight: .bold).monospacedDigit())
                                .foregroundColor(m.swStart != nil ? accent : .white)
                        }
                        HStack(spacing: 16) {
                            Button { m.toggleStopwatch() } label: {
                                Text(m.swStart == nil ? "Start" : "Pause")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 6)
                                    .background(m.swStart == nil ? accent : Color.orange)
                                    .foregroundColor(.black)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            Button("Reset") { m.swStart = nil; m.swTotal = 0 }
                                .buttonStyle(.bordered)
                        }

                    case .airdrop:
                        Text(m.files.isEmpty ? "Drag files into the notch" : m.files.map { $0.lastPathComponent }.joined(separator: ", "))
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.8))
                            .lineLimit(3)
                            .frame(minHeight: 50)
                        HStack(spacing: 16) {
                            Button { m.airDrop() } label: {
                                Text("AirDrop")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 6)
                                    .background(m.files.isEmpty ? Color.white.opacity(0.15) : accent)
                                    .foregroundColor(m.files.isEmpty ? .white.opacity(0.4) : .black)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .disabled(m.files.isEmpty)
                            Button("Clear") { m.files = [] }
                                .buttonStyle(.bordered)
                        }

                    case .clipboard:
                        if m.clips.isEmpty {
                            Text("Copied text appears here")
                                .font(.caption)
                                .foregroundColor(.white.opacity(0.6))
                        } else {
                            VStack(spacing: 6) {
                                ForEach(m.clips, id: \.self) { clip in
                                    Button {
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString(clip, forType: .string)
                                    } label: {
                                        Text(clip)
                                            .font(.caption)
                                            .lineLimit(1)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .background(Color.white.opacity(0.08))
                                            .clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .frame(height: contentHeight)
                .id(m.tab)
                .transition(m.tab == .ai ? .identity : .opacity)
                .animation(m.tab == .ai ? nil : .easeInOut(duration: 0.2), value: m.tab)

                HStack(spacing: 8) {
                    Text(m.now.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.45))
                    Spacer()
                    if let level = m.battery {
                        Label("\(level)%", systemImage: m.charging ? "bolt.fill" : "battery.75")
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(Color.white.opacity(0.08)))
                            .foregroundColor(level <= 20 ? .red : .white.opacity(0.7))
                    }
                    iconBtn(m.pinned ? "pin.fill" : "pin") { m.pinned.toggle() }
                        .font(.caption2)
                        .foregroundColor(m.pinned ? accent : Color.white.opacity(0.45))
                    iconBtn("power") { NSApp.terminate(nil) }
                        .font(.caption2)
                        .foregroundColor(.white.opacity(0.45))
                }
            }
        }
    }

    func iconBtn(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon) }.buttonStyle(.plain)
    }
}

// MARK: - App Delegate (Notch Panel + Transparent Screen Playground)
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    var panel: NSPanel!
    var activity: NSObjectProtocol?
    var playgroundWindow: NSWindow!
    let model = Model()

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel = IslandPanel(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 640),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        // Without this macOS "naps" background apps after a while and the island stops updating.
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep], reason: "Live island updates")
        ProcessInfo.processInfo.disableAutomaticTermination("Island")
        ProcessInfo.processInfo.disableSuddenTermination()
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = NSHostingView(rootView: Island(m: model))
        model.panelRef = panel

        let screenFrame = NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        playgroundWindow = NSWindow(
            contentRect: screenFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        playgroundWindow.isOpaque = false
        playgroundWindow.backgroundColor = .clear
        playgroundWindow.hasShadow = false
        playgroundWindow.ignoresMouseEvents = true
        playgroundWindow.level = .floating
        playgroundWindow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        playgroundWindow.contentView = NSHostingView(rootView: DesktopPlaygroundView(m: model))

        layoutWindows()
        panel.orderFrontRegardless()
        playgroundWindow.orderFrontRegardless()

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.layoutWindows() }
        }
    }

    func layoutWindows() {
        guard let screen = NSScreen.main else { return }
        panel.setFrameTopLeftPoint(NSPoint(x: screen.frame.midX - 250, y: screen.frame.maxY))
        playgroundWindow.setFrame(screen.frame, display: true)
    }
}

@main @MainActor struct IslandApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}