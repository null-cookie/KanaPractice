import SwiftUI
import UIKit

final class NativeKanaField: UITextField {
    var onChange: (() -> Void)?
    var onWindow: (() -> Void)?
    override func didMoveToWindow() { super.didMoveToWindow(); onWindow?() }
    override func setMarkedText(_ markedText: String?, selectedRange: NSRange) {
        super.setMarkedText(markedText, selectedRange: selectedRange); onChange?()
    }
    override func unmarkText() { super.unmarkText(); onChange?() }
}

struct KanaTextField: UIViewRepresentable {
    let focused: Bool
    let onInput: (String, Bool) -> Void
    let onFocus: () -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> NativeKanaField {
        let field = NativeKanaField()
        field.delegate = context.coordinator
        field.textColor = .clear
        field.tintColor = .clear
        field.backgroundColor = .clear
        field.keyboardType = .default
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.spellCheckingType = .no
        field.smartQuotesType = .no
        field.smartDashesType = .no
        field.returnKeyType = .done
        field.keyboardAppearance = .dark
        field.accessibilityLabel = "일본어 입력"
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        let c = context.coordinator
        field.onChange = { [weak c, weak field] in if let field { c?.observe(field) } }
        field.onWindow = { [weak c, weak field] in if let field { c?.syncFocus(field) } }
        return field
    }
    func updateUIView(_ field: NativeKanaField, context: Context) {
        context.coordinator.parent = self
        context.coordinator.syncFocus(field)
    }
    static func dismantleUIView(_ uiView: NativeKanaField, coordinator: Coordinator) {
        uiView.onChange = nil; uiView.onWindow = nil; uiView.delegate = nil
    }
    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: KanaTextField
        private var lastText = ""
        private var lastMarked = false
        private var queued = false
        private var focusQueued = false
        init(_ parent: KanaTextField) { self.parent = parent }
        @objc func changed(_ field: UITextField) { observe(field) }
        func textFieldDidChangeSelection(_ textField: UITextField) { observe(textField) }
        func textFieldDidBeginEditing(_ textField: UITextField) {
            if !parent.focused { DispatchQueue.main.async { [weak self] in self?.parent.onFocus() } }
        }
        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            textField.unmarkText(); observe(textField); return false
        }
        func observe(_ field: UITextField) {
            guard !queued else { return }
            queued = true
            DispatchQueue.main.async { [weak self, weak field] in
                guard let self, let field else { return }
                self.queued = false
                let text = field.text ?? ""
                let marked = field.markedTextRange != nil
                guard text != self.lastText || marked != self.lastMarked else { return }
                self.lastText = text; self.lastMarked = marked
                self.parent.onInput(text, marked)
            }
        }
        func syncFocus(_ field: UITextField) {
            guard field.window != nil, parent.focused != field.isFirstResponder, !focusQueued else { return }
            focusQueued = true
            DispatchQueue.main.async { [weak self, weak field] in
                guard let self, let field else { return }
                self.focusQueued = false
                guard field.window != nil else { return }
                if self.parent.focused { if !field.isFirstResponder { field.becomeFirstResponder() } }
                else if field.isFirstResponder { field.resignFirstResponder() }
            }
        }
    }
}
