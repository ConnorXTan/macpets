# Mac Pets — the pet app (Swift) and the sensor lab (C) it is built on.
#
# The C side is the original lightswitch engine: a hardware-free gesture
# detector plus a CLI for watching, recording and replaying the sensor.
#
#   make            build build/lightswitch
#   make test       build and run the unit tests (no sensor required)
#   make demo       replay the committed fixtures through the detector
#   make traces     regenerate the fixtures in tests/traces
#   make ci         warnings-as-errors build plus tests
#   make check      everything CI runs, on a copy (scripts/check.sh)
#   make install    install to $(PREFIX)/bin  (default /usr/local)
#   make app        build/MacPets.app, the pet (Swift)
#   make swift-test the Swift unit tests (the C suite is `make test`)
#   make run        build the app and open it
#   make demo-frames render the pet's animation for the demo video into demo/public

CC      ?= cc
CFLAGS  ?= -O2 -g
PREFIX  ?= /usr/local

BUILD   := build
WARN    := -Wall -Wextra -Wshadow -Wstrict-prototypes -Wmissing-prototypes
BASE    := -std=c11 -Iinclude $(WARN) $(CFLAGS)

UNAME_S := $(shell uname -s)
ifeq ($(UNAME_S),Darwin)
  # Darwin's default namespace already exposes POSIX; forcing _POSIX_C_SOURCE
  # here would hide symbols the system frameworks need.
  ALL_CFLAGS := $(BASE) -DLS_HAVE_IOKIT=1
  PLATFORM_SRC_C := src/sensor_iokit.c
  PLATFORM_SRC_M := src/mediakey_macos.m src/overlay_macos.m
  FRAMEWORKS := -framework CoreFoundation -framework IOKit \
                -framework ApplicationServices -framework AppKit \
                -framework QuartzCore
  # Core action.o calls ls_media_key_post on Darwin, so tests link it too.
  TEST_PLATFORM_OBJ := $(BUILD)/mediakey_macos.o
else
  ALL_CFLAGS := $(BASE) -DLS_HAVE_IOKIT=0 -D_POSIX_C_SOURCE=200809L
  PLATFORM_SRC_C :=
  PLATFORM_SRC_M :=
  FRAMEWORKS :=
  TEST_PLATFORM_OBJ :=
endif

LDLIBS := -lm

CORE_SRC := src/detector.c src/config.c src/action.c src/trace.c \
            src/sensor.c src/sensor_replay.c src/ui.c src/glow.c

CORE_OBJ     := $(patsubst src/%.c,$(BUILD)/%.o,$(CORE_SRC))
PLATFORM_OBJ := $(patsubst src/%.c,$(BUILD)/%.o,$(PLATFORM_SRC_C)) \
                $(patsubst src/%.m,$(BUILD)/%.o,$(PLATFORM_SRC_M))
APP_OBJ      := $(CORE_OBJ) $(PLATFORM_OBJ) $(BUILD)/main.o

TEST_SRC := tests/test_detector.c tests/test_config.c tests/test_action.c \
            tests/test_trace.c tests/test_ui.c tests/test_glow.c
TEST_BIN := $(patsubst tests/%.c,$(BUILD)/%,$(TEST_SRC))

TRACES := idle tap double_tap hold walk_past drift dark office_session
TRACE_FILES := $(patsubst %,tests/traces/%.lstrace,$(TRACES))

.PHONY: all test demo traces ci check clean install uninstall help app run cloud-app release publish swift swift-test icon demo-frames

all: $(BUILD)/lightswitch

$(BUILD):
	@mkdir -p $(BUILD)

$(BUILD)/%.o: src/%.c | $(BUILD)
	$(CC) $(ALL_CFLAGS) -c $< -o $@

$(BUILD)/%.o: src/%.m | $(BUILD)
	$(CC) $(ALL_CFLAGS) -fobjc-arc -c $< -o $@

$(BUILD)/lightswitch: $(APP_OBJ)
	$(CC) $(ALL_CFLAGS) $^ -o $@ $(FRAMEWORKS) $(LDLIBS)

$(BUILD)/lstrace-synth: tools/lstrace-synth.c | $(BUILD)
	$(CC) $(ALL_CFLAGS) $< -o $@ $(LDLIBS)

$(BUILD)/touchprobe: tools/touchprobe.c | $(BUILD)
ifeq ($(UNAME_S),Darwin)
	$(CC) $(ALL_CFLAGS) $< -o $@ -framework CoreFoundation -framework IOKit
else
	@echo "touchprobe is macOS-only; skipping"
endif

# Every test links the whole core; the objects are tiny and it keeps the
# dependency list from rotting as tests grow.
$(BUILD)/test_%: tests/test_%.c $(CORE_OBJ) $(TEST_PLATFORM_OBJ) tests/harness.h | $(BUILD)
	$(CC) $(ALL_CFLAGS) -Itests $< $(CORE_OBJ) $(TEST_PLATFORM_OBJ) -o $@ $(FRAMEWORKS) $(LDLIBS)

test: $(TEST_BIN)
	@echo
	@fail=0; for t in $(TEST_BIN); do ./$$t || fail=1; done; \
	 if [ $$fail -ne 0 ]; then echo "TESTS FAILED"; exit 1; fi; \
	 echo "all tests passed"

# Replay every fixture through the real binary — the fastest way to see what
# the detector does without owning the hardware.
demo: $(BUILD)/lightswitch
	@echo "Replaying recorded traces through the detector."
	@echo "Each fixture is a scenario; the lines under it are what was recognised."
	@echo
	@for f in $(TRACE_FILES); do \
	   printf '  %s\n' "$$(basename $$f .lstrace)"; \
	   out=$$($(BUILD)/lightswitch --no-config --replay $$f 2>&1 \
	          | grep -E '^\[|too low' || true); \
	   if [ -n "$$out" ]; then \
	     printf '%s\n' "$$out" | sed 's/^/      /'; \
	   else \
	     echo "      (nothing — correctly ignored)"; \
	   fi; \
	 done

traces: $(BUILD)/lstrace-synth
	@mkdir -p tests/traces
	@for s in $(TRACES); do \
	   $(BUILD)/lstrace-synth $$s > tests/traces/$$s.lstrace && \
	   echo "wrote tests/traces/$$s.lstrace"; \
	 done

ci:
	$(MAKE) clean
	$(MAKE) CFLAGS="-O2 -g -Werror" all test
	$(MAKE) CFLAGS="-O2 -g -Werror" $(BUILD)/lstrace-synth

# Everything .github/workflows/ci.yml runs, on copies under .build/check
# (never here: `make ci` deletes build/). The pre-push hook runs it too.
check:
	scripts/check.sh

install: $(BUILD)/lightswitch
	install -d $(DESTDIR)$(PREFIX)/bin
	install -m 755 $(BUILD)/lightswitch $(DESTDIR)$(PREFIX)/bin/lightswitch

uninstall:
	rm -f $(DESTDIR)$(PREFIX)/bin/lightswitch

clean:
	rm -rf $(BUILD)

help:
	@sed -n '1,18p' Makefile | sed 's/^# \{0,1\}//'

# ---- the app -----------------------------------------------------------------
# The Swift package (Package.swift) builds the pet app; this wraps the
# release binary as a bundle so Launch Services treats it as an app (menu bar
# extra, LSUIElement, login item).

APP        := $(BUILD)/MacPets.app
# The server the bundled app talks to: the local stack (`supabase start`)
# unless pointed at the cloud project, e.g.
#   make -B app SUPABASE_URL=https://<ref>.supabase.co SUPABASE_KEY=sb_publishable_...
SUPABASE_URL ?= http://127.0.0.1:54321
SUPABASE_KEY ?= sb_publishable_ACJWlzQHlZjBrEguHvfOxg_3BJgxAaH
# Where the app looks for updates (Sparkle's appcast). Empty, so a build
# never updates itself, except `make release`, which sets it.
UPDATE_FEED  ?=
# Who signs the bundle. A real certificate keeps the app's identity the same
# from build to build, so the Keychain (the saved sign-in) and the camera
# permission don't ask again after every rebuild; without one it's signed
# ad hoc ("-"). Override with `make app SIGN_IDENTITY=...`.
SIGN_IDENTITY ?= $(shell security find-identity -v -p codesigning 2>/dev/null | grep -q "Apple Development: CONNOR XIAOYAN TAN" && echo "Apple Development: CONNOR XIAOYAN TAN" || echo -)
ICNS       := $(BUILD)/MacPets.icns
SWIFT_REL  := .build/release/MacPets
SWIFT_SRC  := Package.swift $(shell find MacPets src include -type f 2>/dev/null)

$(ICNS): tools/mkicon.swift | $(BUILD)
	swift tools/mkicon.swift $(BUILD)/MacPets.iconset
	iconutil -c icns $(BUILD)/MacPets.iconset -o $(ICNS)

icon: $(ICNS)

swift:
	swift build

swift-test:
	swift test

app: $(APP)

$(APP): $(SWIFT_SRC) $(ICNS)
	swift build -c release
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS $(APP)/Contents/Resources
	cp $(SWIFT_REL) $(APP)/Contents/MacOS/MacPets
	ditto .build/release/Sparkle.framework $(APP)/Contents/Frameworks/Sparkle.framework
	install_name_tool -add_rpath @executable_path/../Frameworks $(APP)/Contents/MacOS/MacPets
	cp MacPets/Info.plist $(APP)/Contents/Info.plist
	plutil -replace SupabaseURL -string '$(SUPABASE_URL)' $(APP)/Contents/Info.plist
	plutil -replace SupabaseKey -string '$(SUPABASE_KEY)' $(APP)/Contents/Info.plist
	$(if $(UPDATE_FEED),plutil -replace SUFeedURL -string '$(UPDATE_FEED)' $(APP)/Contents/Info.plist)
	cp $(ICNS) $(APP)/Contents/Resources/MacPets.icns
	cp -R MacPets/Resources/Sounds $(APP)/Contents/Resources/Sounds
	tools/sign-app.sh "$(SIGN_IDENTITY)" $(APP)
	@echo "built $(APP)"

run: app
	open $(APP)

# The app pointed at the cloud project, for testers: build/cloud/MacPets.app
# and a zip of it to share. build/MacPets.app is rebuilt for the local stack
# afterwards, so the everyday build stays local.
CLOUD_URL  ?= https://qcbjqsiiyuqjceswbbhw.supabase.co
CLOUD_KEY  ?= sb_publishable_pyNHWaomB4yDvF1rWTdq-w_Tx8D6J5o
CLOUD_APP  := $(BUILD)/cloud/MacPets.app

cloud-app:
	$(MAKE) -B app SUPABASE_URL=$(CLOUD_URL) SUPABASE_KEY=$(CLOUD_KEY)
	rm -rf $(BUILD)/cloud
	mkdir -p $(BUILD)/cloud
	ditto $(APP) $(CLOUD_APP)
	cd $(BUILD)/cloud && ditto -c -k --keepParent MacPets.app MacPets.zip
	$(MAKE) -B app
	@echo "built $(CLOUD_APP) and $(BUILD)/cloud/MacPets.zip"

# The cloud app for anyone to download: signed with the Developer ID
# certificate and the hardened runtime, notarized by Apple and stapled, so it
# opens without a Gatekeeper warning. build/release/MacPets.zip is the one to
# share. Needs, once: a "Developer ID Application" certificate in the login
# keychain (Xcode > Settings > Accounts > Manage Certificates), and notarytool
# credentials saved under NOTARY_PROFILE:
#   xcrun notarytool store-credentials macpets-notary --apple-id <you> --team-id <team>
RELEASE_IDENTITY ?= $(shell security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Developer ID Application: [^"]*\)".*/\1/p' | head -1)
NOTARY_PROFILE   ?= macpets-notary
# The appcast releases check, served by the site from releases/latest.json.
RELEASE_FEED     ?= https://macpets-site.vercel.app/appcast.xml
ENTITLEMENTS     := MacPets/MacPets.entitlements
RELEASE_DIR      := $(BUILD)/release
# dmgbuild lays out the disk image window (tools/dmg). 1.6.7 or later: older
# ones write a background bookmark that Finder on macOS 26.2+ can't follow,
# so the window shows blank. It needs Python 3.10 or later.
DMG_PYTHON       ?= $(shell for p in python3.14 python3.13 python3.12 python3.11 python3.10; do command -v $$p && break; done)
DMG_VENV         := .build/dmg-venv
DMGBUILD         := $(DMG_VENV)/bin/dmgbuild

release: $(DMGBUILD)
	@test -n "$(RELEASE_IDENTITY)" || { echo "no Developer ID Application certificate in the keychain"; exit 1; }
	$(MAKE) -B app SUPABASE_URL=$(CLOUD_URL) SUPABASE_KEY=$(CLOUD_KEY) UPDATE_FEED=$(RELEASE_FEED)
	tools/sign-app.sh "$(RELEASE_IDENTITY)" $(APP) $(ENTITLEMENTS)
	rm -rf $(RELEASE_DIR)
	mkdir -p $(RELEASE_DIR)
	ditto $(APP) $(RELEASE_DIR)/MacPets.app
	cd $(RELEASE_DIR) && ditto -c -k --keepParent MacPets.app upload.zip
	xcrun notarytool submit $(RELEASE_DIR)/upload.zip --keychain-profile $(NOTARY_PROFILE) --wait
	xcrun stapler staple $(RELEASE_DIR)/MacPets.app
	rm $(RELEASE_DIR)/upload.zip
	cd $(RELEASE_DIR) && ditto -c -k --keepParent MacPets.app MacPets.zip
	spctl --assess --type execute --verbose $(RELEASE_DIR)/MacPets.app
	# The download: a disk image whose window says drag it into Applications.
	# Signed, notarized and stapled itself, so it opens with no warning even
	# offline. The zip stays for Sparkle's updates.
	$(DMGBUILD) -s tools/dmg/settings.py -D app=$(RELEASE_DIR)/MacPets.app "Mac Pets" $(RELEASE_DIR)/MacPets.dmg
	codesign --sign "$(RELEASE_IDENTITY)" --timestamp $(RELEASE_DIR)/MacPets.dmg
	xcrun notarytool submit $(RELEASE_DIR)/MacPets.dmg --keychain-profile $(NOTARY_PROFILE) --wait
	xcrun stapler staple $(RELEASE_DIR)/MacPets.dmg
	spctl --assess --type open --context context:primary-signature --verbose $(RELEASE_DIR)/MacPets.dmg
	$(MAKE) -B app
	@echo "notarized $(RELEASE_DIR)/MacPets.zip and $(RELEASE_DIR)/MacPets.dmg"

$(DMGBUILD):
	@test -n "$(DMG_PYTHON)" || { echo "dmgbuild needs Python 3.10 or later"; exit 1; }
	$(DMG_PYTHON) -m venv $(DMG_VENV)
	$(DMG_VENV)/bin/pip install --quiet dmgbuild==1.6.7

# Puts the notarized disk image and zip on the website (Vercel Blob in the
# macpets-site repo): the download button gets the disk image, Sparkle's
# updates the zip. Run after `make release`.
publish:
	tools/publish.sh

# Transparent PNG frames of the real pet animation (and a few stills) for the
# Remotion video in demo/. The "mine" clip reads your pet library, read-only.
# The video shows only Mochi (and your pet on the friends board), so no dog by
# default; set DEMO_DOG to a photo to render one.
DEMO_DOG ?=
# The video shows Mochi large, so its frames are rendered at 4x.
DEMO_SCALE ?= 4

demo-frames:
	swift build
	MACPETS_RENDER_DEMO=$(CURDIR)/demo/public MACPETS_DEMO_DOG=$(if $(DEMO_DOG),$(abspath $(DEMO_DOG))) MACPETS_DEMO_SCALE=$(DEMO_SCALE) .build/debug/MacPets
