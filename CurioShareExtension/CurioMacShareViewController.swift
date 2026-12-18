import AppKit
import CurioCore
import SwiftUI

@objc(CurioMacShareViewController)
final class CurioMacShareViewController: NSViewController {
    private let model = WebClipShareViewModel()

    override func loadView() {
        let rootView = WebClipShareSheetView(
            model: model,
            onCancel: { [weak self] in
                let cancelError = NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError)
                self?.extensionContext?.cancelRequest(withError: cancelError)
            },
            onSaved: { [weak self] in
                self?.extensionContext?.completeRequest(returningItems: [], completionHandler: nil)
            }
        )
        .frame(width: 428, height: 432)

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = NSRect(x: 0, y: 0, width: 428, height: 432)
        self.view = hostingView
        self.preferredContentSize = NSSize(width: 428, height: 432)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        model.loadFromExtensionItems(items)
    }
}
