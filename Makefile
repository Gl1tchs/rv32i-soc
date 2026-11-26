CPU_CORE := berke:cpu:rv32i_core:0.1.0
SOC_CORE := berke:soc:tangnano20k_soc:0.1.0

CPU_TESTS := alu regfile imm_gen decoder cpu_core
SOC_TESTS := uart_tx soc_top

SW_HEX     := sw/build/program.hex
SRAM_JSON  := build/berke_soc_tangnano20k_soc_0.1.0/tangnano20k/berke_soc_tangnano20k_soc_0.1.0.json
FLASH_JSON := build/berke_soc_tangnano20k_soc_0.1.0/tangnano20k_flash/berke_soc_tangnano20k_soc_0.1.0.json

.PHONY: all sw lint test test-cpu build flash flash-sram diagram clean $(addprefix test-,$(CPU_TESTS) $(SOC_TESTS))

all: sw test build

sw:
	$(MAKE) -C sw

lint:
	fusesoc run --target=lint $(CPU_CORE)
	fusesoc run --target=lint $(SOC_CORE)

test:
	fusesoc run --target=sim_all $(SOC_CORE)

test-cpu:
	fusesoc run --target=sim_all $(CPU_CORE)

$(addprefix test-,$(CPU_TESTS)): test-%:
	fusesoc run --target=sim_$* $(CPU_CORE)

$(addprefix test-,$(SOC_TESTS)): test-%:
	fusesoc run --target=sim_$* $(SOC_CORE)

build: sw
	@if [ -f $(SRAM_JSON) ] && [ $(SW_HEX) -nt $(SRAM_JSON) ]; then rm -f $(SRAM_JSON); fi
	fusesoc run --target=tangnano20k --build $(SOC_CORE)

flash-sram: sw
	@if [ -f $(SRAM_JSON) ] && [ $(SW_HEX) -nt $(SRAM_JSON) ]; then rm -f $(SRAM_JSON); fi
	fusesoc run --target=tangnano20k $(SOC_CORE)

flash: sw
	@if [ -f $(FLASH_JSON) ] && [ $(SW_HEX) -nt $(FLASH_JSON) ]; then rm -f $(FLASH_JSON); fi
	fusesoc run --target=tangnano20k_flash $(SOC_CORE)

RTL_SRCS := rtl/cpu_pkg.sv rtl/alu.sv rtl/regfile.sv rtl/imm_gen.sv rtl/decoder.sv \
            rtl/cpu_core.sv rtl/imem.sv rtl/dmem.sv rtl/uart_tx.sv rtl/soc_top.sv
DIAG_DIR := docs/diagrams
DIAG_MODS := soc_top cpu_core alu decoder uart_tx

diagram:
	mkdir -p $(DIAG_DIR)
	yosys -q -m slang -p '\
		read_slang --keep-hierarchy -DSYNTHESIS -GHEX_FILE="" --top soc_top $(RTL_SRCS); \
		rename cpu_core$$soc_top.u_core cpu_core; \
		rename alu$$soc_top.u_core.u_alu alu; \
		rename regfile$$soc_top.u_core.u_regfile regfile; \
		rename imm_gen$$soc_top.u_core.u_imm_gen imm_gen; \
		rename decoder$$soc_top.u_core.u_decoder decoder; \
		rename imem$$soc_top.u_imem imem; \
		rename dmem$$soc_top.u_dmem dmem; \
		rename uart_tx$$soc_top.u_uart_tx uart_tx; \
		proc; opt -fast; \
		show -format dot -colors 2 -width -stretch -prefix $(DIAG_DIR)/soc_top soc_top; \
		show -format dot -colors 2 -width -stretch -prefix $(DIAG_DIR)/cpu_core cpu_core; \
		show -format dot -colors 2 -width -stretch -prefix $(DIAG_DIR)/alu alu; \
		show -format dot -colors 2 -width -stretch -prefix $(DIAG_DIR)/decoder decoder; \
		show -format dot -colors 2 -width -stretch -prefix $(DIAG_DIR)/uart_tx uart_tx;'
	@for m in $(DIAG_MODS); do \
		dot -Tsvg $(DIAG_DIR)/$$m.dot -o $(DIAG_DIR)/$$m.svg && \
		dot -Tpng -Gdpi=150 $(DIAG_DIR)/$$m.dot -o $(DIAG_DIR)/$$m.png; \
	done
	@echo "Generated diagrams in $(DIAG_DIR)/"

clean:
	$(MAKE) -C sw clean
	rm -rf build
