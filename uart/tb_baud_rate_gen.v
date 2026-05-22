`timescale 1ns/1ps

module tb_baud_rate_gen;
    reg clk;
    reg reset;
    wire baud_tick;

    // Instancia del generador de baud rate
    baud_rate_generator #(
        .CLOCK_FREQ(100000000),
        .BAUD_RATE(9600)
    ) uut (
        .clk(clk),
        .reset(reset),
        .baud_tick(baud_tick)
    );

    initial clk = 0;
    always #5 clk = ~clk; // 100 MHz clock (ajusta si necesitas otro valor)

    initial begin
        reset = 1;
        #20;
        reset = 0;
        $display("Simulando baud_rate_generator...");
        repeat(1000) begin
            @(posedge clk);
            if (baud_tick)
                $display("baud_tick generado en t=%t", $time);
        end
        $finish;
    end
endmodule
