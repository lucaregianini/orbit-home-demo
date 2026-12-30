import SwiftUI
import WidgetKit

@main
struct OrbitHomeWidgetBundle: WidgetBundle {
    var body: some Widget {
        OrbitLockSummaryWidget()
        OrbitLaunchWidget()
        OrbitAlexConditionsWidget()
        OrbitHomeSummaryWidget()
        S40ProLiveActivityWidget()
        BambuPrinterLiveActivityWidget()

        if #available(iOS 18.0, *) {
            AlexLampsControl()
            AlexACControl()
            SleepCoolControl()
            AlexAllOffControl()
            StartWholeHomeCleaningControl()
        }
    }
}
