.PHONY: bootstrap gen build run test e2e perf clean
DERIVED := build/DerivedData
APP := $(DERIVED)/Build/Products/Debug/Dew.app
CONFIG ?= Debug

bootstrap:
	scripts/bootstrap-cef.sh

gen:
ifeq ($(PUBLIC),1)
	@mkdir -p build && sed '/# private-begin/,/# private-end/d' project.yml > build/project-public.yml
	xcodegen generate --quiet --spec build/project-public.yml --project-root . --project .
else
	xcodegen generate --quiet
endif

build: gen
	xcodebuild -project Dew.xcodeproj -scheme Dew -configuration $(CONFIG) -derivedDataPath $(DERIVED) -quiet build

run: build
	open -n "$(DERIVED)/Build/Products/$(CONFIG)/Dew.app" --args --use-mock-keychain

test: gen
	xcodebuild -project Dew.xcodeproj -scheme Dew -configuration Debug -derivedDataPath $(DERIVED) -quiet test

e2e: build
	scripts/run-e2e.sh

perf:
	CONFIG=Release scripts/run-perf.sh

clean:
	rm -rf build Dew.xcodeproj
