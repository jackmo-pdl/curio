import SwiftUI
import WidgetKit

@main
struct CurioiOSWidgetBundle: WidgetBundle {
    var body: some Widget {
        CurioCollectionSummaryWidget()
        CurioChartPulseWidget()
        CurioGallerySlideshowWidget()
        CurioVaultStatsWidget()
        CurioPinnedItemsWidget()
        CurioQuickAddControl()
        CurioScanBarcodeControl()
        CurioOpenPinnedControl()
        CurioLockVaultsControl()
    }
}
