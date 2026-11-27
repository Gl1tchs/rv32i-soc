BUILD_DIR := build
ELF       := $(BUILD_DIR)/program.elf
BIN       := $(BUILD_DIR)/program.bin
HEX       := $(BUILD_DIR)/program.hex
DIS       := $(BUILD_DIR)/program.dis

OBJS      := $(BUILD_DIR)/crt0.o $(BUILD_DIR)/main.o

# Auto-detect RV32I binutils/linker toolchain: prefer riscv GCC if installed, else LLVM/Clang + lld
RISCV_PREFIX ?= $(firstword $(foreach p,riscv32-unknown-elf- riscv-none-elf- riscv64-unknown-elf-,$(if $(shell command -v $(p)gcc 2>/dev/null),$(p))))

ifneq ($(RISCV_PREFIX),)
  CC      := $(RISCV_PREFIX)gcc
  LD      := $(RISCV_PREFIX)gcc
  OBJCOPY := $(RISCV_PREFIX)objcopy
  OBJDUMP := $(RISCV_PREFIX)objdump
  SIZE    := $(RISCV_PREFIX)size
  ASFLAGS := -march=rv32i -mabi=ilp32 -ffreestanding -nostdlib -O2 -ffunction-sections -fdata-sections
  LDFLAGS := $(ASFLAGS) -T link.ld -Wl,--gc-sections
  LINK_CMD = $(LD) $(LDFLAGS) $(OBJS) -o $(ELF)
else
  LLVM_BIN ?= $(firstword $(foreach d,/opt/homebrew/opt/llvm@22/bin /opt/homebrew/opt/llvm/bin /usr/local/opt/llvm/bin,$(if $(wildcard $(d)/clang),$(d))))
  LLD_BIN  ?= $(firstword $(foreach d,/opt/homebrew/opt/lld@22/bin /opt/homebrew/opt/lld/bin /usr/local/opt/lld/bin $(LLVM_BIN),$(if $(wildcard $(d)/ld.lld),$(d))))
  CC      := $(if $(LLVM_BIN),$(LLVM_BIN)/clang,clang)
  LD      := $(if $(LLD_BIN),$(LLD_BIN)/ld.lld,ld.lld)
  OBJCOPY := $(if $(LLVM_BIN),$(LLVM_BIN)/llvm-objcopy,llvm-objcopy)
  OBJDUMP := $(if $(LLVM_BIN),$(LLVM_BIN)/llvm-objdump,llvm-objdump)
  SIZE    := $(if $(LLVM_BIN),$(LLVM_BIN)/llvm-size,llvm-size)
  ASFLAGS := --target=riscv32 -march=rv32i -mabi=ilp32 -ffreestanding -nostdlib -O2 -ffunction-sections -fdata-sections
  LDFLAGS := -T link.ld --gc-sections
  LINK_CMD = $(LD) $(LDFLAGS) $(OBJS) -o $(ELF)
endif

ZIG ?= zig
ZIG_FLAGS := -target riscv32-freestanding -mcpu=generic_rv32 -OReleaseSmall \
             -fsingle-threaded -fno-stack-check -fno-stack-protector \
             -ffunction-sections --cache-dir $(BUILD_DIR)/zig-cache

.PHONY: all disasm size clean

all: $(HEX)

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

$(BUILD_DIR)/crt0.o: crt0.S | $(BUILD_DIR)
	$(CC) $(ASFLAGS) -c $< -o $@

$(BUILD_DIR)/main.o: main.zig soc.zig | $(BUILD_DIR)
	$(ZIG) build-obj $(ZIG_FLAGS) -femit-bin=$@ main.zig

$(ELF): $(OBJS) link.ld
	$(LINK_CMD)

$(BIN): $(ELF)
	$(OBJCOPY) -O binary $< $@

$(HEX): $(BIN) ../scripts/bin2hex.py
	python3 ../scripts/bin2hex.py $< $@

disasm: $(ELF)
	$(OBJDUMP) -d -M numeric $(ELF) > $(DIS)
	@echo "Wrote $(DIS)"

size: $(ELF)
	$(SIZE) $(ELF)

clean:
	rm -rf $(BUILD_DIR)
