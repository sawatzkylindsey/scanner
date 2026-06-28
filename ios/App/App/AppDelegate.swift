import UIKit
import Capacitor
import CoreNFC

@UIApplicationMain
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // Override point for customization after application launch.
        return true
    }

    func applicationWillResignActive(_ application: UIApplication) {
        // Sent when the application is about to move from active to inactive state. This can occur for certain types of temporary interruptions (such as an incoming phone call or SMS message) or when the user quits the application and it begins the transition to the background state.
        // Use this method to pause ongoing tasks, disable timers, and invalidate graphics rendering callbacks. Games should use this method to pause the game.
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        // Use this method to release shared resources, save user data, invalidate timers, and store enough application state information to restore your application to its current state in case it is terminated later.
        // If your application supports background execution, this method is called instead of applicationWillTerminate: when the user quits.
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
        // Called as part of the transition from the background to the active state; here you can undo many of the changes made on entering the background.
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        // Restart any tasks that were paused (or not yet started) while the application was inactive. If the application was previously in the background, optionally refresh the user interface.
    }

    func applicationWillTerminate(_ application: UIApplication) {
        // Called when the application is about to terminate. Save data if appropriate. See also applicationDidEnterBackground:.
    }

    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        // Called when the app was launched with a url. Feel free to add additional processing here,
        // but if you want the App API to support tracking app url opens, make sure to keep this call
        return ApplicationDelegateProxy.shared.application(app, open: url, options: options)
    }

    func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
        // Called when the app was launched with an activity, including Universal Links.
        // Feel free to add additional processing here, but if you want the App API to support
        // tracking app url opens, make sure to keep this call
        return ApplicationDelegateProxy.shared.application(application, continue: userActivity, restorationHandler: restorationHandler)
    }

}

// MARK: - UidNfc plugin
//
// Reads the hardware UID of any ISO14443 (MIFARE/NTAG), ISO15693, or FeliCa
// tag using NFCTagReaderSession. Unlike NDEF reader sessions, this does NOT
// require the tag to be NDEF-formatted — it just reads the serial number.
// Capacitor auto-discovers this class via the Obj-C runtime because it
// conforms to CAPBridgedPlugin, so no separate file/registration is needed.
@objc(UidNfcPlugin)
public class UidNfcPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "UidNfcPlugin"
    public let jsName = "UidNfc"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "scan", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "isAvailable", returnType: CAPPluginReturnPromise)
    ]

    private var session: NFCTagReaderSession?
    private var pendingCall: CAPPluginCall?

    @objc func isAvailable(_ call: CAPPluginCall) {
        call.resolve(["available": NFCTagReaderSession.readingAvailable])
    }

    @objc func scan(_ call: CAPPluginCall) {
        guard NFCTagReaderSession.readingAvailable else {
            call.reject("NFC is not available on this device.", "NO_NFC")
            return
        }
        pendingCall = call
        let alertMessage = call.getString("alertMessage") ?? "Hold your tag near the top of the phone"
        DispatchQueue.main.async {
            // NOTE: do NOT add .iso18092 (FeliCa) here — polling FeliCa requires
            // the com.apple.developer.nfc.readersession.felica.systemcodes key in
            // Info.plist, and without it CoreNFC rejects the whole session with a
            // security violation ("missing required entitlement"). .iso14443
            // covers MIFARE/NTAG RFID badges; .iso15693 covers vicinity tags.
            self.session = NFCTagReaderSession(pollingOption: [.iso14443, .iso15693],
                                               delegate: self,
                                               queue: nil)
            self.session?.alertMessage = alertMessage
            self.session?.begin()
        }
    }

    private func uidData(from tag: NFCTag) -> Data? {
        switch tag {
        case let .miFare(t): return t.identifier
        case let .iso7816(t): return t.identifier
        case let .iso15693(t): return t.identifier
        case let .feliCa(t): return t.currentIDm
        @unknown default: return nil
        }
    }
}

extension UidNfcPlugin: NFCTagReaderSessionDelegate {
    public func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    public func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        let call = pendingCall
        pendingCall = nil
        self.session = nil
        guard let call = call else { return }   // already resolved on a successful read
        let nsError = error as NSError
        if nsError.code == NFCReaderError.readerSessionInvalidationErrorUserCanceled.rawValue {
            call.reject("Scan canceled.", "CANCELED")
        } else {
            call.reject(error.localizedDescription, String(nsError.code))
        }
    }

    public func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard let tag = tags.first else {
            session.invalidate(errorMessage: "No tag found.")
            return
        }
        session.connect(to: tag) { [weak self] error in
            guard let self = self else { return }
            if let error = error {
                session.invalidate(errorMessage: "Connect failed: \(error.localizedDescription)")
                return
            }
            guard let uid = self.uidData(from: tag), !uid.isEmpty else {
                session.invalidate(errorMessage: "Could not read tag UID.")
                return
            }
            let hex = uid.map { String(format: "%02X", $0) }.joined()
            session.alertMessage = "Tag read."
            session.invalidate()
            // Clear pendingCall BEFORE the invalidate callback fires so it
            // isn't rejected as a cancellation.
            let call = self.pendingCall
            self.pendingCall = nil
            call?.resolve(["uid": hex])
        }
    }
}

// MARK: - Bridge view controller
//
// Capacitor only auto-registers plugins that come from npm packages (listed in
// the generated capacitor.config.json). An app-local plugin like UidNfc must be
// registered manually here. Main.storyboard points its root view controller at
// this class (customClass="MainViewController", customModule="App").
class MainViewController: CAPBridgeViewController {
    override func capacitorDidLoad() {
        bridge?.registerPluginInstance(UidNfcPlugin())
    }
}
