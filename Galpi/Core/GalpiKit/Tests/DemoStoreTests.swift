//
//  DemoStoreTests.swift
//  GalpiKitTests
//
//  Created by euijjang97 on 12/9/26.
//

import Testing

@testable import GalpiKit

#if DEBUG
struct DemoStoreTests {

    @Test func demoOnUsesDemoStoreFile() {
        #expect(GalpiModelContainer.storeFileName(demo: true) == "Galpi.demo.store")
    }

    @Test func demoOffUsesDefaultStoreFile() {
        #expect(GalpiModelContainer.storeFileName(demo: false) == GalpiConstants.storeFileName)
    }
}
#endif
