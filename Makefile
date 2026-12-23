TALOS_VERSION ?= v1.14.9
.PHONY: build
build:
	mkdir -p out
	docker run --rm -e TALOS_VERSION="$(TALOS_VERSION)" --platform linux/amd64 \
		-v "$(CURDIR)/build:/src/build:ro" \
		-v "$(CURDIR)/manifest.yaml:/src/manifest.yaml:ro" \
		-v "$(CURDIR)/out:/src/out" -w /src ubuntu:26.04 bash build/build.sh
