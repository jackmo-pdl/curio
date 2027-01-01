import SwiftUI
import WidgetKit

@main
struct CurioMacWidgetBundle: WidgetBundle {
    var body: some Widget {
        CurioWorkspaceHomeWidget()
        CurioRediscoverSpotlightWidget()
        CurioCollectionSummaryWidget()
        CurioChartPulseWidget()
        CurioGallerySlideshowWidget()
        CurioVaultStatsWidget()
        CurioPinnedItemsWidget()
        if #available(macOS 26.0, *) {
            CurioQuickAddControl()
            CurioScanBarcodeControl()
            CurioSearchCollectionsControl()
            CurioOpenHomeControl()
            CurioOpenPinnedControl()
            CurioLockVaultsControl()
        }
    }
}
