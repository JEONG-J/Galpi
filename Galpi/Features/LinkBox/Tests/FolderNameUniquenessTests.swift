//
//  FolderNameUniquenessTests.swift
//  LinkBoxPresentationTests
//
//  Created by euijjang97 on 12/4/26.
//

import Foundation
import GalpiKit
import Testing

@Suite("폴더 이름 비교 키")
struct FolderNameKeyTests {

    @Test("대소문자를 가리지 않는다")
    func ignoresCase() {
        #expect(Folder.nameKey("Dev") == Folder.nameKey("dev"))
        #expect(Folder.nameKey("DEV") == Folder.nameKey("Dev"))
    }

    @Test("앞뒤 공백과 안쪽 연속 공백을 같은 것으로 본다")
    func normalizesWhitespace() {
        #expect(Folder.nameKey("  개발 글 ") == Folder.nameKey("개발 글"))
        #expect(Folder.nameKey("개발  글") == Folder.nameKey("개발 글"))
        #expect(Folder.nameKey("개발\n글") == Folder.nameKey("개발 글"))
    }

    @Test("한글 조합형(NFD)과 완성형(NFC)을 같은 것으로 본다")
    func normalizesHangulComposition() {
        let decomposed = "개발".decomposedStringWithCanonicalMapping
        // Swift 의 `==` 는 정규 동등성을 이미 보므로, 분해된 입력인지는 스칼라 수로 확인한다.
        #expect(decomposed.unicodeScalars.count > "개발".unicodeScalars.count)
        #expect(Folder.nameKey(decomposed) == Folder.nameKey("개발"))
    }

    @Test("발음 구별 기호는 구분한다")
    func keepsDiacritics() {
        #expect(Folder.nameKey("café") != Folder.nameKey("cafe"))
    }

    @Test("서로 다른 이름은 다른 키를 받는다")
    func differentNamesDiffer() {
        #expect(Folder.nameKey("개발") != Folder.nameKey("개발 글"))
    }
}

@MainActor
@Suite("폴더 이름 유일성")
struct FolderNameUniquenessTests {

    private func makeUseCase() throws -> (DefaultManageFolderUseCase, any LinkRepository) {
        let repository = SwiftDataLinkRepository(
            container: try GalpiModelContainer.makeInMemory()
        )
        let suiteName = "galpi.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let useCase = DefaultManageFolderUseCase(
            repository: repository,
            settings: GalpiSettings(defaults: defaults)
        )
        return (useCase, repository)
    }

    @Test("같은 이름으로 또 만들면 거절한다")
    func refusesDuplicateName() throws {
        let (useCase, repository) = try makeUseCase()
        _ = try useCase.create(name: "개발 아티클", color: .blue, iconName: "folder")

        #expect(throws: ManageFolderError.self) {
            _ = try useCase.create(name: "  개발  아티클 ", color: .red, iconName: "book")
        }
        #expect(try repository.folders().count == 1)
    }

    @Test("대소문자만 다른 이름도 거절한다")
    func refusesCaseOnlyDuplicate() throws {
        let (useCase, repository) = try makeUseCase()
        _ = try useCase.create(name: "Dev", color: .blue, iconName: "folder")

        #expect(throws: ManageFolderError.self) {
            _ = try useCase.create(name: "dev", color: .blue, iconName: "folder")
        }
        #expect(try repository.folders().count == 1)
    }

    @Test("빈 이름은 거절한다")
    func refusesEmptyName() throws {
        let (useCase, repository) = try makeUseCase()

        #expect(throws: ManageFolderError.self) {
            _ = try useCase.create(name: "   ", color: .blue, iconName: "folder")
        }
        #expect(try repository.folders().isEmpty)
    }

    @Test("표시 이름은 사용자가 쓴 대로 남는다")
    func keepsDisplayNameAsTyped() throws {
        let (useCase, repository) = try makeUseCase()
        _ = try useCase.create(name: "  개발 아티클  ", color: .blue, iconName: "folder")

        #expect(try repository.folders().map(\.name) == ["개발 아티클"])
    }

    @Test("다른 이름이면 그대로 만들어진다")
    func createsDistinctNames() throws {
        let (useCase, repository) = try makeUseCase()
        _ = try useCase.create(name: "개발", color: .blue, iconName: "folder")
        _ = try useCase.create(name: "레시피", color: .green, iconName: "fork.knife")

        #expect(try repository.folders().count == 2)
    }

    @Test("다른 폴더가 쓰는 이름으로는 개명할 수 없다")
    func refusesRenameToExistingName() throws {
        let (useCase, repository) = try makeUseCase()
        _ = try useCase.create(name: "개발", color: .blue, iconName: "folder")
        let recipes = try useCase.create(name: "레시피", color: .green, iconName: "fork.knife")

        #expect(throws: ManageFolderError.self) {
            try useCase.rename(folderID: recipes, to: "개발")
        }
        #expect(try repository.folders().map(\.name).sorted() == ["개발", "레시피"])
    }

    @Test("빈 이름으로는 개명할 수 없다")
    func refusesEmptyRename() throws {
        let (useCase, repository) = try makeUseCase()
        let dev = try useCase.create(name: "개발", color: .blue, iconName: "folder")

        #expect(throws: ManageFolderError.self) {
            try useCase.rename(folderID: dev, to: "   ")
        }
        #expect(try repository.folders().map(\.name) == ["개발"])
    }

    @Test("개행만 붙여 넣은 이름도 빈 이름으로 본다 — 입력란 판정과 같은 기준이다")
    func refusesNewlineOnlyRename() throws {
        let (useCase, repository) = try makeUseCase()
        let dev = try useCase.create(name: "개발", color: .blue, iconName: "folder")

        #expect(throws: ManageFolderError.self) {
            try useCase.rename(folderID: dev, to: "\n\n")
        }
        #expect(try repository.folders().map(\.name) == ["개발"])
    }

    @Test("자기 이름의 대소문자만 바꾸는 개명은 통과한다")
    func allowsCaseOnlyRenameOfItself() throws {
        let (useCase, repository) = try makeUseCase()
        let dev = try useCase.create(name: "dev", color: .blue, iconName: "folder")

        try useCase.rename(folderID: dev, to: "Dev")
        #expect(try repository.folders().map(\.name) == ["Dev"])
    }
}
