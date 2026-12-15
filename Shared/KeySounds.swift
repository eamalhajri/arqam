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

    private static let lock = NSLock()
    private static var loaded: [String: SystemSoundID] = [:]
    private static let queue = DispatchQueue(label: "arqam.sounds", qos: .userInitiated)

    private static func files(_ id: String) -> [String] {
        let variants = id == "marimba" ? ["key0", "key1", "key2", "key3", "key4", "big", "del", "ret"] : ["key", "big", "del", "ret"]
        return variants.map { "snd-\(id)-\($0)" }
    }

    /// Prepares a sound's files in the background (once).
    static func preload(_ id: String) {
        guard id != "default" else { return }
        queue.async {
            for name in files(id) {
                lock.lock(); let have = loaded[name] != nil; lock.unlock()
                if have { continue }
                guard let url = AssetBundle.keyboard.url(forResource: name, withExtension: "wav") else { continue }
                var sid: SystemSoundID = 0
                if AudioServicesCreateSystemSoundID(url as CFURL, &sid) == noErr {
                    lock.lock(); loaded[name] = sid; lock.unlock()
                }
            }
        }
    }

    /// Plays `id` for a key of this kind. "default" plays the iPhone's own keyboard clicks; a pack
    /// sound that is not ready yet plays the iPhone click too (never waits).
    static func play(_ id: String, kind: Kind) {
        let variant: String
        switch kind {
        case .letter: variant = id == "marimba" ? "key\(Int.random(in: 0...4))" : "key"
        case .modifier: variant = "big"
        case .delete: variant = "del"
        case .returnKey: variant = "ret"
        }
        if id != "default" {
            lock.lock(); let sid = loaded["snd-\(id)-\(variant)"]; lock.unlock()
            if let sid { AudioServicesPlaySystemSound(sid); return }
            preload(id)
        }
        switch kind {
        case .delete: AudioServicesPlaySystemSound(1155)
        case .modifier, .returnKey: AudioServicesPlaySystemSound(1156)
        case .letter: AudioServicesPlaySystemSound(1104)
        }
    }

    /// The sound in use (falls back to the free click if the pack is not owned).
    static func current(_ s: KeyboardSettings) -> String {
        s.keySoundID == "default" || Premium.owns(Premium.soundPack.id, s) ? s.keySoundID : "default"
    }
}
