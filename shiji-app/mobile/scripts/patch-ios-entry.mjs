#!/usr/bin/env node
// Capacitor 9's iOS template boots through a SwiftUI `App` (App.swift + CapacitorView.swift).
// Building that with the current iOS SDK hard-links SwiftUICore.framework, which only exists
// on iOS 18+. On iOS 16 / 17 dyld aborts at launch with:
//   Library not loaded: /System/Library/Frameworks/SwiftUICore.framework/SwiftUICore
// This script replaces the SwiftUI entry point with a UIKit + UIScene entry point
// (AppDelegate as @main, SceneDelegate owning the window with CAPBridgeViewController),
// and strips SwiftUI from the two template files (kept so project.pbxproj needs no edits).
//
// It also stamps the Xcode project's MARKETING_VERSION with the mobile package.json
// version, so CFBundleShortVersionString matches the release tag.
//
// Usage: node scripts/patch-ios-entry.mjs [path/to/ios/App/App]

import { existsSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const appDir = resolve(process.argv[2] ?? resolve(here, '../ios/App/App'));

if (!existsSync(resolve(appDir, 'AppDelegate.swift'))) {
  console.error(`patch-ios-entry: ${appDir}/AppDelegate.swift not found — run "npx cap add ios" first`);
  process.exit(1);
}

const appDelegate = `import UIKit
import Capacitor

// UIKit entry point (replaces the Capacitor 9 SwiftUI App so the binary never links SwiftUICore).
@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        ApplicationDelegateProxy.shared.application(application, supportedInterfaceOrientationsFor: window)
    }
}
`;

const sceneDelegate = `import UIKit
import Capacitor

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        // Keeps Capacitor's scene notifications and queued link deliveries working.
        SceneDelegateProxy.shared.scene(scene, willConnectTo: session, options: connectionOptions)
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = CAPBridgeViewController()
        self.window = window
        window.makeKeyAndVisible()
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        SceneDelegateProxy.shared.scene(scene, openURLContexts: URLContexts)
    }

    func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
        SceneDelegateProxy.shared.scene(scene, continue: userActivity)
    }
}
`;

const stub = (what) => `// ${what} is unused.\n// The iOS entry point is AppDelegate.swift + SceneDelegate.swift (UIKit + UIScene).\n// Kept as an empty file so the Xcode project's Sources phase stays valid.\n`;

writeFileSync(resolve(appDir, 'AppDelegate.swift'), appDelegate);
writeFileSync(resolve(appDir, 'SceneDelegate.swift'), sceneDelegate);
writeFileSync(resolve(appDir, 'App.swift'), stub('The SwiftUI App struct'));
writeFileSync(resolve(appDir, 'CapacitorView.swift'), stub('The SwiftUI CapacitorView wrapper'));

// Version stamp: CFBundleShortVersionString comes from $(MARKETING_VERSION) in the
// Capacitor template's Info.plist (hardcoded 1.0 in project.pbxproj otherwise).
let stampedVersion = null;
const pbxprojPath = resolve(appDir, '../App.xcodeproj/project.pbxproj');
const packageJsonPath = resolve(here, '../package.json');
if (existsSync(pbxprojPath) && existsSync(packageJsonPath)) {
  const version = JSON.parse(readFileSync(packageJsonPath, 'utf8')).version;
  const pbxproj = readFileSync(pbxprojPath, 'utf8');
  if (version && /MARKETING_VERSION = [^;]+;/.test(pbxproj)) {
    writeFileSync(pbxprojPath, pbxproj.replace(/MARKETING_VERSION = [^;]+;/g, `MARKETING_VERSION = ${version};`));
    stampedVersion = version;
  }
}

console.log(`patch-ios-entry: UIKit entry point written to ${appDir}`);
if (stampedVersion) {
  console.log(`patch-ios-entry: MARKETING_VERSION stamped to ${stampedVersion}`);
}
