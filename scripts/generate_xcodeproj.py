#!/usr/bin/env python3
"""
Generates a complete, clean, build-ready Xcode 15/16 `MotionXElite.xcodeproj/project.pbxproj`
including MotionXElite (iOS Application) and MotionXEliteTests (Unit Test Bundle) targets,
all Swift sources, Metal shaders, bridging header, Assets.xcassets, and Arabic/English Localizable.strings.
"""
import hashlib
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP_DIR = ROOT / "MotionXElite"
TEST_DIR = ROOT / "MotionXEliteTests"
XCODEPROJ = ROOT / "MotionXElite.xcodeproj"


def uid(seed: str) -> str:
    return hashlib.sha1(seed.encode("utf-8")).hexdigest()[:24].upper()


def collect_files(base: Path, exts: set[str]) -> list[str]:
    found = []
    for p in sorted(base.rglob("*")):
        if p.is_file() and p.suffix in exts:
            found.append(str(p.relative_to(ROOT)))
    return found


def main():
    swift_app = collect_files(APP_DIR, {".swift"})
    metal_app = collect_files(APP_DIR, {".metal"})
    headers_app = collect_files(APP_DIR, {".h"})
    swift_tests = collect_files(TEST_DIR, {".swift"})

    app_sources = swift_app + metal_app
    test_sources = swift_tests

    # Core UUIDs
    PROJECT_ID = uid("PROJECT_MotionXElite")
    MAIN_GROUP_ID = uid("GROUP_Main")
    APP_GROUP_ID = uid("GROUP_MotionXElite")
    TEST_GROUP_ID = uid("GROUP_MotionXEliteTests")
    PRODUCTS_GROUP_ID = uid("GROUP_Products")

    APP_TARGET_ID = uid("TARGET_MotionXElite")
    TEST_TARGET_ID = uid("TARGET_MotionXEliteTests")

    APP_PRODUCT_ID = uid("PRODUCT_MotionXElite.app")
    TEST_PRODUCT_ID = uid("PRODUCT_MotionXEliteTests.xctest")

    APP_SOURCES_PHASE = uid("PHASE_AppSources")
    APP_RESOURCES_PHASE = uid("PHASE_AppResources")
    APP_FRAMEWORKS_PHASE = uid("PHASE_AppFrameworks")

    TEST_SOURCES_PHASE = uid("PHASE_TestSources")
    TEST_FRAMEWORKS_PHASE = uid("PHASE_TestFrameworks")

    PROJ_CONFIG_LIST = uid("CONFIGLIST_Project")
    APP_CONFIG_LIST = uid("CONFIGLIST_App")
    TEST_CONFIG_LIST = uid("CONFIGLIST_Tests")

    PROJ_DEBUG = uid("CONFIG_Project_Debug")
    PROJ_RELEASE = uid("CONFIG_Project_Release")
    APP_DEBUG = uid("CONFIG_App_Debug")
    APP_RELEASE = uid("CONFIG_App_Release")
    TEST_DEBUG = uid("CONFIG_Test_Debug")
    TEST_RELEASE = uid("CONFIG_Test_Release")

    ASSETS_REF = uid("FILEREF_Assets.xcassets")
    ASSETS_BUILD = uid("BUILDFILE_Assets.xcassets")
    INFO_PLIST_REF = uid("FILEREF_Info.plist")
    ENTITLEMENTS_REF = uid("FILEREF_Entitlements")

    LOC_VARIANT_ID = uid("VARIANT_Localizable.strings")
    LOC_BUILD_ID = uid("BUILDFILE_Localizable.strings")
    EN_STRINGS_REF = uid("FILEREF_en_Localizable.strings")
    AR_STRINGS_REF = uid("FILEREF_ar_Localizable.strings")

    TEST_DEP_ID = uid("TARGETDEP_Tests_App")
    TEST_PROXY_ID = uid("CONTAINERPROXY_App")

    build_files = []
    file_refs = []
    app_source_builds = []
    test_source_builds = []
    app_group_children = [INFO_PLIST_REF, ENTITLEMENTS_REF, ASSETS_REF, LOC_VARIANT_ID]
    test_group_children = []

    def add_file(rel_path: str, file_type: str, in_build_list: list | None, group_list: list):
        fref = uid(f"FILEREF_{rel_path}")
        name = Path(rel_path).name
        file_refs.append(
            f'\t\t{fref} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {file_type}; name = "{name}"; path = "{rel_path}"; sourceTree = SOURCE_ROOT; }};'
        )
        group_list.append(fref)
        if in_build_list is not None:
            bf = uid(f"BUILDFILE_{rel_path}")
            build_files.append(f'\t\t{bf} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fref} /* {name} */; }};')
            in_build_list.append((bf, name))

    for f in swift_app:
        add_file(f, "sourcecode.swift", app_source_builds, app_group_children)
    for f in metal_app:
        add_file(f, "sourcecode.metal", app_source_builds, app_group_children)
    for f in headers_app:
        add_file(f, "sourcecode.c.h", None, app_group_children)
    for f in swift_tests:
        add_file(f, "sourcecode.swift", test_source_builds, test_group_children)

    # Static resource & product file references
    file_refs.extend([
        f'\t\t{APP_PRODUCT_ID} /* MotionXElite.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = MotionXElite.app; sourceTree = BUILT_PRODUCTS_DIR; }};',
        f'\t\t{TEST_PRODUCT_ID} /* MotionXEliteTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = MotionXEliteTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};',
        f'\t\t{ASSETS_REF} /* Assets.xcassets */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; name = Assets.xcassets; path = "MotionXElite/Resources/Assets.xcassets"; sourceTree = SOURCE_ROOT; }};',
        f'\t\t{INFO_PLIST_REF} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; name = Info.plist; path = "MotionXElite/Info.plist"; sourceTree = SOURCE_ROOT; }};',
        f'\t\t{ENTITLEMENTS_REF} /* MotionXElite.entitlements */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.entitlements; name = MotionXElite.entitlements; path = "MotionXElite/MotionXElite.entitlements"; sourceTree = SOURCE_ROOT; }};',
        f'\t\t{EN_STRINGS_REF} /* en */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.strings; name = en; path = "MotionXElite/Localization/en.lproj/Localizable.strings"; sourceTree = SOURCE_ROOT; }};',
        f'\t\t{AR_STRINGS_REF} /* ar */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.strings; name = ar; path = "MotionXElite/Localization/ar.lproj/Localizable.strings"; sourceTree = SOURCE_ROOT; }};',
    ])

    build_files.extend([
        f'\t\t{ASSETS_BUILD} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; fileRef = {ASSETS_REF} /* Assets.xcassets */; }};',
        f'\t\t{LOC_BUILD_ID} /* Localizable.strings in Resources */ = {{isa = PBXBuildFile; fileRef = {LOC_VARIANT_ID} /* Localizable.strings */; }};',
    ])

    pbx = f"""// !$*UTF8*$!
{{
\tarchiveVersion = 1;
\tclasses = {{
\t}};
\tobjectVersion = 56;
\tobjects = {{

/* Begin PBXBuildFile section */
{chr(10).join(build_files)}
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
\t\t{TEST_PROXY_ID} /* PBXContainerItemProxy */ = {{
\t\t\tisa = PBXContainerItemProxy;
\t\t\tcontainerPortal = {PROJECT_ID} /* Project object */;
\t\t\tproxyType = 1;
\t\t\tremoteGlobalIDString = {APP_TARGET_ID};
\t\t\tremoteInfo = MotionXElite;
\t\t}};
/* End PBXContainerItemProxy section */

/* Begin PBXFileReference section */
{chr(10).join(file_refs)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
\t\t{APP_FRAMEWORKS_PHASE} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{TEST_FRAMEWORKS_PHASE} /* Frameworks */ = {{
\t\t\tisa = PBXFrameworksBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
\t\t{MAIN_GROUP_ID} = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{APP_GROUP_ID} /* MotionXElite */,
\t\t\t\t{TEST_GROUP_ID} /* MotionXEliteTests */,
\t\t\t\t{PRODUCTS_GROUP_ID} /* Products */,
\t\t\t);
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{APP_GROUP_ID} /* MotionXElite */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{chr(10).join(f'\t\t\t\t{c},' for c in app_group_children)}
\t\t\t);
\t\t\tname = MotionXElite;
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{TEST_GROUP_ID} /* MotionXEliteTests */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{chr(10).join(f'\t\t\t\t{c},' for c in test_group_children)}
\t\t\t);
\t\t\tname = MotionXEliteTests;
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{PRODUCTS_GROUP_ID} /* Products */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{APP_PRODUCT_ID} /* MotionXElite.app */,
\t\t\t\t{TEST_PRODUCT_ID} /* MotionXEliteTests.xctest */,
\t\t\t);
\t\t\tname = Products;
\t\t\tsourceTree = "<group>";
\t\t}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
\t\t{APP_TARGET_ID} /* MotionXElite */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {APP_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "MotionXElite" */;
\t\t\tbuildPhases = (
\t\t\t\t{APP_SOURCES_PHASE} /* Sources */,
\t\t\t\t{APP_FRAMEWORKS_PHASE} /* Frameworks */,
\t\t\t\t{APP_RESOURCES_PHASE} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = MotionXElite;
\t\t\tproductName = MotionXElite;
\t\t\tproductReference = {APP_PRODUCT_ID} /* MotionXElite.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t}};
\t\t{TEST_TARGET_ID} /* MotionXEliteTests */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {TEST_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "MotionXEliteTests" */;
\t\t\tbuildPhases = (
\t\t\t\t{TEST_SOURCES_PHASE} /* Sources */,
\t\t\t\t{TEST_FRAMEWORKS_PHASE} /* Frameworks */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t\t{TEST_DEP_ID} /* PBXTargetDependency */,
\t\t\t);
\t\t\tname = MotionXEliteTests;
\t\t\tproductName = MotionXEliteTests;
\t\t\tproductReference = {TEST_PRODUCT_ID} /* MotionXEliteTests.xctest */;
\t\t\tproductType = "com.apple.product-type.bundle.unit-test";
\t\t}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\t{PROJECT_ID} /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1600;
\t\t\t\tLastUpgradeCheck = 1600;
\t\t\t}};
\t\t\tbuildConfigurationList = {PROJ_CONFIG_LIST} /* Build configuration list for PBXProject "MotionXElite" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tar,
\t\t\t\tBase,
\t\t\t);
\t\t\tmainGroup = {MAIN_GROUP_ID};
\t\t\tproductRefGroup = {PRODUCTS_GROUP_ID} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t{APP_TARGET_ID} /* MotionXElite */,
\t\t\t\t{TEST_TARGET_ID} /* MotionXEliteTests */,
\t\t\t);
\t\t}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
\t\t{APP_RESOURCES_PHASE} /* Resources */ = {{
\t\t\tisa = PBXResourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t\t{ASSETS_BUILD} /* Assets.xcassets in Resources */,
\t\t\t\t{LOC_BUILD_ID} /* Localizable.strings in Resources */,
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
\t\t{APP_SOURCES_PHASE} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{chr(10).join(f'\t\t\t\t{bf} /* {name} in Sources */,' for bf, name in app_source_builds)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
\t\t{TEST_SOURCES_PHASE} /* Sources */ = {{
\t\t\tisa = PBXSourcesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
{chr(10).join(f'\t\t\t\t{bf} /* {name} in Sources */,' for bf, name in test_source_builds)}
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXSourcesBuildPhase section */

/* Begin PBXTargetDependency section */
\t\t{TEST_DEP_ID} /* PBXTargetDependency */ = {{
\t\t\tisa = PBXTargetDependency;
\t\t\ttarget = {APP_TARGET_ID} /* MotionXElite */;
\t\t\ttargetProxy = {TEST_PROXY_ID} /* PBXContainerItemProxy */;
\t\t}};
/* End PBXTargetDependency section */

/* Begin PBXVariantGroup section */
\t\t{LOC_VARIANT_ID} /* Localizable.strings */ = {{
\t\t\tisa = PBXVariantGroup;
\t\t\tchildren = (
\t\t\t\t{EN_STRINGS_REF} /* en */,
\t\t\t\t{AR_STRINGS_REF} /* ar */,
\t\t\t);
\t\t\tname = Localizable.strings;
\t\t\tsourceTree = "<group>";
\t\t}};
/* End PBXVariantGroup section */

/* Begin XCBuildConfiguration section */
\t\t{PROJ_DEBUG} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tENABLE_TESTABILITY = YES;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tMTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
\t\t\t\tONLY_ACTIVE_ARCH = YES;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tSWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-Onone";
\t\t\t\tSWIFT_VERSION = 5.9;
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{PROJ_RELEASE} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tALWAYS_SEARCH_USER_PATHS = NO;
\t\t\t\tCLANG_ENABLE_MODULES = YES;
\t\t\t\tCLANG_ENABLE_OBJC_ARC = YES;
\t\t\t\tIPHONEOS_DEPLOYMENT_TARGET = 17.0;
\t\t\t\tMTL_ENABLE_DEBUG_INFO = NO;
\t\t\t\tSDKROOT = iphoneos;
\t\t\t\tSWIFT_COMPILATION_MODE = wholemodule;
\t\t\t\tSWIFT_OPTIMIZATION_LEVEL = "-O";
\t\t\t\tSWIFT_VERSION = 5.9;
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{APP_DEBUG} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tASSETCATALOG_COMPILER_ACCENT_COLOR_NAME = AccentColor;
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tCODE_SIGN_ENTITLEMENTS = MotionXElite/MotionXElite.entitlements;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tINFOPLIST_FILE = MotionXElite/Info.plist;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.motionxelite.studio;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSWIFT_OBJC_BRIDGING_HEADER = "MotionXElite/Rendering/MotionXElite-Bridging-Header.h";
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{APP_RELEASE} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tASSETCATALOG_COMPILER_ACCENT_COLOR_NAME = AccentColor;
\t\t\t\tASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
\t\t\t\tCODE_SIGN_ENTITLEMENTS = MotionXElite/MotionXElite.entitlements;
\t\t\t\tCODE_SIGN_STYLE = Automatic;
\t\t\t\tCURRENT_PROJECT_VERSION = 1;
\t\t\t\tINFOPLIST_FILE = MotionXElite/Info.plist;
\t\t\t\tLD_RUNPATH_SEARCH_PATHS = (
\t\t\t\t\t"$(inherited)",
\t\t\t\t\t"@executable_path/Frameworks",
\t\t\t\t);
\t\t\t\tMARKETING_VERSION = 1.0.0;
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.motionxelite.studio;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tSWIFT_OBJC_BRIDGING_HEADER = "MotionXElite/Rendering/MotionXElite-Bridging-Header.h";
\t\t\t\tTARGETED_DEVICE_FAMILY = 1;
\t\t\t}};
\t\t\tname = Release;
\t\t}};
\t\t{TEST_DEBUG} /* Debug */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tBUNDLE_LOADER = "$(TEST_HOST)";
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.motionxelite.studio.tests;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tTEST_HOST = "$(BUILT_PRODUCTS_DIR)/MotionXElite.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/MotionXElite";
\t\t\t}};
\t\t\tname = Debug;
\t\t}};
\t\t{TEST_RELEASE} /* Release */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
\t\t\t\tBUNDLE_LOADER = "$(TEST_HOST)";
\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = com.motionxelite.studio.tests;
\t\t\t\tPRODUCT_NAME = "$(TARGET_NAME)";
\t\t\t\tTEST_HOST = "$(BUILT_PRODUCTS_DIR)/MotionXElite.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/MotionXElite";
\t\t\t}};
\t\t\tname = Release;
\t\t}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
\t\t{PROJ_CONFIG_LIST} /* Build configuration list for PBXProject "MotionXElite" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{PROJ_DEBUG} /* Debug */,
\t\t\t\t{PROJ_RELEASE} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{APP_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "MotionXElite" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{APP_DEBUG} /* Debug */,
\t\t\t\t{APP_RELEASE} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{TEST_CONFIG_LIST} /* Build configuration list for PBXNativeTarget "MotionXEliteTests" */ = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{TEST_DEBUG} /* Debug */,
\t\t\t\t{TEST_RELEASE} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
/* End XCConfigurationList section */
\t}};
\trootObject = {PROJECT_ID} /* Project object */;
}}
"""

    XCODEPROJ.mkdir(parents=True, exist_ok=True)
    pbx_path = XCODEPROJ / "project.pbxproj"
    pbx_path.write_text(pbx, encoding="utf-8")

    # Shared xcscheme so xcodebuild -scheme MotionXElite works out of the box
    schemes_dir = XCODEPROJ / "xcshareddata" / "xcschemes"
    schemes_dir.mkdir(parents=True, exist_ok=True)
    scheme_xml = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="1600" version="1.7">
   <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting="YES" buildForRunning="YES" buildForProfiling="YES" buildForArchiving="YES" buildForAnalyzing="YES">
            <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{APP_TARGET_ID}" BuildableName="MotionXElite.app" BlueprintName="MotionXElite" ReferencedContainer="container:MotionXElite.xcodeproj"/>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv="YES">
      <Testables>
         <TestableReference skipped="NO">
            <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{TEST_TARGET_ID}" BuildableName="MotionXEliteTests.xctest" BlueprintName="MotionXEliteTests" ReferencedContainer="container:MotionXElite.xcodeproj"/>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction buildConfiguration="Debug" selectedDebuggerIdentifier="Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier="Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle="0" useCustomWorkingDirectory="NO" ignoresPersistentStateOnLaunch="NO" debugDocumentVersioning="YES" allowLocationSimulation="YES">
      <BuildableProductRunnable runnableDebuggingMode="0">
         <BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{APP_TARGET_ID}" BuildableName="MotionXElite.app" BlueprintName="MotionXElite" ReferencedContainer="container:MotionXElite.xcodeproj"/>
      </BuildableProductRunnable>
   </LaunchAction>
   <ArchiveAction buildConfiguration="Release" revealArchiveInOrganizer="YES"/>
</Scheme>
"""
    (schemes_dir / "MotionXElite.xcscheme").write_text(scheme_xml, encoding="utf-8")

    print(f"Generated {pbx_path} with {len(swift_app)} app Swift files, {len(metal_app)} Metal shaders, {len(headers_app)} headers, and {len(swift_tests)} test files.")


if __name__ == "__main__":
    main()
