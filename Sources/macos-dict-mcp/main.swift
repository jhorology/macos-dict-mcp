import Foundation
import Logging
import MCP
import Utilities

let logFileURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
  "Library/Logs/macos-dict-mcp/server.log"
)
var logger = Logger(label: "macos-dict-mcp") { label in
  SimpleFileLogHandler(label: label, fileURL: logFileURL)
}
logger.logLevel = .info

let server = Server(name: "macos-dict-mcp", version: "0.1.0")
await registerDictionaryTools(on: server, service: DictionaryService())

do {
  logger.info("Starting MCP server (stdio)")
  try await server.start(transport: StdioTransport(logger: logger))
  try await server.waitUntilFinished()
  logger.info("MCP server stopped")
} catch {
  logger.error("MCP server failed: \(error)")
  exit(EXIT_FAILURE)
}
