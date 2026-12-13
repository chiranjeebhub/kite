import AppKit

/// Chrome-style inline autocomplete for a text field: typing "you" fills in "youtube.com" with
/// "tube.com" selected, so the next letter replaces the rest, Return opens it, and Delete takes
/// it off. Deleting never completes again until you type forward.
struct InlineAutocomplete: Equatable {
    /// What the person typed, without the completed part. Results are found for this.
    private(set) var typed: String
    /// The field's whole text while a completion shows.
    private(set) var completed: String?
    /// Whether the last edit typed forward (so a completion may show).
    private(set) var allowsInline = true

    init(typed: String = "") { self.typed = typed }

    /// Call when the field's text changes. Returns false for the completion's own write,
    /// which needs no new results.
    mutating func fieldChanged(to text: String) -> Bool {
        if let completed, text == completed { return false }
        // Delete, or Delete taking the completion off: text is what was typed, or less of it.
        allowsInline = !typed.hasPrefix(text)
        typed = text
        completed = nil
        return true
    }

    /// The text to put in the field for `completion`, or nil when the field should stay as it is.
    mutating func apply(_ completion: String?) -> String? {
        guard allowsInline, let completion, completion.count > typed.count,
              completion.lowercased().hasPrefix(typed.lowercased()) else {
            if completed != nil, completion == nil {
                // Suggestions changed and nothing completes any more: put back what was typed.
                completed = nil
                return typed
            }
            return nil
        }
        guard completion != completed else { return nil }
        completed = completion
        return completion
    }

    /// Selects the completed part once the field shows `completed`. SwiftUI hands the text to
    /// the field on its next update, so this waits for that (a few turns of the main queue).
    @MainActor static func selectCompletion(typed: String, completed: String, attempt: Int = 0) {
        DispatchQueue.main.async {
            guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView else { return }
            guard editor.string == completed else {
                if attempt < 4 { selectCompletion(typed: typed, completed: completed, attempt: attempt + 1) }
                return
            }
            let start = (typed as NSString).length
            let length = (completed as NSString).length - start
            guard length > 0 else { return }
            editor.setSelectedRange(NSRange(location: start, length: length))
        }
    }
}
