import copy
import json
from pathlib import Path
import unittest
from unittest.mock import patch
import tempfile
import base64
import io
import plistlib
import prepare
from prepare import https_origin, validate


class NativeConfigurationTests(unittest.TestCase):
    def setUp(self):
        self.mapping = json.loads((Path(__file__).resolve().parents[2] / "config/environments.json").read_text())
        self.firebase = {"BUNDLE_ID": "com.aplime.app.stagging", "PROJECT_ID": "aplime-stagging",
                         "API_KEY": "unit-test", "GOOGLE_APP_ID": "unit-test", "GCM_SENDER_ID": "unit-test",
                         "CLIENT_ID": "unit-test", "REVERSED_CLIENT_ID": "unit-test"}
        self.config = {"environment": "stagging", "firebase": {"projectId": "aplime-stagging"}}

    def test_exact_stagging_identity(self):
        target, bundle = validate("stagging", self.mapping, self.firebase, self.config)
        self.assertEqual(bundle, "com.aplime.app.stagging")
        self.assertEqual(target["environment"], "stagging")

    def test_existing_environment_identities_are_preserved(self):
        for branch, expected in [("development", "com.aplime.app.dev"), ("main", "com.servicetones.app")]:
            firebase = {**self.firebase, "BUNDLE_ID": expected, "PROJECT_ID": "test-project"}
            public = {"environment": self.mapping[branch]["environment"], "firebase": {"projectId": "test-project"}}
            self.assertEqual(validate(branch, self.mapping, firebase, public)[1], expected)

    def test_wrong_environment_or_project_is_rejected(self):
        for field, value in [("BUNDLE_ID", "com.servicetones.app.staging"), ("PROJECT_ID", "development")]:
            with self.subTest(field=field), self.assertRaises(ValueError):
                validate("stagging", self.mapping, {**self.firebase, field: value}, self.config)
        with self.assertRaises(ValueError):
            validate("development", self.mapping, self.firebase, self.config)
        with self.assertRaises(ValueError):
            validate("staging", self.mapping, self.firebase, self.config)

    def test_missing_google_configuration_rejected(self):
        firebase = copy.copy(self.firebase)
        del firebase["REVERSED_CLIENT_ID"]
        with self.assertRaisesRegex(ValueError, "REVERSED_CLIENT_ID"):
            validate("stagging", self.mapping, firebase, self.config)

    def test_url_boundaries(self):
        self.assertEqual(https_origin("https://example.com/"), "https://example.com")
        for url in ["http://example.com", "https://user:pass@example.com", "https://example.com/api", "https://example.com?key=secret", "https://example.com/#fragment", "file:///tmp"]:
            with self.subTest(url=url), self.assertRaises(ValueError):
                https_origin(url)

    def test_generated_files_contain_only_public_configuration(self):
        response = io.BytesIO(json.dumps(self.config).encode())
        response.url = "https://api.example.invalid/api/config"
        environment = {
            "GITHUB_REF_NAME": "stagging", "API_URL": "https://api.example.invalid",
            "SITE_URL": "https://web.example.invalid", "BUILD_NUMBER": "12345",
            "APPLE_TEAM_ID": "ABCDEFGHIJ", "DATABASE_URL": "must-not-be-embedded",
            "GOOGLE_SERVICE_INFO_PLIST_BASE64": base64.b64encode(plistlib.dumps(self.firebase)).decode(),
        }
        with tempfile.TemporaryDirectory() as directory:
            dest = Path(directory)
            with patch.dict("os.environ", environment, clear=True), patch.object(prepare, "DEST", dest), patch("urllib.request.urlopen", return_value=response):
                prepare.main()
            config = plistlib.loads((dest / "AppConfig.plist").read_bytes())
            self.assertEqual(set(config), {"apiURL", "siteURL", "environment"})
            self.assertEqual(config["environment"], "stagging")
            info = plistlib.loads((dest / "Info.plist").read_bytes())
            self.assertEqual(info["CFBundleVersion"], "12345")
            self.assertEqual(info["CFBundleShortVersionString"], "1.0")
            self.assertIn("MARKETING_VERSION = 1.0\n", (dest / "App.xcconfig").read_text())
            self.assertIsInstance(config["apiURL"], str)
            self.assertIsInstance(config["siteURL"], str)
            self.assertEqual(set(info["UISupportedInterfaceOrientations~ipad"]), {
                "UIInterfaceOrientationPortrait", "UIInterfaceOrientationPortraitUpsideDown",
                "UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight",
            })
            self.assertEqual(set(info["UISupportedInterfaceOrientations"]), {
                "UIInterfaceOrientationPortrait", "UIInterfaceOrientationLandscapeLeft",
                "UIInterfaceOrientationLandscapeRight",
            })
            self.assertFalse(info.get("UIRequiresFullScreen", False))
            self.assertEqual(info["CFBundleURLTypes"][0]["CFBundleURLSchemes"], ["unit-test"])
            self.assertIn("com.aplime.app.stagging", (dest / "App.xcconfig").read_text())
            self.assertFalse(info["FirebaseMessagingAutoInitEnabled"])
            self.assertTrue(info["NSCameraUsageDescription"])
            self.assertTrue(info["NSMicrophoneUsageDescription"])
            self.assertEqual(info["UIBackgroundModes"], ["audio"])
            self.assertTrue((dest / "Assets.xcassets/AppIcon.appiconset/Contents.json").exists())


if __name__ == "__main__":
    unittest.main()
