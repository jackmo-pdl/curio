import CurioCore
import SwiftUI
import UIKit

@objc(CurioiOSShareViewController)
final class CurioiOSShareViewController: UIViewController {
    private let model = WebClipShareViewModel()

    override func viewDidLoad() {
        super.viewDidLoad()

        let rootView = WebClipShareSheetView(
            model: model,
            onCancel: { [weak self] in
                let cancelError = NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError)
                self?.extensionContext?.cancelRequest(withError: cancelError)
            },
            onSaved: { [weak self] in
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                self?.extensionContext?.completeRequest(returningItems: [], completionHandler: nil)
            }
        )

        let host = UIHostingController(rootView: rootView)
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(host.view)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        host.didMove(toParent: self)

        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        model.loadFromExtensionItems(items)
    }
}
