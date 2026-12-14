import Foundation
import AudioToolbox

/// Key sounds: the iPhone's own click (free) and the Sound Pack. Each sound is a few short
/// files inside the keyboard, played as system sounds (light, and they follow the silent switch).
enum KeySounds {
    struct Sound: Identifiable, Equatable {
        let id: String
        let name: String
        let detail: String
        let symbol: String
        var isFree: Bool { id == "default" }
    }

    enum Kind { case letter, modifier, delete, returnKey }

    static let all: [Sound] = [
        Sound(id: "default", name: "iPhone Click", detail: "The standard iPhone key click (default, free)", symbol: "iphone"),
        Sound(id: "mechanical", name: "Mechanical", detail: "Clicky switches, like a gaming keyboard", symbol: "keyboard"),
        Sound(id: "thock", name: "Soft Thock", detail: "Deep, muted and satisfying", symbol: "circle.fill"),
        Sound(id: "typewriter", name: "Typewriter", detail: "Crisp strikes, with a bell on Return", symbol: "doc.plaintext"),
        Sound(id: "bubble", name: "Bubble", detail: "Light, playful pops", symbol: "bubbles.and.sparkles"),
        Sound(id: "wood", name: "Wood Block", detail: "Warm, hollow wooden taps", symbol: "square.stack.3d.down.forward"),
        Sound(id: "glass", name: "Glass", detail: "Clear, delicate chimes", symbol: "wineglass"),
        Sound(id: "drop", name: "Water Drop", detail: "Calm drips of water", symbol: "drop.fill"),
        Sound(id: "marimba", name: "Marimba", detail: "Every key plays a soft note", symbol: "music.note"),
        Sound(id: "retro", name: "Retro Arcade", detail: "8-bit game blips", symbol: "gamecontroller.fill"),
    ]

    private static var loaded: [String: SystemSoundID] = [:]

    /// Plays `id` for a key of this kind. "default" plays the iPhone's own keyboard clicks.
    static func play(_ id: String, kind: Kind) {
        guard id != "default" else {
            switch kind {
            case .delete: AudioServicesPlaySystemSound(1155)
            case .modifier, .returnKey: AudioServicesPlaySystemSound(1156)
            case .letter: AudioServicesPlaySystemSound(1104)
            }
            return
        }
        let variant: String
        switch kind {
        case .letter: variant = id == "marimba" ? "key\(Int.random(in: 0...4))" : "key"
        case .modifier: variant = "big"
        case .delete: variant = "del"
        case .returnKey: variant = "ret"
        }
        let name = "snd-\(id)-\(variant)"
        if let sid = loaded[name] { AudioServicesPlaySystemSound(sid); return }
        guard let url = AssetBundle.keyboard.url(forResource: name, withExtension: "wav") else { return }
        var sid: SystemSoundID = 0
        if AudioServicesCreateSystemSoundID(url as CFURL, &sid) == noErr {
            loaded[name] = sid
            AudioServicesPlaySystemSound(sid)
        }
    }

    /// The sound in use (falls back to the free click if the pack is not owned).
    static func current(_ s: KeyboardSettings) -> String {
        s.keySoundID == "default" || Premium.owns(Premium.soundPack.id, s) ? s.keySoundID : "default"
    }
}
