import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    excludeLocalFinanceDataFromBackup()
    GeneratedPluginRegistrant.register(with: self)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func excludeLocalFinanceDataFromBackup() {
    let fileManager = FileManager.default
    for directory in [FileManager.SearchPathDirectory.libraryDirectory,
                      FileManager.SearchPathDirectory.documentDirectory] {
      guard let url = fileManager.urls(for: directory, in: .userDomainMask).first else {
        continue
      }
      var directoryUrl = url
      var resourceValues = URLResourceValues()
      resourceValues.isExcludedFromBackup = true
      try? directoryUrl.setResourceValues(resourceValues)
    }
  }
}
