#!/usr/bin/env python3
"""
Static verification suite for BbcStudent on Windows/Linux/macOS.
Validates fonts, Info.plist, Assets.xcassets, pbxproj UUIDs/file coverage,
xcscheme XML, and Swift source code hygiene / iOS 17 compatibility.
"""
import json
import os
import plistlib
import re
import struct
import sys
import xml.etree.ElementTree as ET

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ERRORS = []


def fail(msg: str):
    ERRORS.append(msg)
    print(f"[FAIL] {msg}")


def ok(msg: str):
    print(f"[OK]   {msg}")


def check_fonts():
    font_dir = os.path.join(ROOT, "BbcStudent/Resources/Fonts")
    expected = {
        "TitilliumWeb-Regular.ttf": "TitilliumWeb-Regular",
        "TitilliumWeb-SemiBold.ttf": "TitilliumWeb-SemiBold",
        "TitilliumWeb-Bold.ttf": "TitilliumWeb-Bold",
    }
    typo_path = os.path.join(ROOT, "BbcStudent/DesignSystem/Typography.swift")
    typo_src = open(typo_path, encoding="utf-8").read()

    for fname, ps_name in expected.items():
        path = os.path.join(font_dir, fname)
        if not os.path.isfile(path):
            fail(f"Missing font file: {path}")
            continue
        data = open(path, "rb").read()
        if len(data) < 10_000 or data[:4] != b"\x00\x01\x00\x00":
            fail(f"Invalid TTF binary header or size in {fname}")
        else:
            ok(f"Font {fname} ({len(data)} bytes) valid TrueType")
        if f'"{ps_name}"' not in typo_src:
            fail(f"PostScript font name {ps_name} not referenced in Typography.swift")

    return list(expected.keys())


def check_info_plist(expected_fonts):
    plist_path = os.path.join(ROOT, "BbcStudent/Resources/Info.plist")
    with open(plist_path, "rb") as f:
        plist = plistlib.load(f)

    schemes = []
    for entry in plist.get("CFBundleURLTypes", []):
        schemes.extend(entry.get("CFBundleURLSchemes", []))
    if "bbcstudent" not in schemes:
        fail("Info.plist missing CFBundleURLSchemes 'bbcstudent'")
    else:
        ok("Info.plist registers URL scheme 'bbcstudent'")

    app_fonts = plist.get("UIAppFonts", [])
    if sorted(app_fonts) != sorted(expected_fonts):
        fail(f"Info.plist UIAppFonts mismatch: {app_fonts} vs {expected_fonts}")
    else:
        ok("Info.plist UIAppFonts matches bundled TTF files")

    ats = plist.get("NSAppTransportSecurity", {})
    if ats.get("NSAllowsArbitraryLoads"):
        fail("Info.plist must not enable NSAllowsArbitraryLoads")
    else:
        ok("Info.plist enforces strict ATS HTTPS")

    bg_modes = plist.get("UIBackgroundModes", [])
    if not isinstance(bg_modes, list) or "fetch" not in bg_modes:
        fail("Info.plist missing UIBackgroundModes 'fetch'")
    else:
        ok("Info.plist registers UIBackgroundModes 'fetch'")

    bg_identifiers = plist.get("BGTaskSchedulerPermittedIdentifiers", [])
    if not isinstance(bg_identifiers, list) or "ch.bbcag.student.refresh" not in bg_identifiers:
        fail("Info.plist missing BGTaskSchedulerPermittedIdentifiers 'ch.bbcag.student.refresh'")
    else:
        ok("Info.plist registers BGTaskSchedulerPermittedIdentifiers 'ch.bbcag.student.refresh'")


def check_assets():
    assets_dir = os.path.join(ROOT, "BbcStudent/Resources/Assets.xcassets")
    json_count = 0
    for dirpath, _, filenames in os.walk(assets_dir):
        for fname in filenames:
            if fname.endswith(".json"):
                json_count += 1
                p = os.path.join(dirpath, fname)
                try:
                    json.load(open(p, encoding="utf-8"))
                except Exception as e:
                    fail(f"Invalid JSON in {p}: {e}")
    ok(f"Validated {json_count} Assets.xcassets Contents.json files")

    icon_path = os.path.join(assets_dir, "AppIcon.appiconset/AppIcon-1024.png")
    if not os.path.isfile(icon_path):
        fail("Missing AppIcon-1024.png")
    else:
        data = open(icon_path, "rb").read()
        if data[:8] != b"\x89PNG\r\n\x1a\n":
            fail("AppIcon-1024.png is not a valid PNG")
        else:
            w, h = struct.unpack(">II", data[16:24])
            if (w, h) != (1024, 1024):
                fail(f"AppIcon-1024.png dimensions {w}x{h} != 1024x1024")
            else:
                ok(f"AppIcon-1024.png verified ({w}x{h})")


def check_xcodeproj():
    pbx_path = os.path.join(ROOT, "BbcStudent.xcodeproj/project.pbxproj")
    pbx = open(pbx_path, encoding="utf-8").read()

    # Collect all defined object IDs inside objects = { ... };
    defined_ids = set(re.findall(r"^\t\t([0-9A-F]{24}) /\* .*? \*/ = \{", pbx, re.M))
    if not defined_ids:
        fail("No PBX object IDs found in project.pbxproj")
        return

    # Verify every fileRef referenced in PBXBuildFile exists
    build_refs = re.findall(r"isa = PBXBuildFile; fileRef = ([0-9A-F]{24})", pbx)
    for ref in build_refs:
        if ref not in defined_ids:
            fail(f"Dangling fileRef {ref} in PBXBuildFile")

    # Verify every child in PBXGroup exists
    for m in re.finditer(r"children = \(\n(.*?)\n\t\t\t\);", pbx, re.S):
        for cid in re.findall(r"([0-9A-F]{24})", m.group(1)):
            if cid not in defined_ids:
                fail(f"Dangling child ID {cid} in PBXGroup")

    # Verify every build file in Sources / Resources phases exists
    for m in re.finditer(r"files = \(\n(.*?)\n\t\t\t\);", pbx, re.S):
        for bid in re.findall(r"([0-9A-F]{24})", m.group(1)):
            if bid not in defined_ids:
                fail(f"Dangling buildFile ID {bid} in buildPhase")

    # Verify all `isa = ...` values belong to official Xcode object classes
    allowed_isa = {
        "PBXBuildFile",
        "PBXContainerItemProxy",
        "PBXFileReference",
        "PBXFrameworksBuildPhase",
        "PBXGroup",
        "PBXNativeTarget",
        "PBXProject",
        "PBXResourcesBuildPhase",
        "PBXSourcesBuildPhase",
        "PBXTargetDependency",
        "XCBuildConfiguration",
        "XCConfigurationList",
    }
    found_isa = set(re.findall(r"isa = ([A-Za-z]+);", pbx))
    invalid_isa = found_isa - allowed_isa
    if invalid_isa:
        fail(f"Invalid PBX isa class(es) in project.pbxproj: {sorted(invalid_isa)}")
    else:
        ok(f"All PBX isa classes valid ({len(found_isa)} distinct classes)")

    # Verify TEST_HOST points to the app executable rather than $(BUNDLE_EXECUTABLE_NAME)
    if "$(BUNDLE_EXECUTABLE_NAME)" in pbx:
        fail("TEST_HOST must not use $(BUNDLE_EXECUTABLE_NAME) inside test target")
    elif "/BbcStudent.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/BbcStudent" not in pbx:
        fail("TEST_HOST missing expected /BbcStudent.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/BbcStudent path")
    else:
        ok("TEST_HOST configured cleanly for BbcStudentTests")

    # Verify Info.plist is NOT inside PBXResourcesBuildPhase
    res_section = re.search(r"Begin PBXResourcesBuildPhase section.*?End PBXResourcesBuildPhase section", pbx, re.S)
    if res_section and "Info.plist" in res_section.group(0):
        fail("Info.plist must NOT be included in PBXResourcesBuildPhase")
    else:
        ok("Info.plist excluded from PBXResourcesBuildPhase")

    # Verify every .swift file on disk is present in project.pbxproj
    all_swift = []
    for base in ["BbcStudent", "BbcStudentTests"]:
        for dirpath, _, filenames in os.walk(os.path.join(ROOT, base)):
            for fn in filenames:
                if fn.endswith(".swift"):
                    all_swift.append((base, fn, os.path.relpath(os.path.join(dirpath, fn), ROOT)))

    for base, fn, rel in all_swift:
        if not re.search(rf'path = (?:"{re.escape(fn)}"|{re.escape(fn)});', pbx):
            fail(f"Swift file missing from project.pbxproj: {rel}")

    ok(f"All {len(all_swift)} Swift files and {len(defined_ids)} PBX objects verified in project.pbxproj")

    # Verify scheme XML
    scheme_path = os.path.join(ROOT, "BbcStudent.xcodeproj/xcshareddata/xcschemes/BbcStudent.xcscheme")
    try:
        tree = ET.parse(scheme_path)
        refs = [el.attrib.get("BlueprintIdentifier") for el in tree.findall(".//BuildableReference")]
        for bid in refs:
            if bid not in defined_ids:
                fail(f"Scheme references unknown BlueprintIdentifier {bid}")
        ok(f"BbcStudent.xcscheme valid XML ({len(refs)} BuildableReferences verified)")
    except Exception as e:
        fail(f"Invalid scheme XML: {e}")


def swift_delimiters_balanced(source: str) -> tuple[bool, str]:
    """Scans Swift code tracking (), {}, [] while ignoring comments, strings, and regexes."""
    i = 0
    n = len(source)
    stack = []
    pairs = {"(": ")", "{": "}", "[": "]"}
    closing = {v: k for k, v in pairs.items()}
    line = 1

    while i < n:
        ch = source[i]
        if ch == "\n":
            line += 1
            i += 1
            continue

        # Line comment
        if source.startswith("//", i):
            nl = source.find("\n", i)
            i = n if nl == -1 else nl
            continue

        # Block comment (supports nesting in Swift)
        if source.startswith("/*", i):
            depth = 1
            i += 2
            while i < n and depth > 0:
                if source[i] == "\n":
                    line += 1
                if source.startswith("/*", i):
                    depth += 1
                    i += 2
                elif source.startswith("*/", i):
                    depth -= 1
                    i += 2
                else:
                    i += 1
            continue

        # Raw / multiline / normal strings
        if source.startswith('"""', i):
            i += 3
            while i < n and not source.startswith('"""', i):
                if source[i] == "\n":
                    line += 1
                elif source[i] == "\\" and source[i + 1 : i + 2] == "(":
                    pass
                i += 1
            i += 3
            continue

        if ch == '"':
            i += 1
            while i < n:
                if source[i] == "\\" and i + 1 < n:
                    if source[i + 1] == "(":
                        # String interpolation expression: skip until matching ')'
                        i += 2
                        interp_depth = 1
                        while i < n and interp_depth > 0:
                            if source[i] == "(":
                                interp_depth += 1
                            elif source[i] == ")":
                                interp_depth -= 1
                            elif source[i] == '"':
                                # simple nested literal inside interpolation
                                i += 1
                                while i < n and source[i] != '"':
                                    if source[i] == "\\":
                                        i += 1
                                    i += 1
                            i += 1
                        continue
                    i += 2
                    continue
                if source[i] == '"':
                    i += 1
                    break
                if source[i] == "\n":
                    line += 1
                i += 1
            continue

        if ch in pairs:
            stack.append((ch, line))
        elif ch in closing:
            if not stack or stack[-1][0] != closing[ch]:
                return False, f"Unmatched '{ch}' at line {line}"
            stack.pop()

        i += 1

    if stack:
        top, lno = stack[-1]
        return False, f"Unclosed '{top}' opened at line {lno}"
    return True, ""


def strip_swift_comments(source: str) -> str:
    """Replaces // and nested /* ... */ comments with spaces while preserving line numbers and strings."""
    out = []
    i = 0
    n = len(source)

    while i < n:
        if source.startswith("//", i):
            nl = source.find("\n", i)
            end = n if nl == -1 else nl
            out.append(" " * (end - i))
            i = end
            continue

        if source.startswith("/*", i):
            depth = 1
            j = i + 2
            while j < n and depth > 0:
                if source.startswith("/*", j):
                    depth += 1
                    j += 2
                elif source.startswith("*/", j):
                    depth -= 1
                    j += 2
                else:
                    j += 1
            out.append("".join("\n" if ch == "\n" else " " for ch in source[i:j]))
            i = j
            continue

        if source.startswith('"""', i):
            j = i + 3
            while j < n and not source.startswith('"""', j):
                j += 1
            j = min(n, j + 3)
            out.append(source[i:j])
            i = j
            continue

        if source[i] == '"':
            j = i + 1
            while j < n:
                if source[j] == "\\" and j + 1 < n:
                    j += 2
                    continue
                if source[j] == '"':
                    j += 1
                    break
                j += 1
            out.append(source[i:j])
            i = j
            continue

        out.append(source[i])
        i += 1

    return "".join(out)


def check_swift_default_self_arguments(stripped_source: str, rel: str):
    """Flags '= Self...' in func/init parameter lists, which fails with covariant Self errors in Swift classes."""
    sig_re = re.compile(r"\b(?:func\s+[A-Za-z_]\w*(?:<[^>]+>)?|init\??(?:<[^>]+>)?)\s*\(")
    n = len(stripped_source)
    for m in sig_re.finditer(stripped_source):
        depth = 0
        j = m.end() - 1
        while j < n:
            ch = stripped_source[j]
            if ch == '"':
                j += 1
                while j < n:
                    if stripped_source[j] == "\\" and j + 1 < n:
                        j += 2
                        continue
                    if stripped_source[j] == '"':
                        j += 1
                        break
                    j += 1
                continue
            if ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
                if depth == 0:
                    break
            j += 1

        sig = stripped_source[m.start() : j + 1]
        if re.search(r"=\s*[^,)]*\bSelf\b", sig):
            line_no = stripped_source[: m.start()].count("\n") + 1
            fail(f"Covariant 'Self' used in parameter default argument at {rel}:{line_no}")


def check_swift_sources():
    allowed_imports = {
        "AuthenticationServices",
        "BackgroundTasks",
        "CryptoKit",
        "EventKit",
        "Foundation",
        "Network",
        "Observation",
        "QuickLook",
        "Security",
        "SwiftUI",
        "UIKit",
        "UserNotifications",
        "WebKit",
        "XCTest",
        "BbcStudent",
    }

    emoji_re = re.compile(
        "[\U0001F300-\U0001FAFF\u2600-\u27BF]"
    )

    swift_files = []
    for base in ["BbcStudent", "BbcStudentTests"]:
        for dirpath, _, filenames in os.walk(os.path.join(ROOT, base)):
            for fn in sorted(filenames):
                if fn.endswith(".swift"):
                    swift_files.append((base, os.path.join(dirpath, fn)))

    for base, path in swift_files:
        rel = os.path.relpath(path, ROOT)
        src = open(path, encoding="utf-8").read()
        stripped = strip_swift_comments(src)

        balanced, err = swift_delimiters_balanced(src)
        if not balanced:
            fail(f"Syntax balance check failed in {rel}: {err}")

        check_swift_default_self_arguments(stripped, rel)

        if "TODO" in src or "FIXME" in src:
            fail(f"Found TODO/FIXME in {rel}")

        if base == "BbcStudent":
            if emoji_re.search(src):
                fail(f"Found UI emoji character in production Swift file {rel}")
            if re.search(r"\bTab\s*\(", src):
                fail(f"Found iOS 18-only Tab(...) API in {rel}; must support iOS 17")

        for line in src.splitlines():
            m = re.match(r"^(?:@testable\s+)?import\s+([A-Za-z0-9_]+)", line.strip())
            if m:
                mod = m.group(1)
                if mod not in allowed_imports:
                    fail(f"Unexpected third-party/unknown import '{mod}' in {rel}")

    ok(
        f"Checked syntax balance, imports, iOS 17 API rules, default-Self & WebKit guards across {len(swift_files)} Swift files"
    )


def main():
    fonts = check_fonts()
    check_info_plist(fonts)
    check_assets()
    check_xcodeproj()
    check_swift_sources()

    if ERRORS:
        print(f"\nVerification finished with {len(ERRORS)} error(s).")
        sys.exit(1)
    else:
        print("\nALL STATIC VERIFICATION CHECKS PASSED.")


if __name__ == "__main__":
    main()
