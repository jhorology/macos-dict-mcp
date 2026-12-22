import Foundation
import MCP

private let readOnlyAnnotations: Tool.Annotations = [
  .readOnly, .nonDestructive, .idempotent, .closedWorld,
]

private let listDictionariesOutputSchema: Value = [
  "type": "object",
  "properties": [
    "dictionaries": [
      "type": "array",
      "items": [
        "type": "object",
        "properties": ["name": ["type": "string"], "identifier": ["type": "string"]],
        "required": ["name", "identifier"], "additionalProperties": false,
      ],
    ]
  ], "required": ["dictionaries"], "additionalProperties": false,
]

private let lookupWordOutputSchema: Value = [
  "type": "object",
  "properties": [
    "results": [
      "type": "array",
      "items": [
        "type": "object",
        "properties": [
          "headword": ["type": "string"], "dictionary": ["type": "string"],
          "dictionary_identifier": ["type": "string"], "definition": ["type": "string"],
          "truncated": ["type": "boolean"],
        ], "required": ["headword", "dictionary", "dictionary_identifier", "definition"],
        "additionalProperties": false,
      ],
    ]
  ], "required": ["results"], "additionalProperties": false,
]

// Transport に依存せず、ツール定義と処理を Server に登録する。
func registerDictionaryTools(on server: Server, service: any DictionaryProviding) async {
  await server.addTool(
    Tool(
      name: "list_dictionaries",
      description: "List the names and identifiers of dictionaries enabled in macOS Dictionary.",
      inputSchema: ["type": "object", "properties": [:], "additionalProperties": false],
      annotations: readOnlyAnnotations,
      outputSchema: listDictionariesOutputSchema
    )
  ) { arguments, _ in try await handleListDictionaries(arguments: arguments, service: service) }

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
          "max_results": [
            "type": "integer", "description": "Optional maximum number of entries to return",
            "minimum": 1,
          ],
          "max_definition_chars": [
            "type": "integer",
            "description": "Optional maximum character length per definition before truncation",
            "minimum": 1,
          ],
        ], "required": ["term"], "additionalProperties": false,
      ],
      annotations: readOnlyAnnotations,
      outputSchema: lookupWordOutputSchema
    )
  ) { arguments, _ in try await handleLookupWord(arguments: arguments, service: service) }
}

func handleListDictionaries(
  arguments: [String: Value],
  service: any DictionaryProviding
) async throws -> CallTool.Result {
  guard arguments.isEmpty else { return .error("This tool takes no arguments.") }
  let dictionaries = await service.listDictionaries()
  return try jsonResult(["dictionaries": dictionaries])
}

func handleLookupWord(
  arguments: [String: Value],
  service: any DictionaryProviding
) async throws -> CallTool.Result {
  let supportedKeys: Set<String> = ["term", "dictionary", "max_results", "max_definition_chars"]
  guard arguments.keys.allSatisfy({ supportedKeys.contains($0) }) else {
    return .error(
      "Only 'term', 'dictionary', 'max_results', and 'max_definition_chars' are supported."
    )
  }

  guard let term = arguments["term"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
    !term.isEmpty
  else { return .error("A non-empty string 'term' is required.") }

  let dictionary: String?
  switch arguments["dictionary"] {
  case nil, .null: dictionary = nil
  case .string(let raw):
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    dictionary = trimmed.isEmpty ? nil : trimmed
  default: return .error("'dictionary' must be a string.")
  }

  let maxResults: Int?
  switch parsePositiveInt(arguments["max_results"], name: "max_results") {
  case .success(let value): maxResults = value
  case .failure(let message): return .error(message)
  }

  let maxDefinitionChars: Int?
  switch parsePositiveInt(arguments["max_definition_chars"], name: "max_definition_chars") {
  case .success(let value): maxDefinitionChars = value
  case .failure(let message): return .error(message)
  }

  let results = try await service.lookup(
    term: term,
    dictionary: dictionary,
    maxResults: maxResults,
    maxDefinitionChars: maxDefinitionChars
  )
  return try jsonResult(["results": results])
}

private enum ArgumentParseResult {
  case success(Int?)
  case failure(String)
}

private func parsePositiveInt(_ value: Value?, name: String) -> ArgumentParseResult {
  switch value {
  case nil, .null: return .success(nil)
  case .int(let number) where number >= 1: return .success(number)
  default: return .failure("'\(name)' must be an integer >= 1.")
  }
}

// 新旧の MCP クライアント向けに、構造化 JSON とテキストの両方を返す。
private func jsonResult(_ value: some Encodable) throws -> CallTool.Result {
  let encoder = JSONEncoder()
  encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
  let data = try encoder.encode(value)
  return try CallTool.Result(
    content: [.text(String(decoding: data, as: UTF8.self))],
    structuredContent: Value(encoding: value)
  )
}
