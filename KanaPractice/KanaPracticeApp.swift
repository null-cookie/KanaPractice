import SwiftUI

@main
struct KanaPracticeApp: App {
    var body: some Scene { WindowGroup { PracticeView() } }
}

@MainActor
final class PracticeModel: ObservableObject {
    @Published private(set) var session: PracticeSession
    @Published private(set) var lastCharacter = ""
    @Published var keyboardVisible = true
    @Published var settingsVisible = false
    private var restoreKeyboard = true
    private var feedbackTask: Task<Void, Never>?
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private static let preferenceKey = "kana.selectedGroups.v1"
    init() {
        let saved = UserDefaults.standard.stringArray(forKey: Self.preferenceKey) ?? []
        session = PracticeSession(groups: KanaGroup.restore(saved))
    }
    func start() { session.start(at: now) }
    func input(_ raw: String, marked: Bool) {
        lastCharacter = PracticeSession.normalized(raw).last.map(String.init) ?? ""
        let oldFeedback = session.feedback
        let oldWrongCount = session.wrongCount
        let accepted = session.input(raw, at: now, marked: marked)
        if accepted {
            feedbackTask?.cancel()
            feedbackTask = Task { [weak self] in
                do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return }
                guard let self, !Task.isCancelled else { return }
                self.session.next(at: self.now)
            }
        } else if session.feedback == .incorrect && (oldFeedback != .incorrect || oldWrongCount != session.wrongCount) {
            feedbackTask?.cancel()
            feedbackTask = Task { [weak self] in
                do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return }
                guard let self, !Task.isCancelled else { return }
                self.session.clearIncorrectFeedback()
            }
        }
    }
    func openSettings() {
        restoreKeyboard = keyboardVisible
        session.pause(at: now)
        keyboardVisible = false
        settingsVisible = true
    }
    func closeSettings() {
        session.resume(at: now)
        keyboardVisible = restoreKeyboard
    }
    func apply(_ groups: Set<KanaGroup>) {
        guard session.applyGroups(groups, at: now) else { return }
        feedbackTask?.cancel()
        UserDefaults.standard.set(groups.map(\.rawValue).sorted(), forKey: Self.preferenceKey)
    }
}

struct PracticeView: View {
    @StateObject private var model = PracticeModel()
    @Environment(\.scenePhase) private var phase
    private let panel = Color(red: 0.13, green: 0.17, blue: 0.24)
    private let muted = Color(red: 0.69, green: 0.74, blue: 0.83)
    private let good = Color(red: 0.22, green: 0.85, blue: 0.54)
    private let bad = Color(red: 1, green: 0.37, blue: 0.42)
    private var promptColor: Color {
        switch model.session.feedback { case .waiting: return .white; case .correct: return good; case .incorrect: return bad }
    }
    private var message: String {
        switch model.session.feedback { case .waiting: return "화면의 글자를 입력하세요"; case .correct: return "정답!"; case .incorrect: return "계속 입력해 보세요" }
    }
    var body: some View {
        GeometryReader { geo in
            let compact = geo.size.height < 390
            VStack(spacing: compact ? 6 : 14) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("かな").font(.system(size: 24, weight: .bold))
                        if !compact { Text("일본어 문자 연습").font(.caption).foregroundColor(muted) }
                    }
                    Spacer()
                    icon(model.keyboardVisible ? "keyboard.chevron.compact.down" : "keyboard", label: model.keyboardVisible ? "키보드 숨기기" : "키보드 표시") { model.keyboardVisible.toggle() }
                    icon("gearshape", label: "출제 설정") { model.openSettings() }
                }
                HStack(spacing: 10) {
                    stat("평균 정답 시간", model.session.averageSeconds.map { String(format: "%.2f 초", $0) } ?? "—", .white, compact)
                    stat("평균 정답률", model.session.accuracy.map { String(format: "%.1f%%", $0) } ?? "—", good, compact)
                }
                HStack(spacing: 12) {
                    Text("정답 \(model.session.correctCount)").foregroundColor(good)
                    Text("오답 \(model.session.wrongCount)").foregroundColor(bad)
                    Text("출제 \(KanaGroup.pool(model.session.groups).count)자").foregroundColor(muted)
                }.font(.system(size: 13, weight: .medium)).monospacedDigit()
                Spacer(minLength: 0)
                VStack(spacing: compact ? 1 : 6) {
                    Text(model.session.prompt)
                        .font(.system(size: min(170, max(48, geo.size.height * 0.30)), weight: .medium))
                        .lineLimit(1).minimumScaleFactor(0.5).foregroundColor(promptColor)
                        .accessibilityLabel("문제 \(model.session.prompt)")
                    Text(message).font(.system(size: 13, weight: .medium))
                        .foregroundColor(model.session.feedback == .waiting ? muted : promptColor)
                }
                Spacer(minLength: 0)
                ZStack {
                    RoundedRectangle(cornerRadius: 13).fill(panel)
                    RoundedRectangle(cornerRadius: 13).strokeBorder(muted.opacity(0.4), lineWidth: 1)
                    // UIKit keeps the complete input for IME composition. Only its last grapheme is shown.
                    KanaTextField(focused: model.keyboardVisible && !model.settingsVisible,
                                  onInput: { model.input($0, marked: $1) },
                                  onFocus: { if !model.settingsVisible { model.keyboardVisible = true } })
                    Text(model.lastCharacter.isEmpty ? "일본어 입력" : model.lastCharacter)
                        .font(.system(size: model.lastCharacter.isEmpty ? 16 : 28, weight: .medium))
                        .foregroundColor(model.lastCharacter.isEmpty ? muted : .white)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }.frame(height: compact ? 42 : 56)
            }
            .padding(.horizontal, 20).padding(.vertical, compact ? 5 : 14)
            .frame(maxWidth: 620).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundColor(.white)
        .background(Color(red: 0.055, green: 0.078, blue: 0.125).ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear { model.start() }
        .sheet(isPresented: $model.settingsVisible, onDismiss: { model.closeSettings() }) {
            SettingsView(groups: model.session.groups, onSave: { model.apply($0) })
        }
    }
    private func icon(_ name: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: 21, weight: .medium))
                .frame(width: 44, height: 44).background(panel, in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain).accessibilityLabel(label)
    }
    private func stat(_ title: String, _ value: String, _ color: Color, _ compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 12)).foregroundColor(muted)
            Text(value).font(.system(size: compact ? 20 : 27, weight: .bold, design: .rounded))
                .monospacedDigit().foregroundColor(color).lineLimit(1).minimumScaleFactor(0.55)
        }.frame(maxWidth: .infinity, alignment: .leading)
            .padding(compact ? 8 : 13).background(panel, in: RoundedRectangle(cornerRadius: 14))
    }
}

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @State var groups: Set<KanaGroup>
    let onSave: (Set<KanaGroup>) -> Void
    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text("선택된 출제 문자")
                        Spacer()
                        Text("\(KanaGroup.pool(groups).count)자").font(.title3.bold()).foregroundStyle(.green)
                    }
                    Button("전체 선택") { groups = Set(KanaGroup.allCases) }
                    Button("기본 히라가나만 선택") { groups = [.hiragana] }
                } footer: { Text("최소 한 항목은 선택해야 합니다.") }
                Section("히라가나 · ひらがな") {
                    ForEach(KanaGroup.allCases.filter { !$0.isKatakana }) { group in row(group) }
                }
                Section("가타카나 · カタカナ") {
                    ForEach(KanaGroup.allCases.filter(\.isKatakana)) { group in row(group) }
                }
                Section {
                    Text("선택한 항목의 글자를 합쳐 무작위로 출제합니다. 선택값은 앱을 종료해도 유지됩니다.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Text("일본어 키보드의 조합을 유지하기 위해 마지막 글자만 표시합니다. 요음(きゃ 등 두 글자 조합)은 출제하지 않습니다.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("출제 설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") { onSave(groups); dismiss() }.fontWeight(.semibold).disabled(groups.isEmpty)
                }
            }
        }.preferredColorScheme(.dark)
    }
    private func row(_ group: KanaGroup) -> some View {
        let selected = groups.contains(group)
        let isLast = selected && groups.count == 1
        return Button {
            if selected { if !isLast { groups.remove(group) } } else { groups.insert(group) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: selected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 22)).foregroundStyle(selected ? Color.green : Color.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(group.title).foregroundStyle(.primary)
                    Text(group.sample + " …").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(group.letters.count)자").font(.subheadline).foregroundStyle(.secondary)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(isLast)
            .accessibilityAddTraits(selected ? [.isSelected] : [])
            .accessibilityHint(isLast ? "마지막 선택 항목이므로 해제할 수 없습니다" : "출제 범위 선택")
    }
}
