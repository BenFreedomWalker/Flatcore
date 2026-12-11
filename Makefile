# Flatcore shared build interface (GNU Make + Bash)
# Use Git Bash on Windows and Bash on Linux/WSL.

SHELL := bash
.DEFAULT_GOAL := build

FASM ?= fasm
PYTHON ?= python3
FASM_INCLUDE ?=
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
BUILD_DIR := build
WINDOWS95 := $(BUILD_DIR)/flatcore95.exe
WINDOWS95_ASM := src/platform/windows95/flatcore.asm

ifeq ($(WINDOWS),1)
FLATCORE := $(BUILD_DIR)/flatcore.exe
RUNTIME_TEST := $(BUILD_DIR)/runtime-selftest.exe
WINDOWS_ASM := src/platform/windows/flatcore.asm
else
FLATCORE := $(BUILD_DIR)/flatcore
RUNTIME_TEST := $(BUILD_DIR)/runtime-selftest
WINDOWS_ASM :=
endif

.PHONY: build build-windows95 test test-windows95 clean install

build: $(FLATCORE)

build-windows95: $(WINDOWS95)

$(WINDOWS95): $(WINDOWS95_ASM) $(ASM_FILES)
	@mkdir -p "$(BUILD_DIR)"
	"$(FASM)" "$(WINDOWS95_ASM)" "$@"
	@echo "Built: $@"

$(FLATCORE): $(if $(filter 1,$(WINDOWS)),$(WINDOWS_ASM),src/flatcore.asm) $(ASM_FILES)
	@mkdir -p "$(BUILD_DIR)"
ifeq ($(WINDOWS),1)
	@FASM_INCLUDE_DIR="$(FASM_INCLUDE)"; \
	 if [ -z "$$FASM_INCLUDE_DIR" ]; then FASM_PATH=$$(command -v $(FASM)); FASM_DIR=$$(dirname "$$FASM_PATH"); FASM_INCLUDE_DIR="$$FASM_DIR/include"; fi; \
	 if [ ! -f "$$FASM_INCLUDE_DIR/win64a.inc" ]; then echo "error: win64a.inc not found; set FASM_INCLUDE to the directory containing it" >&2; exit 1; fi; \
	 if command -v cygpath >/dev/null 2>&1; then export INCLUDE="$$(cygpath -w "$$FASM_INCLUDE_DIR")"; else export INCLUDE="$$FASM_INCLUDE_DIR"; fi; \
	"$(FASM)" "$(WINDOWS_ASM)" "$@"
else
	"$(FASM)" src/flatcore.asm "$@"
endif
	@echo "Built: $@"

test: build
	@PYTHON_BIN="$(PYTHON)"; if ! command -v "$$PYTHON_BIN" >/dev/null 2>&1; then PYTHON_BIN=python; fi; if ! command -v "$$PYTHON_BIN" >/dev/null 2>&1; then echo "error: Python 3 is required for tests/smoke.py (set PYTHON=...)" >&2; exit 1; fi; FASM="$(FASM)" FASM_INCLUDE="$(FASM_INCLUDE)" "$$PYTHON_BIN" tests/smoke.py "$(FLATCORE)"

test-windows95: build-windows95
	@PYTHON_BIN="$(PYTHON)"; if ! command -v "$$PYTHON_BIN" >/dev/null 2>&1; then PYTHON_BIN=python; fi; if ! command -v "$$PYTHON_BIN" >/dev/null 2>&1; then echo "error: Python 3 is required for tests/windows95-smoke.py (set PYTHON=...)" >&2; exit 1; fi; "$$PYTHON_BIN" tests/windows95-smoke.py "$(WINDOWS95)"

clean:
	rm -rf build

install: build
ifeq ($(WINDOWS),1)
	@echo "Install is not supported by this Makefile on Windows." >&2
	@exit 2
else
	@mkdir -p "$(DESTDIR)$(PREFIX)/bin"
	@install -m 755 "$(FLATCORE)" "$(DESTDIR)$(PREFIX)/bin/flatcore"
	@echo "Installed Flatcore into $(DESTDIR)$(PREFIX)/bin"
endif
