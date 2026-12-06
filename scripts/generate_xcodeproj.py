#!/usr/bin/env python3
"""
Deterministic generator for FajrClub.xcodeproj (Xcode 26 / iOS 26.0+ SwiftUI).
Creates:
  - FajrClub (Main iOS App target)
  - FajrClubWidgets (WidgetKit + ActivityKit + AlarmKit Live Activities extension)
  - FajrClubTests (XCTest unit test target)
  - Shared scheme `FajrClub` with `FajrClub.storekit` attached for local StoreKit 2 testing.
"""

from __future__ import annotations

import hashlib
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PROJ_DIR = ROOT / "FajrClub.xcodeproj"


def uid(seed: str) -> str:
    return hashlib.sha1(seed.encode("utf-8")).hexdigest()[:24].upper()


def q(value: str) -> str:
    if value == "" or any(c in value for c in ' +-$/@().,;:=[]{}"\'\n'):
        escaped = value.replace("\\", "\\\\").replace('"', '\\"')
        return f'"{escaped}"'
    return value


def file_type_for(path: str) -> str:
    if path.endswith(".swift"):
        return "sourcecode.swift"
    if path.endswith(".xcconfig"):
        return "text.xcconfig"
    if path.endswith(".plist"):
        return "text.plist.xml"
    if path.endswith(".entitlements"):
        return "text.plist.entitlements"
    if path.endswith(".xcassets"):
        return "folder.assetcatalog"
    if path.endswith(".xcprivacy"):
        return "text.xml"
    if path.endswith(".storekit"):
        return "text"
    if path.endswith(".sql"):
        return "sourcecode.sql"
    return "text"


def collect_swift_files(rel_dir: str) -> list[str]:
    base = ROOT / rel_dir
    files = []
    for p in sorted(base.rglob("*.swift")):
        files.append(p.relative_to(ROOT).as_posix())
    return files


def generate() -> None:
    shared_swift = collect_swift_files("Shared")
    app_swift = collect_swift_files("FajrClub")
    widget_swift = collect_swift_files("FajrClubWidgets")
    test_swift = collect_swift_files("FajrClubTests")

    config_files = [
        "Config/Base.xcconfig",
        "Config/Secrets.xcconfig.example",
    ]
    app_resources = [
        "FajrClub/Resources/Assets.xcassets",
        "FajrClub/Resources/PrivacyInfo.xcprivacy",
    ]
    app_support_files = [
        "FajrClub/Resources/Info.plist",
        "FajrClub/Resources/FajrClub.entitlements",
        "FajrClub/Resources/FajrClub.storekit",
    ]
    widget_resources = [
        "FajrClubWidgets/PrivacyInfo.xcprivacy",
    ]
    widget_support_files = [
        "FajrClubWidgets/Info.plist",
        "FajrClubWidgets/FajrClubWidgets.entitlements",
    ]
    extra_files = [
        "supabase/schema.sql",
        "project.yml",
    ]

    all_file_paths = sorted(set(
        shared_swift
        + app_swift
        + widget_swift
        + test_swift
        + config_files
        + app_resources
        + app_support_files
        + widget_resources
        + widget_support_files
        + extra_files
    ))

    # Core object IDs
    project_id = uid("project:FajrClub")
    main_group_id = uid("group:ROOT")
    products_group_id = uid("group:Products")

    app_product_id = uid("product:FajrClub.app")
    widget_product_id = uid("product:FajrClubWidgets.appex")
    test_product_id = uid("product:FajrClubTests.xctest")

    app_target_id = uid("target:FajrClub")
    widget_target_id = uid("target:FajrClubWidgets")
    test_target_id = uid("target:FajrClubTests")

    project_cfg_list_id = uid("cfglist:project")
    app_cfg_list_id = uid("cfglist:FajrClub")
    widget_cfg_list_id = uid("cfglist:FajrClubWidgets")
    test_cfg_list_id = uid("cfglist:FajrClubTests")

    project_debug_id = uid("cfg:project:Debug")
    project_release_id = uid("cfg:project:Release")
    app_debug_id = uid("cfg:FajrClub:Debug")
    app_release_id = uid("cfg:FajrClub:Release")
    widget_debug_id = uid("cfg:FajrClubWidgets:Debug")
    widget_release_id = uid("cfg:FajrClubWidgets:Release")
    test_debug_id = uid("cfg:FajrClubTests:Debug")
    test_release_id = uid("cfg:FajrClubTests:Release")

    base_xcconfig_ref = uid("fileref:Config/Base.xcconfig")

    # Build phases
    app_sources_phase = uid("phase:FajrClub:Sources")
    app_frameworks_phase = uid("phase:FajrClub:Frameworks")
    app_resources_phase = uid("phase:FajrClub:Resources")
    app_embed_ext_phase = uid("phase:FajrClub:EmbedExtensions")

    widget_sources_phase = uid("phase:FajrClubWidgets:Sources")
    widget_frameworks_phase = uid("phase:FajrClubWidgets:Frameworks")
    widget_resources_phase = uid("phase:FajrClubWidgets:Resources")

    test_sources_phase = uid("phase:FajrClubTests:Sources")
    test_frameworks_phase = uid("phase:FajrClubTests:Frameworks")
    test_resources_phase = uid("phase:FajrClubTests:Resources")

    # Target dependencies
    widget_proxy_id = uid("proxy:FajrClubWidgets")
    app_dep_widget_id = uid("dep:FajrClub->FajrClubWidgets")
    app_proxy_id = uid("proxy:FajrClub")
    test_dep_app_id = uid("dep:FajrClubTests->FajrClub")

    # Build files
    build_files: list[tuple[str, str, str, str | None]] = []

    def add_build_file(target_name: str, rel_path: str, extra_settings: str | None = None) -> str:
        bf_id = uid(f"bf:{target_name}:{rel_path}")
        ref_id = uid(f"fileref:{rel_path}")
        build_files.append((bf_id, ref_id, Path(rel_path).name, extra_settings))
        return bf_id

    app_source_bfs = [add_build_file("FajrClub", p) for p in (shared_swift + app_swift)]
    app_resource_bfs = [add_build_file("FajrClub", p) for p in app_resources]

    embed_widget_bf = uid("bf:FajrClub:Embed:FajrClubWidgets.appex")
    build_files.append((embed_widget_bf, widget_product_id, "FajrClubWidgets.appex", "settings = {ATTRIBUTES = (RemoveHeadersOnCopy, ); }; "))

    widget_source_bfs = [add_build_file("FajrClubWidgets", p) for p in (shared_swift + widget_swift)]
    widget_resource_bfs = [add_build_file("FajrClubWidgets", p) for p in widget_resources]

    test_source_bfs = [add_build_file("FajrClubTests", p) for p in test_swift]

    # Build nested PBXGroup tree matching directory structure
    groups: dict[str, dict] = {"": {"id": main_group_id, "name": None, "subdirs": set(), "files": []}}
    for rel_path in all_file_paths:
        parts = Path(rel_path).parts
        cur = ""
        for folder in parts[:-1]:
            nxt = f"{cur}/{folder}" if cur else folder
            groups[cur]["subdirs"].add(nxt)
            if nxt not in groups:
                groups[nxt] = {"id": uid(f"group:{nxt}"), "name": folder, "subdirs": set(), "files": []}
            cur = nxt
        groups[cur]["files"].append(rel_path)

    lines: list[str] = []
    lines.append("// !$*UTF8*$!")
    lines.append("{")
    lines.append("\tarchiveVersion = 1;")
    lines.append("\tclasses = {")
    lines.append("\t};")
    lines.append("\tobjectVersion = 56;")
    lines.append("\tobjects = {")
    lines.append("")

    # PBXBuildFile
    lines.append("/* Begin PBXBuildFile section */")
    for bf_id, ref_id, name, extra in build_files:
        extra_str = extra or ""
        lines.append(f"\t\t{bf_id} /* {name} */ = {{isa = PBXBuildFile; fileRef = {ref_id} /* {name} */; {extra_str}}};")
    lines.append("/* End PBXBuildFile section */")
    lines.append("")

    # PBXContainerItemProxy
    lines.append("/* Begin PBXContainerItemProxy section */")
    lines.append(
        f"\t\t{widget_proxy_id} /* PBXContainerItemProxy */ = {{\n"
        f"\t\t\tisa = PBXContainerItemProxy;\n"
        f"\t\t\tcontainerPortal = {project_id} /* Project object */;\n"
        f"\t\t\tproxyType = 1;\n"
        f"\t\t\tremoteGlobalIDString = {widget_target_id};\n"
        f"\t\t\tremoteInfo = FajrClubWidgets;\n"
        f"\t\t}};"
    )
    lines.append(
        f"\t\t{app_proxy_id} /* PBXContainerItemProxy */ = {{\n"
        f"\t\t\tisa = PBXContainerItemProxy;\n"
        f"\t\t\tcontainerPortal = {project_id} /* Project object */;\n"
        f"\t\t\tproxyType = 1;\n"
        f"\t\t\tremoteGlobalIDString = {app_target_id};\n"
        f"\t\t\tremoteInfo = FajrClub;\n"
        f"\t\t}};"
    )
    lines.append("/* End PBXContainerItemProxy section */")
    lines.append("")

    # PBXCopyFilesBuildPhase (Embed Foundation Extensions)
    lines.append("/* Begin PBXCopyFilesBuildPhase section */")
    lines.append(
        f"\t\t{app_embed_ext_phase} /* Embed Foundation Extensions */ = {{\n"
        f"\t\t\tisa = PBXCopyFilesBuildPhase;\n"
        f"\t\t\tbuildActionMask = 2147483647;\n"
        f"\t\t\tdstPath = \"\";\n"
        f"\t\t\tdstSubfolderSpec = 13;\n"
        f"\t\t\tfiles = (\n"
        f"\t\t\t\t{embed_widget_bf} /* FajrClubWidgets.appex in Embed Foundation Extensions */,\n"
        f"\t\t\t);\n"
        f"\t\t\tname = \"Embed Foundation Extensions\";\n"
        f"\t\t\trunOnlyForDeploymentPostprocessing = 0;\n"
        f"\t\t}};"
    )
    lines.append("/* End PBXCopyFilesBuildPhase section */")
    lines.append("")

    # PBXFileReference
    lines.append("/* Begin PBXFileReference section */")
    for rel_path in all_file_paths:
        ref_id = uid(f"fileref:{rel_path}")
        name = Path(rel_path).name
        ftype = file_type_for(rel_path)
        lines.append(
            f"\t\t{ref_id} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; "
            f"name = {q(name)}; path = {q(rel_path)}; sourceTree = SOURCE_ROOT; }};"
        )
    lines.append(
        f"\t\t{app_product_id} /* FajrClub.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; "
        f"includeInIndex = 0; path = FajrClub.app; sourceTree = BUILT_PRODUCTS_DIR; }};"
    )
    lines.append(
        f"\t\t{widget_product_id} /* FajrClubWidgets.appex */ = {{isa = PBXFileReference; explicitFileType = \"wrapper.app-extension\"; "
        f"includeInIndex = 0; path = FajrClubWidgets.appex; sourceTree = BUILT_PRODUCTS_DIR; }};"
    )
    lines.append(
        f"\t\t{test_product_id} /* FajrClubTests.xctest */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; "
        f"includeInIndex = 0; path = FajrClubTests.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};"
    )
    lines.append("/* End PBXFileReference section */")
    lines.append("")

    # PBXFrameworksBuildPhase
    lines.append("/* Begin PBXFrameworksBuildPhase section */")
    for pid, label in [
        (app_frameworks_phase, "FajrClub"),
        (widget_frameworks_phase, "FajrClubWidgets"),
        (test_frameworks_phase, "FajrClubTests"),
    ]:
        lines.append(
            f"\t\t{pid} /* Frameworks ({label}) */ = {{\n"
            f"\t\t\tisa = PBXFrameworksBuildPhase;\n"
            f"\t\t\tbuildActionMask = 2147483647;\n"
            f"\t\t\tfiles = (\n"
            f"\t\t\t);\n"
            f"\t\t\trunOnlyForDeploymentPostprocessing = 0;\n"
            f"\t\t}};"
        )
    lines.append("/* End PBXFrameworksBuildPhase section */")
    lines.append("")

    # PBXGroup
    lines.append("/* Begin PBXGroup section */")
    for gpath in sorted(groups.keys()):
        g = groups[gpath]
        children = []
        for sub in sorted(g["subdirs"]):
            children.append(f"\t\t\t\t{groups[sub]['id']} /* {groups[sub]['name']} */,")
        for fp in sorted(g["files"]):
            children.append(f"\t\t\t\t{uid('fileref:' + fp)} /* {Path(fp).name} */,")
        if gpath == "":
            children.append(f"\t\t\t\t{products_group_id} /* Products */,")
        name_line = f"\t\t\tname = {q(g['name'])};\n" if g["name"] else ""
        lines.append(
            f"\t\t{g['id']} /* {g['name'] or 'ROOT'} */ = {{\n"
            f"\t\t\tisa = PBXGroup;\n"
            f"\t\t\tchildren = (\n"
            + "\n".join(children) + "\n"
            f"\t\t\t);\n"
            f"{name_line}"
            f"\t\t\tsourceTree = \"<group>\";\n"
            f"\t\t}};"
        )
    lines.append(
        f"\t\t{products_group_id} /* Products */ = {{\n"
        f"\t\t\tisa = PBXGroup;\n"
        f"\t\t\tchildren = (\n"
        f"\t\t\t\t{app_product_id} /* FajrClub.app */,\n"
        f"\t\t\t\t{widget_product_id} /* FajrClubWidgets.appex */,\n"
        f"\t\t\t\t{test_product_id} /* FajrClubTests.xctest */,\n"
        f"\t\t\t);\n"
        f"\t\t\tname = Products;\n"
        f"\t\t\tsourceTree = \"<group>\";\n"
        f"\t\t}};"
    )
    lines.append("/* End PBXGroup section */")
    lines.append("")

    # PBXNativeTarget
    lines.append("/* Begin PBXNativeTarget section */")
    lines.append(
        f"\t\t{app_target_id} /* FajrClub */ = {{\n"
        f"\t\t\tisa = PBXNativeTarget;\n"
        f"\t\t\tbuildConfigurationList = {app_cfg_list_id} /* Build configuration list for PBXNativeTarget \"FajrClub\" */;\n"
        f"\t\t\tbuildPhases = (\n"
        f"\t\t\t\t{app_sources_phase} /* Sources */,\n"
        f"\t\t\t\t{app_frameworks_phase} /* Frameworks */,\n"
        f"\t\t\t\t{app_resources_phase} /* Resources */,\n"
        f"\t\t\t\t{app_embed_ext_phase} /* Embed Foundation Extensions */,\n"
        f"\t\t\t);\n"
        f"\t\t\tbuildRules = (\n"
        f"\t\t\t);\n"
        f"\t\t\tdependencies = (\n"
        f"\t\t\t\t{app_dep_widget_id} /* PBXTargetDependency */,\n"
        f"\t\t\t);\n"
        f"\t\t\tname = FajrClub;\n"
        f"\t\t\tproductName = FajrClub;\n"
        f"\t\t\tproductReference = {app_product_id} /* FajrClub.app */;\n"
        f"\t\t\tproductType = \"com.apple.product-type.application\";\n"
        f"\t\t}};"
    )
    lines.append(
        f"\t\t{widget_target_id} /* FajrClubWidgets */ = {{\n"
        f"\t\t\tisa = PBXNativeTarget;\n"
        f"\t\t\tbuildConfigurationList = {widget_cfg_list_id} /* Build configuration list for PBXNativeTarget \"FajrClubWidgets\" */;\n"
        f"\t\t\tbuildPhases = (\n"
        f"\t\t\t\t{widget_sources_phase} /* Sources */,\n"
        f"\t\t\t\t{widget_frameworks_phase} /* Frameworks */,\n"
        f"\t\t\t\t{widget_resources_phase} /* Resources */,\n"
        f"\t\t\t);\n"
        f"\t\t\tbuildRules = (\n"
        f"\t\t\t);\n"
        f"\t\t\tdependencies = (\n"
        f"\t\t\t);\n"
        f"\t\t\tname = FajrClubWidgets;\n"
        f"\t\t\tproductName = FajrClubWidgets;\n"
        f"\t\t\tproductReference = {widget_product_id} /* FajrClubWidgets.appex */;\n"
        f"\t\t\tproductType = \"com.apple.product-type.app-extension\";\n"
        f"\t\t}};"
    )
    lines.append(
        f"\t\t{test_target_id} /* FajrClubTests */ = {{\n"
        f"\t\t\tisa = PBXNativeTarget;\n"
        f"\t\t\tbuildConfigurationList = {test_cfg_list_id} /* Build configuration list for PBXNativeTarget \"FajrClubTests\" */;\n"
        f"\t\t\tbuildPhases = (\n"
        f"\t\t\t\t{test_sources_phase} /* Sources */,\n"
        f"\t\t\t\t{test_frameworks_phase} /* Frameworks */,\n"
        f"\t\t\t\t{test_resources_phase} /* Resources */,\n"
        f"\t\t\t);\n"
        f"\t\t\tbuildRules = (\n"
        f"\t\t\t);\n"
        f"\t\t\tdependencies = (\n"
        f"\t\t\t\t{test_dep_app_id} /* PBXTargetDependency */,\n"
        f"\t\t\t);\n"
        f"\t\t\tname = FajrClubTests;\n"
        f"\t\t\tproductName = FajrClubTests;\n"
        f"\t\t\tproductReference = {test_product_id} /* FajrClubTests.xctest */;\n"
        f"\t\t\tproductType = \"com.apple.product-type.bundle.unit-test\";\n"
        f"\t\t}};"
    )
    lines.append("/* End PBXNativeTarget section */")
    lines.append("")

    # PBXProject
    lines.append("/* Begin PBXProject section */")
    lines.append(
        f"\t\t{project_id} /* Project object */ = {{\n"
        f"\t\t\tisa = PBXProject;\n"
        f"\t\t\tattributes = {{\n"
        f"\t\t\t\tBuildIndependentTargetsInParallel = 1;\n"
        f"\t\t\t\tLastSwiftUpdateCheck = 2660;\n"
        f"\t\t\t\tLastUpgradeCheck = 2660;\n"
        f"\t\t\t\tTargetAttributes = {{\n"
        f"\t\t\t\t\t{test_target_id} = {{\n"
        f"\t\t\t\t\t\tTestTargetID = {app_target_id};\n"
        f"\t\t\t\t\t}};\n"
        f"\t\t\t\t}};\n"
        f"\t\t\t}};\n"
        f"\t\t\tbuildConfigurationList = {project_cfg_list_id} /* Build configuration list for PBXProject \"FajrClub\" */;\n"
        f"\t\t\tcompatibilityVersion = \"Xcode 15.0\";\n"
        f"\t\t\tdevelopmentRegion = en;\n"
        f"\t\t\thasScannedForEncodings = 0;\n"
        f"\t\t\tknownRegions = (\n"
        f"\t\t\t\ten,\n"
        f"\t\t\t\tBase,\n"
        f"\t\t\t);\n"
        f"\t\t\tmainGroup = {main_group_id};\n"
        f"\t\t\tproductRefGroup = {products_group_id} /* Products */;\n"
        f"\t\t\tprojectDirPath = \"\";\n"
        f"\t\t\tprojectRoot = \"\";\n"
        f"\t\t\ttargets = (\n"
        f"\t\t\t\t{app_target_id} /* FajrClub */,\n"
        f"\t\t\t\t{widget_target_id} /* FajrClubWidgets */,\n"
        f"\t\t\t\t{test_target_id} /* FajrClubTests */,\n"
        f"\t\t\t);\n"
        f"\t\t}};"
    )
    lines.append("/* End PBXProject section */")
    lines.append("")

    # PBXResourcesBuildPhase
    lines.append("/* Begin PBXResourcesBuildPhase section */")
    for pid, bfs, label in [
        (app_resources_phase, app_resource_bfs, "FajrClub"),
        (widget_resources_phase, widget_resource_bfs, "FajrClubWidgets"),
        (test_resources_phase, [], "FajrClubTests"),
    ]:
        entries = "\n".join(f"\t\t\t\t{b}," for b in bfs)
        files_block = f"\n{entries}\n" if entries else "\n"
        lines.append(
            f"\t\t{pid} /* Resources ({label}) */ = {{\n"
            f"\t\t\tisa = PBXResourcesBuildPhase;\n"
            f"\t\t\tbuildActionMask = 2147483647;\n"
            f"\t\t\tfiles = ({files_block}\t\t\t);\n"
            f"\t\t\trunOnlyForDeploymentPostprocessing = 0;\n"
            f"\t\t}};"
        )
    lines.append("/* End PBXResourcesBuildPhase section */")
    lines.append("")

    # PBXSourcesBuildPhase
    lines.append("/* Begin PBXSourcesBuildPhase section */")
    for pid, bfs, label in [
        (app_sources_phase, app_source_bfs, "FajrClub"),
        (widget_sources_phase, widget_source_bfs, "FajrClubWidgets"),
        (test_sources_phase, test_source_bfs, "FajrClubTests"),
    ]:
        entries = "\n".join(f"\t\t\t\t{b}," for b in bfs)
        lines.append(
            f"\t\t{pid} /* Sources ({label}) */ = {{\n"
            f"\t\t\tisa = PBXSourcesBuildPhase;\n"
            f"\t\t\tbuildActionMask = 2147483647;\n"
            f"\t\t\tfiles = (\n{entries}\n\t\t\t);\n"
            f"\t\t\trunOnlyForDeploymentPostprocessing = 0;\n"
            f"\t\t}};"
        )
    lines.append("/* End PBXSourcesBuildPhase section */")
    lines.append("")

    # PBXTargetDependency
    lines.append("/* Begin PBXTargetDependency section */")
    lines.append(
        f"\t\t{app_dep_widget_id} /* PBXTargetDependency */ = {{\n"
        f"\t\t\tisa = PBXTargetDependency;\n"
        f"\t\t\ttarget = {widget_target_id} /* FajrClubWidgets */;\n"
        f"\t\t\ttargetProxy = {widget_proxy_id} /* PBXContainerItemProxy */;\n"
        f"\t\t}};"
    )
    lines.append(
        f"\t\t{test_dep_app_id} /* PBXTargetDependency */ = {{\n"
        f"\t\t\tisa = PBXTargetDependency;\n"
        f"\t\t\ttarget = {app_target_id} /* FajrClub */;\n"
        f"\t\t\ttargetProxy = {app_proxy_id} /* PBXContainerItemProxy */;\n"
        f"\t\t}};"
    )
    lines.append("/* End PBXTargetDependency section */")
    lines.append("")

    # XCBuildConfiguration
    def format_settings(settings: dict[str, object]) -> str:
        out = []
        for k in sorted(settings.keys()):
            v = settings[k]
            if isinstance(v, list):
                items = "\n".join(f"\t\t\t\t\t{q(str(i))}," for i in v)
                out.append(f"\t\t\t\t{k} = (\n{items}\n\t\t\t\t);")
            else:
                out.append(f"\t\t\t\t{k} = {q(str(v))};")
        return "\n".join(out)

    common_project_settings = {
        "ALWAYS_SEARCH_USER_PATHS": "NO",
        "CLANG_ENABLE_MODULES": "YES",
        "CLANG_ENABLE_OBJC_ARC": "YES",
        "CODE_SIGN_STYLE": "Automatic",
        "ENABLE_STRICT_OBJC_MSGSEND": "YES",
        "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
        "IPHONEOS_DEPLOYMENT_TARGET": "26.0",
        "SDKROOT": "iphoneos",
        "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator",
        "SWIFT_EMIT_LOC_STRINGS": "YES",
        "SWIFT_VERSION": "6.0",
        "TARGETED_DEVICE_FAMILY": "1,2",
    }

    project_debug_settings = {
        **common_project_settings,
        "DEBUG_INFORMATION_FORMAT": "dwarf",
        "ENABLE_TESTABILITY": "YES",
        "GCC_OPTIMIZATION_LEVEL": "0",
        "ONLY_ACTIVE_ARCH": "YES",
        "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG $(inherited)",
        "SWIFT_OPTIMIZATION_LEVEL": "-Onone",
    }
    project_release_settings = {
        **common_project_settings,
        "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym",
        "ENABLE_NS_ASSERTIONS": "NO",
        "SWIFT_COMPILATION_MODE": "wholemodule",
        "VALIDATE_PRODUCT": "YES",
    }

    app_common = {
        "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
        "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
        "CODE_SIGN_ENTITLEMENTS": "FajrClub/Resources/FajrClub.entitlements",
        "INFOPLIST_FILE": "FajrClub/Resources/Info.plist",
        "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
        "PRODUCT_BUNDLE_IDENTIFIER": "$(APP_BUNDLE_ID)",
        "PRODUCT_NAME": "$(TARGET_NAME)",
    }

    widget_common = {
        "APPLICATION_EXTENSION_API_ONLY": "YES",
        "CODE_SIGN_ENTITLEMENTS": "FajrClubWidgets/FajrClubWidgets.entitlements",
        "INFOPLIST_FILE": "FajrClubWidgets/Info.plist",
        "LD_RUNPATH_SEARCH_PATHS": [
            "$(inherited)",
            "@executable_path/Frameworks",
            "@executable_path/../../Frameworks",
        ],
        "PRODUCT_BUNDLE_IDENTIFIER": "$(APP_BUNDLE_ID).widgets",
        "PRODUCT_NAME": "$(TARGET_NAME)",
        "SKIP_INSTALL": "YES",
    }

    test_common = {
        "BUNDLE_LOADER": "$(TEST_HOST)",
        "GENERATE_INFOPLIST_FILE": "YES",
        "PRODUCT_BUNDLE_IDENTIFIER": "$(APP_BUNDLE_ID).tests",
        "PRODUCT_NAME": "$(TARGET_NAME)",
        "TEST_HOST": "$(BUILT_PRODUCTS_DIR)/FajrClub.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/FajrClub",
    }

    lines.append("/* Begin XCBuildConfiguration section */")
    for cid, name, settings in [
        (project_debug_id, "Debug", project_debug_settings),
        (project_release_id, "Release", project_release_settings),
        (app_debug_id, "Debug", app_common),
        (app_release_id, "Release", app_common),
        (widget_debug_id, "Debug", widget_common),
        (widget_release_id, "Release", widget_common),
        (test_debug_id, "Debug", test_common),
        (test_release_id, "Release", test_common),
    ]:
        lines.append(
            f"\t\t{cid} /* {name} */ = {{\n"
            f"\t\t\tisa = XCBuildConfiguration;\n"
            f"\t\t\tbaseConfigurationReference = {base_xcconfig_ref} /* Base.xcconfig */;\n"
            f"\t\t\tbuildSettings = {{\n"
            f"{format_settings(settings)}\n"
            f"\t\t\t}};\n"
            f"\t\t\tname = {name};\n"
            f"\t\t}};"
        )
    lines.append("/* End XCBuildConfiguration section */")
    lines.append("")

    # XCConfigurationList
    lines.append("/* Begin XCConfigurationList section */")
    for list_id, dbg, rel, desc in [
        (project_cfg_list_id, project_debug_id, project_release_id, 'PBXProject "FajrClub"'),
        (app_cfg_list_id, app_debug_id, app_release_id, 'PBXNativeTarget "FajrClub"'),
        (widget_cfg_list_id, widget_debug_id, widget_release_id, 'PBXNativeTarget "FajrClubWidgets"'),
        (test_cfg_list_id, test_debug_id, test_release_id, 'PBXNativeTarget "FajrClubTests"'),
    ]:
        lines.append(
            f"\t\t{list_id} /* Build configuration list for {desc} */ = {{\n"
            f"\t\t\tisa = XCConfigurationList;\n"
            f"\t\t\tbuildConfigurations = (\n"
            f"\t\t\t\t{dbg} /* Debug */,\n"
            f"\t\t\t\t{rel} /* Release */,\n"
            f"\t\t\t);\n"
            f"\t\t\tdefaultConfigurationIsVisible = 0;\n"
            f"\t\t\tdefaultConfigurationName = Release;\n"
            f"\t\t}};"
        )
    lines.append("/* End XCConfigurationList section */")
    lines.append("\t};")
    lines.append(f"\trootObject = {project_id} /* Project object */;")
    lines.append("}")

    # Write project.pbxproj
    PROJ_DIR.mkdir(parents=True, exist_ok=True)
    (PROJ_DIR / "project.pbxproj").write_text("\n".join(lines) + "\n", encoding="utf-8")

    # Write workspace data
    ws_dir = PROJ_DIR / "project.xcworkspace"
    ws_dir.mkdir(parents=True, exist_ok=True)
    (ws_dir / "contents.xcworkspacedata").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<Workspace\n'
        '   version = "1.0">\n'
        '   <FileRef\n'
        '      location = "self:">\n'
        '   </FileRef>\n'
        '</Workspace>\n',
        encoding="utf-8",
    )

    # Write shared scheme `FajrClub.xcscheme`
    schemes_dir = PROJ_DIR / "xcshareddata" / "xcschemes"
    schemes_dir.mkdir(parents=True, exist_ok=True)
    scheme_xml = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "2660"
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
               BuildableName = "FajrClub.app"
               BlueprintName = "FajrClub"
               ReferencedContainer = "container:FajrClub.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{widget_target_id}"
               BuildableName = "FajrClubWidgets.appex"
               BlueprintName = "FajrClubWidgets"
               ReferencedContainer = "container:FajrClub.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "NO"
            buildForProfiling = "NO"
            buildForArchiving = "NO"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{test_target_id}"
               BuildableName = "FajrClubTests.xctest"
               BlueprintName = "FajrClubTests"
               ReferencedContainer = "container:FajrClub.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference
            skipped = "NO">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{test_target_id}"
               BuildableName = "FajrClubTests.xctest"
               BlueprintName = "FajrClubTests"
               ReferencedContainer = "container:FajrClub.xcodeproj">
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
            BuildableName = "FajrClub.app"
            BlueprintName = "FajrClub"
            ReferencedContainer = "container:FajrClub.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
      <StoreKitConfigurationFileReference
         identifier = "../../FajrClub/Resources/FajrClub.storekit">
      </StoreKitConfigurationFileReference>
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
            BuildableName = "FajrClub.app"
            BlueprintName = "FajrClub"
            ReferencedContainer = "container:FajrClub.xcodeproj">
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
'''
    (schemes_dir / "FajrClub.xcscheme").write_text(scheme_xml, encoding="utf-8")

    print(
        f"Generated FajrClub.xcodeproj successfully: "
        f"{len(shared_swift)} Shared, {len(app_swift)} App, "
        f"{len(widget_swift)} Widget, {len(test_swift)} Test Swift files."
    )


if __name__ == "__main__":
    generate()
