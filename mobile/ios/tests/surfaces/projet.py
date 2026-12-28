#!/usr/bin/env python3
"""Engendre un projet Xcode de test d'interface, hors du dépôt : une seule cible, sans app hôte, qui pilote l'écran d'accueil du simulateur.
   python3 mobile/ios/tests/surfaces/projet.py <dossier>      écrit <dossier>/Surfaces.xcodeproj et dit son chemin
Il n'entre jamais dans App.xcodeproj. Les sources restent ici : corriger un geste ne demande pas de relancer ce script."""
import hashlib, pathlib, sys

here = pathlib.Path(__file__).resolve().parent
uid = lambda what: hashlib.md5(('surfaces:' + what).encode()).hexdigest()[:24].upper()
quote = lambda s: '"' + str(s).replace('\\', '\\\\').replace('"', '\\"') + '"'


def settings(name, values):
    lines = ''.join(f'\t\t\t\t{k} = {quote(v)};\n' for k, v in sorted(values.items()))
    return f'\t\t{uid(name)} /* Debug */ = {{\n\t\t\tisa = XCBuildConfiguration;\n\t\t\tbuildSettings = {{\n{lines}\t\t\t}};\n\t\t\tname = Debug;\n\t\t}};\n'


def configs(name):
    return (f'\t\t{uid(name + " liste")} = {{\n\t\t\tisa = XCConfigurationList;\n\t\t\tbuildConfigurations = (\n\t\t\t\t{uid(name)},\n\t\t\t);\n'
            '\t\t\tdefaultConfigurationIsVisible = 0;\n\t\t\tdefaultConfigurationName = Debug;\n\t\t};\n')


def project():
    files = sorted(here.glob('*.swift'))
    refs = ''.join(f'\t\t{uid(f.name)} /* {f.name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; name = {quote(f.name)}; path = {quote(f)}; sourceTree = "<absolute>"; }};\n' for f in files)
    built = ''.join(f'\t\t{uid(f.name + " source")} = {{isa = PBXBuildFile; fileRef = {uid(f.name)}; }};\n' for f in files)
    P, T, G, PG, S, F, R = (uid(x) for x in ('projet', 'cible', 'groupe', 'produits', 'sources', 'cadres', 'produit'))
    return f'''// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 56;
	objects = {{
{built}{refs}		{R} = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = Surfaces.xctest; sourceTree = BUILT_PRODUCTS_DIR; }};
		{G} = {{
			isa = PBXGroup;
			children = (
{''.join(f"				{uid(f.name)},{chr(10)}" for f in files)}				{PG},
			);
			sourceTree = "<group>";
		}};
		{PG} = {{
			isa = PBXGroup;
			children = (
				{R},
			);
			name = Products;
			sourceTree = "<group>";
		}};
		{S} = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{''.join(f"				{uid(f.name + ' source')},{chr(10)}" for f in files)}			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{F} = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
		{T} /* Surfaces */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {uid('cible reglages liste')};
			buildPhases = (
				{S},
				{F},
			);
			buildRules = (
			);
			dependencies = (
			);
			name = Surfaces;
			productName = Surfaces;
			productReference = {R};
			productType = "com.apple.product-type.bundle.ui-testing";
		}};
		{P} = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastUpgradeCheck = 2600;
			}};
			buildConfigurationList = {uid('projet reglages liste')};
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = fr;
			hasScannedForEncodings = 0;
			knownRegions = (
				fr,
				Base,
			);
			mainGroup = {G};
			productRefGroup = {PG};
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{T},
			);
		}};
{settings('projet reglages', {'SDKROOT': 'iphoneos', 'ONLY_ACTIVE_ARCH': 'YES', 'ENABLE_TESTABILITY': 'YES', 'SWIFT_OPTIMIZATION_LEVEL': '-Onone', 'CLANG_ENABLE_MODULES': 'YES', 'COMPILER_INDEX_STORE_ENABLE': 'NO'})}{settings('cible reglages', {
        'PRODUCT_NAME': '$(TARGET_NAME)', 'PRODUCT_BUNDLE_IDENTIFIER': 'coffee.wheres.recette.surfaces', 'GENERATE_INFOPLIST_FILE': 'YES',
        'IPHONEOS_DEPLOYMENT_TARGET': '17.0', 'SWIFT_VERSION': '5.0', 'TARGETED_DEVICE_FAMILY': '1', 'SUPPORTED_PLATFORMS': 'iphonesimulator',
        'CODE_SIGN_STYLE': 'Manual', 'CODE_SIGN_IDENTITY': '-', 'CODE_SIGNING_REQUIRED': 'NO', 'DEVELOPMENT_TEAM': '',
        'LD_RUNPATH_SEARCH_PATHS': '$(inherited) @executable_path/Frameworks @loader_path/Frameworks'})}{configs('projet reglages')}{configs('cible reglages')}	}};
	rootObject = {P};
}}
'''


def scheme():
    ref = f'''<BuildableReference BuildableIdentifier="primary" BlueprintIdentifier="{uid('cible')}" BuildableName="Surfaces.xctest" BlueprintName="Surfaces" ReferencedContainer="container:Surfaces.xcodeproj"/>'''
    return f'''<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion="2600" version="1.7">
  <BuildAction parallelizeBuildables="YES" buildImplicitDependencies="YES">
    <BuildActionEntries>
      <BuildActionEntry buildForTesting="YES" buildForRunning="NO" buildForProfiling="NO" buildForArchiving="NO" buildForAnalyzing="NO">{ref}</BuildActionEntry>
    </BuildActionEntries>
  </BuildAction>
  <TestAction buildConfiguration="Debug" selectedDebuggerIdentifier="" selectedLauncherIdentifier="Xcode.IDEFoundation.Launcher.PosixSpawn" shouldUseLaunchSchemeArgsEnv="NO">
    <Testables><TestableReference skipped="NO" parallelizable="NO">{ref}</TestableReference></Testables>
  </TestAction>
</Scheme>
'''


if __name__ == '__main__':
    if len(sys.argv) != 2: raise SystemExit(__doc__)
    home = pathlib.Path(sys.argv[1]).resolve()
    if here.parents[3] in [home, *home.parents]: raise SystemExit('Le projet engendré ne va pas dans le dépôt.')
    out = home / 'Surfaces.xcodeproj'
    schemes = out / 'xcshareddata/xcschemes'
    schemes.mkdir(parents=True, exist_ok=True)
    for path, text in ((out / 'project.pbxproj', project()), (schemes / 'Surfaces.xcscheme', scheme())):
        if not path.exists() or path.read_text() != text: path.write_text(text)  # inchangé : Xcode ne recompile pas
    print(out)
