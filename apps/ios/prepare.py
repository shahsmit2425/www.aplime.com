"""Generate only the independent SwiftUI target's local build configuration."""
import base64
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import urllib.request
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[2]
DEST = Path(__file__).resolve().parent / "Generated"
# Continue the existing iOS 1.0 release train, independent of the npm version.
MARKETING_VERSION = "1.0"


def https_origin(value):
    parsed = urlsplit(value)
    if (parsed.scheme != "https" or not parsed.hostname or parsed.username or
            parsed.password or parsed.query or parsed.fragment or parsed.path not in ("", "/")):
        raise ValueError("SITE_URL and API_URL must be HTTPS origins without paths or credentials.")
    return value.rstrip("/")


def validate(branch, mapping, firebase, public_config):
    if branch not in mapping:
        raise ValueError("Choose development, stagging, or main.")
    target = mapping[branch]
    bundle_id = target.get("iosAppId", target["appId"])
    if public_config.get("environment") != target["environment"]:
        raise ValueError("API environment does not match the selected branch.")
    if firebase.get("BUNDLE_ID") != bundle_id:
        raise ValueError("Firebase BUNDLE_ID does not match the iOS environment mapping.")
    if not firebase.get("PROJECT_ID") or firebase["PROJECT_ID"] != public_config.get("firebase", {}).get("projectId"):
        raise ValueError("Firebase PROJECT_ID does not match the selected API.")
    for key in ("API_KEY", "GOOGLE_APP_ID", "GCM_SENDER_ID", "CLIENT_ID", "REVERSED_CLIENT_ID"):
        if not isinstance(firebase.get(key), str) or not firebase[key].strip():
            raise ValueError(f"Firebase plist is missing {key}. Enable Google sign-in and download it again.")
    return target, bundle_id


def main():
    branch = os.environ.get("GITHUB_REF_NAME", os.environ.get("IOS_BRANCH", ""))
    mapping = json.loads((ROOT / "config/environments.json").read_text())
    api = https_origin(os.environ["API_URL"])
    site = https_origin(os.environ["SITE_URL"])
    firebase_data = base64.b64decode(os.environ["GOOGLE_SERVICE_INFO_PLIST_BASE64"], validate=True)
    firebase = plistlib.loads(firebase_data)
    with urllib.request.urlopen(api + "/api/config", timeout=30) as response:
        if urlsplit(response.url).netloc != urlsplit(api).netloc:
            raise ValueError("API config redirected to another host.")
        public_config = json.load(response)
    target, bundle_id = validate(branch, mapping, firebase, public_config)
    build = os.environ.get("BUILD_NUMBER", "1")
    if not re.fullmatch(r"[1-9][0-9]{0,8}", build):
        raise ValueError("BUILD_NUMBER must be a positive integer of at most nine digits.")
    team = os.environ.get("APPLE_TEAM_ID", "")
    if team and not re.fullmatch(r"[A-Z0-9]{10}", team):
        raise ValueError("Invalid APPLE_TEAM_ID.")
    DEST.mkdir(exist_ok=True)
    (DEST / "GoogleService-Info.plist").write_bytes(firebase_data)
    with (DEST / "AppConfig.plist").open("wb") as handle:
        plistlib.dump({"apiURL": api, "siteURL": site, "environment": target["environment"]}, handle)
    info = {
        "CFBundleDisplayName": target["appName"], "CFBundleName": "Aplime",
        "CFBundleIdentifier": "$(PRODUCT_BUNDLE_IDENTIFIER)",
        "CFBundleExecutable": "$(EXECUTABLE_NAME)", "CFBundlePackageType": "APPL",
        "CFBundleShortVersionString": MARKETING_VERSION, "CFBundleVersion": build,
        "CFBundleInfoDictionaryVersion": "6.0", "LSRequiresIPhoneOS": True,
        "UILaunchScreen": {}, "UIApplicationSupportsIndirectInputEvents": True,
        "UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait", "UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight"],
        # iPad multitasking requires all four orientations; keep the iPhone
        # orientation policy separate from this device-specific override.
        "UISupportedInterfaceOrientations~ipad": ["UIInterfaceOrientationPortrait", "UIInterfaceOrientationPortraitUpsideDown", "UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight"],
        "CFBundleURLTypes": [{"CFBundleTypeRole": "Editor", "CFBundleURLSchemes": [firebase["REVERSED_CLIENT_ID"]]}],
        "UIBackgroundModes": ["audio"],
        "NSCameraUsageDescription": "Use your camera for project video estimates.",
        "NSMicrophoneUsageDescription": "Use your microphone for project audio and video calls.",
        "FirebaseAppDelegateProxyEnabled": False,
        "FirebaseMessagingAutoInitEnabled": False,
    }
    with (DEST / "Info.plist").open("wb") as handle:
        plistlib.dump(info, handle)
    (DEST / "App.xcconfig").write_text(
        f"PRODUCT_BUNDLE_IDENTIFIER = {bundle_id}\nDEVELOPMENT_TEAM = {team}\n"
        f"CURRENT_PROJECT_VERSION = {build}\nMARKETING_VERSION = {MARKETING_VERSION}\n"
        "APNS_ENVIRONMENT = development\nAPNS_ENVIRONMENT[config=Release] = production\n"
    )
    shutil.copytree(ROOT / "ios/App/App/Assets.xcassets/AppIcon.appiconset",
                    DEST / "Assets.xcassets/AppIcon.appiconset", dirs_exist_ok=True)
    print(f"Prepared native iOS: {target['environment']} / {bundle_id}")


if __name__ == "__main__":
    main()
