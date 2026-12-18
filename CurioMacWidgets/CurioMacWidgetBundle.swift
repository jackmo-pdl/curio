import SwiftUI
import WidgetKit

@main
struct CurioMacWidgetBundle: WidgetBundle {
    var body: some Widget {
        CurioCollectionSummaryWidget()
        CurioChartPulseWidget()
        CurioGallerySlideshowWidget()
        CurioVaultStatsWidget()
        CurioPinnedItemsWidget()
        if #available(macOS 26.0, *) {
            CurioQuickAddControl()
            CurioOpenPinnedControl()
            CurioLockVaultsControl()
        }
    }
}
