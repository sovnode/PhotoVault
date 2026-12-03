import Testing
import Foundation
import ImageIO
import SQLite3
import UniformTypeIdentifiers
@testable import PhotoVaultCore

extension TestVault {
    /// A real JPEG whose XMP carries `keywords` in `dc:subject` and `records` in
    /// PhotoVault's `pv:classifications` — what the tag writer will produce, and
    /// what another app's keywords look like.
    @discardableResult
    func writeTaggedImage(_ relPath: String, keywords: [String], records: [ToolRecord] = [], seed: Double = 0.5) throws -> URL {
        let url = photos.appendingPathComponent(relPath)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let source = CGImageSourceCreateWithData(try TestVault.jpegData(size: 64, seed: seed) as CFData, nil)!
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
        let metadata = CGImageMetadataCreateMutable()
        var error: Unmanaged<CFError>?
        CGImageMetadataRegisterNamespaceForPrefix(metadata, PhotoVaultXMP.namespace as CFString,
                                                  PhotoVaultXMP.prefix as CFString, &error)
        if !keywords.isEmpty {
            let subject = CGImageMetadataTagCreate("http://purl.org/dc/elements/1.1/" as CFString, "dc" as CFString,
                                                   "subject" as CFString, .arrayUnordered, keywords as CFArray)!
            CGImageMetadataSetTagWithPath(metadata, nil, "dc:subject" as CFString, subject)
        }
        if !records.isEmpty {
            let tag = CGImageMetadataTagCreate(PhotoVaultXMP.namespace as CFString, PhotoVaultXMP.prefix as CFString,
                                               PhotoVaultXMP.classifications as CFString, .arrayUnordered,
                                               records.map(\.line) as CFArray)!
            CGImageMetadataSetTagWithPath(metadata, nil, "pv:classifications" as CFString, tag)
        }
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImageAndMetadata(dest, image, metadata, nil)
        guard CGImageDestinationFinalize(dest) else { throw VaultError.packCorrupt("couldn't write \(relPath)") }
        return url
    }
}

@Suite("Tag names and records")
struct TagNameTests {
    @Test func keysIgnoreCaseUnderscoresAndSpacing() {
        #expect(TagKey.key("Blonde_Hair") == "blonde hair")
        #expect(TagKey.key("  blonde   hair ") == "blonde hair")
        #expect(TagKey.key("6+boys") == "6+boys")
    }

    @Test func displayKeepsEmoticonUnderscores() {
        #expect(TagKey.display("blonde_hair") == "blonde hair")
        #expect(TagKey.display("star_(sky)") == "star (sky)")
        #expect(TagKey.display("^_^") == "^_^")
        #expect(TagKey.display(":d") == ":d")
    }

    @Test func recordsRoundTripAndTolerateMessyInput() throws {
        let date = Date(timeIntervalSince1970: 1_791_000_000)
        let record = ToolRecord(prefix: "sg", tool: "SigLIP 2", version: "1", date: date)
        #expect(record.line == "prefix=sg; tool=SigLIP 2; version=1; date=2026-10-03T04:00:00Z")
        #expect(ToolRecord(parsing: record.line) == record)
        let messy = try #require(ToolRecord(parsing: "  tool = OtherTagger ;prefix=ext;extra=1;; "))
        #expect(messy.prefix == "ext" && messy.tool == "OtherTagger" && messy.version == nil && messy.date == nil)
        #expect(ToolRecord(parsing: "tool=SigLIP 2") == nil, "a record needs a prefix")
        #expect(ToolRecord(parsing: "prefix=Jt!") == nil, "prefixes are lower-case letters and digits")
        #expect(ToolRecord(parsing: "prefix=SG")?.prefix == "sg", "read case-insensitively")
    }

    @Test func keywordsAreSortedBySource() {
        let file = FileTags(keywords: ["child", "sg:beach", "ext:sea", "place: Paris", "SG:Boat", " ", "child", "sg:"],
                            records: [ToolRecord(prefix: "ext", tool: "OtherTagger")])
        let tags = TagSources.split(file)
        #expect(tags.map { "\($0.source)|\($0.name)" } == [
            "manual|child", "sg|beach", "ext|sea", "manual|place: Paris", "sg|Boat", "manual|sg:",
        ])
    }

    @Test func anUndeclaredPrefixIsAPersonsOwnKeyword() {
        let tags = TagSources.split(FileTags(keywords: ["ext:sea"]))
        #expect(tags.map(\.source) == ["manual"])
        #expect(tags.first?.name == "ext:sea", "kept exactly as written")
    }
}

@Suite("Tag reader", .serialized)
struct TagReaderTests {
    let vault: TestVault
    init() throws { vault = try TestVault() }

    @Test func readsXMPKeywordsAndPhotoVaultRecords() throws {
        let record = ToolRecord(prefix: "sg", tool: "SigLIP 2", version: "1", date: Date(timeIntervalSince1970: 1_791_000_000))
        let url = try vault.writeTaggedImage("a.jpg", keywords: ["child", "sg:beach"], records: [record])
        let tags = try #require(TagReader.read(url: url))
        #expect(Set(tags.keywords) == ["child", "sg:beach"])
        #expect(tags.records == [record])
    }

    @Test func fallsBackToIPTCKeywords() throws {
        let url = vault.photos.appendingPathComponent("iptc.jpg")
        let source = CGImageSourceCreateWithData(try TestVault.jpegData(size: 64, seed: 0.3) as CFData, nil)!
        let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, CGImageSourceCreateImageAtIndex(source, 0, nil)!, [
            kCGImagePropertyIPTCDictionary: [kCGImagePropertyIPTCKeywords: ["lake", "dog"]]
        ] as CFDictionary)
        #expect(CGImageDestinationFinalize(dest))
        #expect(Set(try #require(TagReader.read(url: url)).keywords) == ["lake", "dog"])
    }

    @Test func aPhotoWithoutKeywordsHasNone() throws {
        let tags = try #require(TagReader.read(url: try vault.writeImage("plain.jpg")))
        #expect(tags.keywords.isEmpty && tags.records.isEmpty)
    }

    @Test func anUnreadableFileIsNil() throws {
        #expect(TagReader.read(url: try vault.writeJunk("junk.jpg")) == nil)
    }
}

@Suite("Tag groups file")
struct TagGroupsTests {
    /// The vault's own file is hidden; a visible one from before 1.3.0 still
    /// counts until the vault scripts rename it; the app's copy comes last.
    @Test func theVaultsHiddenFileComesFirst() async throws {
        let vault = try TestVault()
        let store = try Store(root: vault.root)
        let fallback = vault.root.appendingPathComponent("app-copy.txt")
        try "[App]\nboat\n".write(to: fallback, atomically: true, encoding: .utf8)
        #expect(await store.tagGroups(fallback: fallback).names == ["App"])
        try "[Old]\nboat\n".write(to: vault.root.appendingPathComponent("Tag Groups.txt"), atomically: true, encoding: .utf8)
        #expect(await store.tagGroups(fallback: fallback).names == ["Old"])
        try "[Hidden]\nboat\n".write(to: vault.root.appendingPathComponent(".Tag Groups.txt"), atomically: true, encoding: .utf8)
        #expect(await store.tagGroups(fallback: fallback).names == ["Hidden"])
        await store.close()
    }

    @Test func parsesGroupsInOrderIgnoringCommentsAndCase() {
        let groups = TagGroups(text: """
            # a comment
            [Nature]
            Beach
            blonde_hair

            [People]
            child
            beach
            [Nature]
            lake
            """)
        #expect(groups.names == ["Nature", "People"])
        #expect(groups.members["Nature"] == ["beach", "blonde hair", "lake"])
        #expect(groups.groups(of: "beach") == ["Nature", "People"], "a tag can be in two groups")
        #expect(groups.groups(of: TagKey.key("Blonde Hair")) == ["Nature"])
        #expect(groups.groups(of: "tractor") == [TagGroups.other])
    }

    /// The groups in the shipped file.
    @Test func theShippedFileSortsSigLIPsTags() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("Resources").appendingPathComponent("Tag Groups.txt")
        let groups = try TagGroups(url: file)
        #expect(groups.names.count == 23)
        #expect(groups.names.first == "People")
        #expect(groups.groups(of: "man") == ["People"])
        #expect(groups.groups(of: "dog") == ["Animals"])
        #expect(groups.groups(of: "hiking trail") == ["Nature and outdoors"])
        #expect(groups.groups(of: "hat") == ["Clothing", "Hats and headwear"], "a tag can be in two groups")
        // SigLIP 2's 900, some of them in two groups.
        #expect(groups.members.values.reduce(0) { $0 + $1.count } == 947)
    }

    /// Every one of SigLIP 2's tags is in a group, and the same group as in its
    /// tag list.
    @Test func everySigLIPTagHasItsGroup() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let groups = try TagGroups(url: root.appendingPathComponent("Resources/Tag Groups.txt"))
        let vocabulary = try TagGroups(text: String(contentsOf: root.appendingPathComponent("Scripts/siglip/vocabulary.txt"), encoding: .utf8)
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.split(separator: "=", maxSplits: 1).first.map(String.init) ?? "" }
            .joined(separator: "\n"))
        var count = 0
        for name in vocabulary.names {
            for key in vocabulary.members[name] ?? [] {
                #expect(groups.groups(of: key).contains(name), "\(key) under \(name)")
                count += 1
            }
        }
        #expect(count == 900)
    }
}
@Suite("Smart albums from tag rules", .serialized)
struct TagRuleTests {
    let vault: TestVault
    init() throws { vault = try TestVault() }

    @Test func aClickCyclesIncludeExcludeOffAndKeepsOrder() {
        var rules = TagRules()
        rules.cycle(.tag, "beach")
        rules.cycle(.group, "Weather")
        rules.cycle(.tag, "boat")
        #expect(rules.items.map(\.name) == ["beach", "Weather", "boat"])
        rules.cycle(.group, "Weather")
        #expect(rules.state(.group, "Weather") == .exclude)
        #expect(rules.items.map(\.name) == ["beach", "Weather", "boat"], "changing a state keeps its place")
        rules.cycle(.group, "Weather")
        #expect(rules.state(.group, "Weather") == nil)
        #expect(rules.items.map(\.name) == ["beach", "boat"])
    }

    @Test func noRulesMeansEveryPhoto() {
        #expect(TagRules().sql(groups: TagGroups(text: "")) == nil)
    }

    /// Photos: a = beach boat, b = beach lake, c = lake, d = beach rain, e = no tags.
    private func catalogWithPhotos() throws -> Catalog {
        let catalog = try Catalog(url: vault.catalogFile)
        let tags: [String: [String]] = ["a": ["beach", "boat"], "b": ["beach", "lake"], "c": ["lake"], "d": ["beach", "rain"], "e": []]
        try catalog.transaction {
            for name in tags.keys.sorted() {
                let id = try catalog.upsertPhoto(PhotoItem(relPath: "Photos/\(name).jpg", mtime: 1))
                try catalog.setFileTags(photoID: id, tags: tags[name]!.map { FileTag(source: "sg", name: $0) }, records: [], fileMtime: 1)
            }
        }
        return catalog
    }

    private func names(_ catalog: Catalog, _ rules: TagRules, _ groups: String = "[Nature]\nbeach\nlake\n[Weather]\nrain\n") throws -> [String] {
        let id = try catalog.createSmartAlbum(name: "Test", rules: rules)
        defer { try? catalog.deleteSmartAlbum(id: id) }
        return try catalog.items(scope: .smart(id), filter: .all, sort: .name, groups: TagGroups(text: groups))
            .map { ($0.relPath as NSString).lastPathComponent.replacingOccurrences(of: ".jpg", with: "") }
    }

    @Test func includeAllAndAnyNarrowAndWiden() throws {
        let catalog = try catalogWithPhotos()
        defer { catalog.closeCleanly() }
        let both = [TagRules.Item(kind: .tag, name: "beach", state: .include), .init(kind: .tag, name: "lake", state: .include)]
        #expect(try names(catalog, TagRules(items: both, include: .all)) == ["b"])
        #expect(try names(catalog, TagRules(items: both, include: .any)) == ["a", "b", "c", "d"])
    }

    @Test func excludeAnyAndAllHide() throws {
        let catalog = try catalogWithPhotos()
        defer { catalog.closeCleanly() }
        let out = [TagRules.Item(kind: .tag, name: "boat", state: .exclude), .init(kind: .tag, name: "beach", state: .exclude)]
        #expect(try names(catalog, TagRules(items: out, exclude: .any)) == ["c", "e"])
        #expect(try names(catalog, TagRules(items: out, exclude: .all)) == ["b", "c", "d", "e"], "only photos with both are hidden")
    }

    @Test func groupsCountAsOneItemAndFollowTheFile() throws {
        let catalog = try catalogWithPhotos()
        defer { catalog.closeCleanly() }
        let rules = TagRules(items: [.init(kind: .tag, name: "beach", state: .include), .init(kind: .group, name: "Weather", state: .exclude)])
        #expect(try names(catalog, rules) == ["a", "b"], "the Weather group hides the rainy photo")
        #expect(try names(catalog, rules, "[Weather]\nboat\n") == ["b", "d"], "an edited Tag Groups.txt changes what the group means")
        let nature = TagRules(items: [.init(kind: .group, name: "Nature", state: .include)])
        #expect(try names(catalog, nature) == ["a", "b", "c", "d"])
    }

    @Test func otherMeansTagsInNoGroup() throws {
        let catalog = try catalogWithPhotos()
        defer { catalog.closeCleanly() }
        let other = TagRules(items: [.init(kind: .group, name: TagGroups.other, state: .include)])
        #expect(try names(catalog, other) == ["a"], "boat is in no group")
    }

    @Test func rulesAreSavedRenamedAndOldAlbumsStillWork() throws {
        let catalog = try catalogWithPhotos()
        defer { catalog.closeCleanly() }
        let id = try catalog.createSmartAlbum(name: "Lakes", rules: TagRules(items: [.init(kind: .tag, name: "lake", state: .include)]))
        try catalog.updateSmartAlbum(id: id, name: "Lakes and boats",
                                     rules: TagRules(items: [.init(kind: .tag, name: "lake", state: .include), .init(kind: .tag, name: "boat", state: .include)], include: .any))
        let saved = try #require(try catalog.smartAlbum(id: id))
        #expect(saved.name == "Lakes and boats")
        #expect(saved.rules?.include == .any && saved.rules?.items.count == 2)
        #expect(try catalog.items(scope: .smart(id), filter: .all, sort: .name).count == 3)

        let old = try catalog.createSmartAlbum(name: "Old", predicate: "p.rel_path = 'Photos/e.jpg'")
        #expect(try catalog.smartAlbum(id: old)?.rules == nil, "a predicate album has no rules to edit")
        #expect(try catalog.items(scope: .smart(old), filter: .all).map(\.relPath) == ["Photos/e.jpg"])
    }
}
