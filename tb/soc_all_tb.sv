module soc_all_tb;

    alu_tb u_alu ();
    regfile_tb u_regfile ();
    imm_gen_tb u_imm_gen ();
    decoder_tb u_decoder ();
    div_unit_tb u_div_unit ();
    cpu_core_tb u_cpu_core ();
    uart_tx_tb u_uart_tx ();
    uart_rx_tb u_uart_rx ();
    uart_bootloader_tb u_uart_bootloader ();
    soc_top_tb u_soc_top ();

    initial begin
        wait (u_alu.tb_done && u_regfile.tb_done && u_imm_gen.tb_done &&
              u_decoder.tb_done && u_div_unit.tb_done && u_cpu_core.tb_done &&
              u_uart_tx.tb_done && u_uart_rx.tb_done &&
              u_uart_bootloader.tb_done && u_soc_top.tb_done);
        $display("=============================================");
        $display("PASS: All 10 CPU + SoC testbenches passed.");
        $display("=============================================");
        $finish;
    end

endmodule
