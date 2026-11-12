import CoreGraphics
import Foundation
import PDFKit
import Testing
@testable import WSPPrep

/// The Preview's PDF view applies what is wanted after the update pass, never inside it: an update
/// that comes while the task waits only changes what is wanted, and the task shows the latest
/// document and zoom, setting the document once.
@MainActor struct ResumePDFViewTests {
    /// Counts the documents it is given.
    final class CountingPDFView: PDFView {
        var documentSets = 0
        override var document: PDFDocument? { didSet { documentSets += 1 } }
    }

    /// A PDF of `pages` blank letter pages.
    private static func pdf(pages: Int) throws -> Data {
        let pdf = NSMutableData()
        var page = CGRect(x: 0, y: 0, width: 612, height: 792)
        let consumer = try #require(CGDataConsumer(data: pdf))
        let context = try #require(CGContext(consumer: consumer, mediaBox: &page, nil))
        for _ in 0..<pages {
            context.beginPDFPage(nil)
            context.endPDFPage()
        }
        context.closePDF()
        return pdf as Data
    }

    @Test func anUpdateWhileTheTaskWaitsShowsTheLatestDocumentAndZoom() async throws {
        let a = try Self.pdf(pages: 1)
        let b = try Self.pdf(pages: 2)
        let coordinator = ResumePDFView.Coordinator()
        let view = CountingPDFView(frame: CGRect(x: 0, y: 0, width: 400, height: 600))
        let setsBefore = view.documentSets

        ResumePDFView(data: a, zoom: .width).update(view, coordinator)
        #expect(coordinator.scheduled)
        ResumePDFView(data: b, zoom: .p150).update(view, coordinator)
        #expect(view.documentSets == setsBefore, "Nothing is shown inside the update pass.")

        var turns = 0
        while coordinator.scheduled, turns < 100 {
            await Task.yield()
            turns += 1
        }
        #expect(!coordinator.scheduled)
        #expect(view.document?.pageCount == 2)
        #expect(coordinator.shownData == b)
        #expect(coordinator.shownZoom == .p150)
        #expect(view.documentSets == setsBefore + 1)
        #expect(!view.autoScales)
        #expect(abs(view.scaleFactor - 1.5) < 0.001)
        #expect(!coordinator.pending)
    }
}
