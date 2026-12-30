APP := DisplayTrueScale
LABEL := dev.etnik.displaytruescale
BUNDLE := build/$(APP).app
INSTALL_DIR := $(HOME)/Applications
INSTALLED := $(INSTALL_DIR)/$(APP).app
AGENT := $(HOME)/Library/LaunchAgents/$(LABEL).plist
DOMAIN := gui/$(shell id -u)
VERSION := $(shell /usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Support/Info.plist)
ARCHIVE := build/$(APP)-$(VERSION).zip
SIGN_IDENTITY ?=
NOTARY_PROFILE ?=

.PHONY: build app install uninstall dist clean

build:
	swift build -c release

app: build
	rm -rf $(BUNDLE)
	mkdir -p $(BUNDLE)/Contents/MacOS $(BUNDLE)/Contents/Resources
	.build/release/$(APP) --render-iconset build/AppIcon.iconset
	iconutil -c icns build/AppIcon.iconset -o $(BUNDLE)/Contents/Resources/AppIcon.icns
	cp .build/release/$(APP) $(BUNDLE)/Contents/MacOS/$(APP)
	cp Support/Info.plist $(BUNDLE)/Contents/Info.plist
	codesign --force --sign - $(BUNDLE)

install: app
	-launchctl bootout $(DOMAIN)/$(LABEL) 2>/dev/null
	mkdir -p $(INSTALL_DIR) $(dir $(AGENT))
	rm -rf $(INSTALLED)
	cp -R $(BUNDLE) $(INSTALLED)
	$(INSTALLED)/Contents/MacOS/$(APP) --enable-login
	launchctl bootstrap $(DOMAIN) $(AGENT)

dist: app
	@test -n "$(SIGN_IDENTITY)" || (echo "SIGN_IDENTITY is required, e.g. make dist SIGN_IDENTITY='Developer ID Application: …' NOTARY_PROFILE=…" && exit 1)
	@test -n "$(NOTARY_PROFILE)" || (echo "NOTARY_PROFILE is required: the name given to xcrun notarytool store-credentials" && exit 1)
	codesign --force --options runtime --timestamp --sign "$(SIGN_IDENTITY)" $(BUNDLE)
	ditto -c -k --keepParent $(BUNDLE) $(ARCHIVE)
	xcrun notarytool submit $(ARCHIVE) --keychain-profile "$(NOTARY_PROFILE)" --wait
	xcrun stapler staple $(BUNDLE)
	rm $(ARCHIVE)
	ditto -c -k --keepParent $(BUNDLE) $(ARCHIVE)
	@echo "$(ARCHIVE)"

uninstall:
	-launchctl bootout $(DOMAIN)/$(LABEL) 2>/dev/null
	rm -f $(AGENT)
	rm -rf $(INSTALLED)

clean:
	rm -rf .build build
