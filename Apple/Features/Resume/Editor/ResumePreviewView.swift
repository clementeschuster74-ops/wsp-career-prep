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
// Beside Zoom, Design (the 2026-11-11 rebuild: design changes are made on the live page, not
// blind): the Design controls (`ResumeDesignView`) open over the page as an inspector, on iPhone a
// sheet at half height with the page behind it still scrolling, on iPad and Mac a trailing column;
// the page renders again as each value changes. Then the web's score shortcut
// (`renderScoreShortcut`) as a pill: the Review glyph and "Resume score" and its band, no ring
// (clemente, 2026-10-16), which opens the Review tab. The section and item screens show the same
// page in a sheet (`ResumePreviewSheet`), with neither.

struct ResumePreviewView: View {
    /// The checks, for the score pill; nil in the Preview sheet.
    let review: ResumeReview?
    /// The editor's open tab is this one; a hidden Preview renders nothing until it is shown again.
    let active: Bool
    /// Whether Design is open over the page; nil where Design isn't offered.
    let designing: Binding<Bool>?
    /// Opens the Review tab; nil where the score pill isn't shown.
    let onReview: (() -> Void)?

    @State private var library = ResumeLibrary.shared
    @State private var pdf: Data?
    @State private var failure: String?
    @State private var rendering = false
    @State private var zoom: Zoom = .width
    @State private var attempt = 0
    /// Design's own messages, shown on the Design sheet (the editor's toast would sit under it).
    @State private var designToast: ResumeToastMessage?
    @State private var designReport = ActionBox<String>()
    /// The rendered page's height over its width and the page count, and the width it shows at.
    @State private var pages: (aspect: CGFloat, count: Int)?
    @State private var width: CGFloat = 0
    /// Zoom's menu, opened once Design has closed (`closesDesignFirst`).
    @State private var zoomPending = false

    init(review: ResumeReview? = nil, active: Bool = true, designing: Binding<Bool>? = nil, onReview: (() -> Void)? = nil) {
        self.review = review
        self.active = active
        self.designing = designing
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
        // A binding only, as in ResumeEditorView (no cycle through the box).
        let toastNow = $designToast
        designReport.run = { toastNow.wrappedValue = ResumeToastMessage(text: $0) }
        return VStack(spacing: 0) {
            // In one row, else Zoom and Design over the score, else one under another (large text).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.tight) { controls; score }
                VStack(alignment: .leading, spacing: Space.tight) {
                    HStack(spacing: Space.tight) { controls }
                    score
                }
                VStack(alignment: .leading, spacing: Space.tight) {
                    zoomMenu
                    designButton
                    score
                    progress
                }
            }
            .padding(.horizontal, Space.gutter)
            .padding(.vertical, Space.hair)
            .frame(minHeight: 44)
            content
        }
        .background(.page)
        // A short pause after each change, so typing renders once it settles.
        .task(id: RenderKey(generation: library.generation, attempt: attempt, active: active)) { if active { await render() } }
        .inspector(isPresented: designing ?? .constant(false)) {
            VStack(spacing: 0) {
                SheetHeader("Design", closeLabel: "Close design") { designing?.wrappedValue = false }
                ResumeDesignView()
            }
            .background(.page)
            .environment(\.resumeReport, EnvAction(designReport))
            .resumeToast($designToast)
            #if os(iOS)
            // Half height with the page behind still in view and scrolling, so each change is seen.
            .presentationDetents([.medium, .large])
            .presentationBackgroundInteraction(.enabled(upThrough: .medium))
            // A swipe scrolls the controls instead of growing the sheet over the page.
            .presentationContentInteraction(.scrolls)
            #endif
            .inspectorColumnWidth(min: 320, ideal: 380, max: 480)
        }
    }

    @ViewBuilder private var controls: some View {
        zoomMenu
        designButton
        Spacer(minLength: 0)
        progress
    }

    private var zoomMenu: some View {
        let options = Zoom.allCases.map { ($0, $0.label) }
        return SelectButton(title: "Resume zoom", selection: $zoom, options: options)
            .actionMenu(isPresented: $zoomPending, title: "Resume zoom", items: ActionMenuItem.choices(options, $zoom))
            .closesDesignFirst(designing, open: $zoomPending, label: "Resume zoom")
    }

    @ViewBuilder private var progress: some View {
        if rendering {
            ProgressView()
                .accessibilityLabel("Updating preview")
        }
    }

    @ViewBuilder private var designButton: some View {
        if let designing {
            Button { designing.wrappedValue = true } label: {
                Label("Design", icon: "web.rb-design").fixedSize()
            }
            .outlineButton()
            .font(.inter(.medium, size: 15, relativeTo: .subheadline))
            .accessibilityHint("Opens the design controls over the page")
        }
    }

    @ViewBuilder private var score: some View {
        if let review, let onReview {
            let resume = library.current ?? .null
            let value = ResumeReviewView.shown(review, resume, kind: .resume)
            Button(action: onReview) {
                Label {
                    Text(verbatim: value.map { "\(review.scoreName): \(ResumeReview.band($0))" } ?? review.scoreName)
                        // Wraps in the stacked layout rather than running off the screen.
                        .multilineTextAlignment(.leading)
                } icon: {
                    Image(icon: "web.rb-review")
                        .font(.system(size: 20))
                }
            }
            .pillButton(.secondary)
            .accessibilityLabel(Text(verbatim: ResumeReviewView.spoken(review, resume, generation: library.generation)))
            .accessibilityHint("Opens Review")
        }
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
                // Fit width: as tall as the pages, top-aligned under the controls (PDFKit centres
                // a shorter document in its view, which left an empty band above the page).
                .frame(maxHeight: zoom == .width ? Self.fittedHeight(pages, width: width) : nil)
                .frame(maxHeight: .infinity, alignment: .top)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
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

    /// The pages' height at Fit width in a view `width` wide: each page scaled to the width inside
    /// PDFKit's page-break margins (4 pt each side, 4.75 above and below), or nil while unknown.
    static func fittedHeight(_ pages: (aspect: CGFloat, count: Int)?, width: CGFloat) -> CGFloat? {
        guard let pages, width > 0 else { return nil }
        return (CGFloat(pages.count) * ((width - 8) * pages.aspect + 9.5)).rounded(.up) + 1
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
            if let document = PDFDocument(data: data), let page = document.page(at: 0) {
                let size = page.bounds(for: .mediaBox).size
                pages = (size.height / max(size.width, 1), document.pageCount)
            }
        case .failed(let error):
            failure = error.message
        case .json:
            failure = ResumeGateway.unreadable.message
        }
    }
}

extension View {
    /// While Design is open over the page (`designing`), a tap on this menu's control closes Design
    /// first and then opens the menu (`open`, the control's `actionMenu(isPresented:)`, which waits
    /// for the sheet to go). Presented over Design, the system closed Design itself and left it
    /// marked open, so its button no longer opened it.
    func closesDesignFirst(_ designing: Binding<Bool>?, open: Binding<Bool>, label: String) -> some View {
        let covering = designing?.wrappedValue == true
        return accessibilityHidden(covering)
            .overlay {
                if covering {
                    Button {
                        designing?.wrappedValue = false
                        open.wrappedValue = true
                    } label: {
                        Color.clear.contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: label))
                }
            }
    }
}

/// The page in a sheet, from a section or an item: the same render as the Preview tab, under the
/// sheet header, without Design or the score.
struct ResumePreviewSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader("Preview", closeLabel: "Close preview") { dismiss() }
            ResumePreviewView()
        }
        .background(.page)
        .presentationDetents([.large])
    }
}

/// PDFKit's view for the rendered page: continuous pages on the page background, the zoom set
/// from `zoom` (pinch zoom works between changes).
@MainActor struct ResumePDFView {
    let data: Data
    let zoom: ResumePreviewView.Zoom

    /// What is wanted (the latest update's) and what the PDFView shows.
    @MainActor final class Coordinator {
        var data: Data?
        var zoom: ResumePreviewView.Zoom?
        var shownData: Data?
        var shownZoom: ResumePreviewView.Zoom?
        var scheduled = false

        var pending: Bool { data != shownData || zoom != shownZoom }

        /// Shows what is wanted now: the document first, keeping the student's place and scale,
        /// then the zoom.
        func apply(to view: PDFView) {
            if let data, data != shownData {
                let scale = view.scaleFactor
                view.document = PDFDocument(data: data)
                if shownData != nil, !view.autoScales { view.scaleFactor = scale }
                shownData = data
            }
            guard let zoom, zoom != shownZoom else { return }
            shownZoom = zoom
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

    func update(_ view: PDFView, _ coordinator: Coordinator) {
        coordinator.data = data
        coordinator.zoom = zoom
        guard coordinator.pending, !coordinator.scheduled else { return }
        coordinator.scheduled = true
        // After this update pass, never inside it: a new document makes one of PDFKit's subviews
        // first responder, and the hosting view then re-entered the graph mid-update and hung
        // (100% CPU on Preview). The task applies whatever is wanted when it runs.
        Task { @MainActor [weak view] in
            coordinator.scheduled = false
            if let view { coordinator.apply(to: view) }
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
