import Foundation

enum KanaGroup: String, CaseIterable, Identifiable {
    case hiragana, hiraganaVoiced, hiraganaSemiVoiced, hiraganaSmall
    case katakana, katakanaVoiced, katakanaSemiVoiced, katakanaSmall
    var id: String { rawValue }
    var isKatakana: Bool { rawValue.hasPrefix("katakana") }
    var title: String {
        switch self {
        case .hiragana, .katakana: return "기본 문자 (청음)"
        case .hiraganaVoiced, .katakanaVoiced: return "탁음"
        case .hiraganaSemiVoiced, .katakanaSemiVoiced: return "반탁음"
        case .hiraganaSmall, .katakanaSmall: return "작은 글자"
        }
    }
    var letters: [String] {
        let base: String
        switch self {
        case .hiragana, .katakana: base = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん"
        case .hiraganaVoiced, .katakanaVoiced: base = "がぎぐげござじずぜぞだぢづでどばびぶべぼ"
        case .hiraganaSemiVoiced, .katakanaSemiVoiced: base = "ぱぴぷぺぽ"
        case .hiraganaSmall, .katakanaSmall: base = "ぁぃぅぇぉゃゅょっ"
        }
        if isKatakana {
            return base.unicodeScalars.map { String(UnicodeScalar($0.value + 0x60)!) }
        }
        return base.map(String.init)
    }
    var sample: String { letters.prefix(5).joined(separator: " ") }
    static func pool(_ groups: Set<KanaGroup>) -> [String] {
        allCases.filter { groups.contains($0) }.flatMap(\.letters)
    }
    static func restore(_ raw: [String]) -> Set<KanaGroup> {
        let result = Set(raw.compactMap(KanaGroup.init(rawValue:)))
        return result.isEmpty ? [.hiragana] : result
    }
}

struct PracticeSession {
    enum Feedback: Equatable { case waiting, correct, incorrect }
    private(set) var groups: Set<KanaGroup>
    private(set) var prompt: String
    private(set) var feedback: Feedback = .waiting
    private(set) var correctCount = 0
    private(set) var wrongCount = 0
    private(set) var totalSeconds: Double = 0
    private(set) var startedAt: TimeInterval?
    private var pausedAt: TimeInterval?
    private var lastRaw = ""
    private var lastWrong: String?
    init(groups: Set<KanaGroup> = [.hiragana], prompt: String? = nil) {
        let valid: Set<KanaGroup> = groups.isEmpty ? [.hiragana] : groups
        self.groups = valid
        let pool = KanaGroup.pool(valid)
        self.prompt = prompt.flatMap { pool.contains($0) ? $0 : nil } ?? pool.randomElement()!
    }
    var attempts: Int { correctCount + wrongCount }
    var accuracy: Double? { attempts == 0 ? nil : Double(correctCount) / Double(attempts) * 100 }
    var averageSeconds: Double? { correctCount == 0 ? nil : totalSeconds / Double(correctCount) }
    static func normalized(_ value: String) -> String { value.precomposedStringWithCanonicalMapping }
    static func isKana(_ value: String) -> Bool {
        guard value.count == 1 else { return false }
        return value.unicodeScalars.allSatisfy { (0x3041...0x3096).contains($0.value) || (0x30A1...0x30FA).contains($0.value) }
    }
    // Do not penalize a base kana while it is being changed into a voiced/semi-voiced target.
    static func base(_ value: String) -> String {
        String(String.UnicodeScalarView(value.decomposedStringWithCanonicalMapping.unicodeScalars.filter { $0.value != 0x3099 && $0.value != 0x309A }))
    }
    mutating func start(at now: TimeInterval) { if startedAt == nil { startedAt = now } }
    mutating func pause(at now: TimeInterval) { if pausedAt == nil { pausedAt = now } }
    mutating func resume(at now: TimeInterval) {
        if let paused = pausedAt, let started = startedAt { startedAt = started + max(0, now - paused) }
        pausedAt = nil
    }
    @discardableResult
    mutating func applyGroups(_ new: Set<KanaGroup>, at now: TimeInterval) -> Bool {
        guard !new.isEmpty, new != groups else { return false }
        groups = new
        next(at: now)
        return true
    }
    // A full input snapshot is used for deduplication. Existing characters are never erased.
    // The last grapheme alone is compared, with NFC normalization for combining marks.
    @discardableResult
    mutating func input(_ raw: String, at now: TimeInterval, marked: Bool = false, countWrong: Bool = true) -> Bool {
        let normalized = Self.normalized(raw)
        let old = lastRaw
        lastRaw = normalized
        guard pausedAt == nil, feedback != .correct, let start = startedAt else { return false }
        guard let character = normalized.last else { feedback = .waiting; lastWrong = nil; return false }
        let value = String(character)
        // Backspacing must not award a correct answer from older retained input.
        if old != normalized, old.hasPrefix(normalized), normalized.count < old.count {
            feedback = .waiting; lastWrong = nil; return false
        }
        guard Self.isKana(value) else { return false }
        guard old != normalized || (countWrong && feedback == .incorrect && lastWrong != normalized) else { return false }
        if value == prompt {
            correctCount += 1
            totalSeconds += max(0, now - start)
            feedback = .correct
            lastWrong = nil
            return true
        }
        feedback = .incorrect
        let sameBase = Self.base(value) == Self.base(prompt) && Self.base(prompt) != prompt
        // Japanese keyboards often produce hiragana before converting to katakana.
        let katakanaEquivalent = String(String.UnicodeScalarView(value.unicodeScalars.map {
            (0x3041...0x3096).contains($0.value) ? UnicodeScalar($0.value + 0x60)! : $0
        }))
        let scriptConversion = marked && (katakanaEquivalent == prompt ||
            (Self.base(katakanaEquivalent) == Self.base(prompt) && Self.base(prompt) != prompt))
        let intermediate = sameBase || scriptConversion
        if countWrong && !intermediate && lastWrong != normalized {
            wrongCount += 1; lastWrong = normalized
        }
        return false
    }
    mutating func next(at now: TimeInterval) {
        let pool = KanaGroup.pool(groups)
        let alternatives = pool.filter { $0 != prompt }
        prompt = (alternatives.isEmpty ? pool : alternatives).randomElement()!
        feedback = .waiting; lastWrong = nil; startedAt = now
        if pausedAt != nil { pausedAt = now }
    }
    mutating func clearIncorrectFeedback() { if feedback == .incorrect { feedback = .waiting } }
}
