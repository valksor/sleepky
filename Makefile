APP := build/Sleepky.app

# "-" signs ad hoc. macOS then asks for the permission again after each rebuild.
# To keep the permission, set a certificate hash from: security find-identity -v -p codesigning
SIGN_IDENTITY ?= -
ARCHS ?= $(shell uname -m)
SWIFT_BUILD = swift build -c release $(addprefix --arch ,$(ARCHS))

.PHONY: build test coverage changelog install icon clean

build:
	$(SWIFT_BUILD)
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp "$$($(SWIFT_BUILD) --show-bin-path)/Sleepky" $(APP)/Contents/MacOS/
	# The debug entries hold the full build path, with the home folder of the Mac that builds.
	strip -S $(APP)/Contents/MacOS/Sleepky
	cp Resources/Info.plist $(APP)/Contents/
	suffix=$$(scripts/build-suffix.sh) && \
	version=$$(plutil -extract CFBundleShortVersionString raw -o - Resources/Info.plist) && \
	plutil -replace CFBundleShortVersionString -string "$$version$$suffix" $(APP)/Contents/Info.plist
	cp Resources/AppIcon.icns LICENSE $(APP)/Contents/Resources/
	codesign --force --options runtime --sign "$(SIGN_IDENTITY)" $(APP)
	codesign --verify --strict $(APP)

# Without the plugin path, the Command Line Tools find the test macros only in a fresh build. Xcode ignores it.
SWIFT_TEST = swift test -Xswiftc -plugin-path -Xswiftc "$$(xcode-select -p)/usr/lib/swift/host/plugins/testing"

test:
	$(SWIFT_TEST)

# Line coverage of Sources/ only. The total in Swift's own report also counts the test files.
# The LCOV file is for Coveralls. The name of the test bundle depends on the Swift version.
coverage:
	$(SWIFT_TEST) --enable-code-coverage
	@jq -r '[.data[0].files[] | select(.filename | contains("/Sources/")) | {name: (.filename | split("/") | last), lines: .summary.lines}] | (.[] | "\(.name): \(.lines.covered)/\(.lines.count)"), "Total of Sources/: \(map(.lines.covered) | add)/\(map(.lines.count) | add)"' "$$(swift test --show-codecov-path)"
	@dir=$$(dirname "$$(dirname "$$(swift test --show-codecov-path)")") && xcrun llvm-cov export -format=lcov "$$dir"/*.xctest/Contents/MacOS/* -instr-profile="$$dir/codecov/default.profdata" Sources > .build/coverage.lcov
	@sed -i '' 's|^SF:$(CURDIR)/|SF:|' .build/coverage.lcov

# Needs the Node version in .nvmrc. The check compares the commits with origin/master.
changelog:
	node --test 'scripts/tests/*.test.ts'
	node scripts/check-changelog.mjs

install: build
	-pkill -x -U "$$(id -u)" Sleepky
	while pgrep -x -U "$$(id -u)" Sleepky >/dev/null; do sleep 0.1; done
	ditto $(APP) /Applications/Sleepky.app
	codesign --verify --strict /Applications/Sleepky.app
	open /Applications/Sleepky.app

icon:
	swift scripts/make-icon.swift Resources/AppIcon.png Resources/AppIcon.icns

clean:
	rm -rf .build build
