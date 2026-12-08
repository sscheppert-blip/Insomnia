import Foundation
import IOKit.pwr_mgt

/// Normale Power Assertions (wie `caffeinate`): verhindern Ruhezustand bei
/// Inaktivität. Werden beim Beenden/Absturz der App automatisch freigegeben.
final class PowerAssertions {
    private var systemID: IOPMAssertionID?
    private var displayID: IOPMAssertionID?
    private var currentReason = ""

    func update(active: Bool, keepDisplayAwake: Bool, reason: String) {
        if !active {
            release(&systemID)
            release(&displayID)
            currentReason = ""
            return
        }

        if reason != currentReason {
            // Grund geändert (andere App) -> neu anlegen, damit `pmset -g assertions` stimmt.
            release(&systemID)
            release(&displayID)
            currentReason = reason
        }

        if systemID == nil {
            systemID = create(kIOPMAssertionTypePreventUserIdleSystemSleep, reason: reason)
        }
        if keepDisplayAwake {
            if displayID == nil {
                displayID = create(kIOPMAssertionTypePreventUserIdleDisplaySleep, reason: reason)
            }
        } else {
            release(&displayID)
        }
    }

    private func create(_ type: String, reason: String) -> IOPMAssertionID? {
        var id: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(type as CFString,
                                                 IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                 reason as CFString,
                                                 &id)
        return result == kIOReturnSuccess ? id : nil
    }

    private func release(_ id: inout IOPMAssertionID?) {
        if let value = id {
            IOPMAssertionRelease(value)
            id = nil
        }
    }
}
