.PHONY: build
build:
	mkdir -p out
	docker run --rm --platform linux/amd64 \
		-v "$(CURDIR)/build:/src/build:ro" \
		-v "$(CURDIR)/manifest.yaml:/src/manifest.yaml:ro" \
		-v "$(CURDIR)/out:/src/out" -w /src ubuntu:26.04 bash build/build.sh
	cd out && sha256sum -c SHA256SUMS
