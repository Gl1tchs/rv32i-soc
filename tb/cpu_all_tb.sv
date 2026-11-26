module cpu_all_tb;

    alu_tb      u_alu ();
    regfile_tb  u_regfile ();
    imm_gen_tb  u_imm_gen ();
    decoder_tb  u_decoder ();
    cpu_core_tb u_cpu_core ();

    initial begin
        wait (u_alu.tb_done && u_regfile.tb_done && u_imm_gen.tb_done &&
              u_decoder.tb_done && u_cpu_core.tb_done);
        $display("=============================================");
        $display("PASS: All 5 CPU testbenches passed!");
        $display("=============================================");
        $finish;
    end

endmodule
