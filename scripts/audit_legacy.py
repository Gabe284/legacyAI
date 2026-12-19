#!/usr/bin/env python3
"""Static checks for the legacyAI iPhone 4S / iOS 9 build baseline."""

from __future__ import annotations

import plistlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROJECT = ROOT / "ChatGPT.xcodeproj" / "project.pbxproj"
APP_PLIST = ROOT / "ChatGPT" / "SupportingFiles" / "ChatGPT-Info.plist"
TESTS = ROOT / "ChatGPTTests" / "ChatGPTTests.m"

errors: list[str] = []
warnings: list[str] = []


def fail(message: str) -> None:
    errors.append(message)
    print(f"ERROR: {message}")


def warn(message: str) -> None:
    warnings.append(message)
    print(f"WARNING: {message}")


def require(condition: bool, message: str) -> None:
    if not condition:
        fail(message)


def main() -> int:
    require(PROJECT.is_file(), "Xcode project file is missing.")
    require(APP_PLIST.is_file(), "App Info.plist is missing.")

    # Parse every checked-in plist instead of merely checking that the XML exists.
    plist_paths = sorted(
        path for base in (ROOT / "ChatGPT", ROOT / "ChatGPTTests")
        if base.exists() for path in base.rglob("*.plist")
    )
    for path in plist_paths:
        try:
            with path.open("rb") as handle:
                plistlib.load(handle)
        except Exception as exc:  # plistlib exposes several parser exceptions
            fail(f"Invalid property list {path.relative_to(ROOT)}: {exc}")

    if APP_PLIST.is_file():
        try:
            with APP_PLIST.open("rb") as handle:
                app_info = plistlib.load(handle)
            capabilities = app_info.get("UIRequiredDeviceCapabilities", [])
            if isinstance(capabilities, str):
                capabilities = [capabilities]
            require("armv7" in capabilities, "App Info.plist must require armv7.")
        except Exception as exc:
            fail(f"Unable to inspect app Info.plist: {exc}")

    if PROJECT.is_file():
        project_text = PROJECT.read_text(encoding="utf-8", errors="replace")
        require("SDKROOT = iphoneos;" in project_text,
                "SDKROOT should use the generic iphoneos SDK.")
        require("TARGETED_DEVICE_FAMILY = 1;" in project_text,
                "The app should remain iPhone-only (TARGETED_DEVICE_FAMILY = 1).")
        require(bool(re.search(r'VALID_ARCHS\s*=\s*"[^"]*armv7[^"]*";', project_text)),
                "The project must retain an ARMv7 architecture setting.")
        require(bool(re.search(r"IPHONEOS_DEPLOYMENT_TARGET\s*=\s*[0-9.]+;", project_text)),
                "No iOS deployment target was found.")
        require("/Users/" not in project_text,
                "The Xcode project contains a machine-specific /Users/... path.")
        require('GCC_PREFIX_HEADER = "ChatGPT/SupportingFiles/ChatGPT-Prefix.pch";' in project_text,
                "Xcode targets should use the checked-in app prefix header.")
        require('GCC_PREFIX_HEADER = "ChatGPT/ChatGPT-Prefix.pch";' not in project_text,
                "The test target references a missing legacy prefix header path.")

        inactive_unsafe_references = (
            "NSURLConnection+FoundationCompletions.m in Sources",
            "libcurl.a in Frameworks",
            "libssl.a in Frameworks",
            "libcrypto.a in Frameworks",
        )
        for reference in inactive_unsafe_references:
            require(reference not in project_text,
                    f"The app target unexpectedly references removed legacy transport item: {reference}")

    if TESTS.is_file():
        test_text = TESTS.read_text(encoding="utf-8", errors="replace")
        require('XCTFail(@"No implementation' not in test_text,
                "ChatGPTTests must not retain the template unconditional failure.")
        require("testTextConverterCreatesAssistantMessage" in test_text,
                "ChatGPTTests should include a valid text-conversion test.")
        require("testImageConverterRejectsInvalidBase64" in test_text,
                "ChatGPTTests should include invalid image Base64 coverage.")

    chat_controller = ROOT / "ChatGPT" / "Classes" / "View Controllers" / "Chat View" / "CGChatViewController.m"
    communicator = ROOT / "ChatGPT" / "Classes" / "API" / "CGAPICommunicator.m"
    if chat_controller.is_file() and communicator.is_file():
        controller_text = chat_controller.read_text(encoding="utf-8", errors="replace")
        communicator_text = communicator.read_text(encoding="utf-8", errors="replace")
        if "UIImagePNGRepresentation" in controller_text and "data:image/jpeg;base64," in communicator_text:
            warn("Image attachments are PNG-encoded but serialized with a JPEG MIME prefix.")
        if "imageHash = encodedImage" in controller_text and "createChatCompletionwithContent:self.messages" in controller_text:
            warn("Review image upload ordering: ensure encoding completes before the API request serializes messages.")

    if communicator.is_file():
        api_text = communicator.read_text(encoding="utf-8", errors="replace")
        require("request.timeoutInterval = 60.0;" in api_text,
                "Chat completion requests must set an explicit timeout.")
        require("request.timeoutInterval = 120.0;" in api_text,
                "Image generation requests must set an explicit timeout.")
        require("CGParseAPIResponse" in api_text and "CGHTTPStatusCode" in api_text,
                "API requests must validate JSON responses and HTTP status codes.")
        require("choices.count > 0" in api_text and "images.count > 0" in api_text,
                "API response arrays must be checked before indexing.")
        if "sendSynchronousRequest" in api_text:
            warn("API calls still use synchronous NSURLConnection on background queues; cancellation/progress handling remains future work.")

    api_helper = ROOT / "ChatGPT" / "Classes" / "API" / "CGAPIHelper.m"
    if api_helper.is_file():
        helper_source = api_helper.read_text(encoding="utf-8", errors="replace")
        require("contentValue isKindOfClass:[NSString class]" in helper_source,
                "Text response conversion should validate assistant content before measuring it.")
        require("decodedImage == nil" in helper_source,
                "Image response conversion should reject invalid Base64/image payloads.")

    helper_header = ROOT / "ChatGPT" / "Classes" / "API" / "CGAPIHelper.h"
    if helper_header.is_file():
        helper_text = helper_header.read_text(encoding="utf-8", errors="replace")
        if "updateChecks YES" in helper_text and 'UDCheckServer @"http://' in helper_text:
            warn("The optional update checker still points to a plain-HTTP endpoint; disable or replace it before release.")

    # This legacy cURL implementation may remain as unlinked historical source.
    # Report it for cleanup, but only the active project references above are fatal.
    for source in (ROOT / "ChatGPT").rglob("*.m"):
        source_text = source.read_text(encoding="utf-8", errors="replace")
        if "CURLOPT_SSL_VERIFYPEER" in source_text and "CURLOPT_SSL_VERIFYPEER, 0" in source_text:
            warn(f"Unverified legacy cURL code remains in tree (confirm it stays out of the target): {source.relative_to(ROOT)}")

    if errors:
        print(f"\nAudit failed: {len(errors)} error(s), {len(warnings)} warning(s).")
        return 1

    print(f"\nAudit passed: {len(plist_paths)} plist file(s) parsed; {len(warnings)} warning(s).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
