# Flatcore shared build interface (GNU Make + Bash)
# Use Git Bash on Windows and Bash on Linux/WSL.

SHELL := bash
.DEFAULT_GOAL := build

FASM ?= fasm
PREFIX ?= /usr/local
DESTDIR ?=

UNAME_S := $(shell uname -s 2>/dev/null || echo unknown)
WINDOWS := 0
ifeq ($(OS),Windows_NT)
WINDOWS := 1
endif
ifneq (,$(findstring MINGW,$(UNAME_S)))
WINDOWS := 1
endif
ifneq (,$(findstring MSYS,$(UNAME_S)))
WINDOWS := 1
endif
ifneq (,$(findstring CYGWIN,$(UNAME_S)))
WINDOWS := 1
endif

ASM_FILES := $(shell find src -type f -name '*.inc') $(shell find src -type f -name '*.asm')
COMMANDS := help echo true false pwd cat ls mkdir rmdir rm touch cp mv clear uname basename dirname head wc ln readlink stat chmod kill sync id hostname uptime sleep

ifeq ($(WINDOWS),1)
BUILD_DIR := build/windows
FLATCORE := $(BUILD_DIR)/flatcore.exe
RUNTIME_TEST := $(BUILD_DIR)/runtime-selftest.exe
else
BUILD_DIR := build
FLATCORE := $(BUILD_DIR)/flatcore
RUNTIME_TEST := $(BUILD_DIR)/runtime-selftest
endif

.PHONY: build links test clean install

build: $(FLATCORE) links

$(FLATCORE): src/flatcore.asm $(ASM_FILES)
ifeq ($(WINDOWS),1)
	@mkdir -p "$(BUILD_DIR)"
	@FASM_DIR="$$(dirname "$$(command -v "$(FASM)")")"; \
	 if command -v cygpath >/dev/null 2>&1; then \
	   export INCLUDE="$$(cygpath -w "$$FASM_DIR/include");$\${INCLUDE}"; \
	 else \
	   export INCLUDE="$$FASM_DIR/include;$\${INCLUDE}"; \
	 fi; \
	"$(FASM)" src/platform/windows/flatcore.asm "$@"
	@echo "Built: $@"
else
	@mkdir -p "$(BUILD_DIR)"
	"$(FASM)" src/flatcore.asm "$@"
	@echo "Built: $@"
endif

links: $(FLATCORE)
	@mkdir -p "$(BUILD_DIR)/bin"
ifeq ($(WINDOWS),1)
	@for command in $(COMMANDS); do cp -f "$(FLATCORE)" "$(BUILD_DIR)/bin/$$command.exe"; done
else
	@for command in $(COMMANDS); do ln -sfn ../$$(basename "$(FLATCORE)") "$(BUILD_DIR)/bin/$$command"; done
endif
	@echo "Created command aliases in $(BUILD_DIR)/bin"

test: build
ifeq ($(WINDOWS),1)
	@FASM_DIR="$$(dirname "$$(command -v "$(FASM)")")"; \
	 if command -v cygpath >/dev/null 2>&1; then \
	   export INCLUDE="$$(cygpath -w "$$FASM_DIR/include");$\${INCLUDE}"; \
	 else \
	   export INCLUDE="$$FASM_DIR/include;$\${INCLUDE}"; \
	 fi; \
	"$(FASM)" tests/runtime-windows.asm "$(RUNTIME_TEST)"
	@"$(RUNTIME_TEST)"
	@echo "Flatcore shared runtime and Windows backend tests passed."
	@cmd.exe /c "$$(cygpath -w tests/windows-smoke.bat)"
else
	"$(FASM)" tests/runtime-linux.asm "$(RUNTIME_TEST)"
	"$(RUNTIME_TEST)"
	@echo "Flatcore shared runtime helper tests passed."
	@tests/smoke.sh "$(BUILD_DIR)"
endif

clean:
	rm -rf build

install: build
ifeq ($(WINDOWS),1)
	@echo "Install is not supported by this Makefile on Windows; use the built executable and command aliases." >&2
	@exit 2
else
	@mkdir -p "$(DESTDIR)$(PREFIX)/bin"
	@install -m 755 "$(FLATCORE)" "$(DESTDIR)$(PREFIX)/bin/flatcore"
	@for command in $(COMMANDS); do ln -sfn flatcore "$(DESTDIR)$(PREFIX)/bin/$$command"; done
	@echo "Installed Flatcore into $(DESTDIR)$(PREFIX)/bin"
endif
