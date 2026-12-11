import SwiftUI

/// ⌘F: a small glass bar over the page's top-right corner. Return finds the next match,
/// Shift-Return the previous one, Escape closes it.
struct FindBar: View {
    @Environment(PagePool.self) private var pool
    @Environment(BrowserStore.self) private var store
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField("Find on Page", text: $text)
                .textFieldStyle(.plain)
                .focused($isFocused)
                .onSubmit { step(forward: !NSEvent.modifierFlags.contains(.shift)) }
                .frame(minWidth: 140)
            if let result = pool.findResult, !text.isEmpty {
                Text(result.count == 0 ? "No matches" : "\(result.active) of \(result.count)")
                    .font(.system(size: 11))
                    .foregroundStyle(result.count == 0 ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                    .monospacedDigit()
                    .fixedSize()
            }
            HStack(spacing: 2) {
                Button { step(forward: false) } label: { Image(systemName: "chevron.up") }
                    .help("Previous Match (⇧⌘G)")
                Button { step(forward: true) } label: { Image(systemName: "chevron.down") }
                    .help("Next Match (⌘G)")
                Button { pool.closeFind(returningKeyboard: true) } label: { Image(systemName: "xmark") }
                    .help("Done")
            }
            .buttonStyle(.borderless)
        }
        .font(.system(size: 13))
        .padding(.horizontal, 12)
        .frame(height: 34)
        .glassEffect(.regular, in: .capsule)
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        .frame(width: 340)
        .onKeyPress(.escape) { pool.closeFind(returningKeyboard: true); return .handled }
        .onChange(of: text) { pool.find(text) }
        .onAppear { text = pool.lastFindText }
        // ⌘F while it's open puts the keyboard back in the field, the last search selected.
        .task(id: pool.findFocusRequest) { await takeKeyboard() }
    }

    /// The web page has the keyboard when ⌘F is pressed, and a plain focus request loses to it:
    /// no caret, and typing goes to the page. Take the keyboard from the page and ask again
    /// until the field really has it (as the command bar and address editor do).
    private func takeKeyboard() async {
        for delay in [0, 60, 200] {
            try? await Task.sleep(for: .milliseconds(delay))
            guard !Task.isCancelled else { return }
            let window = store.hostWindow ?? NSApp.keyWindow
            if isFocused, window?.firstResponder is NSTextView { break }
            if !(window?.firstResponder is NSTextView) { window?.makeFirstResponder(nil) }
            isFocused = false
            isFocused = true
        }
        // Selected, so typing replaces the last search, as in Safari and Chrome.
        if !text.isEmpty, let editor = (store.hostWindow ?? NSApp.keyWindow)?.firstResponder as? NSTextView {
            editor.selectAll(nil)
        }
    }

    private func step(forward: Bool) {
        guard !text.isEmpty else { return }
        pool.find(text, forward: forward, findNext: true)
    }
}
