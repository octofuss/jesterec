"""Writes jesterec.xcodeproj/project.pbxproj (Xcode 16+ format with a synchronized source folder,
so every file inside jesterec/ is picked up automatically)."""
import hashlib, os
def oid(name): return hashlib.md5(name.encode()).hexdigest()[:24].upper()
P = {k: oid(k) for k in ['product','rootgroup','frameworks','maingroup','products','target','targetcfg','sources','resources','project','projectcfg','pDebug','pRelease','tDebug','tRelease']}

common_project = """				ALWAYS_SEARCH_USER_PATHS = NO;
				ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;
				CLANG_ANALYZER_NONNULL = YES;
				CLANG_CXX_LANGUAGE_STANDARD = "gnu++20";
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				CLANG_ENABLE_OBJC_WEAK = YES;
				COPY_PHASE_STRIP = NO;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				ENABLE_USER_SCRIPT_SANDBOXING = YES;
				GCC_C_LANGUAGE_STANDARD = gnu17;
				GCC_NO_COMMON_BLOCKS = YES;
				LOCALIZATION_PREFERS_STRING_CATALOGS = YES;
				MACOSX_DEPLOYMENT_TARGET = 15.0;
				MTL_FAST_MATH = YES;
				SDKROOT = macosx;
"""
def proj_cfg(name, debug):
    extra = """				DEBUG_INFORMATION_FORMAT = dwarf;
				ENABLE_TESTABILITY = YES;
				GCC_DYNAMIC_NO_PIC = NO;
				GCC_OPTIMIZATION_LEVEL = 0;
				GCC_PREPROCESSOR_DEFINITIONS = (
					"DEBUG=1",
					"$(inherited)",
				);
				MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
				ONLY_ACTIVE_ARCH = YES;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
""" if debug else """				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				ENABLE_NS_ASSERTIONS = NO;
				MTL_ENABLE_DEBUG_INFO = NO;
				SWIFT_COMPILATION_MODE = wholemodule;
"""
    return f"""		{P['pDebug' if debug else 'pRelease']} /* {name} */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
{common_project}{extra}			}};
			name = {name};
		}};
"""
target_settings = """				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				CODE_SIGN_IDENTITY = "-";
				CODE_SIGN_STYLE = Manual;
				COMBINE_HIDPI_IMAGES = YES;
				CURRENT_PROJECT_VERSION = 1;
				ENABLE_APP_SANDBOX = NO;
				ENABLE_HARDENED_RUNTIME = NO;
				ENABLE_PREVIEWS = YES;
				GENERATE_INFOPLIST_FILE = YES;
				INFOPLIST_KEY_CFBundleDisplayName = jesterec;
				INFOPLIST_KEY_LSApplicationCategoryType = "public.app-category.music";
				INFOPLIST_KEY_LSUIElement = YES;
				INFOPLIST_KEY_NSHumanReadableCopyright = "";
				INFOPLIST_KEY_NSMicrophoneUsageDescription = "jesterec records your microphone or audio interface only when you pick it as a source.";
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/../Frameworks",
				);
				MACOSX_DEPLOYMENT_TARGET = 15.0;
				MARKETING_VERSION = 1.2;
				PRODUCT_BUNDLE_IDENTIFIER = com.jester.jesterec;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = NO;
				SWIFT_VERSION = 5.0;
"""
def tgt_cfg(name, debug):
    return f"""		{P['tDebug' if debug else 'tRelease']} /* {name} */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
{target_settings}			}};
			name = {name};
		}};
"""
txt = f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 77;
	objects = {{

/* Begin PBXFileReference section */
		{P['product']} /* jesterec.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = jesterec.app; sourceTree = BUILT_PRODUCTS_DIR; }};
/* End PBXFileReference section */

/* Begin PBXFileSystemSynchronizedRootGroup section */
		{P['rootgroup']} /* jesterec */ = {{
			isa = PBXFileSystemSynchronizedRootGroup;
			path = jesterec;
			sourceTree = "<group>";
		}};
/* End PBXFileSystemSynchronizedRootGroup section */

/* Begin PBXFrameworksBuildPhase section */
		{P['frameworks']} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		{P['maingroup']} = {{
			isa = PBXGroup;
			children = (
				{P['rootgroup']} /* jesterec */,
				{P['products']} /* Products */,
			);
			sourceTree = "<group>";
		}};
		{P['products']} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{P['product']} /* jesterec.app */,
			);
			name = Products;
			sourceTree = "<group>";
		}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{P['target']} /* jesterec */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {P['targetcfg']} /* Build configuration list for PBXNativeTarget "jesterec" */;
			buildPhases = (
				{P['sources']} /* Sources */,
				{P['frameworks']} /* Frameworks */,
				{P['resources']} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			fileSystemSynchronizedGroups = (
				{P['rootgroup']} /* jesterec */,
			);
			name = jesterec;
			packageProductDependencies = (
			);
			productName = jesterec;
			productReference = {P['product']} /* jesterec.app */;
			productType = "com.apple.product-type.application";
		}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		{P['project']} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 2600;
				LastUpgradeCheck = 2600;
				TargetAttributes = {{
					{P['target']} = {{
						CreatedOnToolsVersion = 26.0;
					}};
				}};
			}};
			buildConfigurationList = {P['projectcfg']} /* Build configuration list for PBXProject "jesterec" */;
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				Base,
			);
			mainGroup = {P['maingroup']};
			minimizedProjectReferenceProxies = 1;
			preferredProjectObjectVersion = 77;
			productRefGroup = {P['products']} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{P['target']} /* jesterec */,
			);
		}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		{P['resources']} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{P['sources']} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
{proj_cfg('Debug', True)}{proj_cfg('Release', False)}{tgt_cfg('Debug', True)}{tgt_cfg('Release', False)}/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		{P['projectcfg']} /* Build configuration list for PBXProject "jesterec" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{P['pDebug']} /* Debug */,
				{P['pRelease']} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{P['targetcfg']} /* Build configuration list for PBXNativeTarget "jesterec" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{P['tDebug']} /* Debug */,
				{P['tRelease']} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
/* End XCConfigurationList section */
	}};
	rootObject = {P['project']} /* Project object */;
}}
"""
os.makedirs('jesterec.xcodeproj', exist_ok=True)
open('jesterec.xcodeproj/project.pbxproj', 'w').write(txt)
print('project.pbxproj written', len(txt), 'bytes')
