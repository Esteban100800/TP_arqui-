// ============================================================
// RISCV_TB.v  -  Testbench del procesador RISC-V pipeline
// ============================================================
`timescale 1ns / 1ps

module RISCV_TB;

    // ----------------------------------------------------------
    // Señales del DUT
    // ----------------------------------------------------------
    reg clk;
    reg rst;

    // ----------------------------------------------------------
    // Instancia del procesador
    // ----------------------------------------------------------
    RISCV_Top dut (
        .clk (clk),
        .rst (rst)
    );

    // ----------------------------------------------------------
    // Generador de reloj: periodo = 10 ns (100 MHz)
    // ----------------------------------------------------------
    initial clk = 0;
    always #5 clk = ~clk;

    // ----------------------------------------------------------
    // Secuencia de reset y ejecución
    // ----------------------------------------------------------
    initial begin
        // Reset activo por 3 ciclos
        rst = 1;
        repeat(3) @(posedge clk);
        @(negedge clk);
        rst = 0;

        // Correr 30 ciclos para que el pipeline se llene y
        // las 5 instrucciones de prueba completen WB
        repeat(30) @(posedge clk);

        $finish;
    end

    // ----------------------------------------------------------
    // Monitor: imprime PC e instrucción en cada ciclo
    // ----------------------------------------------------------
    initial begin
        $display("Ciclo |  PC  | Instrucción");
        $display("------+------+------------");
    end

    integer ciclo = 0;
    always @(posedge clk) begin
        if (!rst) begin
            $display(" %3d  | %h | %h",
                ciclo,
                dut.if_pc,
                dut.if_instruction);
            ciclo = ciclo + 1;
        end
    end

    // ----------------------------------------------------------
    // Volcado de waveforms para Vivado / GTKWave
    // ----------------------------------------------------------
    initial begin
        $dumpfile("riscv_sim.vcd");
        $dumpvars(0, RISCV_TB);
    end

endmodule
