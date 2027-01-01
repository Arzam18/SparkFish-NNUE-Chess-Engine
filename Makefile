# SparkFish 4.1 Beta Cross-Platform & Automatch Makefile
#
# Directory layout:
#   src/main.cpp, src/arch_core.cpp, src/*.hpp, src/syzygy/tbprobe.c
#   (also works when placed directly inside src/)
#
# Main targets:
#   - Linux x86-64 automatch (Clang + opt Full LTO, optional PGO=1):
#       make [automatch] [PGO=1] [STATIC=1] [EXE=SparkFish-4.1-Beta-automatch] [EVALFILE=Fish_123026FTRP3.bin]
#   - Linux x86-64 automatch fallback (GCC namespace-isolated):
#       make automatch-gcc [STATIC=1] [EXE=SparkFish-4.1-Beta-automatch] [EVALFILE=Fish_123026FTRP3.bin]
#   - Single-tier native / OpenBench build:
#       make openbench EXE=<out> EVALFILE=<path/to/net.bin>
#   - ARM64 / macOS / Android single-tier targets:
#       make linux-arm64 | make macos-arm64 | make macos-x64 | make android-arm64
#   - Download default weights:
#       make net
#   - Offline / no-embed build:
#       make NO_NET=1

ENGINE_VERSION   := SparkFish 4.1 Beta
ifneq ($(wildcard src/main.cpp),)
    SRC_DIR := src
else
    SRC_DIR := .
endif
SYZYGY_DIR       := $(SRC_DIR)/syzygy
MAIN_SRC         := $(SRC_DIR)/main.cpp
CORE_SRC         := $(SRC_DIR)/arch_core.cpp
TB_SRC           := $(SYZYGY_DIR)/tbprobe.c

DEFAULT_NET_FILE := Fish_123026FTRP3.bin
DEFAULT_NET_URL  := https://huggingface.co/datasets/Charles102221/SparkFish-network/resolve/main/Fish_123026FTRP3.bin

UNAME_S := $(shell uname -s 2>/dev/null || echo Unknown)
UNAME_M := $(shell uname -m 2>/dev/null || echo x86_64)

ifeq ($(ANDROID),1)
    TARGET_OS := android
else ifeq ($(OS),Windows_NT)
    TARGET_OS := windows
else ifeq ($(UNAME_S),Darwin)
    TARGET_OS := macos
else
    TARGET_OS := linux
endif

OPT       ?= opt
PROFDATA  ?= llvm-profdata
PGO       ?= 0
PGO_DEPTH ?= 14
NO_NET    ?= 0

# Auto-select Clang when available; fall back to GCC on pure-GCC hosts
HAS_CLANGXX := $(shell command -v clang++ >/dev/null 2>&1 && echo 1)
HAS_CLANG   := $(shell command -v clang >/dev/null 2>&1 && echo 1)
HAS_OPT     := $(shell command -v $(OPT) >/dev/null 2>&1 && echo 1)

ifneq ($(filter default undefined,$(origin CXX)),)
    ifeq ($(HAS_CLANGXX),1)
        CXX := clang++
    else
        CXX := g++
    endif
endif

ifneq ($(filter default undefined,$(origin CC)),)
    ifeq ($(HAS_CLANG),1)
        CC := clang
    else
        CC := gcc
    endif
endif

GCC_CXX := $(if $(findstring g++,$(CXX)),$(CXX),g++)
GCC_CC  := $(if $(findstring gcc,$(CC)),$(CC),gcc)

ifeq ($(TARGET_OS),windows)
    EXE ?= SparkFish-4.1-Beta-automatch.exe
else
    EXE ?= SparkFish-4.1-Beta-automatch
endif

COMMON_CXXFLAGS := -std=c++20 -O3 -DNDEBUG -Wall -Wextra -Wno-unused-parameter -I$(SRC_DIR) -I$(SYZYGY_DIR)
COMMON_CFLAGS   := -std=c11 -O3 -DNDEBUG -Wno-deprecated-declarations -Wno-macro-redefined -I$(SRC_DIR) -I$(SYZYGY_DIR)
LDFLAGS         :=

ifeq ($(SPSA),1)
    COMMON_CXXFLAGS += -DSPARKFISH_SPSA
endif

ifeq ($(TARGET_OS),windows)
    LDFLAGS += -static -static-libgcc -static-libstdc++ -Wl,--stack,8388608 -lpthread
else ifeq ($(TARGET_OS),macos)
    COMMON_CXXFLAGS += -pthread
    LDFLAGS         += -pthread -Wl,-stack_size,0x800000
else ifeq ($(TARGET_OS),android)
    COMMON_CXXFLAGS += -pthread
    LDFLAGS         += -static-libstdc++ -pthread
else
    COMMON_CXXFLAGS += -pthread
    LDFLAGS         += -pthread
    ifeq ($(STATIC),1)
        LDFLAGS += -static-libstdc++ -static-libgcc
    endif
endif

# Single shared embedded NNUE resolution (EVALFILE=... > local net > auto-download unless NO_NET=1)
NET_PREREQ     :=
EMBED_EVALFILE :=
ifneq ($(strip $(EVALFILE)),)
    EMBED_EVALFILE := $(subst \,/,$(EVALFILE))
else ifneq ($(wildcard $(DEFAULT_NET_FILE)),)
    EMBED_EVALFILE := $(DEFAULT_NET_FILE)
else ifneq ($(wildcard $(SRC_DIR)/$(DEFAULT_NET_FILE)),)
    EMBED_EVALFILE := $(SRC_DIR)/$(DEFAULT_NET_FILE)
else ifneq ($(NO_NET),1)
    EMBED_EVALFILE := $(DEFAULT_NET_FILE)
    NET_PREREQ     := net
endif

EMBED_FLAGS :=
ifneq ($(strip $(EMBED_EVALFILE)),)
    EMBED_FLAGS := -DSPARKFISH_EMBED_NNUE "-DSPARKFISH_EVALFILE=\"$(EMBED_EVALFILE)\""
endif

BUILD_DIR := build_make_tmp

AVX512_FLAGS := -mavx512f -mavx512bw -mavx512vl -mavx512dq -mavx2 -mbmi2 -mfma -mpopcnt
BMI2_FLAGS   := -mavx2 -mbmi2 -mfma -mpopcnt
AVX2_FLAGS   := -mavx2 -mfma -mpopcnt -DVALKYRIE_NO_PEXT
SSE41_FLAGS  := -msse4.1 -mpopcnt -DVALKYRIE_NO_PEXT

# Default target: Clang+opt automatch when both exist, GCC automatch fallback on pure-GCC x86-64, openbench on non-x86
ifeq ($(filter x86_64 amd64 AMD64,$(UNAME_M)),)
    DEFAULT_TARGET := openbench
else ifneq ($(findstring clang,$(CXX)),)
    ifeq ($(HAS_OPT),1)
        DEFAULT_TARGET := automatch
    else
        DEFAULT_TARGET := automatch-gcc
    endif
else
    DEFAULT_TARGET := automatch-gcc
endif

.PHONY: all net automatch automatch-gcc openbench native linux-arm64 macos-arm64 macos-x64 android-arm64 clean

all: $(DEFAULT_TARGET)

net:
	@if [ ! -f "$(DEFAULT_NET_FILE)" ]; then \
		echo "Downloading $(ENGINE_VERSION) NNUE weights to $(DEFAULT_NET_FILE)..."; \
		if command -v curl >/dev/null 2>&1; then \
			curl -fL --retry 3 --retry-delay 5 "$(DEFAULT_NET_URL)" -o "$(DEFAULT_NET_FILE).tmp"; \
		elif command -v wget >/dev/null 2>&1; then \
			wget -O "$(DEFAULT_NET_FILE).tmp" "$(DEFAULT_NET_URL)"; \
		else \
			echo "Error: neither curl nor wget is available to download $(DEFAULT_NET_URL)"; \
			exit 1; \
		fi; \
		NET_SIZE=$$(wc -c < "$(DEFAULT_NET_FILE).tmp"); \
		if [ "$$NET_SIZE" -lt 110000000 ]; then \
			echo "Error: downloaded NNUE file is unexpectedly small ($$NET_SIZE bytes)."; \
			rm -f "$(DEFAULT_NET_FILE).tmp"; \
			exit 1; \
		fi; \
		mv "$(DEFAULT_NET_FILE).tmp" "$(DEFAULT_NET_FILE)"; \
		echo "Downloaded $(DEFAULT_NET_FILE) ($$NET_SIZE bytes)."; \
	fi

# Four-tier x86-64 automatch binary (Clang + opt internalize Full LTO, optional per-tier PGO=1)
automatch: $(NET_PREREQ)
	@mkdir -p $(BUILD_DIR)
	$(CC) $(COMMON_CFLAGS) -mpopcnt -mno-avx -mno-sse4.1 -c $(TB_SRC) -o $(BUILD_DIR)/tbprobe_base.o
	$(CXX) $(COMMON_CXXFLAGS) $(EMBED_FLAGS) -mno-avx -mno-sse4.1 -c $(MAIN_SRC) -o $(BUILD_DIR)/main_dispatch.o
	@if [ "$(PGO)" = "1" ]; then \
	    echo "[PGO] Collecting per-tier profiles on host CPU..."; \
	    $(CXX) $(COMMON_CXXFLAGS) $(EMBED_FLAGS) -DSPARKFISH_EMBED_ONLY -mno-avx -mno-sse4.1 -c $(MAIN_SRC) -o $(BUILD_DIR)/pgo_embed.o; \
	    printf 'extern "C" int sparkfish_entry_bmi2(int,char**); int main(int c,char**v){return sparkfish_entry_bmi2(c,v);}\n' > $(BUILD_DIR)/stub_bmi2.cpp; \
	    printf 'extern "C" int sparkfish_entry_avx2(int,char**); int main(int c,char**v){return sparkfish_entry_avx2(c,v);}\n' > $(BUILD_DIR)/stub_avx2.cpp; \
	    printf 'extern "C" int sparkfish_entry_sse41(int,char**); int main(int c,char**v){return sparkfish_entry_sse41(c,v);}\n' > $(BUILD_DIR)/stub_sse41.cpp; \
	    $(CXX) $(COMMON_CXXFLAGS) $(EMBED_FLAGS) $(SSE41_FLAGS) -DSPARKFISH_ARCH_ENTRY=sparkfish_entry_sse41 -DSPARKFISH_ARCH_NAME=\"sse41\" -fprofile-generate=$(BUILD_DIR)/prof_sse41 $(CORE_SRC) $(BUILD_DIR)/stub_sse41.cpp $(BUILD_DIR)/pgo_embed.o $(BUILD_DIR)/tbprobe_base.o -o $(BUILD_DIR)/pgo_sse41 $(LDFLAGS) && $(BUILD_DIR)/pgo_sse41 bench $(PGO_DEPTH) >/dev/null && $(PROFDATA) merge -output=$(BUILD_DIR)/sse41.profdata $(BUILD_DIR)/prof_sse41; \
	    PGO_SSE41="-fprofile-use=$(BUILD_DIR)/sse41.profdata -Wno-profile-instr-unprofiled"; \
	    if grep -q "avx2" /proc/cpuinfo 2>/dev/null; then \
	        $(CXX) $(COMMON_CXXFLAGS) $(EMBED_FLAGS) $(AVX2_FLAGS) -DSPARKFISH_ARCH_ENTRY=sparkfish_entry_avx2 -DSPARKFISH_ARCH_NAME=\"avx2\" -fprofile-generate=$(BUILD_DIR)/prof_avx2 $(CORE_SRC) $(BUILD_DIR)/stub_avx2.cpp $(BUILD_DIR)/pgo_embed.o $(BUILD_DIR)/tbprobe_base.o -o $(BUILD_DIR)/pgo_avx2 $(LDFLAGS) && $(BUILD_DIR)/pgo_avx2 bench $(PGO_DEPTH) >/dev/null && $(PROFDATA) merge -output=$(BUILD_DIR)/avx2.profdata $(BUILD_DIR)/prof_avx2; \
	        PGO_AVX2="-fprofile-use=$(BUILD_DIR)/avx2.profdata -Wno-profile-instr-unprofiled"; \
	    else \
	        PGO_AVX2="$$PGO_SSE41"; \
	    fi; \
	    if grep -q "bmi2" /proc/cpuinfo 2>/dev/null && grep -q "avx2" /proc/cpuinfo 2>/dev/null; then \
	        $(CXX) $(COMMON_CXXFLAGS) $(EMBED_FLAGS) $(BMI2_FLAGS) -DSPARKFISH_ARCH_ENTRY=sparkfish_entry_bmi2 -DSPARKFISH_ARCH_NAME=\"bmi2\" -fprofile-generate=$(BUILD_DIR)/prof_bmi2 $(CORE_SRC) $(BUILD_DIR)/stub_bmi2.cpp $(BUILD_DIR)/pgo_embed.o $(BUILD_DIR)/tbprobe_base.o -o $(BUILD_DIR)/pgo_bmi2 $(LDFLAGS) && $(BUILD_DIR)/pgo_bmi2 bench $(PGO_DEPTH) >/dev/null && $(PROFDATA) merge -output=$(BUILD_DIR)/bmi2.profdata $(BUILD_DIR)/prof_bmi2; \
	        PGO_BMI2="-fprofile-use=$(BUILD_DIR)/bmi2.profdata -Wno-profile-instr-unprofiled"; \
	    else \
	        PGO_BMI2="$$PGO_AVX2"; \
	    fi; \
	    if grep -q "avx512bw" /proc/cpuinfo 2>/dev/null && grep -q "avx512vl" /proc/cpuinfo 2>/dev/null; then \
	        printf 'extern "C" int sparkfish_entry_avx512(int,char**); int main(int c,char**v){return sparkfish_entry_avx512(c,v);}\n' > $(BUILD_DIR)/stub_avx512.cpp; \
	        $(CXX) $(COMMON_CXXFLAGS) $(EMBED_FLAGS) $(AVX512_FLAGS) -DSPARKFISH_ARCH_ENTRY=sparkfish_entry_avx512 -DSPARKFISH_ARCH_NAME=\"avx512\" -fprofile-generate=$(BUILD_DIR)/prof_avx512 $(CORE_SRC) $(BUILD_DIR)/stub_avx512.cpp $(BUILD_DIR)/pgo_embed.o $(BUILD_DIR)/tbprobe_base.o -o $(BUILD_DIR)/pgo_avx512 $(LDFLAGS) && $(BUILD_DIR)/pgo_avx512 bench $(PGO_DEPTH) >/dev/null && $(PROFDATA) merge -output=$(BUILD_DIR)/avx512.profdata $(BUILD_DIR)/prof_avx512; \
	        PGO_AVX512="-fprofile-use=$(BUILD_DIR)/avx512.profdata -Wno-profile-instr-unprofiled"; \
	    else \
	        PGO_AVX512="$$PGO_BMI2"; \
	    fi; \
	else \
	    PGO_AVX512=""; PGO_BMI2=""; PGO_AVX2=""; PGO_SSE41=""; \
	fi; \
	$(CXX) $(COMMON_CXXFLAGS) $(EMBED_FLAGS) $(AVX512_FLAGS) -flto $$PGO_AVX512 -DSPARKFISH_ARCH_ENTRY=sparkfish_entry_avx512 -DSPARKFISH_ARCH_NAME=\"avx512\" -c $(CORE_SRC) -o $(BUILD_DIR)/avx512_pre.bc && \
	$(OPT) -passes="internalize,lto<O3>" -internalize-public-api-list=sparkfish_entry_avx512 $(BUILD_DIR)/avx512_pre.bc -o $(BUILD_DIR)/avx512_lto.bc && \
	$(CXX) -O3 $(AVX512_FLAGS) -c $(BUILD_DIR)/avx512_lto.bc -o $(BUILD_DIR)/arch_avx512.o && \
	$(CXX) $(COMMON_CXXFLAGS) $(EMBED_FLAGS) $(BMI2_FLAGS) -flto $$PGO_BMI2 -DSPARKFISH_ARCH_ENTRY=sparkfish_entry_bmi2 -DSPARKFISH_ARCH_NAME=\"bmi2\" -c $(CORE_SRC) -o $(BUILD_DIR)/bmi2_pre.bc && \
	$(OPT) -passes="internalize,lto<O3>" -internalize-public-api-list=sparkfish_entry_bmi2 $(BUILD_DIR)/bmi2_pre.bc -o $(BUILD_DIR)/bmi2_lto.bc && \
	$(CXX) -O3 $(BMI2_FLAGS) -c $(BUILD_DIR)/bmi2_lto.bc -o $(BUILD_DIR)/arch_bmi2.o && \
	$(CXX) $(COMMON_CXXFLAGS) $(EMBED_FLAGS) $(AVX2_FLAGS) -flto $$PGO_AVX2 -DSPARKFISH_ARCH_ENTRY=sparkfish_entry_avx2 -DSPARKFISH_ARCH_NAME=\"avx2\" -c $(CORE_SRC) -o $(BUILD_DIR)/avx2_pre.bc && \
	$(OPT) -passes="internalize,lto<O3>" -internalize-public-api-list=sparkfish_entry_avx2 $(BUILD_DIR)/avx2_pre.bc -o $(BUILD_DIR)/avx2_lto.bc && \
	$(CXX) -O3 $(AVX2_FLAGS) -c $(BUILD_DIR)/avx2_lto.bc -o $(BUILD_DIR)/arch_avx2.o && \
	$(CXX) $(COMMON_CXXFLAGS) $(EMBED_FLAGS) $(SSE41_FLAGS) -flto $$PGO_SSE41 -DSPARKFISH_ARCH_ENTRY=sparkfish_entry_sse41 -DSPARKFISH_ARCH_NAME=\"sse41\" -c $(CORE_SRC) -o $(BUILD_DIR)/sse41_pre.bc && \
	$(OPT) -passes="internalize,lto<O3>" -internalize-public-api-list=sparkfish_entry_sse41 $(BUILD_DIR)/sse41_pre.bc -o $(BUILD_DIR)/sse41_lto.bc && \
	$(CXX) -O3 $(SSE41_FLAGS) -c $(BUILD_DIR)/sse41_lto.bc -o $(BUILD_DIR)/arch_sse41.o
	$(CXX) -O3 $(BUILD_DIR)/main_dispatch.o $(BUILD_DIR)/arch_sse41.o $(BUILD_DIR)/arch_avx2.o $(BUILD_DIR)/arch_bmi2.o $(BUILD_DIR)/arch_avx512.o $(BUILD_DIR)/tbprobe_base.o -o "$(EXE)" $(LDFLAGS)
	@rm -rf $(BUILD_DIR)

# Four-tier x86-64 automatch fallback for GCC toolchains without LLVM opt
automatch-gcc: $(NET_PREREQ)
	@mkdir -p $(BUILD_DIR)
	$(GCC_CC) $(COMMON_CFLAGS) -mpopcnt -mno-avx -mno-sse4.1 -c $(TB_SRC) -o $(BUILD_DIR)/tbprobe_base.o
	$(GCC_CXX) $(COMMON_CXXFLAGS) $(EMBED_FLAGS) -mno-avx -mno-sse4.1 -c $(MAIN_SRC) -o $(BUILD_DIR)/main_dispatch.o
	$(GCC_CXX) $(COMMON_CXXFLAGS) $(EMBED_FLAGS) $(AVX512_FLAGS) -DSPARKFISH_ARCH_NS=valkyrie_avx512 -DSPARKFISH_ARCH_ENTRY=sparkfish_entry_avx512 -DSPARKFISH_ARCH_NAME=\"avx512\" -c $(CORE_SRC) -o $(BUILD_DIR)/arch_avx512.o
	$(GCC_CXX) $(COMMON_CXXFLAGS) $(EMBED_FLAGS) $(BMI2_FLAGS) -DSPARKFISH_ARCH_NS=valkyrie_bmi2 -DSPARKFISH_ARCH_ENTRY=sparkfish_entry_bmi2 -DSPARKFISH_ARCH_NAME=\"bmi2\" -c $(CORE_SRC) -o $(BUILD_DIR)/arch_bmi2.o
	$(GCC_CXX) $(COMMON_CXXFLAGS) $(EMBED_FLAGS) $(AVX2_FLAGS) -DSPARKFISH_ARCH_NS=valkyrie_avx2 -DSPARKFISH_ARCH_ENTRY=sparkfish_entry_avx2 -DSPARKFISH_ARCH_NAME=\"avx2\" -c $(CORE_SRC) -o $(BUILD_DIR)/arch_avx2.o
	$(GCC_CXX) $(COMMON_CXXFLAGS) $(EMBED_FLAGS) $(SSE41_FLAGS) -DSPARKFISH_ARCH_NS=valkyrie_sse41 -DSPARKFISH_ARCH_ENTRY=sparkfish_entry_sse41 -DSPARKFISH_ARCH_NAME=\"sse41\" -c $(CORE_SRC) -o $(BUILD_DIR)/arch_sse41.o
	$(GCC_CXX) -O3 $(BUILD_DIR)/main_dispatch.o $(BUILD_DIR)/arch_sse41.o $(BUILD_DIR)/arch_avx2.o $(BUILD_DIR)/arch_bmi2.o $(BUILD_DIR)/arch_avx512.o $(BUILD_DIR)/tbprobe_base.o -o "$(EXE)" $(LDFLAGS)
	@rm -rf $(BUILD_DIR)

# Single-tier native build (for OpenBench / ARM64 / macOS / Android)
ARCH_FLAGS ?= -march=native
LTO        ?= 1
SINGLE_LTO := $(if $(filter 1,$(LTO)),-flto,)

openbench: $(NET_PREREQ)
	@mkdir -p $(BUILD_DIR)
	$(CC) $(COMMON_CFLAGS) $(ARCH_FLAGS) -c $(TB_SRC) -o $(BUILD_DIR)/tbprobe_single.o
	$(CXX) $(COMMON_CXXFLAGS) $(EMBED_FLAGS) $(ARCH_FLAGS) $(SINGLE_LTO) -DSPARKFISH_SINGLE_ARCH $(MAIN_SRC) $(CORE_SRC) $(BUILD_DIR)/tbprobe_single.o -o "$(EXE)" $(LDFLAGS) $(SINGLE_LTO)
	@rm -rf $(BUILD_DIR)

native:
	$(MAKE) openbench ARCH_FLAGS="-march=native" EXE="$(EXE)" EVALFILE="$(EVALFILE)" LTO="$(LTO)" NO_NET="$(NO_NET)"

linux-arm64:
	$(MAKE) openbench ARCH_FLAGS="-march=armv8-a+simd" EXE="$(if $(filter SparkFish-4.1-Beta-automatch,$(EXE)),sparkfish-4.1-beta-linux-arm64,$(EXE))" EVALFILE="$(EVALFILE)" NO_NET="$(NO_NET)"

macos-arm64:
	$(MAKE) openbench CXX=clang++ CC=clang ARCH_FLAGS="-arch arm64" LTO=0 EXE="$(if $(filter SparkFish-4.1-Beta-automatch,$(EXE)),sparkfish-4.1-beta-macos-arm64,$(EXE))" EVALFILE="$(EVALFILE)" NO_NET="$(NO_NET)"

macos-x64:
	$(MAKE) openbench CXX=clang++ CC=clang ARCH_FLAGS="-arch x86_64 -mavx2 -mbmi2 -mfma -mpopcnt" LTO=0 EXE="$(if $(filter SparkFish-4.1-Beta-automatch,$(EXE)),sparkfish-4.1-beta-macos-x86_64-avx2,$(EXE))" EVALFILE="$(EVALFILE)" NO_NET="$(NO_NET)"

android-arm64:
	$(MAKE) openbench ANDROID=1 ARCH_FLAGS="-march=armv8-a+simd" LTO=0 EXE="$(if $(filter SparkFish-4.1-Beta-automatch,$(EXE)),sparkfish-4.1-beta-android-arm64,$(EXE))" EVALFILE="$(EVALFILE)" NO_NET="$(NO_NET)"

clean:
	rm -rf $(BUILD_DIR) SparkFish SparkFish.exe SparkFish-4.1-Beta-* sparkfish-4.1-*
