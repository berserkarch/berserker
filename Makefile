SHELL := /bin/bash

# Berserker Go backend binary (repo root, gitignored)
BINARY := berserker
BACKEND_DIR := backend

GO ?= go
GOFLAGS ?=

# Install layout (make install, used by packaging/arch/PKGBUILD)
PREFIX ?= /usr
DESTDIR ?=
SHAREDIR := $(PREFIX)/share/berserker
VERSION := $(shell cat version)

# What the shell loads at runtime; installed to $(SHAREDIR)
SHELL_FILES := shell.qml version
SHELL_DIRS := modules config translations scripts
# assets/ entries left out of the package
ASSET_EXCLUDES :=

.PHONY: all build vet lint run clean dev install dist pkg

all: build

## build: compile the Go backend into $(BINARY) at the repo root
build:
	@cd $(BACKEND_DIR) && $(GO) build -mod=vendor -trimpath $(GOFLAGS) \
		-ldflags "-X main.version=$(VERSION)" -o ../$(BINARY) ./cmd/berserker
	@echo "Built ./$(BINARY)"

## install: install the binary and shell files under $(DESTDIR)$(PREFIX)
install:
	@[ -x $(BINARY) ] || $(MAKE) build
	install -Dm755 $(BINARY) "$(DESTDIR)$(PREFIX)/bin/berserker"
	install -dm755 "$(DESTDIR)$(SHAREDIR)"
	install -m644 $(SHELL_FILES) "$(DESTDIR)$(SHAREDIR)/"
	cp -r --no-preserve=ownership $(SHELL_DIRS) "$(DESTDIR)$(SHAREDIR)/"
	install -dm755 "$(DESTDIR)$(SHAREDIR)/assets"
	for f in assets/*; do \
		case " $(ASSET_EXCLUDES) " in *" $${f#assets/} "*) continue ;; esac; \
		cp -r --no-preserve=ownership "$$f" "$(DESTDIR)$(SHAREDIR)/assets/"; \
	done
	find "$(DESTDIR)$(SHAREDIR)" -name 'AGENTS.md' -delete
	chmod 755 "$(DESTDIR)$(SHAREDIR)/scripts/"*.sh
	install -Dm644 LICENSE "$(DESTDIR)$(PREFIX)/share/licenses/berserker/LICENSE"
	install -Dm644 assets/fonts/phosphor/LICENSE \
		"$(DESTDIR)$(PREFIX)/share/licenses/berserker/LICENSE.phosphor-icons"
	install -Dm644 README.md "$(DESTDIR)$(PREFIX)/share/doc/berserker/README.md"
	install -Dm644 CREDITS.md "$(DESTDIR)$(PREFIX)/share/doc/berserker/CREDITS.md"

## dist: source tarball of the working tree (tracked and new files, not
##       ignored ones), for packaging/arch/PKGBUILD
dist:
	@mkdir -p dist
	@git ls-files -co --exclude-standard -z | while IFS= read -r -d '' f; do \
		[ -e "$$f" ] && printf '%s\0' "$$f"; done | \
		tar --null -T - --transform 's,^,berserker-$(VERSION)/,' \
			-czf dist/berserker-$(VERSION).tar.gz
	@echo "Wrote dist/berserker-$(VERSION).tar.gz"

## package: build the Arch package from the working tree into dist/
pkg: dist
	@cp dist/berserker-$(VERSION).tar.gz packaging/arch/
	@cd packaging/arch && makepkg --nodeps -f --cleanbuild $(MAKEPKG_FLAGS) && \
		mv -f berserker-$(VERSION)-*.pkg.tar.zst ../../dist/ && \
		rm -rf src pkg berserker-$(VERSION).tar.gz
	@ls dist/*.pkg.tar.zst

pkg-sign: dist
	@cp dist/berserker-$(VERSION).tar.gz packaging/arch/
	@cd packaging/arch && makepkg --nodeps -f --cleanbuild --sign $(MAKEPKG_FLAGS) && \
		mv -f berserker-$(VERSION)-*.pkg.tar.zst* ../../dist/ && \
		rm -rf src pkg berserker-$(VERSION).tar.gz
	@ls dist/*.pkg.tar.zst*

## vet: run go vet on the backend
vet:
	@cd $(BACKEND_DIR) && $(GO) vet ./...

## lint: go vet + QML lint (best effort)
lint: vet

## run: build and launch the shell (the berserker binary itself is the
##       daemon; it supervises Quickshell and berserkerctl children)
run: build
	@./$(BINARY)

## dev: alias for run
dev: build
	@./$(BINARY)

## clean: remove the compiled binary and dist/
clean:
	@rm -rf $(BINARY) dist
	@echo "Removed ./$(BINARY) and dist/"
