.PHONY: help open generate build test clean

help:           ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'

open:           ## Regenerate project and open in Xcode
	@bin/generate.sh

generate:       ## Regenerate TopUpLah.xcodeproj only (no open)
	@bin/generate.sh --no-open

build:          ## Build the iOS app for the simulator
	@xcodebuild \
		-project TopUpLah.xcodeproj \
		-scheme TopUpLah \
		-configuration Debug \
		-destination 'generic/platform=iOS Simulator' \
		build

test:           ## Run unit tests
	@xcodebuild \
		-project TopUpLah.xcodeproj \
		-scheme TopUpLah \
		-destination 'platform=iOS Simulator,name=iPhone 15 Pro' \
		test

clean:          ## Remove generated artifacts
	@rm -rf TopUpLah.xcodeproj
	@rm -rf ~/Library/Developer/Xcode/DerivedData/TopUpLah-*
