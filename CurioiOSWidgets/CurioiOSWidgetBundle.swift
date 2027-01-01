import SwiftUI
import WidgetKit

@main
struct CurioiOSWidgetBundle: WidgetBundle {
    var body: some Widget {
        CurioWorkspaceHomeWidget()
        CurioRediscoverSpotlightWidget()
        CurioCollectionSummaryWidget()
        CurioChartPulseWidget()
        CurioGallerySlideshowWidget()
        CurioVaultStatsWidget()
        CurioPinnedItemsWidget()
        CurioQuickAddControl()
        CurioScanBarcodeControl()
        CurioSearchCollectionsControl()
        CurioOpenHomeControl()
        CurioOpenPinnedControl()
        CurioLockVaultsControl()
    }
}
