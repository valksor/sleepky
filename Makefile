APP := build/Sleepky.app
DEV_APP := build/Sleepky-dev.app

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

# Installs next to the release. macOS ties the permission to the bundle ID and the signature, so a local build
# with the ID of the release would break its permission. The own process name keeps pkill away from the release.
install: build
	rm -rf $(DEV_APP)
	ditto $(APP) $(DEV_APP)
	mv $(DEV_APP)/Contents/MacOS/Sleepky $(DEV_APP)/Contents/MacOS/Sleepky-dev
	plutil -replace CFBundleExecutable -string Sleepky-dev $(DEV_APP)/Contents/Info.plist
	plutil -replace CFBundleIdentifier -string com.valksor.sleepky.dev $(DEV_APP)/Contents/Info.plist
	plutil -replace CFBundleName -string Sleepky-dev $(DEV_APP)/Contents/Info.plist
	codesign --force --options runtime --sign "$(SIGN_IDENTITY)" $(DEV_APP)
	codesign --verify --strict $(DEV_APP)
	-pkill -x -U "$$(id -u)" Sleepky-dev
	while pgrep -x -U "$$(id -u)" Sleepky-dev >/dev/null; do sleep 0.1; done
	ditto $(DEV_APP) /Applications/Sleepky-dev.app
	codesign --verify --strict /Applications/Sleepky-dev.app
	open /Applications/Sleepky-dev.app

icon:
	swift scripts/make-icon.swift Resources/AppIcon.png Resources/AppIcon.icns

clean:
	rm -rf .build build
