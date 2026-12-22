import Foundation
import MCP
import Testing

@testable import macos_dict_mcp

private actor MockDictionaryService: DictionaryProviding {
  struct LookupCall: Equatable, Sendable {
    let term: String
    let dictionary: String?
    let maxResults: Int?
    let maxDefinitionChars: Int?
  }

  let dictionaries: [DictionaryInfo]
  let entries: [DictionaryEntry]
  var lastCall: LookupCall?

  init(
    dictionaries: [DictionaryInfo] = [
      DictionaryInfo(name: "Test Dict", identifier: "com.example.dict")
    ],
    entries: [DictionaryEntry] = [
      DictionaryEntry(
        headword: "apple",
        dictionary: "Test Dict",
        dictionaryIdentifier: "com.example.dict",
        definition: "A round fruit.",
        truncated: nil
      )
    ]
  ) {
    self.dictionaries = dictionaries
    self.entries = entries
  }

  func listDictionaries() async -> [DictionaryInfo] { dictionaries }

  func lookup(
    term: String,
    dictionary: String?,
    maxResults: Int?,
    maxDefinitionChars: Int?
  ) async throws -> [DictionaryEntry] {
    lastCall = LookupCall(
      term: term,
      dictionary: dictionary,
      maxResults: maxResults,
      maxDefinitionChars: maxDefinitionChars
    )
    if let dictionary,
      !dictionaries.contains(where: { $0.name == dictionary || $0.identifier == dictionary })
    {
      throw DictionaryError.unknownDictionary(dictionary)
    }
    var result = entries
    if let maxResults { result = Array(result.prefix(maxResults)) }
    if let maxDefinitionChars {
      result = result.map { entry in
        let (text, truncated) = truncateDefinition(entry.definition, maxChars: maxDefinitionChars)
        return DictionaryEntry(
          headword: entry.headword,
          dictionary: entry.dictionary,
          dictionaryIdentifier: entry.dictionaryIdentifier,
          definition: text,
          truncated: truncated ? true : nil
        )
      }
    }
    return result
  }
}

@Suite("DictionaryTools") struct DictionaryToolsTests {
  @Test("list_dictionaries returns dictionaries and rejects unexpected arguments")
  func listDictionariesValidation() async throws {
    let service = MockDictionaryService()

    let ok = try await handleListDictionaries(arguments: [:], service: service)
    #expect(ok.isError != true)
    #expect(ok.structuredContent != nil)

    let bad = try await handleListDictionaries(
      arguments: ["extra": .string("value")],
      service: service
    )
    #expect(bad.isError == true)
  }

  @Test("lookup_word treats null and whitespace dictionary as omitted")
  func lookupDictionaryNullAndEmpty() async throws {
    let service = MockDictionaryService()

    for value in [Value.null, .string(""), .string("   ")] {
      let result = try await handleLookupWord(
        arguments: ["term": .string(" apple "), "dictionary": value],
        service: service
      )
      #expect(result.isError != true)
      let call = await service.lastCall
      #expect(call?.term == "apple")
      #expect(call?.dictionary == nil)
    }
  }

  @Test("lookup_word rejects invalid argument types and ranges") func lookupInvalidArguments()
    async throws
  {
    let service = MockDictionaryService()

    let invalidCases: [[String: Value]] = [
      [:], ["term": .string("   ")], ["term": .int(123)],
      ["term": .string("apple"), "dictionary": .int(1)],
      ["term": .string("apple"), "max_results": .int(0)],
      ["term": .string("apple"), "max_results": .string("2")],
      ["term": .string("apple"), "max_definition_chars": .int(-1)],
      ["term": .string("apple"), "unknown": .string("x")],
    ]

    for args in invalidCases {
      let result = try await handleLookupWord(arguments: args, service: service)
      #expect(result.isError == true)
    }
  }

  @Test("lookup_word forwards max_results and max_definition_chars") func lookupLimits()
    async throws
  {
    let service = MockDictionaryService(entries: [
      DictionaryEntry(
        headword: "apple",
        dictionary: "Test Dict",
        dictionaryIdentifier: "com.example.dict",
        definition: "1234567890",
        truncated: nil
      ),
      DictionaryEntry(
        headword: "apple pie",
        dictionary: "Test Dict",
        dictionaryIdentifier: "com.example.dict",
        definition: "A pie made of apples.",
        truncated: nil
      ),
    ])

    let result = try await handleLookupWord(
      arguments: [
        "term": .string("apple"), "dictionary": .string("  com.example.dict  "),
        "max_results": .int(1), "max_definition_chars": .int(5),
      ],
      service: service
    )
    #expect(result.isError != true)
    let call = await service.lastCall
    #expect(call?.dictionary == "com.example.dict")
    #expect(call?.maxResults == 1)
    #expect(call?.maxDefinitionChars == 5)

    let results = result.structuredContent?.objectValue?["results"]?.arrayValue
    #expect(results?.count == 1)
    #expect(results?.first?.objectValue?["definition"]?.stringValue == "12345…")
    #expect(results?.first?.objectValue?["truncated"]?.boolValue == true)
  }

  @Test("lookup_word throws unknownDictionary for inactive dictionary")
  func lookupUnknownDictionary() async throws {
    let service = MockDictionaryService()
    await #expect(throws: DictionaryError.unknownDictionary("NoSuchDict")) {
      _ = try await handleLookupWord(
        arguments: ["term": .string("apple"), "dictionary": .string("NoSuchDict")],
        service: service
      )
    }
  }

  @Test("truncateDefinition handles edge cases") func truncateDefinitionBehavior() {
    #expect(truncateDefinition("hello", maxChars: nil) == ("hello", false))
    #expect(truncateDefinition("hello", maxChars: 5) == ("hello", false))
    #expect(truncateDefinition("hello", maxChars: 4) == ("hell…", true))
    #expect(truncateDefinition("日本語テスト", maxChars: 3) == ("日本語…", true))
  }
}

@Suite("DictionaryService integration") struct DictionaryServiceIntegrationTests {
  @Test("DictionaryService enumerates and looks up words via macOS Dictionary Services")
  func liveLookupSmokeTest() async throws {
    let service = DictionaryService()
    let dictionaries = await service.listDictionaries()

    let missing = try await service.lookup(term: "qzxzqzxnotaword", dictionary: nil)
    #expect(missing.isEmpty)

    await #expect(throws: DictionaryError.unknownDictionary("__nonexistent_dict__")) {
      _ = try await service.lookup(term: "apple", dictionary: "__nonexistent_dict__")
    }

    if !dictionaries.isEmpty {
      let entries = try await service.lookup(
        term: "apple",
        dictionary: nil,
        maxResults: 2,
        maxDefinitionChars: 40
      )
      #expect(entries.count <= 2)
      for entry in entries {
        #expect(!entry.dictionaryIdentifier.isEmpty)
        #expect(entry.definition.count <= 41)
      }
    }
  }
}
