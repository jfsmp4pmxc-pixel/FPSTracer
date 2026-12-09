# FPSTracer - build libFPSTracer.dylib cho iOS (arm64).
# Cần macOS có Xcode (hoặc Command Line Tools kèm iOS SDK).
#
#   make                 # build ra build/libFPSTracer.dylib
#   make MIN_IOS=14.0    # đổi iOS tối thiểu
#   make clean

NAME    := FPSTracer
OUT_DIR := build
TARGET  := $(OUT_DIR)/lib$(NAME).dylib

ARCHS   ?= arm64
MIN_IOS ?= 12.0

SDK_PATH := $(shell xcrun --sdk iphoneos --show-sdk-path 2>/dev/null)
CXX      := $(shell xcrun --sdk iphoneos -f clang++ 2>/dev/null)

SOURCES := $(wildcard Sources/*.mm)
HEADERS := $(wildcard Sources/*.h)

CXXFLAGS := -std=c++17 -fobjc-arc -fvisibility=hidden -O2 \
            -Wall -Wextra -Wno-unused-parameter -Wno-deprecated-declarations \
            -isysroot "$(SDK_PATH)" $(foreach a,$(ARCHS),-arch $(a)) \
            -miphoneos-version-min=$(MIN_IOS)

LDFLAGS := -dynamiclib -install_name @rpath/lib$(NAME).dylib \
           -framework Foundation -framework UIKit -framework QuartzCore \
           -framework Metal -framework CoreGraphics

.PHONY: all clean

all: $(TARGET)

$(TARGET): $(SOURCES) $(HEADERS) Makefile
	@test -n "$(SDK_PATH)" || { echo "error: không tìm thấy iOS SDK (cần macOS + Xcode)"; exit 1; }
	@mkdir -p $(OUT_DIR)
	"$(CXX)" $(CXXFLAGS) $(LDFLAGS) $(SOURCES) -o $@
	codesign -f -s - $@
	@echo "Built $@"

clean:
	rm -rf $(OUT_DIR)
