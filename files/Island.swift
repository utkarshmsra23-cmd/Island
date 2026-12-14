import SwiftUI
import AppKit
import AVFoundation
import CoreAudio
import IOKit.ps
import Carbon.HIToolbox

// MARK: - Tabs
enum Tab: String, CaseIterable {
    case music = "music.note"
    case pets = "pawprint.fill"
    case timer = "timer"
    case calls = "phone.fill"
    case camera = "camera"
    case stopwatch = "stopwatch"
    case airdrop = "square.and.arrow.up"
    case clipboard = "doc.on.clipboard"

    var label: String {
        switch self {
        case .music: return "Music"
        case .pets: return "Pets"
        case .timer: return "Focus"
        case .calls: return "Calls"
        case .camera: return "Camera"
        case .stopwatch: return "Watch"
        case .airdrop: return "AirDrop"
        case .clipboard: return "Clips"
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

// MARK: - App State Model
@MainActor final class Model: ObservableObject {
    @Published var expanded = false
    @Published var hovering = false
    @Published var tab = Tab.music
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
    @Published var art: NSImage?
    private var artKey = ""
    private var lastElapsedBase = 0.0
    private var lastElapsedTimestamp: Date?
    private var lyricFetchKey = ""
    private var fetchedLyricCache: [String: String] = [:]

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
        Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        setupEscKeyMonitors()
    }

    private func setupEscKeyMonitors() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            let model = Unmanaged<Model>.fromOpaque(userData).takeUnretainedValue()
            Task { @MainActor in model.recallPet() }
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
            return
        }

        // 1. Check CoreAudio hardware microphone running state
        micActive = isDefaultMicRunning()

        // 2. Scan running VoIP apps & browser call tabs off main thread
        Task.detached {
            var detected: ActiveCall?

            // Check native apps (WhatsApp Desktop, FaceTime, Zoom, Discord)
            let callApps: [(name: String, bundle: String, keywords: [String])] = [
                ("WhatsApp", "net.whatsapp.WhatsApp", ["incoming", "calling", "voice call", "video call", "ringing"]),
                ("FaceTime", "com.apple.FaceTime", ["incoming", "facetime", "calling"]),
                ("Zoom", "us.zoom.xos", ["zoom meeting", "incoming", "calling"]),
                ("Discord", "com.hnc.Discord", ["incoming", "calling", "voice connected"])
            ]

            for item in callApps {
                let running = !NSRunningApplication.runningApplications(withBundleIdentifier: item.bundle).isEmpty
                    || NSWorkspace.shared.runningApplications.contains(where: { $0.localizedName == item.name })
                guard running else { continue }

                var err: NSDictionary?
                let winTitles = NSAppleScript(source: """
                tell application "System Events"
                  if exists process "\(item.name)" then
                    return name of windows of process "\(item.name)"
                  end if
                  return ""
                end tell
                """)?.executeAndReturnError(&err).stringValue ?? ""

                let lower = winTitles.lowercased()
                if item.keywords.contains(where: { lower.contains($0) }) {
                    let cleanCaller = winTitles.components(separatedBy: ",").first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? item.name
                    detected = ActiveCall(
                        appName: item.name,
                        caller: cleanCaller.isEmpty ? "\(item.name) Call" : cleanCaller,
                        subtitle: "Active / Incoming \(item.name) Call",
                        bundleID: item.bundle,
                        isIncoming: true
                    )
                    break
                }
            }

            // Check Chromium browsers for WhatsApp Web / Google Meet / Zoom calls
            if detected == nil {
                for browser in ["Google Chrome", "Arc", "Brave Browser", "Microsoft Edge"] {
                    guard NSWorkspace.shared.runningApplications.contains(where: { $0.localizedName == browser }) else { continue }
                    var err: NSDictionary?
                    let script = """
                    tell application "\(browser)"
                      repeat with w in windows
                        repeat with t in tabs of w
                          set u to URL of t
                          set ttl to title of t
                          if u contains "meet.google.com/" or u contains "zoom.us/j/" or (u contains "web.whatsapp.com" and (ttl contains "Calling" or ttl contains "Incoming" or ttl contains "Call")) then
                            return ttl & "||" & u
                          end if
                        end repeat
                      end repeat
                      return ""
                    end tell
                    """
                    if let out = NSAppleScript(source: script)?.executeAndReturnError(&err).stringValue, !out.isEmpty {
                        let parts = out.components(separatedBy: "||")
                        let tabTitle = parts.first ?? "Browser Call"
                        let urlStr = parts.count > 1 ? parts[1] : ""
                        let service = urlStr.contains("whatsapp") ? "WhatsApp Web" : (urlStr.contains("meet.google") ? "Google Meet" : "Browser Call")
                        detected = ActiveCall(
                            appName: browser,
                            caller: tabTitle,
                            subtitle: "\(service) in \(browser)",
                            bundleID: nil,
                            isIncoming: true
                        )
                        break
                    }
                }
            }

            let finalCall = detected
            await MainActor.run {
                if let call = finalCall {
                    let key = "\(call.appName)|\(call.caller)"
                    if key != self.dismissedCallKey {
                        if self.activeCall != call {
                            NSSound(named: "Glass")?.play()
                        }
                        self.activeCall = call
                    }
                } else {
                    self.activeCall = nil
                    self.dismissedCallKey = ""
                }
            }
        }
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

    func setHover(_ inside: Bool) {
        hovering = inside
        collapseWork?.cancel()
        if inside {
            withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                expanded = true
            }
        } else {
            let work = DispatchWorkItem { [weak self] in
                guard let self, !self.hovering else { return }
                withAnimation(.spring(response: 0.30, dampingFraction: 0.85)) {
                    self.expanded = false
                }
            }
            collapseWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
        }
    }

    func tick() {
        now = Date()
        ticks += 1

        if playing, let ts = lastElapsedTimestamp {
            let computed = lastElapsedBase + now.timeIntervalSince(ts)
            position = duration > 1 ? min(duration, computed) : max(0, computed)
            (lyric, nextLyric) = lyricLines(at: position)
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
        }
        checkClipboard()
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
            Task.detached {
                var err: NSDictionary?
                NSAppleScript(source: "tell application \"\(p)\" to \(action)")?.executeAndReturnError(&err)
                await MainActor.run { self.refreshMedia() }
            }
        }
    }

    func refreshMedia() {
        media.fetchNowPlaying { [weak self] info in
            guard let self else { return }
            let mrTitle = info["kMRMediaRemoteNowPlayingInfoTitle"] as? String ?? ""
            let mrArtist = info["kMRMediaRemoteNowPlayingInfoArtist"] as? String
                ?? info["kMRMediaRemoteNowPlayingInfoAlbum"] as? String ?? ""
            let rate = (info["kMRMediaRemoteNowPlayingInfoPlaybackRate"] as? NSNumber)?.doubleValue ?? 0
            let dur = (info["kMRMediaRemoteNowPlayingInfoDuration"] as? NSNumber)?.doubleValue ?? 0
            let elap = (info["kMRMediaRemoteNowPlayingInfoElapsedTime"] as? NSNumber)?.doubleValue ?? 0
            let ts = info["kMRMediaRemoteNowPlayingInfoTimestamp"] as? Date ?? Date()
            let artData = info["kMRMediaRemoteNowPlayingInfoArtworkData"] as? Data

            if !mrTitle.isEmpty && dur > 0 {
                Task { @MainActor in
                    self.applyMediaState(
                        player: nil,
                        title: mrTitle,
                        artist: mrArtist.isEmpty ? "Browser / Media" : mrArtist,
                        playing: rate > 0,
                        position: rate > 0 ? min(dur, elap + Date().timeIntervalSince(ts)) : elap,
                        duration: dur,
                        art: artData.flatMap { NSImage(data: $0) }
                    )
                }
            } else {
                self.pollBrowserAndApps(fallbackTitle: mrTitle, fallbackArtist: mrArtist, fallbackPlaying: rate > 0, fallbackArt: artData.flatMap { NSImage(data: $0) })
            }
        }
    }

    private func pollBrowserAndApps(fallbackTitle: String, fallbackArtist: String, fallbackPlaying: Bool, fallbackArt: NSImage?) {
        Task.detached {
            let chromiumApps = ["Google Chrome", "Arc", "Brave Browser", "Microsoft Edge"]
            for appName in chromiumApps {
                guard NSWorkspace.shared.runningApplications.contains(where: { $0.localizedName == appName }) else { continue }
                var err: NSDictionary?
                let script = """
                tell application "\(appName)"
                  repeat with w in windows
                    repeat with t in tabs of w
                      set u to URL of t
                      if u contains "youtube.com/watch" or u contains "music.youtube.com" or u contains "open.spotify.com" then
                        set tabTitle to title of t
                        set jsRes to ""
                        try
                          set jsRes to execute t javascript "(() => { const v = document.querySelector('video'); if (!v || !v.duration) return ''; const ch = document.querySelector('#channel-name a, .ytd-channel-name a')?.innerText || ''; return v.currentTime + '|' + v.duration + '|' + (!v.paused) + '|' + ch; })()"
                        end try
                        return tabTitle & "||" & jsRes
                      end if
                    end repeat
                  end repeat
                  return ""
                end tell
                """
                if let out = NSAppleScript(source: script)?.executeAndReturnError(&err).stringValue, !out.isEmpty {
                    let mainParts = out.components(separatedBy: "||")
                    let cleanTitle = mainParts[0].replacingOccurrences(of: " - YouTube", with: "").trimmingCharacters(in: .whitespaces)
                    if mainParts.count == 2 && !mainParts[1].isEmpty {
                        let metrics = mainParts[1].components(separatedBy: "|")
                        if metrics.count >= 3,
                           let pos = Double(metrics[0]),
                           let dur = Double(metrics[1]), dur > 0 {
                            let isPlaying = metrics[2] == "true"
                            let channel = (metrics.count >= 4 && !metrics[3].isEmpty) ? metrics[3] : appName
                            await MainActor.run {
                                self.applyMediaState(player: nil, title: cleanTitle, artist: channel, playing: isPlaying, position: pos, duration: dur, art: fallbackArt)
                            }
                            return
                        }
                    }
                    if !cleanTitle.isEmpty {
                        await MainActor.run {
                            self.applyMediaState(player: nil, title: cleanTitle, artist: "\(appName) (Enable View > Developer > Allow JS)", playing: true, position: self.position, duration: self.duration, art: fallbackArt)
                        }
                        return
                    }
                }
            }

            if !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.Safari").isEmpty {
                var err: NSDictionary?
                let script = """
                tell application "Safari"
                  repeat with w in windows
                    repeat with t in tabs of w
                      set u to URL of t
                      if u contains "youtube.com/watch" or u contains "music.youtube.com" then
                        set tabTitle to name of t
                        set jsRes to ""
                        try
                          set jsRes to do JavaScript "(() => { const v = document.querySelector('video'); if (!v || !v.duration) return ''; return v.currentTime + '|' + v.duration + '|' + (!v.paused); })()" in t
                        end try
                        return tabTitle & "||" & jsRes
                      end if
                    end repeat
                  end repeat
                  return ""
                end tell
                """
                if let out = NSAppleScript(source: script)?.executeAndReturnError(&err).stringValue, !out.isEmpty {
                    let mainParts = out.components(separatedBy: "||")
                    let cleanTitle = mainParts[0].replacingOccurrences(of: " - YouTube", with: "")
                    if mainParts.count == 2 && !mainParts[1].isEmpty {
                        let metrics = mainParts[1].components(separatedBy: "|")
                        if metrics.count == 3,
                           let pos = Double(metrics[0]),
                           let dur = Double(metrics[1]), dur > 0 {
                            let isPlaying = metrics[2] == "true"
                            await MainActor.run {
                                self.applyMediaState(player: nil, title: cleanTitle, artist: "Safari", playing: isPlaying, position: pos, duration: dur, art: fallbackArt)
                            }
                            return
                        }
                    }
                }
            }

            let ids = [("Spotify", "com.spotify.client"), ("Music", "com.apple.Music")]
            let open = ids.filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0.1).isEmpty }
            for (name, _) in open {
                var err: NSDictionary?
                let raw = NSAppleScript(source: """
                tell application "\(name)"
                  if player state is stopped then return ""
                  return (name of current track) & linefeed & (artist of current track) & linefeed & (player position as text) & linefeed & (player state as text) & linefeed & (duration of current track as text)
                end tell
                """)?.executeAndReturnError(&err).stringValue ?? ""
                let parts = raw.components(separatedBy: "\n")
                guard parts.count == 5 else { continue }

                let t = parts[0]
                let a = parts[1]
                let pos = Double(parts[2].replacingOccurrences(of: ",", with: ".")) ?? 0
                let isPlaying = parts[3] == "playing"
                let len = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 1
                let dur = max(1, name == "Spotify" ? len / 1000 : len)

                var fetchedArt: NSImage?
                if name == "Music" {
                    var artErr: NSDictionary?
                    if let data = NSAppleScript(source: "tell application \"Music\" to get data of artwork 1 of current track")?.executeAndReturnError(&artErr).data {
                        fetchedArt = NSImage(data: data)
                    }
                }
                let finalArt = fetchedArt

                await MainActor.run {
                    self.applyMediaState(player: name, title: t, artist: a, playing: isPlaying, position: pos, duration: dur, art: finalArt)
                }
                if isPlaying { return }
            }

            await MainActor.run {
                if !fallbackTitle.isEmpty {
                    self.applyMediaState(player: nil, title: fallbackTitle, artist: fallbackArtist, playing: fallbackPlaying, position: self.position, duration: self.duration, art: fallbackArt)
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

    private func applyMediaState(player: String?, title: String, artist: String, playing: Bool, position: Double, duration: Double, art: NSImage?) {
        self.legacyPlayer = player
        self.title = title
        self.artist = artist
        self.playing = playing
        self.position = position
        self.duration = max(1, duration)
        self.lastElapsedBase = position
        self.lastElapsedTimestamp = playing ? Date() : nil

        let key = artist + title
        if key != self.artKey {
            self.artKey = key
            if let art { self.art = art }
            self.fetchOnlineLyricsIfNeeded(title: title, artist: artist)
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

        let text = fetchedLyricCache[cacheKey]
            ?? candidates.compactMap({ try? String(contentsOf: dir.appendingPathComponent($0), encoding: .utf8) }).first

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
            self.statusText = "Saved to Pictures!"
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
    let total = max(0, Int(t))
    return String(format: "%02d:%02d", total / 60, total % 60)
}

// MARK: - Main Island View
struct Island: View {
    @ObservedObject var m: Model
    @StateObject private var camera = Camera()

    var open: Bool { m.expanded || m.alert != nil || m.activeCall != nil }
    var hasActiveActivity: Bool { m.playing || m.timerEnd != nil || m.swStart != nil || m.playtimeActive || m.micActive }
    let accent = Color(red: 0.82, green: 1.0, blue: 0.0)
    let callGreen = Color(red: 0.15, green: 0.88, blue: 0.45)

    var body: some View {
        let notchHeight = max(28, NSScreen.main?.safeAreaInsets.top ?? 32)

        ZStack(alignment: .top) {
            Color.clear
                .frame(width: open ? 480 : 250, height: open ? 345 : notchHeight + 10)
                .contentShape(Rectangle())
                .onHover { inside in
                    m.setHover(inside)
                    if !inside { camera.stop() }
                }

            VStack(spacing: 0) {
                if open {
                    Spacer().frame(height: notchHeight)
                    expandedView
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                } else if hasActiveActivity {
                    Spacer().frame(height: notchHeight)
                    compactPill
                        .padding(.horizontal, 22)
                        .padding(.bottom, 6)
                } else {
                    Spacer().frame(height: notchHeight)
                }
            }
            .frame(width: open ? 480 : (hasActiveActivity ? 265 : 190))
            .background(
                ZStack {
                    GlassBackground()
                    Color.black.opacity(0.65)
                }
            )
            .clipShape(NotchContour(topShoulder: open ? 16 : 10, bottomRadius: open ? 28 : 16))
            .overlay(
                NotchContour(topShoulder: open ? 16 : 10, bottomRadius: open ? 28 : 16)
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
                if open && m.activeCall == nil {
                    HStack(spacing: 6) {
                        ForEach(m.activePets) { pet in
                            PetAvatar(kind: pet, time: m.now, scale: 0.88)
                        }
                    }
                    .offset(y: 16)
                }
            }
            .shadow(color: m.activeCall != nil ? callGreen.opacity(0.35) : Color.black.opacity(open ? 0.55 : 0.25), radius: open ? 18 : 6, y: 6)
            .opacity((open || hasActiveActivity) ? 1.0 : 0.001)
            .allowsHitTesting(open || hasActiveActivity)
            .onHover { inside in
                m.setHover(inside)
                if !inside { camera.stop() }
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
                HStack(spacing: 3) {
                    ForEach(Tab.allCases, id: \.self) { t in
                        Button {
                            if t != .camera { camera.stop() }
                            m.tab = t
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: t.rawValue).font(.system(size: 10.5))
                                Text(t.label).font(.system(size: 8, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(m.tab == t ? accent.opacity(0.18) : Color.white.opacity(0.05))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(m.tab == t ? accent.opacity(0.75) : Color.clear, lineWidth: 1)
                            )
                            .foregroundColor(m.tab == t ? accent : .white.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                    }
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
                            ProgressView(value: min(m.position, m.duration), total: m.duration)
                                .tint(accent)
                            HStack {
                                Text(clock(m.position))
                                Spacer()
                                Text(clock(m.title.isEmpty ? 0 : m.duration))
                            }
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.white.opacity(0.55))
                        }

                        HStack(spacing: 38) {
                            iconBtn("backward.fill") { m.control("previous track") }
                            iconBtn(m.playing ? "pause.circle.fill" : "play.circle.fill") { m.control("playpause") }
                                .font(.system(size: 34))
                                .foregroundColor(accent)
                            iconBtn("forward.fill") { m.control("next track") }
                        }
                        .font(.title3)

                        if !m.lyric.isEmpty {
                            VStack(spacing: 2) {
                                Text(m.lyric).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                                Text(m.nextLyric).font(.caption2).foregroundColor(.white.opacity(0.5)).lineLimit(1)
                            }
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
                                Text(m.timerEnd == nil ? "Start Focus" : "Cancel")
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
                .frame(height: 198)

                HStack {
                    if let level = m.battery {
                        Label("\(level)%", systemImage: m.charging ? "bolt.fill" : "battery.75")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(level <= 20 ? .red : .white.opacity(0.6))
                    }
                    Spacer()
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
    var playgroundWindow: NSWindow!
    let model = Model()

    func applicationDidFinishLaunching(_ notification: Notification) {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 500, height: 400),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.contentView = NSHostingView(rootView: Island(m: model))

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
