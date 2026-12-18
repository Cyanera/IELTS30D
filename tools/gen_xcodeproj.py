#!/usr/bin/env python3
"""يولّد IELTS30D.xcodeproj/project.pbxproj من شجرة الملفات (App, Tests). شغّليه من جذر المشروع."""
import hashlib, os, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
BUNDLE_ID = os.environ.get("BUNDLE_ID", "ahad.ielts30")
MIC = "يُستخدم الميكروفون فقط لتسجيل إجاباتك في تدريب المحادثة وحفظها على جهازك. لا يُرفع الصوت إلى أي مكان."

def oid(name):
    return hashlib.md5(("ielts30:" + name).encode()).hexdigest()[:24].upper()

def q(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'

def listdir(rel, ext):
    d = os.path.join(ROOT, rel)
    return sorted(f for f in os.listdir(d) if f.endswith(ext))

app_files = [("App", ["IELTS30DApp.swift"])]
core = listdir("App/Core", ".swift")
ui = listdir("App/UI", ".swift")
unit = listdir("Tests/CoreTests", ".swift")
uitests = listdir("Tests/UITests", ".swift")

objs = []   # (id, comment, body)
def add(i, comment, body): objs.append((i, comment, body))

# --- file references
def fileref(path, ftype, name=None):
    i = oid("fr:" + path)
    n = f'name = {q(name)}; ' if name else ""
    add(i, os.path.basename(path), f'isa = PBXFileReference; lastKnownFileType = {ftype}; {n}path = {q(os.path.basename(path))}; sourceTree = "<group>";')
    return i

refs = {}
refs["App/IELTS30DApp.swift"] = fileref("App/IELTS30DApp.swift", "sourcecode.swift")
for f in core: refs["App/Core/" + f] = fileref("App/Core/" + f, "sourcecode.swift")
for f in ui: refs["App/UI/" + f] = fileref("App/UI/" + f, "sourcecode.swift")
refs["App/Resources/Plan.json"] = fileref("App/Resources/Plan.json", "text.json")
refs["App/Resources/Vocabulary.json"] = fileref("App/Resources/Vocabulary.json", "text.json")
fonts = [f for f in sorted(os.listdir(os.path.join(ROOT, "App/Resources"))) if f.lower().endswith((".otf", ".ttf"))]  # خط «ثمانية» إن وُضع هنا
for f in fonts: refs["App/Resources/" + f] = fileref("App/Resources/" + f, "file")
refs["App/Assets.xcassets"] = fileref("App/Assets.xcassets", "folder.assetcatalog")
for f in unit: refs["Tests/CoreTests/" + f] = fileref("Tests/CoreTests/" + f, "sourcecode.swift")
for f in uitests: refs["Tests/UITests/" + f] = fileref("Tests/UITests/" + f, "sourcecode.swift")

prod_app = oid("product:app"); prod_unit = oid("product:unit"); prod_ui = oid("product:ui")
add(prod_app, "IELTS30D.app", 'isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = IELTS30D.app; sourceTree = BUILT_PRODUCTS_DIR;')
add(prod_unit, "IELTS30DTests.xctest", 'isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = IELTS30DTests.xctest; sourceTree = BUILT_PRODUCTS_DIR;')
add(prod_ui, "IELTS30DUITests.xctest", 'isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = IELTS30DUITests.xctest; sourceTree = BUILT_PRODUCTS_DIR;')

# --- build files
def buildfile(key, tag):
    i = oid(f"bf:{tag}:{key}")
    add(i, os.path.basename(key) + " in " + tag, f'isa = PBXBuildFile; fileRef = {refs[key]};')
    return i

app_src = [buildfile(k, "Sources") for k in refs if k.endswith(".swift") and k.startswith("App/")]
app_res = [buildfile("App/Resources/Plan.json", "Resources"), buildfile("App/Resources/Vocabulary.json", "Resources"), buildfile("App/Assets.xcassets", "Resources")] + [buildfile("App/Resources/" + f, "Resources") for f in fonts]
unit_src = [buildfile(k, "UnitSources") for k in refs if k.startswith("Tests/CoreTests/")]
ui_src = [buildfile(k, "UISources") for k in refs if k.startswith("Tests/UITests/")]

# --- groups
def group(name, children, path=None, comment=None):
    i = oid("grp:" + (path or name) + ":" + name)
    p = f'path = {q(path)}; ' if path else ""
    add(i, comment or name, f'isa = PBXGroup; children = (\n' + "".join(f"\t\t\t\t{c},\n" for c in children) + f'\t\t\t); {p}name = {q(name)}; sourceTree = "<group>";')
    return i

g_core = group("Core", [refs["App/Core/" + f] for f in core], "Core")
g_ui = group("UI", [refs["App/UI/" + f] for f in ui], "UI")
g_res = group("Resources", [refs["App/Resources/Plan.json"], refs["App/Resources/Vocabulary.json"]] + [refs["App/Resources/" + f] for f in fonts], "Resources")
g_app = group("App", [refs["App/IELTS30DApp.swift"], g_core, g_ui, g_res, refs["App/Assets.xcassets"]], "App")
g_unit = group("CoreTests", [refs["Tests/CoreTests/" + f] for f in unit], "CoreTests")
g_uit = group("UITests", [refs["Tests/UITests/" + f] for f in uitests], "UITests")
g_tests = group("Tests", [g_unit, g_uit], "Tests")
g_prod = group("Products", [prod_app, prod_unit, prod_ui], None)
g_main = oid("grp:main")
add(g_main, "Main", 'isa = PBXGroup; children = (\n' + "".join(f"\t\t\t\t{c},\n" for c in [g_app, g_tests, g_prod]) + '\t\t\t); sourceTree = "<group>";')

# --- build phases
def phase(kind, tag, files, extra=""):
    i = oid(f"phase:{kind}:{tag}")
    add(i, kind.replace("PBX", ""), f'isa = {kind}; buildActionMask = 2147483647; files = (\n' + "".join(f"\t\t\t\t{f},\n" for f in files) + f'\t\t\t); {extra}runOnlyForDeploymentPostprocessing = 0;')
    return i
ph_app_src = phase("PBXSourcesBuildPhase", "app", app_src)
ph_app_fw = phase("PBXFrameworksBuildPhase", "app", [])
ph_app_res = phase("PBXResourcesBuildPhase", "app", app_res)
ph_unit_src = phase("PBXSourcesBuildPhase", "unit", unit_src)
ph_unit_fw = phase("PBXFrameworksBuildPhase", "unit", [])
ph_unit_res = phase("PBXResourcesBuildPhase", "unit", [])
ph_ui_src = phase("PBXSourcesBuildPhase", "ui", ui_src)
ph_ui_fw = phase("PBXFrameworksBuildPhase", "ui", [])
ph_ui_res = phase("PBXResourcesBuildPhase", "ui", [])

# --- build configurations
proj_id = oid("project")
def cfg(name, tag, settings):
    i = oid(f"cfg:{tag}:{name}")
    body = "".join(f"\t\t\t\t{k} = {v};\n" for k, v in settings.items())
    add(i, name, f'isa = XCBuildConfiguration; buildSettings = {{\n{body}\t\t\t}}; name = {name};')
    return i
def cfglist(tag, cfgs, comment):
    i = oid("cfglist:" + tag)
    add(i, comment, 'isa = XCConfigurationList; buildConfigurations = (\n' + "".join(f"\t\t\t\t{c},\n" for c in cfgs) + '\t\t\t); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release;')
    return i

common = {
    "ALWAYS_SEARCH_USER_PATHS": "NO", "CLANG_ENABLE_MODULES": "YES", "CLANG_ENABLE_OBJC_ARC": "YES",
    "COPY_PHASE_STRIP": "NO", "ENABLE_STRICT_OBJC_MSGSEND": "YES", "GCC_NO_COMMON_BLOCKS": "YES",
    "IPHONEOS_DEPLOYMENT_TARGET": "17.0", "SDKROOT": "iphoneos", "SWIFT_VERSION": "5.0", "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
}
dbg = dict(common, **{"DEBUG_INFORMATION_FORMAT": "dwarf", "ENABLE_TESTABILITY": "YES", "GCC_OPTIMIZATION_LEVEL": "0",
    "ONLY_ACTIVE_ARCH": "YES", "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG", "SWIFT_OPTIMIZATION_LEVEL": q("-Onone"), "MTL_ENABLE_DEBUG_INFO": "INCLUDE_SOURCE"})
rel = dict(common, **{"DEBUG_INFORMATION_FORMAT": q("dwarf-with-dsym"), "ENABLE_NS_ASSERTIONS": "NO", "SWIFT_COMPILATION_MODE": "wholemodule", "VALIDATE_PRODUCT": "YES"})
pc = [cfg("Debug", "proj", dbg), cfg("Release", "proj", rel)]
pl = cfglist("proj", pc, 'Build configuration list for PBXProject "IELTS30D"')

app_common = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon", "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    "CODE_SIGN_STYLE": "Automatic", "CURRENT_PROJECT_VERSION": "1", "DEVELOPMENT_TEAM": q(""),
    "ENABLE_PREVIEWS": "YES", "GENERATE_INFOPLIST_FILE": "YES",
    "INFOPLIST_KEY_CFBundleDisplayName": q("خطوتي"),
    "INFOPLIST_KEY_LSApplicationCategoryType": q("public.app-category.education"),
    "INFOPLIST_KEY_NSMicrophoneUsageDescription": q(MIC),
    "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES", "INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents": "YES",
    "INFOPLIST_KEY_UILaunchScreen_Generation": "YES",
    "INFOPLIST_KEY_UISupportedInterfaceOrientations": q("UIInterfaceOrientationPortrait"),
    "LD_RUNPATH_SEARCH_PATHS": q("$(inherited) @executable_path/Frameworks"), "MARKETING_VERSION": "1.0",
    "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE_ID, "PRODUCT_NAME": q("$(TARGET_NAME)"), "SWIFT_EMIT_LOC_STRINGS": "YES",
    "TARGETED_DEVICE_FAMILY": q("1"), "SWIFT_VERSION": "5.0",
}
ac = [cfg("Debug", "app", app_common), cfg("Release", "app", app_common)]
al = cfglist("app", ac, 'Build configuration list for PBXNativeTarget "IELTS30D"')

unit_s = {"BUNDLE_LOADER": q("$(TEST_HOST)"), "CODE_SIGN_STYLE": "Automatic", "CURRENT_PROJECT_VERSION": "1", "DEVELOPMENT_TEAM": q(""),
    "GENERATE_INFOPLIST_FILE": "YES", "MARKETING_VERSION": "1.0", "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE_ID + ".tests",
    "PRODUCT_NAME": q("$(TARGET_NAME)"), "SWIFT_EMIT_LOC_STRINGS": "NO", "TARGETED_DEVICE_FAMILY": q("1"),
    "TEST_HOST": q("$(BUILT_PRODUCTS_DIR)/IELTS30D.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/IELTS30D"), "SWIFT_VERSION": "5.0"}
uc = [cfg("Debug", "unit", unit_s), cfg("Release", "unit", unit_s)]
ul = cfglist("unit", uc, 'Build configuration list for PBXNativeTarget "IELTS30DTests"')

ui_s = {"CODE_SIGN_STYLE": "Automatic", "CURRENT_PROJECT_VERSION": "1", "DEVELOPMENT_TEAM": q(""), "GENERATE_INFOPLIST_FILE": "YES",
    "MARKETING_VERSION": "1.0", "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE_ID + ".uitests", "PRODUCT_NAME": q("$(TARGET_NAME)"),
    "SWIFT_EMIT_LOC_STRINGS": "NO", "TARGETED_DEVICE_FAMILY": q("1"), "TEST_TARGET_NAME": "IELTS30D", "SWIFT_VERSION": "5.0"}
ic = [cfg("Debug", "ui", ui_s), cfg("Release", "ui", ui_s)]
il = cfglist("ui", ic, 'Build configuration list for PBXNativeTarget "IELTS30DUITests"')

# --- targets
t_app, t_unit, t_ui = oid("target:app"), oid("target:unit"), oid("target:ui")
def proxy(tag, target):
    i = oid("proxy:" + tag)
    add(i, "PBXContainerItemProxy", f'isa = PBXContainerItemProxy; containerPortal = {proj_id}; proxyType = 1; remoteGlobalIDString = {target}; remoteInfo = IELTS30D;')
    return i
def dep(tag, target, px):
    i = oid("dep:" + tag)
    add(i, "PBXTargetDependency", f'isa = PBXTargetDependency; target = {target}; targetProxy = {px};')
    return i
dep_unit = dep("unit", t_app, proxy("unit", t_app)); dep_ui = dep("ui", t_app, proxy("ui", t_app))

def target(i, name, ptype, prod, cl, phases, deps=()):
    add(i, name, f'isa = PBXNativeTarget; buildConfigurationList = {cl}; buildPhases = (\n' + "".join(f"\t\t\t\t{p},\n" for p in phases) +
        '\t\t\t); buildRules = (\n\t\t\t); dependencies = (\n' + "".join(f"\t\t\t\t{d},\n" for d in deps) +
        f'\t\t\t); name = {name}; productName = {name}; productReference = {prod}; productType = {q(ptype)};')
target(t_app, "IELTS30D", "com.apple.product-type.application", prod_app, al, [ph_app_src, ph_app_fw, ph_app_res])
target(t_unit, "IELTS30DTests", "com.apple.product-type.bundle.unit-test", prod_unit, ul, [ph_unit_src, ph_unit_fw, ph_unit_res], [dep_unit])
target(t_ui, "IELTS30DUITests", "com.apple.product-type.bundle.ui-testing", prod_ui, il, [ph_ui_src, ph_ui_fw, ph_ui_res], [dep_ui])

add(proj_id, "Project object", f'isa = PBXProject; attributes = {{\n\t\t\t\tBuildIndependentTargetsInParallel = 1;\n\t\t\t\tLastSwiftUpdateCheck = 1500;\n\t\t\t\tLastUpgradeCheck = 1500;\n\t\t\t\tTargetAttributes = {{\n\t\t\t\t\t{t_app} = {{CreatedOnToolsVersion = 15.0;}};\n\t\t\t\t\t{t_unit} = {{CreatedOnToolsVersion = 15.0; TestTargetID = {t_app};}};\n\t\t\t\t\t{t_ui} = {{CreatedOnToolsVersion = 15.0; TestTargetID = {t_app};}};\n\t\t\t\t}};\n\t\t\t}}; buildConfigurationList = {pl}; compatibilityVersion = "Xcode 14.0"; developmentRegion = ar; hasScannedForEncodings = 0; knownRegions = (\n\t\t\t\tar,\n\t\t\t\ten,\n\t\t\t\tBase,\n\t\t\t); mainGroup = {g_main}; productRefGroup = {g_prod}; projectDirPath = ""; projectRoot = ""; targets = (\n\t\t\t\t{t_app},\n\t\t\t\t{t_unit},\n\t\t\t\t{t_ui},\n\t\t\t);')

order = ["PBXBuildFile", "PBXContainerItemProxy", "PBXFileReference", "PBXFrameworksBuildPhase", "PBXGroup", "PBXNativeTarget", "PBXProject", "PBXResourcesBuildPhase", "PBXSourcesBuildPhase", "PBXTargetDependency", "XCBuildConfiguration", "XCConfigurationList"]
out = ["// !$*UTF8*$!", "{", "\tarchiveVersion = 1;", "\tclasses = {", "\t};", "\tobjectVersion = 56;", "\tobjects = {", ""]
for kind in order:
    sel = [o for o in objs if f"isa = {kind};" in o[2]]
    if not sel: continue
    out.append(f"/* Begin {kind} section */")
    for i, c, b in sorted(sel, key=lambda o: o[0]):
        out.append(f"\t\t{i} /* {c} */ = {{{b}}};")
    out.append(f"/* End {kind} section */\n")
out += ["\t};", f"\trootObject = {proj_id} /* Project object */;", "}", ""]

proj_dir = os.path.join(ROOT, "IELTS30D.xcodeproj")
os.makedirs(os.path.join(proj_dir, "xcshareddata", "xcschemes"), exist_ok=True)
open(os.path.join(proj_dir, "project.pbxproj"), "w", encoding="utf-8").write("\n".join(out))

scheme = f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "1500" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{t_app}" BuildableName = "IELTS30D.app" BlueprintName = "IELTS30D" ReferencedContainer = "container:IELTS30D.xcodeproj"></BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">
      <Testables>
         <TestableReference skipped = "NO">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{t_unit}" BuildableName = "IELTS30DTests.xctest" BlueprintName = "IELTS30DTests" ReferencedContainer = "container:IELTS30D.xcodeproj"></BuildableReference>
         </TestableReference>
         <TestableReference skipped = "NO">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{t_ui}" BuildableName = "IELTS30DUITests.xctest" BlueprintName = "IELTS30DUITests" ReferencedContainer = "container:IELTS30D.xcodeproj"></BuildableReference>
         </TestableReference>
      </Testables>
   </TestAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{t_app}" BuildableName = "IELTS30D.app" BlueprintName = "IELTS30D" ReferencedContainer = "container:IELTS30D.xcodeproj"></BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{t_app}" BuildableName = "IELTS30D.app" BlueprintName = "IELTS30D" ReferencedContainer = "container:IELTS30D.xcodeproj"></BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction buildConfiguration = "Debug"></AnalyzeAction>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES"></ArchiveAction>
</Scheme>
'''
open(os.path.join(proj_dir, "xcshareddata", "xcschemes", "IELTS30D.xcscheme"), "w", encoding="utf-8").write(scheme)
print("generated", len(objs), "objects; bundle id", BUNDLE_ID)
