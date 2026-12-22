import Environment
import JSON
import Linter
import Linter_Reporter_Text
import Process
import Testing

#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#endif

#if canImport(Darwin) || canImport(Glibc)

    private enum Executable {}

    extension Executable {
        fileprivate static let cli = "swift-linter"
        fileprivate static let runner = "swift-linter-cli-runner-fixture"

        #if canImport(Darwin)
            fileprivate static let imageMarker: @convention(c) () -> Void = {}
        #endif

        fileprivate static func string(fromNulTerminated buffer: [CChar]) -> Swift.String {
            buffer.withUnsafeBufferPointer { pointer in
                guard let baseAddress = pointer.baseAddress else { return "" }
                return unsafe Swift.String(cString: baseAddress)
            }
        }

        fileprivate static func runningImagePath() -> Swift.String? {
            #if canImport(Darwin)
                var info = unsafe Dl_info()
                let address: UnsafeRawPointer = unsafe unsafeBitCast(
                    Self.imageMarker,
                    to: UnsafeRawPointer.self
                )
                guard unsafe dladdr(address, &info) != 0 else { return nil }
                guard let name = unsafe info.dli_fname else { return nil }
                return unsafe Swift.String(cString: name)
            #elseif canImport(Glibc)
                var buffer = [CChar](repeating: 0, count: 4096)
                let written = unsafe readlink(
                    "/proc/self/exe",
                    &buffer,
                    buffer.indices.dropLast().count
                )
                guard written > 0 else { return nil }
                buffer[written] = 0
                return Self.string(fromNulTerminated: buffer)
            #else
                return nil
            #endif
        }

        fileprivate static func isExecutable(_ path: Swift.String) -> Swift.Bool {
            path.withCString { unsafe access($0, X_OK) == 0 }
        }

        fileprivate static func product(
            _ name: Swift.String,
            variable: Swift.String
        ) -> Swift.String? {
            if let value = unsafe getenv(variable) {
                let candidate = unsafe Swift.String(cString: value)
                if isExecutable(candidate) { return candidate }
            }
            return built(name)
        }

        fileprivate static func built(_ name: Swift.String) -> Swift.String? {
            guard let executable = runningImagePath(),
                let separator = executable.lastIndex(of: "/")
            else { return nil }
            var directory = Swift.String(executable[..<separator])
            for _ in 0..<5 {
                let candidate = "\(directory)/\(name)"
                if isExecutable(candidate) { return candidate }
                guard let separator = directory.lastIndex(of: "/"),
                    separator != directory.startIndex
                else { break }
                directory = Swift.String(directory[..<separator])
            }
            return nil
        }

        fileprivate static func root(
            testFile: Swift.String = #filePath
        ) -> Swift.String {
            var components =
                testFile
                .split(omittingEmptySubsequences: false, whereSeparator: { $0 == "/" || $0 == "\\" })
                .map(Swift.String.init)
            _ = components.popLast()
            _ = components.popLast()
            _ = components.popLast()
            return components.joined(separator: "/")
        }

        fileprivate static func fixture(_ name: Swift.String) -> Swift.String {
            "\(root())/Tests/Fixtures/\(name)"
        }

        fileprivate static func discardScratch(of name: Swift.String) {
            _ = Result { () throws(Process.Error) in
                try Process.Spawn.run(
                    .init(executable: "/bin/rm", arguments: ["-rf", "\(fixture(name))/.swift-manifest"])
                )
            }
        }

        fileprivate static func environment(
            format: Swift.String? = nil,
            policy: Swift.String? = nil,
            runner: Swift.String? = nil,
            linter: Swift.String? = nil,
            bundle: Swift.String? = nil,
            dispatch: Swift.String? = nil
        ) -> [Swift.String: Swift.String] {
            var values = Environment.Snapshot.current().values
            _ = values.removeValue(forKey: Lint.Reporter.Format.Channel.variable)
            _ = values.removeValue(forKey: Lint.Run.Policy.Channel.variable)
            _ = values.removeValue(forKey: Lint.Rule.Bundle.Baked.Channel.variable)
            _ = values.removeValue(forKey: Lint.File.Single.Channel.selection.variable)
            _ = values.removeValue(forKey: Lint.File.Single.Channel.parent.variable)
            _ = values.removeValue(forKey: "SWIFT_LINTER_RUNNER")
            _ = values.removeValue(forKey: "SWIFT_LINTER_PATH")
            _ = values.removeValue(forKey: Lint.Driver.Dispatch.Prebuilt.variable)
            if let format { values[Lint.Reporter.Format.Channel.variable] = format }
            if let policy { values[Lint.Run.Policy.Channel.variable] = policy }
            if let runner { values["SWIFT_LINTER_RUNNER"] = runner }
            if let linter { values["SWIFT_LINTER_PATH"] = linter }
            if let bundle { values[Lint.Rule.Bundle.Baked.Channel.variable] = bundle }
            if let dispatch { values[Lint.Driver.Dispatch.Prebuilt.variable] = dispatch }
            return values
        }

        fileprivate static func run(
            _ executable: Swift.String,
            arguments: [Swift.String],
            environment: [Swift.String: Swift.String],
            timeout: Swift.Duration = .seconds(600)
        ) -> Process.Output? {
            let configuration = Process.Spawn.Configuration(
                executable: executable,
                arguments: arguments,
                environment: environment,
                stdout: .pipe,
                stderr: .pipe,
                timeout: timeout
            )
            do throws(Process.Error) {
                return try Process.Spawn.run(configuration)
            } catch {
                Issue.record("spawn failed for \(executable): \(error)")
                return nil
            }
        }

        fileprivate static func stdout(_ output: Process.Output) -> Swift.String {
            Swift.String(decoding: output.stdout ?? [], as: UTF8.self)
        }

        fileprivate static func stderr(_ output: Process.Output) -> Swift.String {
            Swift.String(decoding: output.stderr ?? [], as: UTF8.self)
        }

        fileprivate static func expectSARIF(
            _ output: Process.Output,
            results expectedResults: Swift.Int,
            violations expectedViolations: Swift.Int,
            findings expectedFindings: Swift.Int? = nil
        ) {

            let expectedFindings = expectedFindings ?? expectedResults
            let stdout = Self.stdout(output)
            let stderr = Self.stderr(output)
            #expect(!stdout.isEmpty)
            #expect(!stdout.contains("active rules"))
            #expect(!stdout.contains("files linted"))
            #expect(!stdout.contains("violations"))
            #expect(stderr.contains("active rules"))
            #expect(stderr.contains("1 file linted"))
            #expect(
                stderr.contains(
                    expectedViolations == 1
                        ? "1 violation"
                        : "\(expectedViolations) violations"
                )
            )
            #expect(
                stderr.contains(
                    expectedFindings == 1
                        ? "1 finding"
                        : "\(expectedFindings) findings"
                )
            )

            let document: JSON
            do throws(JSON.Error) {
                document = try JSON.parse(stdout)
            } catch {
                Issue.record("stdout was not one valid JSON document: \(error)\n\(stdout)")
                return
            }
            let results = document.runs[0].results.array
            #expect(Swift.String(document.version) == "2.1.0")
            #expect(results?.count == expectedResults)
            #expect(results?.count == expectedFindings)
            if expectedResults == 1 {
                #expect(Swift.String(results?[0].ruleId) == "report format fixture")
                #expect(Swift.String(results?[0].level) == "error")
                #expect(Swift.String(results?[0].message.text) == "fixture rule fired")
            }
        }

        fileprivate static func requireBuilt(_ name: Swift.String) -> Swift.String? {
            guard let path = built(name) else {
                Issue.record(Comment(rawValue: missing(name)))
                return nil
            }
            return path
        }

        fileprivate static func missing(_ name: Swift.String) -> Swift.String {
            "helper executable '\(name)' not found from \(runningImagePath() ?? "<unknown image>")"
        }
    }

    @Suite
    struct `Lint.CLI Tests` {}

    extension `Lint.CLI Tests` {
        @Test
        func `Direct CLI emits one empty SARIF document and keeps its summary on stderr`() {
            guard let cli = Self.cli() else { return }
            guard
                let output = Executable.run(
                    cli,
                    arguments: [
                        "--format", "sarif",
                        "--exit-policy", "strict",
                        Executable.fixture("report-format-direct"),
                    ],
                    environment: Executable.environment()
                )
            else { return }
            #expect(output.status == .exited(code: 0))
            Executable.expectSARIF(
                output,
                results: 0,
                violations: 0
            )
        }

        @Test
        func `Nested package preserves SARIF and strict exit through its spawned executable`() {
            guard let cli = Self.cli() else { return }
            guard
                let runner = Executable.requireBuilt(
                    Executable.runner
                )
            else { return }
            guard
                let output = Executable.run(
                    cli,
                    arguments: [
                        "--format", "sarif",
                        "--exit-policy", "strict",
                        Executable.fixture("report-format-nested"),
                    ],
                    environment: Executable.environment(
                        bundle: "alpha",
                        dispatch: runner
                    )
                )
            else { return }
            #expect(output.status == .exited(code: 1))
            Executable.expectSARIF(
                output,
                results: 1,
                violations: 1
            )
        }

        @Test
        func `Eval fallback preserves SARIF and strict exit through its generated executable`() {
            guard let cli = Self.cli() else { return }
            guard
                let runner = Executable.requireBuilt(
                    Executable.runner
                )
            else { return }
            guard
                let output = Executable.run(
                    cli,
                    arguments: [
                        "--format", "sarif",
                        "--exit-policy", "strict",
                        Executable.fixture("report-format-eval"),
                    ],
                    environment: Executable.environment(
                        linter: Executable.root(),
                        bundle: "alpha",
                        dispatch: runner
                    )
                )
            else { return }
            #expect(output.status == .exited(code: 1))
            Executable.expectSARIF(
                output,
                results: 1,
                violations: 1
            )
        }

        @Test
        func `Prebuilt runner preserves SARIF and strict exit through the provisioned binary`() {
            guard
                let cli = Executable.product(
                    Executable.cli,
                    variable: "SWIFT_LINTER_TEST_CLI"
                ),
                let runner = Executable.product(
                    Executable.runner,
                    variable: "SWIFT_LINTER_TEST_RUNNER"
                )
            else {
                Issue.record("swift-linter or swift-linter-cli-runner-fixture executable not found")
                return
            }
            guard
                let output = Executable.run(
                    cli,
                    arguments: [
                        "--format", "sarif",
                        "--exit-policy", "strict",
                        Executable.fixture("report-format-runner"),
                    ],
                    environment: Executable.environment(runner: runner)
                )
            else { return }
            #expect(output.status == .exited(code: 1))
            Executable.expectSARIF(
                output,
                results: 1,
                violations: 1
            )
        }

        @Test
        func `Unresolvable manifest dependencies exit nonzero instead of linting with zero rules`() {
            guard let cli = Self.cli() else { return }
            defer { Executable.discardScratch(of: "manifest-unresolvable") }
            guard
                let output = Executable.run(
                    cli,
                    arguments: [
                        Executable.fixture("manifest-unresolvable")
                    ],
                    environment: Executable.environment(
                        linter: "/nonexistent-swift-linter-workspace/swift-linter"
                    )
                )
            else { return }
            let stderr = Executable.stderr(output)
            #expect(output.status == .exited(code: 1))
            #expect(output.stdout?.isEmpty == true)
            #expect(stderr.contains("[swift-linter] error: manifest resolution failed:"))
            #expect(!stderr.contains("0 active rules"))
        }

        @Test
        func `An unset linter path exits nonzero instead of linting with zero rules`() {
            guard let cli = Self.cli() else { return }
            defer { Executable.discardScratch(of: "manifest-unresolvable") }
            guard
                let output = Executable.run(
                    cli,
                    arguments: [
                        Executable.fixture("manifest-unresolvable")
                    ],
                    environment: Executable.environment()
                )
            else { return }
            let stderr = Executable.stderr(output)
            #expect(output.status == .exited(code: 1))
            #expect(output.stdout?.isEmpty == true)
            #expect(stderr.contains("[swift-linter] error: manifest resolution failed:"))
            #expect(stderr.contains("SWIFT_LINTER_PATH"))
            #expect(!stderr.contains("0 active rules"))
        }

        @Test(arguments: ["report-format-nested", "report-format-eval"])
        func `An unresolvable dispatch executable fails closed without building the package`(
            fixture: Swift.String
        ) {
            guard let cli = Self.cli() else { return }
            let absent =
                "\(Executable.root())/.build/swift-linter-absent-dispatch-fixture"
            guard
                let output = Executable.run(
                    cli,
                    arguments: [
                        "--format", "sarif",
                        "--exit-policy", "strict",
                        Executable.fixture(fixture),
                    ],
                    environment: Executable.environment(
                        linter: Executable.root(),
                        bundle: "alpha",
                        dispatch: absent
                    ),
                    timeout: .seconds(60)
                )
            else { return }
            let stderr = Executable.stderr(output)
            #expect(output.status == .exited(code: 1))
            #expect(output.stdout?.isEmpty == true)
            #expect(stderr.contains("dispatch failed"))
            #expect(stderr.contains(absent))
            #expect(!stderr.contains("active rules"))
        }
    }

    extension `Lint.CLI Tests` {
        fileprivate static func cli() -> Swift.String? {
            guard let cli = Executable.product(Executable.cli, variable: "SWIFT_LINTER_TEST_CLI") else {
                Issue.record(Comment(rawValue: Executable.missing(Executable.cli)))
                return nil
            }
            return cli
        }

        @Test
        func `A bad argument exits with the usage code`() {
            guard let cli = Self.cli() else { return }
            guard
                let output = Executable.run(
                    cli,
                    arguments: ["--format", "checkstyle", Executable.fixture("report-format-direct")],
                    environment: Executable.environment()
                )
            else { return }
            #expect(output.status == .exited(code: 64))
            #expect(!Executable.stderr(output).contains("active rules"))
        }

        @Test
        func `A local runner with a Lint.swift path exits with the usage code`() {
            guard let cli = Self.cli() else { return }
            guard
                let output = Executable.run(
                    cli,
                    arguments: [
                        "--local-runner", "/nonexistent-runner",
                        "--lint-swift-path", "/nonexistent/Lint.swift",
                        Executable.fixture("report-format-direct"),
                    ],
                    environment: Executable.environment()
                )
            else { return }
            #expect(output.status == .exited(code: 64))
            #expect(Executable.stderr(output).contains("cannot be combined with --lint-swift-path"))
        }

        @Test
        func `A failing child passes its exit code through`() {
            guard let cli = Self.cli() else { return }
            guard let child = Executable.requireBuilt("swift-linter-cli-exit-fixture") else { return }
            guard
                let output = Executable.run(
                    cli,
                    arguments: [Executable.fixture("report-format-nested")],
                    environment: Executable.environment(
                        linter: Executable.root(),
                        bundle: "alpha",
                        dispatch: child
                    ),
                    timeout: .seconds(60)
                )
            else { return }
            #expect(output.status == .exited(code: 3))
        }
    }

#endif
