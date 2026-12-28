.PHONY: test app run install release release-universal clean

VERSION ?= $(shell tr -d '[:space:]' < VERSION)

test:
	swift test

app:
	VERSION=$(VERSION) ./scripts/bundle_app.sh

run: app
	open dist/GemimiPet.app

install:
	VERSION=$(VERSION) ./scripts/install.sh

release:
	./scripts/release.sh $(VERSION)

release-universal:
	UNIVERSAL=1 ./scripts/release.sh $(VERSION)

clean:
	swift package clean
	rm -rf .build dist
