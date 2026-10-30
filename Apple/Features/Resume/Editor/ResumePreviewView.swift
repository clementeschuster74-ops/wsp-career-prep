import PDFKit
import SwiftUI

// resume-builder/app/app.js's Preview mode (index.html:250-262, the Zoom select) as the design
// prototype's Preview tab (design/ResumePreview.dc.html): the open resume's page, with "Zoom" and
// the web's options (Fit page, Fit width, 75% to 200%; Fit width first, as the prototype does on
// a phone). The page is the engine's own render (`/api/pdf`, the file Download makes), so what
// the student sees is what they send; it renders again shortly after each change. While it
// renders the last page stays, with a progress mark; if the engine refuses (a page that
// overflows) or can't be reached, its message shows with Retry.
//
// Custom view: SwiftUI has no PDF view, so `ResumePDFView` hosts PDFKit's, which scrolls, pinches
// to zoom and reads the page to VoiceOver. 100% is the Letter page at 612 pt wide.
// Custom view: the failure card over the last page (a card surface and border with the message
// and Retry), since SwiftUI has no inline banner.
//
// Beside Zoom, the web's score shortcut (`renderScoreShortcut`) as a pill: the Review glyph and
// "Resume score" (the "ATS score" without a banker block) and its band, no ring (clemente, 2026-10-16), which opens the Review tab.

struct ResumePreviewView: View {
    let review: ResumeReview
    /// The editor's open tab is this one; a hidden Preview renders nothing until it is shown again.
    let active: Bool
    let onReview: () -> Void

    @State private var library = ResumeLibrary.shared
    @State private var pdf: Data?
    @State private var failure: String?
    @State private var rendering = false
    @State private var zoom: Zoom = .width
    @State private var attempt = 0

    init(review: ResumeReview, active: Bool = true, onReview: @escaping () -> Void) {
        self.review = review
        self.active = active
        self.onReview = onReview
    }

    /// The web's Zoom options.
    enum Zoom: String, CaseIterable, Identifiable {
        case fit, width, p75, p100, p125, p150, p200
        var id: Self { self }

        var label: String {
            switch self {
            case .fit: "Fit page"
            case .width: "Fit width"
            case .p75: "75%"
            case .p100: "100%"
            case .p125: "125%"
            case .p150: "150%"
            case .p200: "200%"
            }
        }

        /// The scale for a percentage; nil for the two fits.
        var scale: CGFloat? {
            switch self {
            case .fit, .width: nil
            case .p75: 0.75
            case .p100: 1
            case .p125: 1.25
            case .p150: 1.5
            case .p200: 2
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Side by side, stacked when the words don't fit (large text).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { bar(spread: true) }
                VStack(alignment: .leading, spacing: 0) { bar(spread: false) }
            }
            .padding(.horizontal, Space.gutter)
            .frame(minHeight: 44)
            content
        }
        .background(.page)
        // A short pause after each change, so typing renders once it settles.
        .task(id: RenderKey(generation: library.generation, attempt: attempt, active: active)) { if active { await render() } }
    }

    @ViewBuilder private func bar(spread: Bool) -> some View {
        Picker("Zoom", selection: $zoom) {
            ForEach(Zoom.allCases) { Text($0.label).tag($0) }
        }
        .pickerStyle(.menu)
        .accessibilityLabel("Resume zoom")
        if spread { Spacer(minLength: 0) }
        if rendering {
            ProgressView()
                .accessibilityLabel("Updating preview")
        }
        score
    }

    private var score: some View {
        let resume = library.current ?? .null
        let value = ResumeReviewView.shown(review, resume, kind: .resume)
        return Button(action: onReview) {
            Label {
                Text(verbatim: value.map { "\(review.scoreName): \(ResumeReview.band($0))" } ?? review.scoreName)
                    .fixedSize(horizontal: true, vertical: false)
            } icon: {
                Image(icon: "web.rb-review")
                    .font(.system(size: 20))
            }
        }
        .pillButton(.secondary)
        .accessibilityLabel(Text(verbatim: ResumeReviewView.spoken(review, resume, generation: library.generation)))
        .accessibilityHint("Opens Review")
    }

    private struct RenderKey: Equatable {
        let generation: Int
        let attempt: Int
        let active: Bool
    }

    @ViewBuilder private var content: some View {
        if let failure, pdf == nil {
            EmptyState(failure, message: nil, titleStyle: .list, icon: { EmptyView() }, actions: {
                Button("Retry") { attempt += 1 }.pillButton(.secondary)
            })
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let pdf {
            ResumePDFView(data: pdf, zoom: zoom)
                .overlay(alignment: .bottom) {
                    if let failure {
                        HStack(spacing: 12) {
                            Text(failure)
                                .font(.inter(.medium, size: 14, relativeTo: .footnote))
                                .foregroundStyle(.ink)
                            Button("Retry") { attempt += 1 }.pillButton(.secondary)
                        }
                        .padding(12)
                        .background(.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.cardBorder) }
                        .padding(16)
                    }
                }
        } else {
            ProgressView()
                .accessibilityLabel("Updating preview")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func render() async {
        guard let resume = library.current else { return }
        if pdf != nil {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
        }
        rendering = true
        let reply = await ResumeRenderGate.run { await ResumeGateway.live.file("/api/pdf", .object(["resume": resume])) }
        guard let reply, !Task.isCancelled else { return }
        rendering = false
        switch reply {
        case .file(let data):
            pdf = data
            failure = nil
        case .failed(let error):
            failure = error.message
        case .json:
            failure = ResumeGateway.unreadable.message
        }
    }
}

/// PDFKit's view for the rendered page: continuous pages on the page background, the zoom set
/// from `zoom` (pinch zoom works between changes).
struct ResumePDFView {
    let data: Data
    let zoom: ResumePreviewView.Zoom

    final class Coordinator {
        var data: Data?
        var zoom: ResumePreviewView.Zoom?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func makeView() -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = true
        #if os(iOS)
        view.backgroundColor = UIColor(Color.page)
        #else
        view.backgroundColor = NSColor(Color.page)
        #endif
        return view
    }

    private func update(_ view: PDFView, _ coordinator: Coordinator) {
        if coordinator.data != data {
            // A new render keeps the student's place and scale.
            let scale = view.scaleFactor
            view.document = PDFDocument(data: data)
            if coordinator.data != nil, !view.autoScales { view.scaleFactor = scale }
            coordinator.data = data
        }
        guard coordinator.zoom != zoom else { return }
        coordinator.zoom = zoom
        switch zoom {
        case .width:
            view.autoScales = true
        case .fit:
            view.autoScales = false
            if let page = view.document?.page(at: 0) {
                let size = page.bounds(for: .mediaBox).size
                let fit = min(view.bounds.width / max(size.width, 1), view.bounds.height / max(size.height, 1))
                view.scaleFactor = fit > 0 ? fit : view.scaleFactorForSizeToFit
            }
        default:
            view.autoScales = false
            view.scaleFactor = zoom.scale ?? 1
        }
    }
}

#if os(iOS)
extension ResumePDFView: UIViewRepresentable {
    func makeUIView(context: Context) -> PDFView { makeView() }
    func updateUIView(_ view: PDFView, context: Context) { update(view, context.coordinator) }
}
#else
extension ResumePDFView: NSViewRepresentable {
    func makeNSView(context: Context) -> PDFView { makeView() }
    func updateNSView(_ view: PDFView, context: Context) { update(view, context.coordinator) }
}
#endif
