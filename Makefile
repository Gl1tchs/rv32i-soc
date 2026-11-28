CPU_CORE := berke:cpu:rv32i_core:0.1.0
SOC_CORE := berke:soc:tangnano20k_soc:0.1.0

CPU_TESTS := alu regfile imm_gen decoder div_unit cpu_core
SOC_TESTS := uart_tx uart_rx soc_top

SW_APP      ?= blink
SW_BIN      := sw/build/program.bin
SW_HEX      := sw/build/program.hex
BOOTROM_HEX := sw/build/bootrom.hex
UART_PORT  ?=
UART_BAUD  ?= 115200
MONITOR    ?= 0
SRAM_JSON  := build/berke_soc_tangnano20k_soc_0.1.0/tangnano20k/berke_soc_tangnano20k_soc_0.1.0.json
FLASH_JSON := build/berke_soc_tangnano20k_soc_0.1.0/tangnano20k_flash/berke_soc_tangnano20k_soc_0.1.0.json

.PHONY: all sw lint test test-cpu build flash flash-sram load diagram clean $(addprefix test-,$(CPU_TESTS) $(SOC_TESTS))

all: sw test build

sw:
	$(MAKE) -C sw APP=$(SW_APP)

lint:
	fusesoc run --target=lint $(CPU_CORE)
	fusesoc run --target=lint $(SOC_CORE)

test: sw
	fusesoc run --target=sim_all $(SOC_CORE)

test-cpu:
	fusesoc run --target=sim_all $(CPU_CORE)

$(addprefix test-,$(CPU_TESTS)): test-%:
	fusesoc run --target=sim_$* $(CPU_CORE)

$(addprefix test-,$(SOC_TESTS)): test-%: sw
	fusesoc run --target=sim_$* $(SOC_CORE)

build: sw
	@if [ -f $(SRAM_JSON) ] && ([ $(SW_HEX) -nt $(SRAM_JSON) ] || [ $(BOOTROM_HEX) -nt $(SRAM_JSON) ]); then rm -f $(SRAM_JSON); fi
	fusesoc run --target=tangnano20k --build $(SOC_CORE)

flash-sram: sw
	@if [ -f $(SRAM_JSON) ] && ([ $(SW_HEX) -nt $(SRAM_JSON) ] || [ $(BOOTROM_HEX) -nt $(SRAM_JSON) ]); then rm -f $(SRAM_JSON); fi
	fusesoc run --target=tangnano20k $(SOC_CORE)

flash: sw
	@if [ -f $(FLASH_JSON) ] && ([ $(SW_HEX) -nt $(FLASH_JSON) ] || [ $(BOOTROM_HEX) -nt $(FLASH_JSON) ]); then rm -f $(FLASH_JSON); fi
	fusesoc run --target=tangnano20k_flash $(SOC_CORE)

load: sw
	python3 scripts/uart_load.py $(SW_BIN) --baud $(UART_BAUD) $(if $(UART_PORT),--port $(UART_PORT)) $(if $(filter 1,$(MONITOR)),--monitor)

clean:
	$(MAKE) -C sw clean
	rm -rf build
