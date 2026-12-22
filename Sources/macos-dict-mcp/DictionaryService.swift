import CoreServices
import Foundation

// Dictionary Services の非公開 API。Get/Copy の所有権を Unmanaged で明示する。
@_silgen_name("DCSGetActiveDictionaries") private func DCSGetActiveDictionaries() -> Unmanaged<
  CFArray
>?

@_silgen_name("DCSDictionaryGetName") private func DCSDictionaryGetName(
  _ dictionary: DCSDictionary
) -> Unmanaged<CFString>?

@_silgen_name("DCSDictionaryGetIdentifier") private func DCSDictionaryGetIdentifier(
  _ dictionary: DCSDictionary
) -> Unmanaged<CFString>?

@_silgen_name("DCSCopyRecordsForSearchString") private func DCSCopyRecordsForSearchString(
  _ dictionary: DCSDictionary,
  _ term: CFString,
  _ options: CFIndex,
  _ maxResults: CFIndex
) -> Unmanaged<CFArray>?

@_silgen_name("DCSRecordGetHeadword") private func DCSRecordGetHeadword(
  _ record: CFTypeRef
) -> Unmanaged<CFString>?

@_silgen_name("DCSRecordCopyDefinition") private func DCSRecordCopyDefinition(
  _ record: CFTypeRef,
  _ format: CFIndex
) -> Unmanaged<CFString>?

struct DictionaryInfo: Encodable, Equatable, Sendable {
  let name: String
  let identifier: String
}

struct DictionaryEntry: Encodable, Equatable, Sendable {
  let headword: String
  let dictionary: String
  let dictionaryIdentifier: String
  let definition: String
  let truncated: Bool?

  private enum CodingKeys: String, CodingKey {
    case headword
    case dictionary
    case dictionaryIdentifier = "dictionary_identifier"
    case definition
    case truncated
  }
}

protocol DictionaryProviding: Sendable {
  func listDictionaries() async -> [DictionaryInfo]
  func lookup(
    term: String,
    dictionary: String?,
    maxResults: Int?,
    maxDefinitionChars: Int?
  ) async throws -> [DictionaryEntry]
}

// 辞書 API へのアクセスを直列化する。
actor DictionaryService: DictionaryProviding {
  private struct ActiveDictionary {
    let reference: DCSDictionary
    let info: DictionaryInfo
  }

  private func activeDictionaries() -> [ActiveDictionary] {
    let dictionaries = DCSGetActiveDictionaries()?.takeUnretainedValue() as? [DCSDictionary] ?? []

    return dictionaries.compactMap { dictionary in
      guard let name = DCSDictionaryGetName(dictionary)?.takeUnretainedValue(),
        let identifier = DCSDictionaryGetIdentifier(dictionary)?.takeUnretainedValue()
      else { return nil }

      return ActiveDictionary(
        reference: dictionary,
        info: DictionaryInfo(name: name as String, identifier: identifier as String)
      )
    }
  }

  func listDictionaries() -> [DictionaryInfo] { activeDictionaries().map(\.info) }

  func lookup(
    term: String,
    dictionary: String?,
    maxResults: Int? = nil,
    maxDefinitionChars: Int? = nil
  ) throws -> [DictionaryEntry] {
    let normalizedDictionary = dictionary?.trimmingCharacters(in: .whitespacesAndNewlines)
    let filterKey = (normalizedDictionary?.isEmpty == false) ? normalizedDictionary : nil

    let dictionaries = activeDictionaries().filter { active in
      guard let filterKey else { return true }
      return active.info.name == filterKey || active.info.identifier == filterKey
    }

    if let filterKey, dictionaries.isEmpty { throw DictionaryError.unknownDictionary(filterKey) }

    var entries: [DictionaryEntry] = []
    for active in dictionaries {
      if let maxResults, entries.count >= maxResults { break }

      let remaining = maxResults.map { CFIndex($0 - entries.count) } ?? 0
      let records =
        DCSCopyRecordsForSearchString(active.reference, term as CFString, 0, remaining)?
        .takeRetainedValue() as? [AnyObject] ?? []

      for record in records {
        if let maxResults, entries.count >= maxResults { break }

        // format 3 は DCSCopyTextDefinition が使用するプレーンテキスト形式。
        guard let headword = DCSRecordGetHeadword(record)?.takeUnretainedValue(),
          let rawDefinition = DCSRecordCopyDefinition(record, 3)?.takeRetainedValue()
        else { continue }

        let cleaned = (rawDefinition as String).trimmingCharacters(in: .whitespacesAndNewlines)
        let (definition, truncated) = truncateDefinition(cleaned, maxChars: maxDefinitionChars)

        entries.append(
          DictionaryEntry(
            headword: headword as String,
            dictionary: active.info.name,
            dictionaryIdentifier: active.info.identifier,
            definition: definition,
            truncated: truncated ? true : nil
          )
        )
      }
    }

    return entries
  }
}

func truncateDefinition(_ text: String, maxChars: Int?) -> (text: String, truncated: Bool) {
  guard let maxChars, maxChars > 0, text.count > maxChars else { return (text, false) }
  return (String(text.prefix(maxChars)) + "…", true)
}

enum DictionaryError: LocalizedError, Equatable {
  case unknownDictionary(String)

  var errorDescription: String? {
    switch self {
    case .unknownDictionary(let name):
      return "Dictionary '\(name)' is not active. Use list_dictionaries."
    }
  }
}
