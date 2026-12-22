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

struct DictionaryInfo: Encodable, Sendable {
  let name: String
  let identifier: String
}

struct DictionaryEntry: Encodable, Sendable {
  let headword: String
  let dictionary: String
  let definition: String
}

// 辞書 API へのアクセスを直列化する。
actor DictionaryService {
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

  func lookup(term: String, dictionary: String?) throws -> [DictionaryEntry] {
    let dictionaries = activeDictionaries().filter { active in
      guard let dictionary else { return true }
      return active.info.name == dictionary || active.info.identifier == dictionary
    }

    if let dictionary, dictionaries.isEmpty { throw DictionaryError.unknownDictionary(dictionary) }

    return dictionaries.flatMap { active in
      let records =
        DCSCopyRecordsForSearchString(active.reference, term as CFString, 0, 0)?.takeRetainedValue()
        as? [AnyObject] ?? []

      return records.compactMap { record -> DictionaryEntry? in
        // format 3 は DCSCopyTextDefinition が使用するプレーンテキスト形式。
        guard let headword = DCSRecordGetHeadword(record)?.takeUnretainedValue(),
          let definition = DCSRecordCopyDefinition(record, 3)?.takeRetainedValue()
        else { return nil }

        return DictionaryEntry(
          headword: headword as String,
          dictionary: active.info.name,
          definition: (definition as String).trimmingCharacters(in: .whitespacesAndNewlines)
        )
      }
    }
  }
}

private enum DictionaryError: LocalizedError {
  case unknownDictionary(String)

  var errorDescription: String? {
    switch self {
    case .unknownDictionary(let name):
      return "Dictionary '\(name)' is not active. Use list_dictionaries."
    }
  }
}
