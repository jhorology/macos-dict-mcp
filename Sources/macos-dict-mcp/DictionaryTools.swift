import Foundation
import MCP

// Transport に依存せず、ツール定義と処理を Server に登録する。
func registerDictionaryTools(on server: Server, service: DictionaryService) async {
  await server.addTool(
    Tool(
      name: "list_dictionaries",
      description: "List the names and identifiers of dictionaries enabled in macOS Dictionary.",
      inputSchema: ["type": "object", "properties": [:], "additionalProperties": false]
    )
  ) { arguments, _ in
    guard arguments.isEmpty else { return .error("This tool takes no arguments.") }
    let dictionaries = await service.listDictionaries()
    return try jsonResult(["dictionaries": dictionaries])
  }

  await server.addTool(
    Tool(
      name: "lookup_word",
      description: "Look up a word or phrase in the active macOS dictionaries.",
      inputSchema: [
        "type": "object",
        "properties": [
          "term": ["type": "string", "description": "Word or phrase to look up", "minLength": 1],
          "dictionary": [
            "type": "string",
            "description": "Optional dictionary name or identifier from list_dictionaries",
          ],
        ], "required": ["term"], "additionalProperties": false,
      ]
    )
  ) { arguments, _ in
    guard arguments.keys.allSatisfy({ $0 == "term" || $0 == "dictionary" }) else {
      return .error("Only 'term' and 'dictionary' are supported.")
    }
    guard
      let term = arguments["term"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
      !term.isEmpty
    else { return .error("A non-empty string 'term' is required.") }
    let dictionary = arguments["dictionary"]?.stringValue
    if arguments["dictionary"] != nil && dictionary == nil {
      return .error("'dictionary' must be a string.")
    }
    let results = try await service.lookup(term: term, dictionary: dictionary)
    return try jsonResult(["results": results])
  }
}

// 新旧の MCP クライアント向けに、構造化 JSON とテキストの両方を返す。
private func jsonResult(_ value: some Encodable) throws -> CallTool.Result {
  let encoder = JSONEncoder()
  encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
  let data = try encoder.encode(value)
  return try CallTool.Result(
    content: [.text(String(decoding: data, as: UTF8.self))],
    structuredContent: Value(encoding: value)
  )
}
