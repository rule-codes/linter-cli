# linter-cli

The command `swift-linter`: runs syntax-tree lint rules over a Swift package from the command line. Use linter when you run the engine from code or write a `Lint.swift` file; this package only starts it.

```bash
swift run swift-linter --format sarif --exit-policy strict path/to/package
```

## Laws

- Nothing is checked by default. With no configuration at the package root, no rules are active.
- The command looks at the first path it is given, by default the current folder, and takes the first of these it finds there: a `Lint.swift` with a `swift-linter-tools-version:` header, a nested `Lint/` package, or a `Lint.swift` without that header. linter says how each is run. The exit status of a program it starts is passed on unchanged.
- `--local-runner` names a prebuilt runner. It fails instead of building when the `Lint.swift` needs more than that runner bakes, and it cannot be combined with `--lint-swift-path`.
- `--format` is `text` (the default), `sarif` or `structured`. Findings go to stdout and a one-line summary to stderr, so stdout holds nothing but the document.
- It exits with 2 when any rule could not measure a file. Otherwise it exits with 1 under `--exit-policy strict` if any finding is an error, and with 0 under the default, `advisory`. A configuration that cannot be read or run exits with 1, and a wrong argument with 64.
