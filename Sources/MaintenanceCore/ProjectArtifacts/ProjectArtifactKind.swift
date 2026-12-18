import Foundation

/// A kind of rebuildable build output found in a developer project (`.projectArtifacts`).
/// A folder is only recognized with evidence next to it; its name alone is never enough.
enum ProjectArtifactKind: String, Sendable, CaseIterable {
    case nodeModules
    case swiftPackageBuild
    case cargoTarget
    case dotnetBin
    case dotnetObj
    case gradleBuild
    case gradleProjectCache

    // MARK: Constants

    /// Project files that mark a .NET project or solution folder.
    static let dotnetProjectExtensions: Set<String> = ["csproj", "fsproj", "vbproj", "sln"]
    /// Gradle build scripts that mark a Gradle project folder.
    static let gradleBuildScripts: Set<String> = ["build.gradle", "build.gradle.kts"]
    /// Cargo writes this tag into every `target` folder it owns.
    static let cargoCacheTag = "CACHEDIR.TAG"

    // MARK: Presentation

    /// The artifact folder's name inside the project root.
    var folderName: String {
        switch self {
        case .nodeModules: "node_modules"
        case .swiftPackageBuild: ".build"
        case .cargoTarget: "target"
        case .dotnetBin: "bin"
        case .dotnetObj: "obj"
        case .gradleBuild: "build"
        case .gradleProjectCache: ".gradle"
        }
    }

    /// Short label shown after the project name, e.g. "target (Rust)".
    var label: String {
        switch self {
        case .nodeModules: "node_modules"
        case .swiftPackageBuild: ".build (SwiftPM)"
        case .cargoTarget: "target (Rust)"
        case .dotnetBin: "bin (.NET)"
        case .dotnetObj: "obj (.NET)"
        case .gradleBuild: "build (Gradle)"
        case .gradleProjectCache: ".gradle (Gradle)"
        }
    }

    // MARK: Detection

    /// The kind of `folder` when the evidence in its parent folder (or in itself, for Cargo) confirms it.
    /// `siblingNames` are the names of the entries next to `folder`.
    static func detect(
        _ folder: URL, siblingNames: Set<String>, inspector: CleanupFileInspector
    ) -> ProjectArtifactKind? {
        switch folder.lastPathComponent {
        case "node_modules":
            return siblingNames.contains("package.json") ? .nodeModules : nil
        case ".build":
            return siblingNames.contains("Package.swift") ? .swiftPackageBuild : nil
        case "target":
            let tagged = inspector.isRegularFile(folder.appendingPathComponent(cargoCacheTag))
            return tagged || siblingNames.contains("Cargo.toml") ? .cargoTarget : nil
        case "bin":
            return hasDotnetProject(siblingNames) ? .dotnetBin : nil
        case "obj":
            return hasDotnetProject(siblingNames) ? .dotnetObj : nil
        case "build":
            return hasGradleScript(siblingNames) ? .gradleBuild : nil
        case ".gradle":
            return hasGradleScript(siblingNames) ? .gradleProjectCache : nil
        default:
            return nil
        }
    }

    private static func hasDotnetProject(_ names: Set<String>) -> Bool {
        names.contains { name in
            dotnetProjectExtensions.contains((name as NSString).pathExtension.lowercased())
        }
    }

    private static func hasGradleScript(_ names: Set<String>) -> Bool {
        !names.isDisjoint(with: gradleBuildScripts)
    }
}
