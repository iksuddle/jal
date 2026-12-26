APP := dist/Jal.app
VERSION := $(shell plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
ARCHIVE := dist/Jal-$(VERSION)-$(shell uname -m).zip
CORE := jal-core/target/release/libjal_core.a
RUST_SOURCES := $(wildcard jal-core/src/*.rs jal-core/src/bin/*.rs)
BINDINGS := Generated/JalCore/jal_core.swift Generated/jal_coreFFI/jal_coreFFI.h Generated/jal_coreFFI/module.modulemap
SWIFT_FLAGS := -Xlinker "-L$(CURDIR)/jal-core/target/release"
export MACOSX_DEPLOYMENT_TARGET := 14.0

# Swift Build can record the deployment target as the SDK, triggering legacy AppKit styling.
SDK_VERSION := $(shell xcrun --show-sdk-version)
APP_PLATFORM := -Xlinker -platform_version -Xlinker macos -Xlinker $(MACOSX_DEPLOYMENT_TARGET) -Xlinker $(SDK_VERSION)

.PHONY: app run test bench bindings release

app: bindings
	swift build -c release --product Jal $(SWIFT_FLAGS) $(APP_PLATFORM)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp .build/release/Jal $(APP)/Contents/MacOS/
	cp Resources/Info.plist $(APP)/Contents/
	cp Resources/Jal.icns $(APP)/Contents/Resources/
	codesign --force --sign - $(APP)
	codesign --verify --strict $(APP)

release: test app
	ditto -c -k --keepParent --norsrc $(APP) $(ARCHIVE)
	shasum -a 256 $(ARCHIVE)

run: app
	open $(APP)

test: bindings
	cd jal-core && cargo test --locked
	swift test $(SWIFT_FLAGS)

bench: bindings
	cd jal-core && cargo bench --locked --bench search
	swift run -c release $(SWIFT_FLAGS) SearchBenchmark

# UniFFI generates all three files in one pass. Use one target even for parallel
# builds, and force regeneration if any individual output has gone missing.
bindings: Generated/JalCore/jal_core.swift

ifneq ($(words $(wildcard $(BINDINGS))),$(words $(BINDINGS)))
.PHONY: Generated/JalCore/jal_core.swift
endif

$(CORE): $(RUST_SOURCES) jal-core/Cargo.toml jal-core/Cargo.lock
	cd jal-core && cargo build --locked --release --lib

Generated/JalCore/jal_core.swift: $(CORE) Makefile
	cd jal-core && cargo run --locked --features bindgen --bin bindgen -- \
		generate --library target/release/libjal_core.a --language swift --no-format --out-dir ../Generated
	mkdir -p Generated/JalCore Generated/jal_coreFFI
	mv Generated/jal_coreFFI.h Generated/jal_coreFFI/
	mv Generated/jal_coreFFI.modulemap Generated/jal_coreFFI/module.modulemap
	mv Generated/jal_core.swift Generated/JalCore/
