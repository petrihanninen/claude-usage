APP = ClaudeUsage
BUNDLE = dist/$(APP).app
SOURCES = $(wildcard Sources/ClaudeUsage/*.swift)

# Direct swiftc build: the SPM manifest loader in the current macOS Command
# Line Tools is broken (ManifestAPI dylib is missing symbols its own
# swiftinterface declares), and this app has no dependencies anyway.
.PHONY: build app install run check clean

build: .build/$(APP)

.build/$(APP): $(SOURCES)
	mkdir -p .build
	swiftc -O -swift-version 5 $(SOURCES) -o .build/$(APP)

app: build
	rm -rf $(BUNDLE)
	mkdir -p $(BUNDLE)/Contents/MacOS
	cp .build/$(APP) $(BUNDLE)/Contents/MacOS/
	cp Resources/Info.plist $(BUNDLE)/Contents/
	codesign --force --sign - $(BUNDLE)

install: app
	pkill -x $(APP) 2>/dev/null || true
	rm -rf /Applications/$(APP).app
	cp -R $(BUNDLE) /Applications/
	open /Applications/$(APP).app

run: app
	pkill -x $(APP) 2>/dev/null || true
	open $(BUNDLE)

check: build
	.build/$(APP) --check

clean:
	rm -rf .build dist
