import AVFoundation
import NaturalLanguage
import Observation

/// One block of readable text from the page, with the UTF-16 offset of every
/// word so speech progress maps back to `<fx-w data-i>` indices.
struct SpeechBlock: Sendable {
    let text: String
    let starts: [Int]
    let first: Int

    var wordRange: Range<Int> { first..<(first + starts.count) }

    init?(json: [String: Any]) {
        guard let text = json["text"] as? String,
              let starts = (json["starts"] as? [NSNumber])?.map(\.intValue),
              let first = (json["first"] as? NSNumber)?.intValue,
              !starts.isEmpty, first >= 0
        else { return nil }
        self.text = text
        self.starts = starts
        self.first = first
    }
}

/// Read-aloud with live word tracking.
@MainActor
@Observable
final class SpeechController: NSObject, AVSpeechSynthesizerDelegate {
    private(set) var isActive = false
    private(set) var isPlaying = false
    private(set) var currentBlock = 0

    var blocks: [SpeechBlock] = []
    @ObservationIgnored var language: String = ""
    @ObservationIgnored var rate: Float = AVSpeechUtteranceDefaultSpeechRate
    @ObservationIgnored var onWord: ((Int) -> Void)?

    @ObservationIgnored private let synth = AVSpeechSynthesizer()
    @ObservationIgnored private var queued: [ObjectIdentifier: (block: Int, base: Int)] = [:]
    @ObservationIgnored private var lastUtterance: ObjectIdentifier?
    @ObservationIgnored private var currentWord: Int?
    @ObservationIgnored private var voice: AVSpeechSynthesisVoice?

    override init() {
        super.init()
        synth.delegate = self
    }

    var hasContent: Bool { !blocks.isEmpty }

    func play(fromWord word: Int? = nil) {
        guard !blocks.isEmpty else { return }
        cancelQueue()
        let target = word ?? currentWord ?? blocks[0].first
        let b = blocks.firstIndex { $0.wordRange.contains(target) }
            ?? blocks.firstIndex { $0.first >= target }
            ?? 0
        let k = blocks[b].wordRange.contains(target) ? target - blocks[b].first : 0
        activateAudio()
        if voice == nil { voice = pickVoice() }

        for i in b..<blocks.count {
            let base = i == b ? blocks[i].starts[k] : 0
            let text = (blocks[i].text as NSString).substring(from: base)
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = voice
            utterance.rate = rate
            utterance.postUtteranceDelay = 0.12
            let id = ObjectIdentifier(utterance)
            queued[id] = (i, base)
            lastUtterance = id
            synth.speak(utterance)
        }
        currentBlock = b
        isActive = true
        isPlaying = true
    }

    func togglePlayPause() {
        if synth.isPaused {
            synth.continueSpeaking()
            isPlaying = true
        } else if synth.isSpeaking {
            synth.pauseSpeaking(at: .word)
            isPlaying = false
        } else {
            play()
        }
    }

    func skip(_ delta: Int) {
        guard !blocks.isEmpty else { return }
        let next = min(max(0, currentBlock + delta), blocks.count - 1)
        play(fromWord: blocks[next].first)
    }

    func stop() {
        cancelQueue()
        isActive = false
        isPlaying = false
        currentWord = nil
        onWord?(-1)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Change rate mid-playback by restarting from the current word.
    func applyRate(_ newRate: Float) {
        rate = newRate
        if isPlaying { play(fromWord: currentWord) }
    }

    private func cancelQueue() {
        queued.removeAll()
        lastUtterance = nil
        if synth.isSpeaking || synth.isPaused { synth.stopSpeaking(at: .immediate) }
    }

    private func activateAudio() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
    }

    private func pickVoice() -> AVSpeechSynthesisVoice? {
        var code = language
        if code.isEmpty {
            let sample = blocks.prefix(6).map(\.text).joined(separator: " ")
            code = NLLanguageRecognizer.dominantLanguage(for: sample)?.rawValue ?? ""
        }
        if code.isEmpty { code = AVSpeechSynthesisVoice.currentLanguageCode() }
        let primary = String(code.prefix { $0 != "-" && $0 != "_" }).lowercased()
        let candidates = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.lowercased().hasPrefix(primary)
        }
        // Prefer the user's regional variant, then the best installed quality.
        let regional = candidates.filter { $0.language.lowercased() == code.lowercased().replacingOccurrences(of: "_", with: "-") }
        let pool = regional.isEmpty ? candidates : regional
        return pool.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: code)
    }

    private func didReach(_ id: ObjectIdentifier, range: NSRange) {
        guard let entry = queued[id] else { return }
        let block = blocks[entry.block]
        let offset = range.location + entry.base
        var lo = 0, hi = block.starts.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if block.starts[mid] <= offset { lo = mid } else { hi = mid - 1 }
        }
        let word = block.first + lo
        currentBlock = entry.block
        currentWord = word
        onWord?(word)
    }

    private func didFinish(_ id: ObjectIdentifier) {
        queued[id] = nil
        if id == lastUtterance {
            isPlaying = false
            isActive = false
            currentWord = nil
            onWord?(-1)
        }
    }

    // MARK: AVSpeechSynthesizerDelegate

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.didReach(id, range: characterRange) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.didFinish(id) }
    }
}
