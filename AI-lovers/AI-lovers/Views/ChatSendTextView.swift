import SwiftUI
import UIKit

/// 多行输入：键盘显示「发送」，点 Return 触发 onSend（不插入换行、不收起键盘）
struct ChatSendTextView: UIViewRepresentable {
    @Binding var text: String
    var placeholder: String
    var isFocused: Binding<Bool>? = nil
    var minHeight: CGFloat = 34
    var maxHeight: CGFloat = 96
    var onSend: () -> Void
    var onTextChange: ((String) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> HeightReportingTextView {
        let tv = HeightReportingTextView()
        tv.delegate = context.coordinator
        tv.font = UIFont.systemFont(ofSize: 16, weight: .regular)
        tv.backgroundColor = .clear
        tv.textContainerInset = UIEdgeInsets(top: 7, left: 10, bottom: 7, right: 10)
        tv.textContainer.lineFragmentPadding = 0
        tv.returnKeyType = .send
        tv.enablesReturnKeyAutomatically = true
        tv.isScrollEnabled = false
        tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        tv.setContentHuggingPriority(.required, for: .vertical)
        tv.setContentCompressionResistancePriority(.required, for: .vertical)

        let placeholderLabel = UILabel()
        placeholderLabel.text = placeholder
        placeholderLabel.font = tv.font
        placeholderLabel.textColor = .placeholderText
        placeholderLabel.numberOfLines = 1
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
        tv.addSubview(placeholderLabel)
        NSLayoutConstraint.activate([
            placeholderLabel.leadingAnchor.constraint(equalTo: tv.leadingAnchor, constant: 14),
            placeholderLabel.centerYAnchor.constraint(equalTo: tv.centerYAnchor),
        ])
        context.coordinator.placeholderLabel = placeholderLabel
        context.coordinator.textView = tv
        return tv
    }

    func updateUIView(_ uiView: HeightReportingTextView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.placeholderLabel?.text = placeholder

        if uiView.text != text {
            let wasFirstResponder = uiView.isFirstResponder
            let selected = uiView.selectedRange
            uiView.text = text
            // 清空/同步文案时尽量保持焦点与光标，避免键盘闪退
            if wasFirstResponder {
                let end = (text as NSString).length
                let cursor = min(selected.location, end)
                uiView.selectedRange = NSRange(location: cursor, length: 0)
            }
        }

        context.coordinator.placeholderLabel?.isHidden = !text.isEmpty
        uiView.minHeight = minHeight
        uiView.maxHeight = maxHeight

        if let focused = isFocused?.wrappedValue {
            if focused {
                if !uiView.isFirstResponder {
                    DispatchQueue.main.async {
                        guard context.coordinator.parent.isFocused?.wrappedValue == true else { return }
                        if !uiView.isFirstResponder {
                            _ = uiView.becomeFirstResponder()
                        }
                    }
                }
            } else if uiView.isFirstResponder {
                uiView.resignFirstResponder()
            }
        }
        uiView.invalidateIntrinsicContentSize()
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: ChatSendTextView
        weak var textView: HeightReportingTextView?
        weak var placeholderLabel: UILabel?

        init(_ parent: ChatSendTextView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
            placeholderLabel?.isHidden = !textView.text.isEmpty
            parent.onTextChange?(textView.text)
            (textView as? HeightReportingTextView)?.invalidateIntrinsicContentSize()
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            parent.isFocused?.wrappedValue = true
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            parent.isFocused?.wrappedValue = false
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            if text == "\n" {
                // 键盘「发送」：只触发发送，保持第一响应者不收起键盘
                parent.isFocused?.wrappedValue = true
                parent.onSend()
                DispatchQueue.main.async { [weak textView, weak self] in
                    guard let self, let textView else { return }
                    self.parent.isFocused?.wrappedValue = true
                    if textView.window != nil, !textView.isFirstResponder {
                        _ = textView.becomeFirstResponder()
                    }
                }
                return false
            }
            return true
        }
    }
}

/// 用 intrinsicContentSize 把高度交给 SwiftUI，避免 UITextView 在 HStack 里被纵向撑开
final class HeightReportingTextView: UITextView {
    var minHeight: CGFloat = 34
    var maxHeight: CGFloat = 96

    override var intrinsicContentSize: CGSize {
        let width = bounds.width > 1 ? bounds.width : (UIScreen.main.bounds.width - 160)
        let fitting = sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        let h = min(max(fitting.height, minHeight), maxHeight)
        isScrollEnabled = fitting.height > maxHeight
        return CGSize(width: UIView.noIntrinsicMetric, height: h)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        invalidateIntrinsicContentSize()
    }
}
