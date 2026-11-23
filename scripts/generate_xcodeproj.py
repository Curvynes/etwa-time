#!/usr/bin/env python3
"""
Deterministically generates BbcStudent.xcodeproj/project.pbxproj and
BbcStudent.xcodeproj/xcshareddata/xcschemes/BbcStudent.xcscheme from the
actual repository files on disk (Xcode 15/16 objectVersion 56 compatible).
"""
import hashlib
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
PROJ_DIR = os.path.join(ROOT, "BbcStudent.xcodeproj")
SCHEME_DIR = os.path.join(PROJ_DIR, "xcshareddata", "xcschemes")


def stable_id(seed: str) -> str:
    return hashlib.sha1(seed.encode("utf-8")).hexdigest()[:24].upper()


def collect_files():
    app_swift = []
    app_fonts = []
    test_swift = []

    app_root = os.path.join(ROOT, "BbcStudent")
    for dirpath, _, filenames in os.walk(app_root):
        for fname in sorted(filenames):
            rel = os.path.relpath(os.path.join(dirpath, fname), ROOT).replace("\\", "/")
            if fname.endswith(".swift"):
                app_swift.append(rel)
            elif fname.endswith(".ttf"):
                app_fonts.append(rel)

    test_root = os.path.join(ROOT, "BbcStudentTests")
    for dirpath, _, filenames in os.walk(test_root):
        for fname in sorted(filenames):
            if fname.endswith(".swift"):
                rel = os.path.relpath(os.path.join(dirpath, fname), ROOT).replace("\\", "/")
                test_swift.append(rel)

    return sorted(app_swift), sorted(app_fonts), sorted(test_swift)


def build_group_tree(paths):
    """Builds nested dict representing folders -> leaves."""
    tree = {}
    for p in paths:
        parts = p.split("/")
        cur = tree
        for part in parts[:-1]:
            cur = cur.setdefault(part, {})
        cur.setdefault("__files__", []).append((parts[-1], p))
    return tree


def main():
    os.makedirs(SCHEME_DIR, exist_ok=True)
    app_swift, app_fonts, test_swift = collect_files()

    assets_path = "BbcStudent/Resources/Assets.xcassets"
    info_plist_path = "BbcStudent/Resources/Info.plist"

    # Stable IDs
    root_project_id = stable_id("PBXProject:root")
    main_group_id = stable_id("PBXGroup:main")
    products_group_id = stable_id("PBXGroup:Products")

    app_target_id = stable_id("PBXNativeTarget:BbcStudent")
    test_target_id = stable_id("PBXNativeTarget:BbcStudentTests")
    app_product_id = stable_id("PBXFileReference:BbcStudent.app")
    test_product_id = stable_id("PBXFileReference:BbcStudentTests.xctest")

    app_sources_phase_id = stable_id("PBXSourcesBuildPhase:BbcStudent")
    app_resources_phase_id = stable_id("PBXResourcesBuildPhase:BbcStudent")
    app_frameworks_phase_id = stable_id("PBXFrameworksBuildPhase:BbcStudent")

    test_sources_phase_id = stable_id("PBXSourcesBuildPhase:BbcStudentTests")
    test_frameworks_phase_id = stable_id("PBXFrameworksBuildPhase:BbcStudentTests")
    test_resources_phase_id = stable_id("PBXResourcesBuildPhase:BbcStudentTests")

    test_dep_id = stable_id("PBXTargetDependency:BbcStudentTests->BbcStudent")
    container_proxy_id = stable_id("PBXContainerItemProxy:BbcStudent")

    proj_config_list_id = stable_id("XCConfigurationList:Project")
    app_config_list_id = stable_id("XCConfigurationList:BbcStudent")
    test_config_list_id = stable_id("XCConfigurationList:BbcStudentTests")

    proj_debug_id = stable_id("XCBuildConfiguration:Project:Debug")
    proj_release_id = stable_id("XCBuildConfiguration:Project:Release")
    app_debug_id = stable_id("XCBuildConfiguration:BbcStudent:Debug")
    app_release_id = stable_id("XCBuildConfiguration:BbcStudent:Release")
    test_debug_id = stable_id("XCBuildConfiguration:BbcStudentTests:Debug")
    test_release_id = stable_id("XCBuildConfiguration:BbcStudentTests:Release")

    # File references & build files
    file_refs = {}  # path -> (ref_id, file_type, name)
    build_files = []  # (build_id, ref_id, path, phase)

    for p in app_swift:
        ref_id = stable_id(f"PBXFileReference:{p}")
        bld_id = stable_id(f"PBXBuildFile:app:{p}")
        file_refs[p] = (ref_id, "sourcecode.swift", os.path.basename(p))
        build_files.append((bld_id, ref_id, os.path.basename(p), "app_sources"))

    for p in app_fonts:
        ref_id = stable_id(f"PBXFileReference:{p}")
        bld_id = stable_id(f"PBXBuildFile:res:{p}")
        file_refs[p] = (ref_id, "file", os.path.basename(p))
        build_files.append((bld_id, ref_id, os.path.basename(p), "app_resources"))

    assets_ref_id = stable_id(f"PBXFileReference:{assets_path}")
    assets_bld_id = stable_id(f"PBXBuildFile:res:{assets_path}")
    file_refs[assets_path] = (assets_ref_id, "folder.assetcatalog", "Assets.xcassets")
    build_files.append((assets_bld_id, assets_ref_id, "Assets.xcassets", "app_resources"))

    info_ref_id = stable_id(f"PBXFileReference:{info_plist_path}")
    file_refs[info_plist_path] = (info_ref_id, "text.plist.xml", "Info.plist")

    for p in test_swift:
        ref_id = stable_id(f"PBXFileReference:{p}")
        bld_id = stable_id(f"PBXBuildFile:test:{p}")
        file_refs[p] = (ref_id, "sourcecode.swift", os.path.basename(p))
        build_files.append((bld_id, ref_id, os.path.basename(p), "test_sources"))

    all_grouped_paths = app_swift + app_fonts + [assets_path, info_plist_path] + test_swift
    tree = build_group_tree(all_grouped_paths)

    groups_lines = []

    def emit_group(group_name, node, parent_rel_path):
        gid = main_group_id if parent_rel_path == "" else stable_id(f"PBXGroup:{parent_rel_path}")
        children_ids = []

        # Subfolders first
        for sub_name in sorted(k for k in node.keys() if k != "__files__"):
            sub_rel = sub_name if parent_rel_path == "" else f"{parent_rel_path}/{sub_name}"
            sub_gid = emit_group(sub_name, node[sub_name], sub_rel)
            children_ids.append((sub_gid, sub_name))

        # Files in this directory
        for fname, full_rel in sorted(node.get("__files__", []), key=lambda x: x[0]):
            ref_id = file_refs[full_rel][0]
            children_ids.append((ref_id, fname))

        if parent_rel_path == "":
            children_ids.append((products_group_id, "Products"))

        children_block = "\n".join(f"\t\t\t\t{cid} /* {cname} */," for cid, cname in children_ids)
        path_line = f'\n\t\t\tpath = "{group_name}";' if parent_rel_path != "" else ""
        groups_lines.append(
            f"\t\t{gid} /* {group_name} */ = {{\n"
            f"\t\t\tisa = PBXGroup;\n"
            f"\t\t\tchildren = (\n"
            f"{children_block}\n"
            f"\t\t\t);{path_line}\n"
            f"\t\t\tsourceTree = \"<group>\";\n"
            f"\t\t}};"
        )
        return gid

    emit_group("Main", tree, "")
    groups_lines.append(
        f"\t\t{products_group_id} /* Products */ = {{\n"
        f"\t\t\tisa = PBXGroup;\n"
        f"\t\t\tchildren = (\n"
        f"\t\t\t\t{app_product_id} /* BbcStudent.app */,\n"
        f"\t\t\t\t{test_product_id} /* BbcStudentTests.xctest */,\n"
        f"\t\t\t);\n"
        f"\t\t\tname = Products;\n"
        f"\t\t\tsourceTree = \"<group>\";\n"
        f"\t\t}};"
    )

    build_file_lines = []
    for bld_id, ref_id, name, phase in build_files:
        group_comment = "Sources" if phase.endswith("_sources") else "Resources"
        build_file_lines.append(
            f"\t\t{bld_id} /* {name} in {group_comment} */ = {{isa = PBXBuildFile; fileRef = {ref_id} /* {name} */; }};"
        )

    file_ref_lines = [
        f'\t\t{app_product_id} /* BbcStudent.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = BbcStudent.app; sourceTree = BUILT_PRODUCTS_DIR; }};',
        f'\t\t{test_product_id} /* BbcStudentTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = BbcStudentTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};',
    ]
    for p in sorted(file_refs.keys()):
        ref_id, ftype, name = file_refs[p]
        file_ref_lines.append(
            f'\t\t{ref_id} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; path = "{name}"; sourceTree = "<group>"; }};'
        )

    def phase_entries(phase_name):
        return "\n".join(
            f"\t\t\t\t{bld_id} /* {name} */,"
            for bld_id, _, name, phase in build_files
            if phase == phase_name
        )

    pbxproj = f"""// !$*UTF8*$!
{{
\tarchiveVersion = 1;
\tclasses = {{
\t}};
\tobjectVersion = 56;
\tobjects = {{

/* Begin PBXBuildFile section */
{chr(10).join(build_file_lines)}
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
\t\t{container_proxy_id} /* PBXContainerItemProxy */ = {{
\t\t\tisa = PBXContainerItemProxy;
\t\t\tcontainerPortal = {root_project_id} /* Project object */;
\t\t\tproxyType = 1;
\t\t\tremoteGlobalIDString = {app_target_id};
\t\t\tremoteInfo = BbcStudent;
\t\t}};
/* End PBXContainerItemProxy section */

/* Begin PBXFileReference section */
{chr(10).join(file_ref_lines)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
\t\t{app_frameworks_phase_id} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{test_frameworks_phase_id} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
{chr(10).join(groups_lines)}
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
\t\t{app_target_id} /* BbcStudent */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {app_config_list_id} /* Build configuration list for PBXNativeTarget "BbcStudent" */;
\t\t\tbuildPhases = (
\t\t\t\t{app_sources_phase_id} /* Sources */,
\t\t\t\t{app_frameworks_phase_id} /* Frameworks */,
\t\t\t\t{app_resources_phase_id} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = BbcStudent;
\t\t\tproductName = BbcStudent;
\t\t\tproductReference = {app_product_id} /* BbcStudent.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t}};
\t\t{test_target_id} /* BbcStudentTests */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {test_config_list_id} /* Build configuration list for PBXNativeTarget "BbcStudentTests" */;
\t\t\tbuildPhases = (
\t\t\t\t{test_sources_phase_id} /* Sources */,
\t\t\t\t{test_frameworks_phase_id} /* Frameworks */,
\t\t\t\t{test_resources_phase_id} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t\t{test_dep_id} /* PBXTargetDependency */,
\t\t\t);
\t\t\tname = BbcStudentTests;
\t\t\tproductName = BbcStudentTests;
\t\t\tproductReference = {test_product_id} /* BbcStudentTests.xctest */;
\t\t\tproductType = "com.apple.product-type.bundle.unit-test";
\t\t}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\t{root_project_id} /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1600;
\t\t\t\tLastUpgradeCheck = 1600;
\t\t\t\tTargetAttributes = {{
\t\t\t\t\t{app_target_id} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;
\t\t\t\t\t}};
\t\t\t\t\t{test_target_id} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;
\t\t\t\t\t\tTestTargetID = {app_target_id};
\t\t\t\t\t}};
\t\t\t\t}};
\t\t\t}};
\t\t\tbuildConfigurationList = {proj_config_list_id} /* Build configuration list for PBXProject "BbcStudent" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tBase,
\t\t\t);
\t\t\tmainGroup = {main_group_id};
\t\t\tproductRefGroup = {products_group_id} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t{app_target_id} /* BbcStudent */,
\t\t\t\t{test_target_id} /* BbcStudentTests */,
\t\t\t);
\t\t}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
\t\t{app_resources_phase_id} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{phase_entries("app_resources")}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{test_resources_phase_id} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
\t\t{app_sources_phase_id} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{phase_entries("app_sources")}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{test_sources_phase_id} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{phase_entries("test_sources")}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
\t\t{test_dep_id} /* PBXTargetDependency */ = {{
\t\t\tisa = PBXTargetDependency;
\t\t\ttarget = {app_target_id} /* BbcStudent */;
\t\t\ttargetProxy = {container_proxy_id} /* PBXContainerItemProxy */;
\t\t}};
/* End PBXTargetDependency section */

/* Begin XCBuildConfiguration section */
\t\t{proj_debug_id} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tDEBUG_INFORMATION_FORMAT = dwarf;
\t\t\t\tENABLE_TESTABILITY = YES;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tONLY_ACTIVE_ARCH = YES;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-Onone";
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{proj_release_id} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tDEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
\t\t\t\tENABLE_NS_ASSERTIONS = NO;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t\tVALIDATE_PRODUCT = YES;
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{app_debug_id} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = BbcStudent/Resources/Info.plist;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = ch.bbcag.student.dashboard;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{app_release_id} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = NO;
\t\t\t\tINFOPLIST_FILE = BbcStudent/Resources/Info.plist;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = ch.bbcag.student.dashboard;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSWIFT_EMIT_LOC_STRINGS = YES;
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{test_debug_id} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tBUNDLE_LOADER = "$(TEST_HOST)";
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = YES;
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = ch.bbcag.student.dashboard.tests;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t\tTEST_HOST = "$(BUILT_PRODUCTS_DIR)/BbcStudent.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/BbcStudent";
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{test_release_id} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tBUNDLE_LOADER = "$(TEST_HOST)";
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tGENERATE_INFOPLIST_FILE = YES;
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = ch.bbcag.student.dashboard.tests;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSWIFT_VERSION = 5.0;
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t\tTEST_HOST = "$(BUILT_PRODUCTS_DIR)/BbcStudent.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/BbcStudent";
\t\t\t}};
\t\t\tname = Release;
\t\t}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
\t\t{proj_config_list_id} /* Build configuration list for PBXProject "BbcStudent" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{proj_debug_id} /* Debug */,
\t\t\t\t{proj_release_id} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{app_config_list_id} /* Build configuration list for PBXNativeTarget "BbcStudent" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{app_debug_id} /* Debug */,
\t\t\t\t{app_release_id} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{test_config_list_id} /* Build configuration list for PBXNativeTarget "BbcStudentTests" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{test_debug_id} /* Debug */,
\t\t\t\t{test_release_id} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
/* End XCConfigurationList section */

\t}};
\trootObject = {root_project_id} /* Project object */;
}}
"""

    pbxproj_path = os.path.join(PROJ_DIR, "project.pbxproj")
    with open(pbxproj_path, "w", encoding="utf-8", newline="\n") as f:
        f.write(pbxproj)

    xcscheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{app_target_id}"
               BuildableName = "BbcStudent.app"
               BlueprintName = "BbcStudent"
               ReferencedContainer = "container:BbcStudent.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES"
      shouldAutocreateTestPlan = "YES">
      <Testables>
         <TestableReference
            skipped = "NO"
            parallelizable = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{test_target_id}"
               BuildableName = "BbcStudentTests.xctest"
               BlueprintName = "BbcStudentTests"
               ReferencedContainer = "container:BbcStudent.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{app_target_id}"
            BuildableName = "BbcStudent.app"
            BlueprintName = "BbcStudent"
            ReferencedContainer = "container:BbcStudent.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{app_target_id}"
            BuildableName = "BbcStudent.app"
            BlueprintName = "BbcStudent"
            ReferencedContainer = "container:BbcStudent.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""

    scheme_path = os.path.join(SCHEME_DIR, "BbcStudent.xcscheme")
    with open(scheme_path, "w", encoding="utf-8", newline="\n") as f:
        f.write(xcscheme)

    print(
        f"Generated {pbxproj_path} and {scheme_path}: "
        f"{len(app_swift)} app Swift files, {len(app_fonts)} fonts, {len(test_swift)} test Swift files."
    )


if __name__ == "__main__":
    main()
