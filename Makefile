.DEFAULT_GOAL := help

# Resolve Flutter binary: respect explicit FLUTTER override, otherwise PATH,
# otherwise the local macOS SDK installation path.
DEFAULT_LOCAL_FLUTTER := /Users/seanrafferty/Documents/sdks/flutter/bin/flutter
FLUTTER ?= $(shell if command -v flutter >/dev/null 2>&1; then command -v flutter; elif [ -x "$(DEFAULT_LOCAL_FLUTTER)" ]; then printf '%s' "$(DEFAULT_LOCAL_FLUTTER)"; else printf 'flutter'; fi)

# Resolve JDK 21 so Gradle uses a compatible Java runtime even when Android
# Studio bundles a newer JDK.
DEFAULT_MAC_JDK21 := /opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
INTEL_MAC_JDK21 := /usr/local/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
JDK_DIR ?= $(shell if [ -d "$(DEFAULT_MAC_JDK21)" ]; then printf '%s' "$(DEFAULT_MAC_JDK21)"; elif [ -d "$(INTEL_MAC_JDK21)" ]; then printf '%s' "$(INTEL_MAC_JDK21)"; elif /usr/libexec/java_home -v 21 >/dev/null 2>&1; then /usr/libexec/java_home -v 21; fi)
ifneq ($(strip $(JDK_DIR)),)
export JAVA_HOME := $(JDK_DIR)
export PATH := $(JDK_DIR)/bin:$(PATH)
endif

# Configuration variables
BUILD_MODE ?= release
BUILD_TARGET ?= both
BUILD_NUMBER ?= $(shell ./scripts/resolve_version.sh --field BUILD_NUMBER)
GIT_TAG ?= $(shell ./scripts/resolve_version.sh --field GIT_TAG)
GIT_SHA ?= $(shell ./scripts/resolve_version.sh --field GIT_SHA)
VERSION ?=
BUILD_NAME ?= $(shell ./scripts/resolve_version.sh --version "$(VERSION)" --build-number "$(BUILD_NUMBER)" --git-tag "$(GIT_TAG)" --field BUILD_NAME)
DEVICE_ID ?=
SKIP_TESTS ?= false
SPLIT_PER_ABI ?= false

DEVICE_FLAG := $(if $(DEVICE_ID), -d "$(DEVICE_ID)",)
SPLIT_PER_ABI_FLAG := $(if $(filter true,$(SPLIT_PER_ABI)), --split-per-abi,)
ANDROID_BUILD_TEST_TARGETS := $(if $(filter true,$(SKIP_TESTS)),,analyze test)
ANDROID_BUILD_ARTIFACT_TARGETS := $(if $(filter apk,$(BUILD_TARGET)),android-apk,$(if $(filter aab,$(BUILD_TARGET)),android-aab,android-apk android-aab))
VERSION_DART_DEFINES := \
	"--dart-define=APP_VERSION=$(BUILD_NAME)" \
	"--dart-define=APP_BUILD_NUMBER=$(BUILD_NUMBER)" \
	$(if $(strip $(GIT_TAG)),"--dart-define=APP_GIT_TAG=$(GIT_TAG)",) \
	$(if $(strip $(GIT_SHA)),"--dart-define=APP_GIT_SHA=$(GIT_SHA)",)

.PHONY: \
	help \
	validate-build-mode \
	validate-build-target \
	pub-get \
	deps \
	codegen \
	analyze \
	test \
	clean \
	ci \
	version \
	version-set \
	android-jdk \
	android-keystore \
	android-keystore-setup \
	android-apk \
	android-aab \
	android-build \
	android-run \
	android-install \
	android-clean

help:
	@echo "Sudo Lift Makefile Controls"
	@echo ""
	@echo "Flutter Targets:"
	@echo "  make pub-get (deps)         Install Flutter dependencies (flutter pub get)"
	@echo "  make codegen                Run Drift/build_runner code generation"
	@echo "  make analyze                Run static analysis (flutter analyze)"
	@echo "  make test                   Run Flutter unit, database & widget tests"
	@echo "  make clean                  Clean Flutter build artifacts"
	@echo "  make ci                     Run pub-get, analyze, and test"
	@echo "  make version                Print resolved app version, build number, and git tag/SHA"
	@echo "  make version-set VERSION=X.Y.Z Update version in pubspec.yaml"
	@echo ""
	@echo "Android Build, Signing & Local Device Targets:"
	@echo "  make android-jdk            Point Flutter at resolved JDK 21 (if present)"
	@echo "  make android-keystore       Verify release keystore & key.properties (when BUILD_MODE=release)"
	@echo "  make android-keystore-setup Run scripts/setup_release_keystore.sh interactively"
	@echo "  make android-apk            Build Android APK and copy to sudo-lift-<mode>.apk"
	@echo "  make android-aab            Build Android App Bundle and copy to sudo-lift-<mode>.aab"
	@echo "  make android-build          Run CI checks, verify keystore, and build BUILD_TARGET (both|apk|aab)"
	@echo "  make android-run            Build & run Android app on local device (default: release)"
	@echo "  make android-install        Build APK and install onto connected Android device"
	@echo "  make android-clean          Clean Android Gradle & Flutter build outputs"
	@echo ""
	@echo "Variables:"
	@echo "  BUILD_MODE=$(BUILD_MODE)          (release | profile | debug)"
	@echo "  BUILD_TARGET=$(BUILD_TARGET)         (both | aab | apk)"
	@echo "  BUILD_NUMBER=$(BUILD_NUMBER)           (integer build number)"
	@echo "  BUILD_NAME=$(BUILD_NAME)       (semantic version name)"
	@echo "  VERSION=$(VERSION)                    (optional semver override, e.g. 1.2.0)"
	@echo "  GIT_TAG=$(GIT_TAG)                    (resolved git release tag if HEAD is tagged)"
	@echo "  GIT_SHA=$(GIT_SHA)             (resolved short git commit SHA)"
	@echo "  DEVICE_ID=$(DEVICE_ID)                (optional Flutter/ADB device ID)"
	@echo "  SKIP_TESTS=$(SKIP_TESTS)           (true | false)"
	@echo "  SPLIT_PER_ABI=$(SPLIT_PER_ABI)        (true | false — APK only)"
	@echo "  FLUTTER=$(FLUTTER)"
	@echo "  JDK_DIR=$(JDK_DIR)"
	@echo ""
	@echo "Examples:"
	@echo "  make android-build"
	@echo "  make android-build BUILD_MODE=release BUILD_TARGET=aab"
	@echo "  make android-apk SPLIT_PER_ABI=true"
	@echo "  make android-run BUILD_MODE=debug DEVICE_ID=emulator-5554"
	@echo "  make android-install SKIP_TESTS=true"

validate-build-mode:
	$(if $(filter-out release profile debug,$(BUILD_MODE)),$(error Invalid BUILD_MODE='$(BUILD_MODE)'. Allowed values: release, profile, debug))

validate-build-target:
	$(if $(filter-out both aab apk,$(BUILD_TARGET)),$(error Invalid BUILD_TARGET='$(BUILD_TARGET)'. Allowed values: both, aab, apk))

pub-get:
	"$(FLUTTER)" pub get

deps: pub-get

codegen:
	"$(FLUTTER)" pub run build_runner build --delete-conflicting-outputs

analyze:
	"$(FLUTTER)" analyze

test:
	"$(FLUTTER)" test

clean:
	"$(FLUTTER)" clean

ci: pub-get analyze test

version:
	@./scripts/resolve_version.sh --version "$(VERSION)" --build-number "$(BUILD_NUMBER)" --git-tag "$(GIT_TAG)" --git-sha "$(GIT_SHA)"
	@echo ""
	@echo "To tag a manual release build for Play Store / CI:"
	@echo "  git tag v$(BUILD_NAME) && git push origin v$(BUILD_NAME)"

version-set:
	@if [ -z "$(VERSION)" ]; then \
		echo "Error: VERSION is required. Example: make version-set VERSION=1.2.0" >&2; \
		exit 1; \
	fi
	@resolved_ver="$$( ./scripts/resolve_version.sh --version "$(VERSION)" --build-number "$(BUILD_NUMBER)" --field BUILD_NAME )"; \
	python3 -c 'import pathlib, re, sys; p = pathlib.Path("pubspec.yaml"); text = p.read_text(encoding="utf-8"); new_line = f"version: {sys.argv[1]}+{sys.argv[2]}"; updated, count = re.subn(r"^version:\s*[^\s#]+", new_line, text, count=1, flags=re.MULTILINE); assert count == 1, "Could not find version field in pubspec.yaml"; p.write_text(updated, encoding="utf-8"); print(f"Updated pubspec.yaml to {new_line}")' "$$resolved_ver" "$(BUILD_NUMBER)"

android-jdk:
ifneq ($(strip $(JDK_DIR)),)
	@"$(FLUTTER)" config --jdk-dir="$(JDK_DIR)" >/dev/null
endif

android-keystore: validate-build-mode
ifeq ($(BUILD_MODE),release)
	@env_ks="$${KEYSTORE_PATH:-$${ANDROID_KEYSTORE_PATH:-}}"; \
	env_sp="$${STORE_PASSWORD:-$${ANDROID_KEYSTORE_PASSWORD:-}}"; \
	env_kp="$${KEY_PASSWORD:-$${ANDROID_KEY_PASSWORD:-}}"; \
	env_ka="$${KEY_ALIAS:-$${ANDROID_KEY_ALIAS:-}}"; \
	if [ -n "$$env_ks" ] && [ -f "$$env_ks" ] && [ -n "$$env_sp" ] && [ -n "$$env_kp" ] && [ -n "$$env_ka" ]; then \
		echo "Release signing configured via environment variables."; \
		exit 0; \
	fi; \
	cd android && \
	if [ -f "app/upload-keystore.jks" ] && [ -f "key.properties" ]; then \
		echo "Release upload keystore verified."; \
	elif [ -f "app/upload-keystore.jks" ] && [ ! -f "key.properties" ]; then \
		echo "Error: android/app/upload-keystore.jks exists, but android/key.properties is missing." >&2; \
		echo "Create android/key.properties or run 'make android-keystore-setup'." >&2; \
		exit 1; \
	elif [ ! -f "app/upload-keystore.jks" ] && [ -f "key.properties" ]; then \
		echo "Error: android/key.properties exists, but android/app/upload-keystore.jks is missing." >&2; \
		echo "Restore your upload keystore or run 'make android-keystore-setup'." >&2; \
		exit 1; \
	else \
		echo "No release keystore found. Generating local upload keystore at android/app/upload-keystore.jks..."; \
		local_pass="$$(openssl rand -base64 18 | tr -dc 'a-zA-Z0-9' | head -c 20)"; \
		keytool -genkeypair -v -keystore app/upload-keystore.jks \
			-alias upload -keyalg RSA -keysize 2048 -validity 10000 \
			-storepass "$$local_pass" -keypass "$$local_pass" \
			-dname "CN=Sudo Lift Local, OU=Mobile, O=Sudo Lift, L=Unknown, ST=Unknown, C=US"; \
		printf 'storePassword=%s\nkeyPassword=%s\nkeyAlias=upload\nstoreFile=upload-keystore.jks\n' \
			"$$local_pass" "$$local_pass" > key.properties; \
		chmod 600 key.properties; \
		echo "WARNING: Generated a local-only keystore. Run 'make android-keystore-setup' for a backed-up Play Store upload key."; \
	fi
else
	@echo "Building in $(BUILD_MODE) mode. Default Android debug signing will be used."
endif

android-keystore-setup:
	./scripts/setup_release_keystore.sh

android-apk: validate-build-mode android-jdk android-keystore
	"$(FLUTTER)" build apk --$(BUILD_MODE)$(SPLIT_PER_ABI_FLAG) \
		--build-number=$(BUILD_NUMBER) \
		--build-name=$(BUILD_NAME) $(VERSION_DART_DEFINES)
	@if [ "$(SPLIT_PER_ABI)" = "true" ]; then \
		for apk in build/app/outputs/flutter-apk/app-*-$(BUILD_MODE).apk; do \
			abi_name="$${apk#build/app/outputs/flutter-apk/app-}"; \
			cp "$$apk" "build/app/outputs/flutter-apk/sudo-lift-$$abi_name"; \
			echo "APK written to build/app/outputs/flutter-apk/sudo-lift-$$abi_name"; \
		done; \
	else \
		cp "build/app/outputs/flutter-apk/app-$(BUILD_MODE).apk" "build/app/outputs/flutter-apk/sudo-lift-$(BUILD_MODE).apk"; \
		echo "APK written to build/app/outputs/flutter-apk/sudo-lift-$(BUILD_MODE).apk"; \
	fi

android-aab: validate-build-mode android-jdk android-keystore
	"$(FLUTTER)" build appbundle --$(BUILD_MODE) \
		--build-number=$(BUILD_NUMBER) \
		--build-name=$(BUILD_NAME) $(VERSION_DART_DEFINES)
	cp "build/app/outputs/bundle/$(BUILD_MODE)/app-$(BUILD_MODE).aab" "build/app/outputs/bundle/$(BUILD_MODE)/sudo-lift-$(BUILD_MODE).aab"
	@echo "AAB written to build/app/outputs/bundle/$(BUILD_MODE)/sudo-lift-$(BUILD_MODE).aab"

android-build: validate-build-mode validate-build-target pub-get $(ANDROID_BUILD_TEST_TARGETS) android-keystore $(ANDROID_BUILD_ARTIFACT_TARGETS)

android-run: validate-build-mode android-jdk android-keystore
	"$(FLUTTER)" run --$(BUILD_MODE)$(DEVICE_FLAG) $(VERSION_DART_DEFINES)

android-install: validate-build-mode android-apk
	"$(FLUTTER)" install --$(BUILD_MODE)$(DEVICE_FLAG)

android-clean:
	cd android && ./gradlew clean
	"$(FLUTTER)" clean
