APP       ?= blink

BUILD_DIR := build
HAL_DIR   := hal
LINKER    := $(HAL_DIR)/link.ld

# Resolve APP from apps/<APP>/*.c, tests/<APP>.c, or tests/<APP>/*.c
ifneq ($(wildcard apps/$(APP)/*.c),)
  APP_SRCS := $(wildcard apps/$(APP)/*.c)
else ifneq ($(wildcard tests/$(APP).c),)
  APP_SRCS := tests/$(APP).c
else ifneq ($(wildcard tests/$(APP)/*.c),)
  APP_SRCS := $(wildcard tests/$(APP)/*.c)
else
  $(error Unknown APP '$(APP)'. Available apps: $(notdir $(wildcard apps/*)) | tests: $(basename $(notdir $(wildcard tests/*.c))))
endif

HAL_SRCS_S := $(HAL_DIR)/crt0.S
HAL_SRCS_C := $(HAL_DIR)/uart.c
HAL_HDRS   := $(wildcard $(HAL_DIR)/*.h)

OBJS := $(patsubst %.S,$(BUILD_DIR)/obj/%.o,$(HAL_SRCS_S)) \
        $(patsubst %.c,$(BUILD_DIR)/obj/%.o,$(HAL_SRCS_C) $(APP_SRCS))

APP_ELF := $(BUILD_DIR)/$(APP).elf
APP_BIN := $(BUILD_DIR)/$(APP).bin
APP_HEX := $(BUILD_DIR)/$(APP).hex
APP_DIS := $(BUILD_DIR)/$(APP).dis

# Default outputs expected by FuseSoC and root Makefile
ELF := $(BUILD_DIR)/program.elf
BIN := $(BUILD_DIR)/program.bin
HEX := $(BUILD_DIR)/program.hex
DIS := $(BUILD_DIR)/program.dis

IFLAGS := -I$(HAL_DIR) -I../vendor/nanoprintf

# Auto-detect RV32I toolchain: prefer riscv GCC if installed, else LLVM/Clang + lld
RISCV_PREFIX ?= $(firstword $(foreach p,riscv32-unknown-elf- riscv-none-elf- riscv64-unknown-elf-,$(if $(shell command -v $(p)gcc 2>/dev/null),$(p))))

ifneq ($(RISCV_PREFIX),)
  CC      := $(RISCV_PREFIX)gcc
  LD      := $(RISCV_PREFIX)gcc
  OBJCOPY := $(RISCV_PREFIX)objcopy
  OBJDUMP := $(RISCV_PREFIX)objdump
  SIZE    := $(RISCV_PREFIX)size
  COMMON_FLAGS := -march=rv32im -mabi=ilp32 -ffreestanding -nostdlib -O2 -Wall -Wextra -ffunction-sections -fdata-sections $(IFLAGS)
  ASFLAGS := $(COMMON_FLAGS)
  CFLAGS  := $(COMMON_FLAGS)
  LDFLAGS := $(COMMON_FLAGS) -T $(LINKER) -Wl,--gc-sections
  LINK_CMD = $(LD) $(LDFLAGS) $(OBJS) -o $@
else
  LLVM_BIN ?= $(firstword $(foreach d,/opt/homebrew/opt/llvm@22/bin /opt/homebrew/opt/llvm/bin /usr/local/opt/llvm/bin,$(if $(wildcard $(d)/clang),$(d))))
  LLD_BIN  ?= $(firstword $(foreach d,/opt/homebrew/opt/lld@22/bin /opt/homebrew/opt/lld/bin /usr/local/opt/lld/bin $(LLVM_BIN),$(if $(wildcard $(d)/ld.lld),$(d))))
  CC      := $(if $(LLVM_BIN),$(LLVM_BIN)/clang,clang)
  LD      := $(if $(LLD_BIN),$(LLD_BIN)/ld.lld,ld.lld)
  OBJCOPY := $(if $(LLVM_BIN),$(LLVM_BIN)/llvm-objcopy,llvm-objcopy)
  OBJDUMP := $(if $(LLVM_BIN),$(LLVM_BIN)/llvm-objdump,llvm-objdump)
  SIZE    := $(if $(LLVM_BIN),$(LLVM_BIN)/llvm-size,llvm-size)
  COMMON_FLAGS := --target=riscv32 -march=rv32im -mabi=ilp32 -ffreestanding -nostdlib -O2 -Wall -Wextra -fno-builtin -ffunction-sections -fdata-sections $(IFLAGS)
  ASFLAGS := $(COMMON_FLAGS)
  CFLAGS  := $(COMMON_FLAGS)
  LDFLAGS := -T $(LINKER) --gc-sections
  LINK_CMD = $(LD) $(LDFLAGS) $(OBJS) -o $@
endif

.PHONY: all disasm size list clean

all: $(APP_HEX) $(APP_BIN) $(APP_ELF)
	@cmp -s $(APP_ELF) $(ELF) || cp $(APP_ELF) $(ELF)
	@cmp -s $(APP_BIN) $(BIN) || cp $(APP_BIN) $(BIN)
	@cmp -s $(APP_HEX) $(HEX) || cp $(APP_HEX) $(HEX)

$(BUILD_DIR)/obj/%.o: %.S
	@mkdir -p $(dir $@)
	$(CC) $(ASFLAGS) -c $< -o $@

$(BUILD_DIR)/obj/%.o: %.c $(HAL_HDRS)
	@mkdir -p $(dir $@)
	$(CC) $(CFLAGS) -c $< -o $@

$(APP_ELF): $(OBJS) $(LINKER)
	@mkdir -p $(dir $@)
	$(LINK_CMD)

$(APP_BIN): $(APP_ELF)
	$(OBJCOPY) -O binary $< $@

$(APP_HEX): $(APP_BIN) ../scripts/bin2hex.py
	python3 ../scripts/bin2hex.py $< $@

disasm: $(APP_ELF)
	$(OBJDUMP) -d -M numeric --mattr=+m $(APP_ELF) > $(APP_DIS)
	@cp $(APP_DIS) $(DIS)
	@echo "Wrote $(APP_DIS)"

size: $(APP_ELF)
	$(SIZE) $(APP_ELF)

list:
	@echo "Apps:  $(notdir $(wildcard apps/*))"
	@echo "Tests: $(basename $(notdir $(wildcard tests/*.c)))"

clean:
	rm -rf $(BUILD_DIR)
